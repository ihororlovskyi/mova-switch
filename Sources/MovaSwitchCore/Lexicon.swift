/// Answers whether a word exists in a language. The detector only calls it with
/// words already made of that language's letters.
public protocol Lexicon {
  func isWord(_ word: String, in language: Language) -> Bool
}

/// Fixed word lists, for tests and for words the system dictionary lacks.
public struct SetLexicon: Lexicon {
  private let words: [Language: Set<String>]

  public init(english: Set<String>, ukrainian: Set<String>) {
    words = [.english: english, .ukrainian: ukrainian]
  }

  public func isWord(_ word: String, in language: Language) -> Bool {
    words[language]?.contains(word.lowercased()) ?? false
  }
}
