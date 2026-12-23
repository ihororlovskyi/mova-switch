import AppKit
import MovaSwitchCore

final class AppDelegate: NSObject, NSApplicationDelegate {
  private let settings = Settings()
  private lazy var corrector = Corrector(settings: settings)
  private lazy var monitor = KeyboardMonitor(
    onWord: { [weak self] in self?.corrector.wordFinished($0, isCaretInPlace: $1) },
    onInterruption: { [weak self] in self?.corrector.typingInterrupted() }
  )
  private var statusMenu: StatusMenu?
  private var retryTimer: Timer?

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusMenu = StatusMenu(settings: settings, corrector: corrector) { [weak self] in
      self?.startMonitorIfPossible()
    }
    startMonitorIfPossible()
    // Permission may be granted while the app runs; retry until the tap exists.
    retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
      self?.startMonitorIfPossible()
    }
  }

  private func startMonitorIfPossible() {
    if !monitor.isRunning, Permissions.canListen {
      monitor.start()
    }
    if monitor.isRunning {
      retryTimer?.invalidate()
      retryTimer = nil
    }
    statusMenu?.refresh(monitorRunning: monitor.isRunning)
  }
}
