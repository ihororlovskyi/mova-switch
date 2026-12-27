import AppKit

/// What the status menu shows.
struct MenuState: Equatable {
  var version = ""
  var isEnabled = true
  var correctionCount = 0
  var canListen = false
  var canPost = false
  var isTapRunning = false
  /// "English", "Ukrainian".
  var missingDictionaries: [String] = []
}

struct MenuActions {
  var about: () -> Void = {}
  var toggleEnabled: () -> Void = {}
  var openPrivacySettings: () -> Void = {}
  var settings: () -> Void = {}
  var checkForUpdates: () -> Void = {}
}

/// Builds the menu of the status item; the item itself belongs to the app delegate.
final class StatusMenu: NSObject, NSMenuDelegate {
  let menu = NSMenu()
  private let actions: MenuActions
  private var about: NSMenuItem?
  private let versionLabel = VersionLabel(labelWithString: "")
  /// A hairline row whose only job is to lead to the menu's window.
  private let anchor = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))

  init(actions: MenuActions) {
    self.actions = actions
    super.init()
    menu.delegate = self
    menu.minimumWidth = 260
  }

  func update(_ state: MenuState) {
    menu.removeAllItems()

    let about = item("About MovaSwitch", #selector(showAbout))
    self.about = about
    versionLabel.removeFromSuperview()
    versionLabel.stringValue = state.version.isEmpty ? "" : "v" + state.version
    versionLabel.font = .menuFont(ofSize: 0)
    versionLabel.textColor = .tertiaryLabelColor
    versionLabel.setAccessibilityElement(false)
    versionLabel.sizeToFit()
    about.setAccessibilityLabel("About MovaSwitch \(versionLabel.stringValue)")
    menu.addItem(about)
    let anchorItem = NSMenuItem()
    anchorItem.view = anchor
    anchorItem.isEnabled = false
    menu.addItem(anchorItem)
    menu.addItem(.separator())

    let enabled = item("Enabled", #selector(toggleEnabled))
    enabled.state = state.isEnabled ? .on : .off
    menu.addItem(enabled)
    menu.addItem(disabled("Corrections this session: \(state.correctionCount)"))
    menu.addItem(.separator())

    menu.addItem(disabled("Input Monitoring: \(state.canListen ? "allowed" : "not allowed")"))
    menu.addItem(disabled("Accessibility: \(state.canPost ? "allowed" : "not allowed")"))
    if state.isEnabled && state.canListen && !state.isTapRunning {
      menu.addItem(disabled("Keyboard tap not running - quit and reopen"))
    }
    if !state.canListen || !state.canPost {
      menu.addItem(disabled("Allow MovaSwitch in both lists in System Settings"))
      menu.addItem(disabled("> Privacy & Security, then reopen the app"))
      menu.addItem(item("Open Privacy Settings...", #selector(openPrivacySettings)))
    }
    for language in state.missingDictionaries {
      menu.addItem(disabled("No \(language) spelling dictionary: fixes are off"))
    }
    menu.addItem(.separator())
    menu.addItem(item("Settings…", #selector(showSettings), key: ","))
    menu.addItem(item("Check for Updates…", #selector(checkForUpdates)))
    menu.addItem(.separator())
    menu.addItem(NSMenuItem(title: "Quit MovaSwitch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
  }

  /// The menu bar of the app itself, for when it is in the Dock.
  func makeMainMenu() -> NSMenu {
    let appMenu = NSMenu()
    appMenu.items = [
      item("About MovaSwitch", #selector(showAbout)),
      .separator(),
      item("Settings…", #selector(showSettings), key: ","),
      item("Check for Updates…", #selector(checkForUpdates)),
      .separator(),
      NSMenuItem(title: "Quit MovaSwitch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
    ]
    let mainMenu = NSMenu()
    let appItem = NSMenuItem()
    appItem.submenu = appMenu
    mainMenu.addItem(appItem)
    return mainMenu
  }

  func menuWillOpen(_ menu: NSMenu) {
    // AppKit lays out the popup after menuWillOpen; place the version once tracking starts.
    RunLoop.main.perform(inModes: [.eventTracking]) { [weak self] in self?.placeVersion() }
  }

  func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
    versionLabel.textColor = item != nil && item === about ? .selectedMenuItemTextColor : .tertiaryLabelColor
  }

  func menuDidClose(_ menu: NSMenu) {
    versionLabel.removeFromSuperview()
  }

  /// The version sits at the right edge of the native About row, so the whole row stays one item.
  private func placeVersion() {
    guard let about, !versionLabel.stringValue.isEmpty,
          let window = anchor.window,
          let content = window.contentView else { return }
    let row = content.convert(window.convertFromScreen(about.accessibilityFrame()), from: nil)
    guard row.intersects(content.bounds) else { return }
    // Match the trailing shortcut inset, including the label's text padding.
    versionLabel.setFrameOrigin(NSPoint(x: row.maxX - 11 - versionLabel.frame.width,
                                        y: floor(row.midY - versionLabel.frame.height / 2)))
    content.addSubview(versionLabel)
  }

  private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    item.target = self
    return item
  }

  private func disabled(_ title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  @objc private func showAbout() { actions.about() }
  @objc private func toggleEnabled() { actions.toggleEnabled() }
  @objc private func openPrivacySettings() { actions.openPrivacySettings() }
  @objc private func showSettings() { actions.settings() }
  @objc private func checkForUpdates() { actions.checkForUpdates() }
}

/// Clicks go through to the menu item under it.
private final class VersionLabel: NSTextField {
  override var allowsVibrancy: Bool { false }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
