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
  /// The closure tells whether the caret is still right after the word and its Space.
  typealias WordHandler = ([KeyStroke], () -> Bool) -> Void

  private struct Input {
    let type: CGEventType
    let keyCode: UInt16
    let flags: CGEventFlags
    let isRepeat: Bool
    /// How many key presses and clicks there were, this one included.
    let number: Int
    let time = ContinuousClock.now
  }

  private let onWord: WordHandler
  private let onInterruption: () -> Void
  private var tap: CFMachPort?
  private var buffer = WordBuffer()
  private var app: pid_t?
  private var layoutID: String?
  private var watchdog: Timer?
  private var lastKeyTime = ContinuousClock.now
  private let inputCount = OSAllocatedUnfairLock(initialState: 0)

  private static let space: UInt16 = 49
  private static let delete: UInt16 = 51
  /// Input handled later than this may belong to an app that is no longer active.
  private static let maxDelay = Duration.milliseconds(300)
  /// A word or held words left alone for longer are forgotten.
  private static let maxPause = Duration.seconds(10)
  /// Return, Tab, Escape, keypad Enter: the next key starts a new word.
  private static let boundaryKeys: Set<UInt16> = [36, 48, 53, 76]
  /// Keys whose characters can be part of a word in either layout (letters,
  /// digits, punctuation keys that carry х ї ж є б ю ґ ʼ in Ukrainian).
  private static let wordKeys = Set<UInt16>((0...50).filter { ![36, 48, 49].contains($0) }.map(UInt16.init))

  init(onWord: @escaping WordHandler, onInterruption: @escaping () -> Void) {
    self.onWord = onWord
    self.onInterruption = onInterruption
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.interrupt() }
  }

  private static var activeApp: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

  var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

  func start() {
    guard tap == nil else { return }
    let mask = (1 << CGEventType.keyDown.rawValue)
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

  /// Runs on the tap's thread.
  private func receive(_ type: CGEventType, _ event: CGEvent) {
    if event.getIntegerValueField(.eventSourceUserData) == syntheticEventMarker { return }
    let number = inputCount.withLock { count in
      count += 1
      return count
    }
    let input = Input(
      type: type,
      keyCode: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
      flags: event.flags,
      isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
      number: number
    )
    DispatchQueue.main.async { self.handle(input) }
  }

  private func handle(_ input: Input) {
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
      onWord(word) {
        inputCount.withLock { $0 } == input.number && Self.activeApp == activeApp
          && ContinuousClock.now - input.time < Self.maxDelay
      }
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
