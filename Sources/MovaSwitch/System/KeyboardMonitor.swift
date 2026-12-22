import AppKit
import CoreGraphics
import MovaSwitchCore

/// Marks events this app posts so its own tap ignores them.
let syntheticEventMarker: Int64 = 0x6D6F_7661 // "mova"

/// Listen-only session event tap that collects the key presses of the current
/// word and hands them over on Space. The buffer lives only in memory and is dropped at
/// every boundary; nothing is logged or stored.
final class KeyboardMonitor {
  /// The closure tells whether the caret is still right after the word.
  typealias WordHandler = ([KeyStroke], @escaping () -> Bool) -> Void

  private let onWord: WordHandler
  private let onInterruption: () -> Void
  private var tap: CFMachPort?
  private var buffer = WordBuffer()
  private var app: pid_t?
  private var interruptionCount = 0

  private static let space: UInt16 = 49
  private static let delete: UInt16 = 51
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
    let info = Unmanaged.passUnretained(self).toOpaque()
    guard let port = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .listenOnly,
      eventsOfInterest: CGEventMask(mask),
      callback: { _, type, event, info in
        if let info {
          Unmanaged<KeyboardMonitor>.fromOpaque(info).takeUnretainedValue().handle(type, event)
        }
        return Unmanaged.passUnretained(event)
      },
      userInfo: info
    ) else { return }
    tap = port
    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)
  }

  private func handle(_ type: CGEventType, _ event: CGEvent) {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
      breakWord()
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    case .leftMouseDown, .rightMouseDown:
      interrupt()
    case .keyDown:
      handleKey(event)
    default:
      break
    }
  }

  private func handleKey(_ event: CGEvent) {
    if event.getIntegerValueField(.eventSourceUserData) == syntheticEventMarker { return }
    let activeApp = Self.activeApp
    if activeApp != app {
      app = activeApp
      interrupt()
    }
    let flags = event.flags
    let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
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
      // Leave the tap callback first so the Space reaches the app before the fix.
      let count = interruptionCount
      DispatchQueue.main.async { [weak self] in
        self?.onWord(word) { self?.interruptionCount == count && Self.activeApp == activeApp }
      }
    case Self.delete:
      buffer.deleteLast()
      if buffer.isBroken { breakWord() }
    case let code where Self.wordKeys.contains(code) && event.getIntegerValueField(.keyboardEventAutorepeat) == 0:
      buffer.append(KeyStroke(
        keyCode: code,
        shift: flags.contains(.maskShift),
        capsLock: flags.contains(.maskAlphaShift)
      ))
    default:
      // Held keys, the number pad and arrows: the word on screen is not the one collected.
      breakWord()
    }
  }

  /// A new word starts here; earlier text is out of reach. Queued like onWord so
  /// both arrive in typing order.
  private func interrupt() {
    buffer.reset()
    interruptionCount += 1
    DispatchQueue.main.async { [onInterruption] in onInterruption() }
  }

  private func breakWord() {
    interrupt()
    buffer.breakWord()
  }
}
