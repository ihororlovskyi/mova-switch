import Testing
@testable import MovaSwitchCore

struct WordBufferTests {
  private let word = strokes("wt", in: .abc)

  private func type(_ keys: [KeyStroke], into buffer: inout WordBuffer) {
    for key in keys { buffer.append(key) }
  }

  @Test func handsOverAWholeWordOnce() {
    var buffer = WordBuffer()
    type(word, into: &buffer)
    #expect(buffer.finish() == word)
    #expect(buffer.finish() == nil)
  }

  @Test func backspaceRemovesTheLastKey() {
    var buffer = WordBuffer()
    type(word + [KeyStroke(keyCode: 0)], into: &buffer)
    buffer.deleteLast()
    #expect(buffer.finish() == word)
  }

  @Test func tailOfABrokenWordIsSkippedUntilTheNextWord() {
    var buffer = WordBuffer()
    buffer.breakWord()
    type(word, into: &buffer)
    #expect(buffer.finish() == nil)
    type(word, into: &buffer)
    #expect(buffer.finish() == word)
  }

  @Test func backspaceIntoEarlierTextBreaksTheWord() {
    var buffer = WordBuffer()
    buffer.deleteLast()
    type(word, into: &buffer)
    #expect(buffer.finish() == nil)
  }

  @Test func tooLongWordIsSkippedWhole() {
    var buffer = WordBuffer()
    type(Array(repeating: KeyStroke(keyCode: 0), count: 41) + word, into: &buffer)
    #expect(buffer.finish() == nil)
  }
}
