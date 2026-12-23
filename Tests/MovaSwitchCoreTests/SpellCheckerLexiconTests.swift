import Testing
@testable import MovaSwitchCore

/// Runs the detector against the real macOS dictionaries. Skipped when either is
/// missing, as on GitHub's runners.
@Suite(.enabled(if: SpellCheckerLexicon().isReady(for: .english) && SpellCheckerLexicon().isReady(for: .ukrainian)))
struct SpellCheckerLexiconTests {
  let lexicon = SpellCheckerLexicon()

  @Test(arguments: [
    ("ghbdsn", "привіт"),
    ("ckjdj", "слово"),
    ("lj,hbq", "добрий"),
    ("dfhsfyn", "варіант"),
    ("pfdlfyyz", "завдання"),
  ])
  func latinTypedUkrainianWordsAreFixed(typed: String, expected: String) {
    let keys = strokes(typed, in: .abc)
    let decision = Detector.decide(strokes: keys, current: .abc, alternative: .ukrainianPC, lexicon: lexicon)
    #expect(decision == .replace(replacement: expected, deleteCount: keys.count, targetLayoutID: KeyMap.ukrainianPC.id))
  }

  @Test(arguments: [
    ("f wt gthtdshrf", "а це перевірка"),
    ("z e vfufpbys", "я у магазині"),
    ("db ghfw.'nt", "ви працюєте"),
    ("pf wt", "за це"),
    ("f hello", "f hello"),
    ("db", "db"),
    ("plan d hello", "plan d hello"),
  ])
  func phrases(typed: String, expected: String) {
    #expect(typePhrase(typed, lexicon: lexicon) == expected + " ")
  }

  @Test(arguments: [("руддщ", "hello"), ("цщкв", "word"), ("дфнщге", "layout")])
  func cyrillicTypedEnglishWordsAreFixed(typed: String, expected: String) {
    let keys = strokes(typed, in: .ukrainianPC)
    let decision = Detector.decide(strokes: keys, current: .ukrainianPC, alternative: .abc, lexicon: lexicon)
    #expect(decision == .replace(replacement: expected, deleteCount: keys.count, targetLayoutID: KeyMap.abc.id))
  }

  @Test(arguments: ["hello", "git", "world"])
  func englishWordsStay(word: String) {
    let keys = strokes(word, in: .abc)
    let decision = Detector.decide(strokes: keys, current: .abc, alternative: .ukrainianPC, lexicon: lexicon)
    #expect(decision == .keep(.validInCurrentLayout))
  }

  @Test(arguments: ["привіт", "слово", "завдання"])
  func ukrainianWordsStay(word: String) {
    let keys = strokes(word, in: .ukrainianPC)
    let decision = Detector.decide(strokes: keys, current: .ukrainianPC, alternative: .abc, lexicon: lexicon)
    #expect(decision == .keep(.validInCurrentLayout))
  }

  /// Measured: the "en" dictionary accepts Cyrillic and "uk" accepts Latin words,
  /// so script filtering in the detector is load-bearing.
  @Test func dictionariesIgnoreForeignScript() {
    #expect(lexicon.isWord("руддщ", in: .english))
    #expect(lexicon.isWord("the", in: .ukrainian))
  }
}
