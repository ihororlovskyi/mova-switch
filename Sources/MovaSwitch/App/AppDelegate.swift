import AppKit
import MovaSwitchCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private let settings = Settings()
  private let history = CorrectionHistory(file: CorrectionHistory.defaultFile)
  private let exceptions = Exceptions(file: Exceptions.defaultFile)
  private let version = AppVersion(info: Bundle.main.infoDictionary ?? [:])
  private lazy var corrector = Corrector(settings: settings, history: history, exceptions: exceptions)
  private lazy var monitor = KeyboardMonitor(
    onWord: { [weak self] in self?.corrector.wordFinished($0, caret: $1) },
    onInterruption: { [weak self] in self?.corrector.typingInterrupted() },
    onInput: { [weak self] in self?.corrector.forgetUndo() }
  )
  private var statusItem: NSStatusItem?
  private lazy var statusMenu = StatusMenu(actions: MenuActions(
    about: { [weak self] in self?.showAbout() },
    toggleEnabled: { [weak self] in
      guard let self else { return }
      setEnabled(!settings.isEnabled)
    },
    openPrivacySettings: { [weak self] in self?.requestPermissions() },
    settings: { [weak self] in self?.showSettings() },
    checkForUpdates: { [weak self] in self?.updater.show() }
  ))
  private lazy var dockIcon = DockIcon(mainMenu: statusMenu.makeMainMenu())
  private lazy var updater: Updater = {
    let updater = Updater(
      version: version,
      icon: NSApp.applicationIconImage,
      method: .detect(
        bundlePath: Bundle.main.bundlePath,
        sourceDirectory: Bundle.main.object(forInfoDictionaryKey: "AppSourceDirectory") as? String,
        version: version,
        isPublished: Bundle.main.object(forInfoDictionaryKey: "AppPublished") as? String == "yes"
      )
    )
    updater.onStateChange = { [weak self] _ in self?.aboutWindow?.update(availableTag: self?.updater.availableTag) }
    return updater
  }()
  private var aboutWindow: AboutWindow?
  private let settingsModel = SettingsModel()
  private var settingsWindow: AppWindow?
  private var retryTimer: Timer?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.menu = statusMenu.menu
    statusItem = item
    corrector.onCorrection = { [weak self] in self?.refresh() }
    corrector.onUndo = { [weak self] in
      self?.refresh()
      if self?.settingsWindow?.isVisible == true { self?.refreshSettings() }
    }
    corrector.onUndoKeyChange = { [weak self] in self?.monitor.setUndoKeyCode($0) }
    // Delivered at once: this app is never the active one, and other delivery waits for that.
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(layoutChanged), name: InputSources.didChange, object: nil,
      suspensionBehavior: .deliverImmediately
    )
    connectSettings()
    startMonitorIfPossible()
    // A new ad-hoc signed build can lose its permissions: ask once after an install or update.
    if settings.noteLaunch(of: version.buildID) {
      requestPermissions()
    }
  }

  private func startMonitorIfPossible() {
    if settings.isEnabled, !monitor.isRunning, Permissions.canListen {
      monitor.start()
    }
    if monitor.isRunning || (!settings.isEnabled && Permissions.canListen) {
      retryTimer?.invalidate()
      retryTimer = nil
    } else if retryTimer == nil {
      // Permission may be granted while the app runs; retry until the tap exists.
      retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.startMonitorIfPossible() }
      }
    }
    refresh()
    // A permission may have just been granted. Not done after a correction: typing must not wait.
    if settingsWindow?.isVisible == true { refreshSettings() }
  }

  @objc private func layoutChanged() {
    corrector.layoutChanged()
    refreshIcon()
  }

  private func refreshIcon() {
    let count = corrector.correctionCount
    let active = InputSources.current()?.keyMap.language
    statusItem?.button?.image = StatusIcon.image(count: count, active: active, isEnabled: settings.isEnabled)
    dockIcon.update(settings.showsInDock ? .init(count: settings.isEnabled ? count : 0, active: active) : nil)
  }

  private func refresh() {
    let count = corrector.correctionCount
    refreshIcon()
    statusMenu.update(MenuState(
      version: version.full,
      isEnabled: settings.isEnabled,
      correctionCount: count,
      canListen: Permissions.canListen,
      canPost: Permissions.canPost,
      isTapRunning: monitor.isRunning,
      missingDictionaries: corrector.missingDictionaries.map { String(describing: $0).capitalized }
    ))
  }

  private func setEnabled(_ isEnabled: Bool) {
    settings.isEnabled = isEnabled
    if !isEnabled { monitor.stop() }
    startMonitorIfPossible()
  }

  private func setShowsInDock(_ showsInDock: Bool) {
    settings.showsInDock = showsInDock
    refreshIcon()
    refreshSettings()
    // Leaving the Dock sends the windows of the app behind the others.
    settingsWindow?.present()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if !hasVisibleWindows { showSettings() }
    return hasVisibleWindows
  }

  private func requestPermissions() {
    Permissions.request()
    startMonitorIfPossible()
  }

  private func showAbout() {
    let about = aboutWindow ?? AboutWindow(
      version: version, icon: NSApp.applicationIconImage,
      showUpdates: { [weak self] in self?.updater.show() }
    )
    aboutWindow = about
    about.update(availableTag: updater.availableTag)
    about.window.present()
  }

  private func connectSettings() {
    settingsModel.setEnabled = { [weak self] in self?.setEnabled($0) }
    settingsModel.setShowsInDock = { [weak self] in self?.setShowsInDock($0) }
    settingsModel.setRecordsWords = { [weak self] in
      self?.settings.recordsWords = $0
      self?.refreshSettings()
    }
    settingsModel.setLaunchesAtLogin = { [weak self] in
      let note = LoginItem.set($0)
      self?.refreshSettings()
      self?.settingsModel.loginNote = note
    }
    settingsModel.clearHistory = { [weak self] in self?.confirmClearHistory() }
    settingsModel.removeExceptions = { [weak self] in
      guard let self else { return }
      if !exceptions.remove($0) { reportExceptionsNotSaved() }
      refreshSettings()
    }
    settingsModel.clearExceptions = { [weak self] in self?.confirmClearExceptions() }
    settingsModel.openPrivacySettings = { [weak self] in self?.requestPermissions() }
  }

  private func refreshSettings() {
    settingsModel.launchesAtLogin = LoginItem.isOn
    settingsModel.loginNote = LoginItem.note
    settingsModel.isEnabled = settings.isEnabled
    settingsModel.showsInDock = settings.showsInDock
    settingsModel.recordsWords = settings.recordsWords
    // While recording is on, a fix may add words at any moment: keep the button usable.
    settingsModel.hasHistory = settings.recordsWords || !history.isEmpty
    settingsModel.historyHasUndoneEntry = history.hasUndoneEntry
    settingsModel.exceptions = exceptions.words
    settingsModel.hasExceptions = !exceptions.isEmpty
    settingsModel.areExceptionsSaved = exceptions.isSaved
    settingsModel.canListen = Permissions.canListen
    settingsModel.canPost = Permissions.canPost
  }

  private func showSettings() {
    let isNew = settingsWindow == nil
    let window = settingsWindow ?? SettingsWindow.make(model: settingsModel)
    settingsWindow = window
    window.delegate = self
    refreshSettings()
    if isNew { window.center() }
    window.present()
  }

  /// Permissions and history may have changed while another app was in front.
  func windowDidBecomeKey(_ notification: Notification) {
    refreshSettings()
  }

  private func reportHistoryNotCleared() {
    report(
      "The recorded words were not cleared",
      "macOS did not let MovaSwitch remove \(history.file.path). Delete the file by hand."
    )
  }

  private func reportExceptionsNotSaved() {
    report("The exceptions were not saved", "macOS did not let MovaSwitch change \(exceptions.file.path).")
  }

  private func report(_ message: String, _ details: String) {
    let alert = NSAlert()
    alert.messageText = message
    alert.informativeText = details
    // After the confirmation sheet has closed.
    DispatchQueue.main.async { [weak self] in
      guard let window = self?.settingsWindow else { return }
      alert.beginSheetModal(for: window)
    }
  }

  private func confirmClearHistory() {
    confirm(
      "Clear the recorded words?", "This cannot be undone. The correction count stays.", button: "Clear History"
    ) { [weak self] in
      guard let self else { return }
      if !history.clear() { reportHistoryNotCleared() }
    }
  }

  private func confirmClearExceptions() {
    confirm(
      "Clear the exceptions?", "This cannot be undone. MovaSwitch will fix these words again.",
      button: "Clear Exceptions"
    ) { [weak self] in
      guard let self else { return }
      if !exceptions.clear() { reportExceptionsNotSaved() }
    }
  }

  private func confirm(_ message: String, _ details: String, button: String, action: @escaping () -> Void) {
    guard let window = settingsWindow, window.attachedSheet == nil else { return }
    let alert = NSAlert()
    alert.messageText = message
    alert.informativeText = details
    alert.addButton(withTitle: button)
    alert.addButton(withTitle: "Cancel")
    // A sheet, so the menu and typing fixes keep working.
    alert.beginSheetModal(for: window) { [weak self] response in
      guard response == .alertFirstButtonReturn else { return }
      action()
      self?.refreshSettings()
    }
  }
}
