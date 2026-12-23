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

  /// The next word was already being typed when the fix was ready.
  @Test func lateFixIsHeldWithTheWordsBeforeIt() {
    var held = HeldWords()
    _ = held.resolve(.hold(replacement: "а"), strokeCount: 1, currentLayoutID: "abc")
    let late = held.resolve(
      .replace(replacement: "це", deleteCount: 2, targetLayoutID: "uk"), strokeCount: 2, currentLayoutID: "abc"
    )
    #expect(late == .replace(replacement: "а це", deleteCount: 4, targetLayoutID: "uk"))
    _ = held.resolve(.hold(replacement: "а це"), strokeCount: 4, currentLayoutID: "abc")
    let next = held.resolve(
      .replace(replacement: "так", deleteCount: 3, targetLayoutID: "uk"), strokeCount: 3, currentLayoutID: "abc"
    )
    #expect(next == .replace(replacement: "а це так", deleteCount: 8, targetLayoutID: "uk"))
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
