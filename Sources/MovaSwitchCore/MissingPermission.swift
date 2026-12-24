/// The permission to ask for next. Only one System Settings page is opened at a time,
/// Input Monitoring first: without it the app sees no typing at all.
public enum MissingPermission: Equatable, Sendable {
  case inputMonitoring
  case accessibility

  public static func first(canListen: Bool, canPost: Bool) -> Self? {
    if !canListen { return .inputMonitoring }
    return canPost ? nil : .accessibility
  }
}
