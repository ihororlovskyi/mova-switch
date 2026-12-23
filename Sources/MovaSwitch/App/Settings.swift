import Foundation

final class Settings {
  private let defaults = UserDefaults.standard
  private let enabledKey = "enabled"

  var isEnabled: Bool {
    get { defaults.object(forKey: enabledKey) as? Bool ?? true }
    set { defaults.set(newValue, forKey: enabledKey) }
  }
}
