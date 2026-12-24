import Foundation

/// How the running copy was installed, which decides the update command.
public enum UpdateMethod: Equatable, Sendable {
  case homebrew
  /// Built and installed by install.sh from the clone in this folder.
  case clone(String)
  /// A release candidate, a development build or a copy outside /Applications: no command is suggested.
  case unknown

  public static let application = "/Applications/MovaSwitch.app"
  public static let caskrooms = ["/opt/homebrew/Caskroom/mova-switch", "/usr/local/Caskroom/mova-switch"]

  /// `sourceDirectory` is stamped into the bundle by install.sh only.
  public static func detect(
    bundlePath: String,
    sourceDirectory: String?,
    exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
  ) -> Self {
    guard bundlePath == application else { return .unknown }
    // The stamp describes this very bundle; a Caskroom folder may be left from an earlier install.
    if let directory = sourceDirectory {
      let isSafe = directory.hasPrefix("/") && !directory.contains("'") && !directory.contains(where: \.isNewline)
      return isSafe && exists(directory + "/install.sh") ? .clone(directory) : .unknown
    }
    return caskrooms.contains(where: exists) ? .homebrew : .unknown
  }

  /// One line without a trailing newline, never taken from the network.
  public var command: String? {
    switch self {
    case .homebrew: return "brew update && brew upgrade --cask mova-switch"
    // The subshell leaves the user's own working directory alone.
    case .clone(let directory): return "(cd '\(directory)' && sh install.sh update)"
    case .unknown: return nil
    }
  }
}
