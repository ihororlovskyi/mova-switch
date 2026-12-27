/// The newest fix, for as long as Cmd-Z can take it back.
public struct LastFix: Equatable, Sendable {
  public static let lifetime = Duration.seconds(10)

  /// Everything the fix replaced, held words included, without the Space at the end.
  public let typed: String
  public let replacement: String
  /// The typed word that caused the fix; it becomes the exception.
  public let word: String
  public let layoutID: String

  /// `layoutID` is the layout the fix switched to.
  public init(typed: String, replacement: String, word: String, layoutID: String) {
    self.typed = typed
    self.replacement = replacement
    self.word = word
    self.layoutID = layoutID
  }

  /// `isCaretInPlace`: no key, click or app change since the fix.
  public func canUndo(age: Duration, isCaretInPlace: Bool, layoutID: String?, isSecureInput: Bool) -> Bool {
    age < Self.lifetime && isCaretInPlace && layoutID == self.layoutID && !isSecureInput
  }
}
