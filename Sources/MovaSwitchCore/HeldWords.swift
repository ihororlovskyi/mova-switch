/// Ambiguous words waiting for the word after them. When that word turns out to be
/// typed in the wrong layout, the held ones are fixed together with it.
public struct HeldWords {
  private var text = ""
  private var typed = ""
  private var layoutID: String?

  public init() {}

  /// The held words as typed, each with its Space.
  public func typed(in currentLayoutID: String) -> String {
    layoutID == currentLayoutID ? typed : ""
  }

  /// Takes the decision on a finished word and returns it widened by the held words.
  public mutating func resolve(_ decision: Decision, typed word: String, currentLayoutID: String) -> Decision {
    if layoutID != currentLayoutID { reset() }
    switch decision {
    case let .hold(replacement):
      text += replacement + " "
      typed += word + " "
      layoutID = currentLayoutID
      return decision
    case let .replace(replacement, count, targetLayoutID):
      defer { reset() }
      return .replace(
        replacement: text + replacement,
        deleteCount: typed.count + count,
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
