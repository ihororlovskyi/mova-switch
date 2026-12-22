/// Key presses of the word being typed. A word whose beginning was missed is
/// never handed over: fixing only its tail would break the text.
public struct WordBuffer {
  private static let maxLength = 40
  private var strokes: [KeyStroke] = []
  public private(set) var isBroken = false

  public init() {}

  public var isEmpty: Bool { strokes.isEmpty }

  public mutating func append(_ stroke: KeyStroke) {
    guard !isBroken else { return }
    strokes.append(stroke)
    if strokes.count > Self.maxLength { breakWord() }
  }

  /// Backspace. With nothing collected the caret moves into earlier text.
  public mutating func deleteLast() {
    if strokes.isEmpty { breakWord() } else { strokes.removeLast() }
  }

  /// Skips everything up to the next word boundary.
  public mutating func breakWord() {
    strokes.removeAll()
    isBroken = true
  }

  /// A new word starts here.
  public mutating func reset() {
    self = WordBuffer()
  }

  /// Space: the finished word, or nil when there is none or it is not whole.
  public mutating func finish() -> [KeyStroke]? {
    defer { reset() }
    return strokes.isEmpty ? nil : strokes
  }
}
