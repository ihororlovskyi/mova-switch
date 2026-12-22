import AppKit
import CoreGraphics
import MovaSwitchCore

/// Marks events this app posts so its own tap ignores them.
let syntheticEventMarker: Int64 = 0x6D6F_7661 // "mova"

/// Listen-only session event tap that collects the key presses of the current
/// word and hands them over on Space with the app they were typed in. The buffer
/// lives only in memory and is dropped at every boundary; nothing is logged or stored.
final class KeyboardMonitor {
  typealias WordHandler = ([KeyStroke], pid_t?) -> Void

  private let onWord: WordHandler
  private let onInterruption: () -> Void
  private var tap: CFMachPort?
  private var buffer = WordBuffer()
  private var app: pid_t?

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
  }

  static var activeApp: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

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
    switch keyCode {
    case Self.space:
      guard let word = buffer.finish() else {
        interrupt()
        return
      }
      // Leave the tap callback first so the Space reaches the app before the fix.
      DispatchQueue.main.async { [onWord] in onWord(word, activeApp) }
    case _ where flags.contains(.maskAlternate):
      breakWord()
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
    DispatchQueue.main.async { [onInterruption] in onInterruption() }
  }

  private func breakWord() {
    interrupt()
    buffer.breakWord()
  }
}
