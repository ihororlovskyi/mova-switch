import AppKit

/// The macOS spell checker as a lexicon. Measured on macOS 14.5: the "en"
/// dictionary accepts any Cyrillic string and the "uk" one accepts Latin words,
/// so callers must pass words in the language's own script (Detector does).
public final class SpellCheckerLexicon: Lexicon {
  private let checker: NSSpellChecker

  public init(checker: NSSpellChecker = .shared) {
    self.checker = checker
  }

  public var availableLanguages: Set<String> {
    Set(checker.availableLanguages)
  }

  public func isWord(_ word: String, in language: Language) -> Bool {
    guard availableLanguages.contains(language.rawValue) else { return false }
    let range = checker.checkSpelling(
      of: word,
      startingAt: 0,
      language: language.rawValue,
      wrap: false,
      inSpellDocumentWithTag: 0,
      wordCount: nil
    )
    return range.location == NSNotFound
  }
}
