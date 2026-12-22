import AppKit
import CoreGraphics
import MovaSwitchCore

/// Marks events this app posts so its own tap ignores them.
let syntheticEventMarker: Int64 = 0x6D6F_7661 // "mova"

/// Listen-only session event tap that collects the key presses of the current
/// word and hands them over on Space. The buffer lives only in memory and is
/// dropped at every boundary; nothing is logged or stored.
final class KeyboardMonitor {
  typealias WordHandler = ([KeyStroke]) -> Void

  private let onWord: WordHandler
  private var tap: CFMachPort?
  private var buffer: [KeyStroke] = []
  private let maxWordLength = 40

  private static let space: UInt16 = 49
  private static let delete: UInt16 = 51
  /// Keys whose characters can be part of a word in either layout (letters,
  /// digits, punctuation keys that carry х ї ж є б ю ґ ʼ in Ukrainian).
  private static let wordKeys = Set<UInt16>((0...50).filter { ![36, 48, 49].contains($0) }.map(UInt16.init))

  init(onWord: @escaping WordHandler) {
    self.onWord = onWord
  }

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
      buffer.removeAll()
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    case .leftMouseDown, .rightMouseDown:
      buffer.removeAll()
    case .keyDown:
      handleKey(event)
    default:
      break
    }
  }

  private func handleKey(_ event: CGEvent) {
    if event.getIntegerValueField(.eventSourceUserData) == syntheticEventMarker { return }
    let flags = event.flags
    if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
      buffer.removeAll()
      return
    }
    let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
    switch keyCode {
    case Self.space:
      let word = buffer
      buffer.removeAll()
      if !word.isEmpty {
        // Leave the tap callback first so the Space reaches the app before the fix.
        DispatchQueue.main.async { [onWord] in onWord(word) }
      }
    case Self.delete:
      if !buffer.isEmpty { buffer.removeLast() }
    case let code where Self.wordKeys.contains(code):
      if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
        buffer.removeAll()
        return
      }
      buffer.append(KeyStroke(
        keyCode: code,
        shift: flags.contains(.maskShift),
        capsLock: flags.contains(.maskAlphaShift)
      ))
      if buffer.count > maxWordLength { buffer.removeAll() }
    default:
      // Return, Tab, Escape, arrows, function keys: the word is over without correction.
      buffer.removeAll()
    }
  }
}
