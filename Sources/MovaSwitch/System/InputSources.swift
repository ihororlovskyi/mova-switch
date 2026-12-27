import Carbon
import MovaSwitchCore

// Carbon declares its own LayoutKeyMap; this one is the detector's.
typealias LayoutKeyMap = MovaSwitchCore.KeyMap

/// Text Input Sources: the current layout, the enabled English/Ukrainian pair,
/// live key tables through UCKeyTranslate, and switching.
enum InputSources {
  struct Layout {
    let source: TISInputSource
    let keyMap: LayoutKeyMap
  }

  /// Posted by macOS to every app when the layout changes, whoever changed it.
  static let didChange = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)

  /// Nil for input methods (Pinyin and the like): they have no key table of their own.
  static func current() -> Layout? {
    guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
    return layout(for: source)
  }

  static func currentID() -> String? {
    guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
    return string(source, kTISPropertyInputSourceID)
  }

  /// First enabled keyboard layout of the other language.
  static func alternative(to language: Language) -> Layout? {
    let filter = [
      kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String,
      kTISPropertyInputSourceIsEnabled as String: true,
    ] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] else {
      return nil
    }
    return list.lazy.compactMap(layout(for:)).first { $0.keyMap.language != language }
  }

  static func select(_ layout: Layout) {
    TISSelectInputSource(layout.source)
  }

  /// The key that types "z" with Command held, which differs in Dvorak and Colemak.
  static func undoKeyCode(in layout: Layout) -> UInt16? {
    let commandModifier = UInt32((cmdKey >> 8) & 0xFF)
    return withKeyboardLayout(layout.source) { keyboard in
      (UInt16(0)...50).first { translate(keyboard, $0, commandModifier) == "z" }
    } ?? nil
  }

  private static var cache: [String: LayoutKeyMap] = [:]

  private static func layout(for source: TISInputSource) -> Layout? {
    guard let id = string(source, kTISPropertyInputSourceID),
          let language = language(of: source) else { return nil }
    if let keyMap = cache[id] { return Layout(source: source, keyMap: keyMap) }
    guard let keyMap = keyMap(for: source, id: id, language: language) else { return nil }
    cache[id] = keyMap
    return Layout(source: source, keyMap: keyMap)
  }

  private static func language(of source: TISInputSource) -> Language? {
    guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages),
          let languages = Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String],
          let primary = languages.first else { return nil }
    switch primary {
    case "en": return .english
    case "uk": return .ukrainian
    default: return nil
    }
  }

  private static func keyMap(for source: TISInputSource, id: String, language: Language) -> LayoutKeyMap? {
    let shiftModifier = UInt32((shiftKey >> 8) & 0xFF)
    return withKeyboardLayout(source) { layout in
      var table: [UInt16: (String, String)] = [:]
      for code in UInt16(0)...50 where ![36, 48, 49].contains(code) {
        table[code] = (translate(layout, code, 0), translate(layout, code, shiftModifier))
      }
      return KeyMap(id: id, language: language, table: table)
    }
  }

  private static func withKeyboardLayout<Result>(
    _ source: TISInputSource, _ body: (UnsafePointer<UCKeyboardLayout>) -> Result
  ) -> Result? {
    guard let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
    let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue()
    guard let bytes = CFDataGetBytePtr(data) else { return nil }
    return bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1, body)
  }

  /// Empty for a dead key: words with one are left alone.
  private static func translate(_ layout: UnsafePointer<UCKeyboardLayout>, _ code: UInt16, _ modifiers: UInt32) -> String {
    var deadKeyState: UInt32 = 0
    var length = 0
    var chars = [UniChar](repeating: 0, count: 4)
    let status = UCKeyTranslate(
      layout, code, UInt16(kUCKeyActionDown), modifiers, UInt32(LMGetKbdType()),
      0, &deadKeyState, chars.count, &length, &chars
    )
    return status == noErr ? String(utf16CodeUnits: chars, count: length) : ""
  }

  private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
    guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
    return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
  }
}
