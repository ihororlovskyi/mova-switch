import AppKit
import Carbon
import MovaSwitchCore

/// Runs the detector on each finished word and, on a wrong-layout verdict,
/// retypes the word and switches the input source.
final class Corrector {
  private let settings: Settings
  private let history: CorrectionHistory
  private let exceptions: Exceptions
  private let lexicon = SpellCheckerLexicon()
  private var held = HeldWords()
  private(set) var correctionCount = 0
  var onCorrection: (() -> Void)?
  /// A fix was undone, so there is a new exception.
  var onUndo: (() -> Void)?
  /// The key that undoes the last fix, nil when there is none to undo.
  var onUndoKeyChange: ((UInt16?) -> Void)?

  private struct Undo {
    let fix: LastFix
    let previous: InputSources.Layout
    let record: Int?
    let caret: KeyboardMonitor.Caret
    /// `Typist.keyDownCount` when no key but Cmd-Z was pressed since the fix. It also counts
    /// the keys that Secure Input hides from the tap.
    let keyDownLimit: Int
    let time = ContinuousClock.now
  }
  private var undo: Undo?
  private var undoTimer: Timer?
  private lazy var undoKey = UndoKey { [weak self] in self?.undoPressed($0) }

  init(settings: Settings, history: CorrectionHistory, exceptions: Exceptions) {
    self.settings = settings
    self.history = history
    self.exceptions = exceptions
    settings.startCorrectionTotal(from: history.entries().count)
  }

  /// Languages whose spell-checker dictionary is not on this Mac; fixes are off until it is.
  var missingDictionaries: [Language] {
    [.english, .ukrainian].filter { !lexicon.isReady(for: $0) }
  }

  func wordFinished(_ strokes: [KeyStroke], caret: KeyboardMonitor.Caret) {
    guard settings.isEnabled, Permissions.canPost, missingDictionaries.isEmpty,
          let current = InputSources.current(),
          let alternative = InputSources.alternative(to: current.keyMap.language),
          let word = current.keyMap.render(strokes), !exceptions.contains(word) else {
      held.reset()
      return
    }
    let typed = held.typed(in: current.keyMap.id) + word
    let decision = held.resolve(
      Detector.decide(
        strokes: strokes,
        current: current.keyMap,
        alternative: alternative.keyMap,
        lexicon: lexicon
      ),
      typed: word,
      currentLayoutID: current.keyMap.id
    )
    guard case let .replace(replacement, deleteCount, _) = decision, !IsSecureEventInputEnabled() else { return }
    // Checked last, since the dictionaries take time. When the next word is already being
    // typed, this one waits for it; any other input resets the held words.
    guard caret.isInPlace() else {
      _ = held.resolve(.hold(replacement: replacement), typed: typed, currentLayoutID: current.keyMap.id)
      return
    }
    // The Space that ended the word is already in the text: delete it too and type it again.
    let keyDownCount = Typist.keyDownCount
    let presses = Typist.retype(deleteCount: deleteCount + 1, text: replacement + " ")
    InputSources.select(alternative)
    correctionCount += 1
    settings.correctionTotal += 1
    let record = settings.recordsWords ? history.record(replacement) : nil
    onCorrection?()
    let fix = LastFix(typed: typed, replacement: replacement, word: word, layoutID: alternative.keyMap.id)
    offerUndo(
      fix, previous: current, target: alternative, record: record, caret: caret,
      keyDownLimit: keyDownCount + presses + 1
    )
  }

  private func offerUndo(
    _ fix: LastFix, previous: InputSources.Layout, target: InputSources.Layout,
    record: Int?, caret: KeyboardMonitor.Caret, keyDownLimit: Int
  ) {
    guard let keyCode = InputSources.undoKeyCode(in: target), undoKey.take(keyCode: keyCode) else { return }
    undo = Undo(fix: fix, previous: previous, record: record, caret: caret, keyDownLimit: keyDownLimit)
    onUndoKeyChange?(keyCode)
    let timer = Timer(timeInterval: TimeInterval(LastFix.lifetime.components.seconds), repeats: false) { [weak self] _ in self?.forgetUndo() }
    // Also while a menu is open.
    RunLoop.main.add(timer, forMode: .common)
    undoTimer = timer
  }

  /// Gives Cmd-Z back to the other apps.
  func forgetUndo() {
    guard undo != nil else { return }
    undo = nil
    undoTimer?.invalidate()
    undoKey.release()
    onUndoKeyChange?(nil)
  }

  /// Every change of the layout ends the undo, except the switch of the fix itself, which macOS
  /// announces within a few dozen milliseconds, sometimes twice. A switch by the user in that time
  /// ends it too: the event tap sees the key or the click.
  func layoutChanged() {
    guard let undo else { return }
    let isOwnSwitch = ContinuousClock.now - undo.time < .milliseconds(500)
      && InputSources.currentID() == undo.fix.layoutID
    if !isOwnSwitch { forgetUndo() }
  }

  private func undoPressed(_ keyCode: UInt16) {
    guard let undo else {
      // Taken just before the undo ended: the shortcut belongs to the app in front.
      Typist.press(keyCode, flags: .maskCommand)
      return
    }
    let canUndo = settings.isEnabled && undo.fix.canUndo(
      age: ContinuousClock.now - undo.time,
      isCaretInPlace: undo.caret.isAfterFix() && Typist.keyDownCount <= undo.keyDownLimit,
      layoutID: InputSources.currentID(),
      isSecureInput: IsSecureEventInputEnabled()
    )
    forgetUndo()
    guard canUndo else {
      Typist.press(keyCode, flags: .maskCommand)
      return
    }
    Typist.retype(deleteCount: undo.fix.replacement.count + 1, text: undo.fix.typed + " ")
    InputSources.select(undo.previous)
    held.reset()
    correctionCount -= 1
    settings.correctionTotal -= 1
    if let record = undo.record { history.removeLast(record) }
    exceptions.add(undo.fix.word)
    onUndo?()
  }

  /// The caret may have moved, so the held words are no longer right before it.
  func typingInterrupted() {
    held.reset()
  }
}

/// Posts synthetic key events marked with syntheticEventMarker.
enum Typist {
  private static let backspace: CGKeyCode = 51

  /// Key presses of this Mac so far, the synthetic ones included.
  static var keyDownCount: Int {
    Int(CGEventSource.counterForEventType(.hidSystemState, eventType: .keyDown))
  }

  /// Returns the number of key presses.
  @discardableResult
  static func retype(deleteCount: Int, text: String) -> Int {
    let source = CGEventSource(stateID: .privateState)
    for _ in 0..<deleteCount {
      post(source: source, keyCode: backspace, text: nil)
    }
    for character in text {
      post(source: source, keyCode: 0, text: String(character))
    }
    return deleteCount + text.count
  }

  static func press(_ keyCode: CGKeyCode, flags: CGEventFlags) {
    post(source: CGEventSource(stateID: .privateState), keyCode: keyCode, text: nil, flags: flags)
  }

  private static func post(source: CGEventSource?, keyCode: CGKeyCode, text: String?, flags: CGEventFlags = []) {
    for keyDown in [true, false] {
      guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: keyDown) else { continue }
      event.flags = flags
      event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
      if let text {
        let units = Array(text.utf16)
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
      }
      event.post(tap: .cghidEventTap)
    }
    // Some apps drop events that arrive in one burst; a short pause keeps the order.
    usleep(2_000)
  }
}
