import ServiceManagement

/// Launch at Login through the system's own list of login items.
enum LoginItem {
  static var isOn: Bool {
    switch SMAppService.mainApp.status {
    case .enabled, .requiresApproval: return true
    default: return false
    }
  }

  static var note: String? {
    SMAppService.mainApp.status == .requiresApproval
      ? "Allow MovaSwitch in System Settings > General > Login Items." : nil
  }

  /// The message to show when macOS refused the change.
  static func set(_ isOn: Bool) -> String? {
    do {
      if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
      return note
    } catch {
      return "macOS did not change Launch at Login: \(error.localizedDescription)"
    }
  }
}
