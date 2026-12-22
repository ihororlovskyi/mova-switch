/// Everyday words the dictionary check alone gets wrong: their keys in the other
/// layout spell something the macOS dictionary accepts ("це" is "wt", "the" is
/// "еру"), or they are a single letter. Measured on macOS 14.5.
enum ShortWords {
  /// Fixed at once: the other reading is hardly ever typed on purpose.
  private static let certain: [Language: Set<String>] = [
    .english: ["the"],
    .ukrainian: ["це", "за", "ну"],
  ]

  /// Plausible in both layouts ("db" is "ви", "f" is "а"): the next word decides.
  private static let ambiguous: [Language: Set<String>] = [
    .english: ["a", "i"],
    .ukrainian: ["а", "б", "в", "є", "ж", "з", "і", "й", "о", "у", "я", "ви", "зі", "лише"],
  ]

  static func isCertain(_ word: String, in language: Language) -> Bool {
    certain[language]?.contains(word.lowercased()) ?? false
  }

  static func isAmbiguous(_ word: String, in language: Language) -> Bool {
    ambiguous[language]?.contains(word.lowercased()) ?? false
  }
}
