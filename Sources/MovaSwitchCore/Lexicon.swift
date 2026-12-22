/// Answers whether a word exists in a language. The detector only calls it with
/// words already made of that language's letters.
public protocol Lexicon {
  func isWord(_ word: String, in language: Language) -> Bool
}

extension Lexicon {
  /// False when the dictionary is missing. macOS lists a language before its
  /// dictionary is downloaded and then accepts any word in it (seen on macOS 15.8).
  public func isReady(for language: Language) -> Bool {
    switch language {
    case .english: return isWord("hello", in: language) && !isWord("zzxqj", in: language)
    case .ukrainian: return isWord("привіт", in: language) && !isWord("ґґжщ", in: language)
    }
  }
}
