import AppKit
import Carbon
import MovaSwitchCore

/// Runs the detector on each finished word and, on a wrong-layout verdict,
/// retypes the word and switches the input source.
final class Corrector {
  private let settings: Settings
  private let lexicon = SpellCheckerLexicon()
  private var held = HeldWords()
  private var areDictionariesReady = false
  private(set) var correctionCount = 0
  var onCorrection: (() -> Void)?

  init(settings: Settings) {
    self.settings = settings
  }

  /// Languages whose spell-checker dictionary is not on this Mac; fixes are off until it is.
  var missingDictionaries: [Language] {
    [.english, .ukrainian].filter { !lexicon.isReady(for: $0) }
  }

  func wordFinished(_ strokes: [KeyStroke], isCaretInPlace: () -> Bool) {
    areDictionariesReady = areDictionariesReady || missingDictionaries.isEmpty
    guard settings.isEnabled, areDictionariesReady, Permissions.canPost,
          let current = InputSources.current(),
          let alternative = InputSources.alternative(to: current.keyMap.language) else {
      held.reset()
      return
    }
    let decision = held.resolve(
      Detector.decide(
        strokes: strokes,
        current: current.keyMap,
        alternative: alternative.keyMap,
        lexicon: lexicon
      ),
      strokeCount: strokes.count,
      currentLayoutID: current.keyMap.id
    )
    guard case let .replace(replacement, deleteCount, _) = decision else { return }
    // Checked last: the dictionaries take time, and Backspace elsewhere deletes other text.
    guard isCaretInPlace(), !IsSecureEventInputEnabled() else { return }
    // The Space that ended the word is already in the text: delete it too and type it again.
    Typist.retype(deleteCount: deleteCount + 1, text: replacement + " ")
    InputSources.select(alternative)
    correctionCount += 1
    onCorrection?()
  }

  /// The caret may have moved, so the held words are no longer right before it.
  func typingInterrupted() {
    held.reset()
  }
}

/// Posts synthetic key events marked with syntheticEventMarker.
enum Typist {
  private static let backspace: CGKeyCode = 51

  static func retype(deleteCount: Int, text: String) {
    let source = CGEventSource(stateID: .privateState)
    for _ in 0..<deleteCount {
      post(source: source, keyCode: backspace, text: nil)
    }
    for character in text {
      post(source: source, keyCode: 0, text: String(character))
    }
  }

  private static func post(source: CGEventSource?, keyCode: CGKeyCode, text: String?) {
    for keyDown in [true, false] {
      guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: keyDown) else { continue }
      event.flags = []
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
