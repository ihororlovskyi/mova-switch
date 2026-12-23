/// Ambiguous words waiting for the word after them. When that word turns out to be
/// typed in the wrong layout, the held ones are fixed together with it.
public struct HeldWords {
  private var text = ""
  private var deleteCount = 0
  private var layoutID: String?

  public init() {}

  /// Takes the decision on a finished word and returns it widened by the held words.
  public mutating func resolve(_ decision: Decision, strokeCount: Int, currentLayoutID: String) -> Decision {
    if layoutID != currentLayoutID { reset() }
    switch decision {
    case let .hold(replacement):
      // One more character for the Space after the word.
      text += replacement + " "
      deleteCount += strokeCount + 1
      layoutID = currentLayoutID
      return decision
    case let .replace(replacement, count, targetLayoutID):
      defer { reset() }
      return .replace(
        replacement: text + replacement,
        deleteCount: deleteCount + count,
        targetLayoutID: targetLayoutID
      )
    case .keep:
      reset()
      return decision
    }
  }

  public mutating func reset() {
    self = HeldWords()
  }
}
