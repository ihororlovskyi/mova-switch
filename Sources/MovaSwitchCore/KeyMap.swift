/// Language a keyboard layout types in. The prototype handles one pair: English and Ukrainian.
public enum Language: String, Sendable {
  case english = "en"
  case ukrainian = "uk"

  /// Letters that belong to the language's script; anything else is not a word letter.
  func isLetter(_ scalar: Unicode.Scalar) -> Bool {
    switch self {
    case .english:
      return ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar)
    case .ukrainian:
      return Language.ukrainianLetters.contains(scalar)
    }
  }

  private static let ukrainianLetters = Set(
    "абвгґдеєжзиіїйклмнопрстуфхцчшщьюяАБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ".unicodeScalars
  )
}

/// One physical key press, independent of the layout it was typed in.
public struct KeyStroke: Hashable, Sendable {
  public var keyCode: UInt16
  public var shift: Bool
  public var capsLock: Bool

  public init(keyCode: UInt16, shift: Bool = false, capsLock: Bool = false) {
    self.keyCode = keyCode
    self.shift = shift
    self.capsLock = capsLock
  }
}

/// Character table of one keyboard layout: key code -> (plain, shifted).
public struct KeyMap: Sendable {
  public let id: String
  public let language: Language
  private let table: [UInt16: (plain: String, shifted: String)]

  public init(id: String, language: Language, table: [UInt16: (String, String)]) {
    self.id = id
    self.language = language
    self.table = table.mapValues { (plain: $0.0, shifted: $0.1) }
  }

  /// The character the key types in this layout, or nil for dead keys and keys outside the table.
  /// Caps Lock inverts Shift for letter keys only, as macOS layouts do.
  public func character(for stroke: KeyStroke) -> String? {
    guard let entry = table[stroke.keyCode] else { return nil }
    var shifted = stroke.shift
    if stroke.capsLock, !entry.plain.isEmpty, entry.plain.unicodeScalars.allSatisfy({ language.isLetter($0) }) {
      shifted.toggle()
    }
    let character = shifted ? entry.shifted : entry.plain
    // The number of key presses is the number of characters to delete.
    return character.count == 1 ? character : nil
  }

  /// The text a sequence of key presses types in this layout, or nil when a key is unmapped.
  public func render(_ strokes: [KeyStroke]) -> String? {
    var text = ""
    for stroke in strokes {
      guard let character = character(for: stroke) else { return nil }
      text += character
    }
    return text
  }
}
