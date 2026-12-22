import Testing
@testable import MovaSwitchCore

struct LexiconTests {
  private struct AcceptsAnything: Lexicon {
    func isWord(_ word: String, in language: Language) -> Bool { true }
  }

  @Test(arguments: [Language.english, .ukrainian])
  func readyOnlyWithARealDictionary(language: Language) {
    #expect(SetLexicon(english: ["hello"], ukrainian: ["привіт"]).isReady(for: language))
    #expect(!SetLexicon(english: [], ukrainian: []).isReady(for: language))
    #expect(!AcceptsAnything().isReady(for: language))
  }
}
