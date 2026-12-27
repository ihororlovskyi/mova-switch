import Foundation

public final class Settings {
  private let defaults: UserDefaults
  private let enabledKey = "enabled"
  private let dockKey = "showInDock"
  private let recordKey = "recordCorrectedWords"
  private let launchedKey = "launchedBuilds"

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  public var isEnabled: Bool {
    get { defaults.object(forKey: enabledKey) as? Bool ?? true }
    set { defaults.set(newValue, forKey: enabledKey) }
  }

  /// Off until the user switches it on.
  public var showsInDock: Bool {
    get { defaults.bool(forKey: dockKey) }
    set { defaults.set(newValue, forKey: dockKey) }
  }

  /// Off until the user switches it on.
  public var recordsWords: Bool {
    get { defaults.bool(forKey: recordKey) }
    set { defaults.set(newValue, forKey: recordKey) }
  }

  /// True at most once for every build, also after going back to it, so permissions are
  /// asked for only after an install or update.
  public func noteLaunch(of build: String) -> Bool {
    let builds = defaults.stringArray(forKey: launchedKey) ?? []
    guard !builds.contains(build) else { return false }
    defaults.set(builds + [build], forKey: launchedKey)
    return true
  }
}
