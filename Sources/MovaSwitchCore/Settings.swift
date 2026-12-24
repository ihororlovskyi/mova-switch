import Foundation

public final class Settings {
  private let defaults: UserDefaults
  private let enabledKey = "enabled"
  private let recordKey = "recordCorrectedWords"
  private let launchedKey = "lastLaunchedBuild"

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  public var isEnabled: Bool {
    get { defaults.object(forKey: enabledKey) as? Bool ?? true }
    set { defaults.set(newValue, forKey: enabledKey) }
  }

  /// Off until the user switches it on.
  public var recordsWords: Bool {
    get { defaults.bool(forKey: recordKey) }
    set { defaults.set(newValue, forKey: recordKey) }
  }

  /// True once for every new build, so permissions are asked for after an install or update.
  public func noteLaunch(of build: String) -> Bool {
    guard defaults.string(forKey: launchedKey) != build else { return false }
    defaults.set(build, forKey: launchedKey)
    return true
  }
}
