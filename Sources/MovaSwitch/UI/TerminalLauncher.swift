import AppKit
import UniformTypeIdentifiers

/// Puts a command at the prompt of the user's terminal and never runs it.
@MainActor
enum TerminalLauncher {
  private static let iTerm = "com.googlecode.iterm2"

  /// The app macOS opens shell scripts with, which is what terminals set as "default terminal".
  /// The caller reads this once per action, so preparing and focusing name the same app.
  static var preferredID: String? {
    let app = UTType("com.apple.terminal.shell-script").flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
      ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
    return app.flatMap { Bundle(url: $0)?.bundleIdentifier }
  }

  // Only iTerm can type text without sending Return. Terminal's `do script` always runs it.
  // The profile may start another program, so the text goes in only once a shell is in front.
  static let script = """
  on run argv
    tell application id "\(iTerm)"
      activate
      set target to (create window with default profile)
      tell current session of target
        repeat 30 times
          if (variable named "jobName") is in {"zsh", "-zsh", "bash", "-bash", "fish", "-fish"} then
            write text (item 1 of argv) newline NO
            return
          end if
          delay 0.1
        end repeat
      end tell
    end tell
    error "no shell prompt"
  end run
  """

  /// Returns false when the command could not be prepared, so the caller offers to copy it.
  static func prepare(_ command: String, in bundleID: String?) async -> Bool {
    guard !command.contains(where: \.isNewline), bundleID == iTerm else { return false }
    return await withCheckedContinuation { continuation in
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
      process.arguments = ["-e", script, command]
      process.standardOutput = FileHandle.nullDevice
      process.standardError = FileHandle.nullDevice
      process.terminationHandler = { continuation.resume(returning: $0.terminationStatus == 0) }
      do { try process.run() } catch {
        process.terminationHandler = nil
        continuation.resume(returning: false)
      }
    }
  }

  /// Brings forward a terminal that is already running. Never starts one or opens a window.
  static func focus(_ bundleID: String) {
    NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.activate()
  }

  /// False when macOS could not open it.
  static func open(_ bundleID: String) async -> Bool {
    guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return false }
    return await withCheckedContinuation { continuation in
      NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { opened, _ in
        continuation.resume(returning: opened != nil)
      }
    }
  }
}
