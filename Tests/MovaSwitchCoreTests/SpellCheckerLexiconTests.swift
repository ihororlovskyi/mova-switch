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

  /// Types whole phrases on ABC and applies every fix the way the app does.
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
    var held = HeldWords()
    var text = ""
    var layout = KeyMap.abc
    for word in typed.split(separator: " ") {
      let keys = word.map { stroke(for: $0, in: .abc) }
      let other = layout.id == KeyMap.abc.id ? KeyMap.ukrainianPC : .abc
      text += (layout.render(keys) ?? "") + " "
      let decision = held.resolve(
        Detector.decide(strokes: keys, current: layout, alternative: other, lexicon: lexicon),
        strokeCount: keys.count,
        currentLayoutID: layout.id
      )
      if case let .replace(replacement, deleteCount, _) = decision {
        text = text.dropLast(deleteCount + 1) + replacement + " "
        layout = other
      }
    }
    #expect(text == expected + " ")
  }

  @Test func interruptionForgetsHeldWords() {
    var held = HeldWords()
    _ = held.resolve(.hold(replacement: "а"), strokeCount: 1, currentLayoutID: "abc")
    held.reset()
    let fix = Decision.replace(replacement: "це", deleteCount: 2, targetLayoutID: "uk")
    #expect(held.resolve(fix, strokeCount: 2, currentLayoutID: "abc") == fix)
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
