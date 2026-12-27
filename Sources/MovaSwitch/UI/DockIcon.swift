import AppKit
import MovaSwitchCore

/// The Dock icon while Show in Dock is on: the same layout and count as in the menu bar.
@MainActor
final class DockIcon {
  struct State: Equatable {
    let count: Int
    /// Nil for a layout of another language.
    let active: Language?
  }

  /// An app in the Dock comes to the front with a menu bar of its own.
  private let mainMenu: NSMenu
  private let view = NSImageView()
  private var state: State?
  private var drawn: State?
  private lazy var tile = Bundle.main.url(forResource: "GlassTile", withExtension: "png")
    .flatMap(NSImage.init(contentsOf:))?.cgImage(forProposedRect: nil, context: nil, hints: nil)

  init(mainMenu: NSMenu) {
    self.mainMenu = mainMenu
  }

  /// Nil takes the app out of the Dock.
  func update(_ new: State?) {
    guard new != state else { return }
    if (new == nil) != (state == nil) {
      NSApp.mainMenu = new == nil ? nil : mainMenu
      NSApp.setActivationPolicy(new == nil ? .accessory : .regular)
      drawn = nil
    }
    state = new
    // Later: typing must not wait, and a fix changes the count and then the layout.
    DispatchQueue.main.async { [weak self] in self?.draw() }
  }

  private func draw() {
    guard let state, state != drawn, let tile,
          let image = GlassIcon.image(on: tile, count: state.count, active: state.active) else { return }
    drawn = state
    view.image = NSImage(cgImage: image, size: .zero)
    NSApp.dockTile.contentView = view
    NSApp.dockTile.display()
  }
}
