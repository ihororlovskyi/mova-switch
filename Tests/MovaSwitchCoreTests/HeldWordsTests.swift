import Testing
@testable import MovaSwitchCore

struct HeldWordsTests {
  private let lexicon = SetLexicon(
    english: ["hello", "plan", "db", "wt", "f"],
    ukrainian: ["це", "перевірка", "магазині", "працюєте"]
  )

  @Test(arguments: [
    ("f wt gthtdshrf", "а це перевірка"),
    ("z e vfufpbys", "я у магазині"),
    ("db ghfw.'nt", "ви працюєте"),
    ("pf wt", "за це"),
    ("f hello", "f hello"),
    ("db", "db"),
    ("plan d hello", "plan d hello"),
    ("DB wt", "DB це"),
  ])
  func phrases(typed: String, expected: String) {
    #expect(typePhrase(typed, lexicon: lexicon) == expected + " ")
  }

  @Test func interruptionForgetsHeldWords() {
    var held = HeldWords()
    _ = held.resolve(.hold(replacement: "а"), strokeCount: 1, currentLayoutID: "abc")
    held.reset()
    let fix = Decision.replace(replacement: "це", deleteCount: 2, targetLayoutID: "uk")
    #expect(held.resolve(fix, strokeCount: 2, currentLayoutID: "abc") == fix)
  }

  @Test func layoutChangeForgetsHeldWords() {
    var held = HeldWords()
    _ = held.resolve(.hold(replacement: "а"), strokeCount: 1, currentLayoutID: "abc")
    let fix = Decision.replace(replacement: "the", deleteCount: 3, targetLayoutID: "abc")
    #expect(held.resolve(fix, strokeCount: 3, currentLayoutID: "uk") == fix)
  }
}
