import AppKit
import CoreGraphics
import MovaSwitchCore

/// Input Monitoring lets the listen-only event tap see key presses; Accessibility
/// lets the app post the backspaces and the corrected text.
enum Permissions {
  static var canListen: Bool { CGPreflightListenEventAccess() }
  static var canPost: Bool { CGPreflightPostEventAccess() }

  /// Shows the system prompt (once per app) and opens the System Settings page of the first
  /// missing permission. Calling it again after that one is allowed moves on to the next.
  static func request() {
    switch MissingPermission.first(canListen: canListen, canPost: canPost) {
    case .inputMonitoring:
      _ = CGRequestListenEventAccess()
      open("Privacy_ListenEvent")
    case .accessibility:
      _ = CGRequestPostEventAccess()
      open("Privacy_Accessibility")
    case nil:
      break
    }
  }

  private static func open(_ anchor: String) {
    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else { return }
    NSWorkspace.shared.open(url)
  }
}
