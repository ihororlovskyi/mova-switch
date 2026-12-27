import Testing
@testable import MovaSwitchCore

/// Fixed word lists instead of the system dictionaries.
struct SetLexicon: Lexicon {
  private let words: [Language: Set<String>]

  init(english: Set<String>, ukrainian: Set<String>) {
    words = [.english: english, .ukrainian: ukrainian]
  }

  func isWord(_ word: String, in language: Language) -> Bool {
    words[language]?.contains(word.lowercased()) ?? false
  }
}

/// Turns text into the key presses that type it in a layout, so cases read as words.
func strokes(_ text: String, in map: KeyMap) -> [KeyStroke] {
  text.map { character in
    for code in UInt16(0)...50 {
      for shift in [false, true] where map.character(for: KeyStroke(keyCode: code, shift: shift)) == String(character) {
        return KeyStroke(keyCode: code, shift: shift)
      }
    }
    Issue.record("\(character) is not on \(map.id)")
    return KeyStroke(keyCode: 999)
  }
}

/// Types a phrase on ABC and applies every fix the way the app does.
func typePhrase(_ typed: String, lexicon: Lexicon) -> String {
  var held = HeldWords()
  var text = ""
  var layout = KeyMap.abc
  for word in typed.split(separator: " ") {
    let keys = strokes(String(word), in: .abc)
    let other = layout.id == KeyMap.abc.id ? KeyMap.ukrainianPC : .abc
    text += (layout.render(keys) ?? "") + " "
    let decision = held.resolve(
      Detector.decide(strokes: keys, current: layout, alternative: other, lexicon: lexicon),
      typed: layout.render(keys) ?? "",
      currentLayoutID: layout.id
    )
    if case let .replace(replacement, deleteCount, _) = decision {
      text = text.dropLast(deleteCount + 1) + replacement + " "
      layout = other
    }
  }
  return text
}
