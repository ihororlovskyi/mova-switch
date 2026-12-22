import AppKit
import MovaSwitchCore

final class StatusMenu: NSObject {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let settings: Settings
  private let corrector: Corrector
  private let onPermissionRequest: () -> Void
  private var monitorRunning = false

  init(settings: Settings, corrector: Corrector, onPermissionRequest: @escaping () -> Void) {
    self.settings = settings
    self.corrector = corrector
    self.onPermissionRequest = onPermissionRequest
    super.init()
    item.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "MovaSwitch")
    corrector.onCorrection = { [weak self] in self?.rebuild() }
    rebuild()
  }

  func refresh(monitorRunning: Bool) {
    self.monitorRunning = monitorRunning
    rebuild()
  }

  private func rebuild() {
    let menu = NSMenu()
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    menu.addItem(disabled("MovaSwitch \(version)"))
    menu.addItem(.separator())

    let enabled = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
    enabled.target = self
    enabled.state = settings.isEnabled ? .on : .off
    menu.addItem(enabled)
    menu.addItem(disabled("Corrections this session: \(corrector.correctionCount)"))
    menu.addItem(.separator())

    let listen = Permissions.canListen
    let post = Permissions.canPost
    menu.addItem(disabled("Input Monitoring: \(listen ? "allowed" : "not allowed")"))
    menu.addItem(disabled("Accessibility: \(post ? "allowed" : "not allowed")"))
    if listen && !monitorRunning {
      menu.addItem(disabled("Keyboard tap not running - quit and reopen"))
    }
    if !listen || !post {
      menu.addItem(disabled("Allow MovaSwitch in both lists in System Settings"))
      menu.addItem(disabled("> Privacy & Security, then reopen the app"))
      let grant = NSMenuItem(title: "Open Privacy Settings...", action: #selector(requestPermissions), keyEquivalent: "")
      grant.target = self
      menu.addItem(grant)
    }
    for language in corrector.missingDictionaries {
      menu.addItem(disabled("No \(String(describing: language).capitalized) spelling dictionary: fixes are off"))
    }
    menu.addItem(.separator())
    menu.addItem(NSMenuItem(title: "Quit MovaSwitch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    item.menu = menu
  }

  private func disabled(_ title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  @objc private func toggleEnabled() {
    settings.isEnabled.toggle()
    rebuild()
  }

  @objc private func requestPermissions() {
    Permissions.request()
    onPermissionRequest()
  }
}
