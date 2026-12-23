import AppKit
import CoreGraphics

/// Input Monitoring lets the listen-only event tap see key presses; Accessibility
/// lets the app post the backspaces and the corrected text.
enum Permissions {
  static var canListen: Bool { CGPreflightListenEventAccess() }
  static var canPost: Bool { CGPreflightPostEventAccess() }

  /// Shows the system prompts (once per app) and opens both System Settings panes.
  static func request() {
    if !canListen { _ = CGRequestListenEventAccess() }
    if !canPost { _ = CGRequestPostEventAccess() }
    if !canListen { open("Privacy_ListenEvent") }
    if !canPost { open("Privacy_Accessibility") }
  }

  private static func open(_ anchor: String) {
    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else { return }
    NSWorkspace.shared.open(url)
  }
}
