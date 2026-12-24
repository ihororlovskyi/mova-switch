import AppKit

/// A window of this menu bar app: there is no main menu, so Cmd-W and Escape are handled here.
final class AppWindow: NSWindow {
  private static let wKeyCode: UInt16 = 13

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    // The key code too: with the Ukrainian layout on, the W key types "ц".
    if event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .command,
       event.keyCode == Self.wKeyCode || event.charactersIgnoringModifiers?.lowercased() == "w" {
      performClose(nil)
      return true
    }
    return super.performKeyEquivalent(with: event)
  }

  override func cancelOperation(_ sender: Any?) {
    performClose(sender)
  }

  static func make(title: String) -> AppWindow {
    let window = AppWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
    window.title = title
    window.isReleasedWhenClosed = false
    window.hidesOnDeactivate = false
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    return window
  }

  /// Brings the window forward, also when it is already open behind other apps.
  func present() {
    if !isVisible { center() }
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
  }
}
