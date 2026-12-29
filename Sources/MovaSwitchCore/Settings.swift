import Foundation

public final class Settings {
  private let defaults: UserDefaults
  private let enabledKey = "enabled"
  private let totalKey = "correctionTotal"
  private let recordKey = "recordCorrectedWords"
  private let launchedKey = "launchedBuilds"

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  public var isEnabled: Bool {
    get { defaults.object(forKey: enabledKey) as? Bool ?? true }
    set { defaults.set(newValue, forKey: enabledKey) }
  }

  /// The fixes of all sessions, without the undone ones.
  public var correctionTotal: Int {
    get { defaults.integer(forKey: totalKey) }
    set { defaults.set(newValue, forKey: totalKey) }
  }

  /// Versions before 0.0.4 kept no total: the first launch starts it from the recorded fixes.
  public func startCorrectionTotal(from recorded: @autoclosure () -> Int) {
    guard defaults.object(forKey: totalKey) == nil else { return }
    correctionTotal = recorded()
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
