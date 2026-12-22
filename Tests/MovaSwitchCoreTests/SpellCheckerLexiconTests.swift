import Testing
@testable import MovaSwitchCore

/// Runs the detector against the real macOS dictionaries. Skipped when the
/// machine has no Ukrainian spell checker.
@Suite(.enabled(if: SpellCheckerLexicon().availableLanguages.isSuperset(of: ["en", "uk"])))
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
    let keys = typed.map { stroke(for: $0, in: .abc) }
    let decision = Detector.decide(strokes: keys, current: .abc, alternative: .ukrainianPC, lexicon: lexicon)
    #expect(decision == .replace(replacement: expected, deleteCount: keys.count, targetLayoutID: KeyMap.ukrainianPC.id))
  }

  @Test(arguments: [("руддщ", "hello"), ("цщкв", "word"), ("дфнщге", "layout")])
  func cyrillicTypedEnglishWordsAreFixed(typed: String, expected: String) {
    let keys = typed.map { stroke(for: $0, in: .ukrainianPC) }
    let decision = Detector.decide(strokes: keys, current: .ukrainianPC, alternative: .abc, lexicon: lexicon)
    #expect(decision == .replace(replacement: expected, deleteCount: keys.count, targetLayoutID: KeyMap.abc.id))
  }

  @Test(arguments: ["hello", "git", "world"])
  func englishWordsStay(word: String) {
    let keys = word.map { stroke(for: $0, in: .abc) }
    let decision = Detector.decide(strokes: keys, current: .abc, alternative: .ukrainianPC, lexicon: lexicon)
    #expect(decision == .keep(.validInCurrentLayout))
  }

  @Test(arguments: ["привіт", "слово", "завдання"])
  func ukrainianWordsStay(word: String) {
    let keys = word.map { stroke(for: $0, in: .ukrainianPC) }
    let decision = Detector.decide(strokes: keys, current: .ukrainianPC, alternative: .abc, lexicon: lexicon)
    #expect(decision == .keep(.validInCurrentLayout))
  }

  /// Measured: the "en" dictionary accepts Cyrillic and "uk" accepts Latin words,
  /// so script filtering in the detector is load-bearing.
  @Test func dictionariesIgnoreForeignScript() {
    #expect(lexicon.isWord("руддщ", in: .english))
    #expect(lexicon.isWord("the", in: .ukrainian))
  }

  private func stroke(for character: Character, in map: KeyMap) -> KeyStroke {
    for code in UInt16(0)...50 {
      for shift in [false, true] where map.character(for: KeyStroke(keyCode: code, shift: shift)) == String(character) {
        return KeyStroke(keyCode: code, shift: shift)
      }
    }
    return KeyStroke(keyCode: 999)
  }
}
