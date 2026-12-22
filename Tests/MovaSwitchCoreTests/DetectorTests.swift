import Testing
@testable import MovaSwitchCore

private let lexicon = SetLexicon(
  english: ["hello", "world", "git", "ok", "don't", "the", "word", "layout"],
  ukrainian: ["привіт", "слово", "добрий", "хліб", "їжак", "пʼять", "варіант", "завдання", "жовтий", "європа", "ґанок", "еру", "і", "и", "так", "ще"]
)

struct DetectorTests {
  struct Case: CustomTestStringConvertible, Sendable {
    let typed: String
    let current: KeyMap
    let alternative: KeyMap
    let expected: String?
    var testDescription: String { "\(typed) on \(current.id) -> \(expected ?? "keep")" }
  }

  static let wrongLayout: [Case] = [
    Case(typed: "ghbdsn", current: .abc, alternative: .ukrainianPC, expected: "привіт"),
    Case(typed: "Ghbdsn", current: .abc, alternative: .ukrainianPC, expected: "Привіт"),
    Case(typed: "GHBDSN", current: .abc, alternative: .ukrainianPC, expected: "ПРИВІТ"),
    Case(typed: "руддщ", current: .ukrainianPC, alternative: .abc, expected: "hello"),
    Case(typed: "Руддщ", current: .ukrainianPC, alternative: .abc, expected: "Hello"),
    Case(typed: "ckjdj", current: .abc, alternative: .ukrainianPC, expected: "слово"),
    Case(typed: "dfhsfyn", current: .abc, alternative: .ukrainianPC, expected: "варіант"),
    Case(typed: "pfdlfyyz", current: .abc, alternative: .ukrainianPC, expected: "завдання"),
    // Letters on punctuation keys: б , ж ; х [ ї ] є ' ґ ` ʼ \
    Case(typed: "lj,hbq", current: .abc, alternative: .ukrainianPC, expected: "добрий"),
    Case(typed: ";jdnbq", current: .abc, alternative: .ukrainianPC, expected: "жовтий"),
    Case(typed: "[ks,", current: .abc, alternative: .ukrainianPC, expected: "хліб"),
    Case(typed: "];fr", current: .abc, alternative: .ukrainianPC, expected: "їжак"),
    Case(typed: "'dhjgf", current: .abc, alternative: .ukrainianPC, expected: "європа"),
    Case(typed: "`fyjr", current: .abc, alternative: .ukrainianPC, expected: "ґанок"),
    Case(typed: "g\\znm", current: .abc, alternative: .ukrainianPC, expected: "пʼять"),
    // Trailing punctuation in the target layout is kept.
    Case(typed: "ghbdsn/", current: .abc, alternative: .ukrainianPC, expected: "привіт."),
    Case(typed: "руддщб", current: .ukrainianPC, alternative: .abc, expected: "hello,"),
    Case(typed: "вщтєе", current: .ukrainianPC, alternative: .abc, expected: "don't"),
    // The dictionary accepts these as typed; ShortWords overrides it.
    Case(typed: "еру", current: .ukrainianPC, alternative: .abc, expected: "the"),
    Case(typed: "wt", current: .abc, alternative: .ukrainianPC, expected: "це"),
    Case(typed: "Wt", current: .abc, alternative: .ukrainianPC, expected: "Це"),
    // Apple's Ukrainian layout swaps і and и against Ukrainian-PC.
    Case(typed: "ghsdbn", current: .abc, alternative: .ukrainian, expected: "привіт"),
  ]

  static let keepAsTyped: [Case] = [
    Case(typed: "hello", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "привіт", current: .ukrainianPC, alternative: .abc, expected: nil),
    Case(typed: "hello,", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "git", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "npm", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "qwrtzx", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "abc123", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "b", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "myVar", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "PCE", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "github.com/x", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "a.b", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "WT", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "DB", current: .abc, alternative: .ukrainianPC, expected: nil),
    Case(typed: "ФЖ", current: .ukrainianPC, alternative: .abc, expected: nil),
    Case(typed: "еруЖ", current: .ukrainianPC, alternative: .abc, expected: nil),
    Case(typed: "dB", current: .abc, alternative: .ukrainianPC, expected: nil),
    // "ok" is a word as typed, so its Ukrainian rendering "щл" is never considered.
    Case(typed: "ok", current: .abc, alternative: .ukrainianPC, expected: nil),
  ]

  @Test(arguments: wrongLayout + keepAsTyped)
  func decides(_ testCase: Case) {
    let keys = strokes(testCase.typed, in: testCase.current)
    let decision = Detector.decide(
      strokes: keys,
      current: testCase.current,
      alternative: testCase.alternative,
      lexicon: lexicon
    )
    if let expected = testCase.expected {
      #expect(decision == .replace(
        replacement: expected,
        deleteCount: keys.count,
        targetLayoutID: testCase.alternative.id
      ))
    } else {
      guard case .keep = decision else {
        Issue.record("expected keep, got \(decision)")
        return
      }
    }
  }

  @Test func capsLockActsAsShiftForLetters() {
    let keys = strokes("ghbdsn", in: .abc).map { KeyStroke(keyCode: $0.keyCode, capsLock: true) }
    let decision = Detector.decide(strokes: keys, current: .abc, alternative: .ukrainianPC, lexicon: lexicon)
    #expect(decision == .replace(replacement: "ПРИВІТ", deleteCount: 6, targetLayoutID: KeyMap.ukrainianPC.id))
  }

  @Test func deadKeyKeepsWord() {
    let map = KeyMap(id: "dead", language: .english, table: [0: ("a", ""), 1: ("", "S")])
    #expect(map.render([KeyStroke(keyCode: 0)]) == "a")
    #expect(map.render([KeyStroke(keyCode: 0, shift: true)]) == nil)
    #expect(map.render([KeyStroke(keyCode: 1)]) == nil)
  }

  @Test func unmappedKeyKeepsWord() {
    let decision = Detector.decide(
      strokes: [KeyStroke(keyCode: 5), KeyStroke(keyCode: 200)],
      current: .abc,
      alternative: .ukrainianPC,
      lexicon: lexicon
    )
    #expect(decision == .keep(.unmappedKey))
  }

  @Test func reasons() {
    func reason(_ text: String) -> Decision {
      Detector.decide(strokes: strokes(text, in: .abc), current: .abc, alternative: .ukrainianPC, lexicon: lexicon)
    }
    #expect(reason("hello") == .keep(.validInCurrentLayout))
    #expect(reason("abc123") == .keep(.containsDigit))
    #expect(reason("b") == .keep(.tooShort))
    #expect(reason("PCE") == .keep(.abbreviation))
    #expect(reason("npm") == .keep(.unknownInBothLayouts))
    #expect(reason("github.com/x") == .keep(.notLettersInOtherLayout))
  }
}
