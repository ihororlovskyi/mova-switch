import AppKit
import Carbon
import CoreGraphics
import MovaSwitchCore
import os

/// Marks events this app posts so its own tap ignores them.
let syntheticEventMarker: Int64 = 0x6D6F_7661 // "mova"

/// Listen-only session event tap that collects the key presses of the current
/// word and hands them over on Space. The buffer lives only in memory and is dropped at
/// every boundary; nothing is logged or stored.
///
/// The tap has a thread of its own that only counts the input and passes it on, so
/// input that arrives while a word is being judged on the main thread is noticed.
final class KeyboardMonitor {
  struct Caret {
    /// The caret is still right after the word and its Space, and the word is fresh.
    let isInPlace: () -> Bool
    /// The same for a fix that has been made: Cmd-Z that undoes it does not count, nor does time.
    let isAfterFix: () -> Bool
  }

  typealias WordHandler = ([KeyStroke], Caret) -> Void

  private struct InputCount {
    var all = 0
    /// Without the presses of the undo key.
    var beforeUndo = 0
    var undoKeyCode: UInt16?
  }

  private struct Input {
    let type: CGEventType
    let keyCode: UInt16
    let flags: CGEventFlags
    let isRepeat: Bool
    /// How many key presses and clicks there were, this one included.
    let number: InputCount
    let isUndo: Bool
    let time = ContinuousClock.now
  }

  private let onWord: WordHandler
  private let onInterruption: () -> Void
  private let onInput: () -> Void
  private var tap: CFMachPort?
  private var buffer = WordBuffer()
  private var app: pid_t?
  private var layoutID: String?
  private var watchdog: Timer?
  private var lastKeyTime = ContinuousClock.now
  private var isStopped = false
  private let inputCount = OSAllocatedUnfairLock(initialState: InputCount())

  private static let space: UInt16 = 49
  private static let delete: UInt16 = 51
  /// Caps Lock and Fn (Globe) can switch the layout without a key press of their own.
  private static let layoutKeys: Set<UInt16> = [57, 63]
  /// Input handled later than this may belong to an app that is no longer active.
  private static let maxDelay = Duration.milliseconds(300)
  /// A word or held words left alone for longer are forgotten.
  private static let maxPause = Duration.seconds(10)
  /// Return, Tab, Escape, keypad Enter: the next key starts a new word.
  private static let boundaryKeys: Set<UInt16> = [36, 48, 53, 76]
  /// Keys whose characters can be part of a word in either layout (letters,
  /// digits, punctuation keys that carry х ї ж є б ю ґ ʼ in Ukrainian).
  private static let wordKeys = Set<UInt16>((0...50).filter { ![36, 48, 49].contains($0) }.map(UInt16.init))

  /// `onInput` reports every key press, click and app change except the undo key, and that some
  /// may have been missed.
  init(onWord: @escaping WordHandler, onInterruption: @escaping () -> Void, onInput: @escaping () -> Void) {
    self.onWord = onWord
    self.onInterruption = onInterruption
    self.onInput = onInput
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.onInput()
      self?.interrupt()
    }
  }

  private static var activeApp: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

  /// The key that undoes the last fix together with Command, while there is one to undo.
  func setUndoKeyCode(_ keyCode: UInt16?) {
    inputCount.withLock { $0.undoKeyCode = keyCode }
  }

  var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

  func start() {
    isStopped = false
    if let tap {
      CGEvent.tapEnable(tap: tap, enable: true)
      return
    }
    let mask = (1 << CGEventType.keyDown.rawValue)
      | (1 << CGEventType.flagsChanged.rawValue)
      | (1 << CGEventType.leftMouseDown.rawValue)
      | (1 << CGEventType.rightMouseDown.rawValue)
      | (1 << CGEventType.otherMouseDown.rawValue)
    let info = Unmanaged.passUnretained(self).toOpaque()
    guard let port = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .listenOnly,
      eventsOfInterest: CGEventMask(mask),
      callback: { _, type, event, info in
        if let info {
          Unmanaged<KeyboardMonitor>.fromOpaque(info).takeUnretainedValue().receive(type, event)
        }
        return Unmanaged.passUnretained(event)
      },
      userInfo: info
    ) else { return }
    tap = port
    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
    CGEvent.tapEnable(tap: port, enable: true)
    Thread.detachNewThread {
      CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
      CFRunLoopRun()
    }
  }

  /// No input reaches the app until the next `start()`; what was collected is dropped.
  func stop() {
    isStopped = true
    if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
    watchdog?.invalidate()
    watchdog = nil
    onInput()
    interrupt()
  }

  /// Runs on the tap's thread.
  private func receive(_ type: CGEventType, _ event: CGEvent) {
    if event.getIntegerValueField(.eventSourceUserData) == syntheticEventMarker { return }
    let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
    if type == .flagsChanged, !Self.layoutKeys.contains(keyCode) { return }
    let isCommandOnly = event.flags.intersection(
      [.maskCommand, .maskShift, .maskControl, .maskAlternate]
    ) == .maskCommand
    let (number, isUndo) = inputCount.withLock { count in
      let isUndo = type == .keyDown && isCommandOnly && keyCode == count.undoKeyCode
      count.all += 1
      if !isUndo { count.beforeUndo += 1 }
      return (count, isUndo)
    }
    let input = Input(
      type: type,
      keyCode: keyCode,
      flags: event.flags,
      isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
      number: number,
      isUndo: isUndo
    )
    DispatchQueue.main.async { self.handle(input) }
  }

  private func handle(_ input: Input) {
    // Input from before the stop, or the notice that the tap is off.
    guard !isStopped else { return }
    if !input.isUndo { onInput() }
    if ContinuousClock.now - input.time > Self.maxDelay { breakWord() }
    switch input.type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
      breakWord()
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    case .leftMouseDown, .rightMouseDown, .otherMouseDown:
      interrupt()
    case .keyDown:
      handleKey(input)
    default:
      break
    }
  }

  /// Keys typed under Secure Input never reach the tap, so what was collected before it
  /// is no longer right before the caret. Runs only while someone is typing.
  private func startWatchdog() {
    guard watchdog == nil else { return }
    var lastCheck = ContinuousClock.now
    watchdog = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] timer in
      guard let self else { return timer.invalidate() }
      let now = ContinuousClock.now
      let isIdle = now - lastKeyTime > Self.maxPause
      // A late check may have missed Secure Input.
      let isLate = now - lastCheck > .milliseconds(500)
      lastCheck = now
      guard isIdle || isLate || IsSecureEventInputEnabled() else { return }
      onInput()
      if buffer.isEmpty, !buffer.isBroken { interrupt() } else { breakWord() }
      if isIdle {
        timer.invalidate()
        watchdog = nil
      }
    }
  }

  private func handleKey(_ input: Input) {
    lastKeyTime = input.time
    startWatchdog()
    let activeApp = Self.activeApp
    if activeApp != app {
      app = activeApp
      interrupt()
    }
    let currentLayoutID = InputSources.currentID()
    if currentLayoutID != layoutID {
      layoutID = currentLayoutID
      // Switched inside a word: its keys belong to two layouts.
      if buffer.isEmpty, !buffer.isBroken { interrupt() } else { breakWord() }
    }
    let flags = input.flags
    let keyCode = input.keyCode
    if flags.contains(.maskCommand) || flags.contains(.maskControl) || Self.boundaryKeys.contains(keyCode) {
      interrupt()
      return
    }
    if flags.contains(.maskAlternate) {
      // Option-Space types a no-break space, other combinations a character or a caret move.
      if keyCode == Self.space { interrupt() } else { breakWord() }
      return
    }
    switch keyCode {
    case Self.space:
      guard let word = buffer.finish() else {
        interrupt()
        return
      }
      onWord(word, Caret(
        isInPlace: { [inputCount] in
          inputCount.withLock { $0.all } == input.number.all && Self.activeApp == activeApp
            && ContinuousClock.now - input.time < Self.maxDelay
        },
        isAfterFix: { [inputCount] in
          inputCount.withLock { $0.beforeUndo } == input.number.beforeUndo && Self.activeApp == activeApp
        }
      ))
    case Self.delete:
      buffer.deleteLast()
      if buffer.isBroken { breakWord() }
    case let code where Self.wordKeys.contains(code) && !input.isRepeat:
      let stroke = KeyStroke(
        keyCode: code,
        shift: flags.contains(.maskShift),
        capsLock: flags.contains(.maskAlphaShift)
      )
      // A dead key types nothing by itself, so presses and characters stop matching.
      if InputSources.current()?.keyMap.character(for: stroke) == nil {
        breakWord()
      } else {
        buffer.append(stroke)
      }
    default:
      // Held keys, the number pad and arrows: the word on screen is not the one collected.
      breakWord()
    }
  }

  /// A new word starts here; earlier text is out of reach.
  private func interrupt() {
    buffer.reset()
    onInterruption()
  }

  private func breakWord() {
    interrupt()
    buffer.breakWord()
  }
}
