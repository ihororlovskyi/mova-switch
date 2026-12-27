import AppKit
import MovaSwitchCore
import Testing

/// Renders the real views offscreen to PNG files, for review by eye:
/// TEST_RUNNER_MOVASWITCH_SNAPSHOTS=<folder> scripts/test.sh
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MOVASWITCH_SNAPSHOTS"] != nil), .serialized)
struct SnapshotTests {
  private let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MOVASWITCH_SNAPSHOTS"] ?? "/")
  private let icon = NSImage(contentsOf: URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Sources/MovaSwitch/Resources/AppIcon.icns"))!
  private let version = AppVersion(info: [
    "CFBundleShortVersionString": "0.0.2", "AppPrerelease": "rc1",
    "AppCommit": "abc1234", "AppBuildDate": "2026-12-24",
  ])
  private let appearances: [(String, NSAppearance.Name)] = [("light", .aqua), ("dark", .darkAqua)]

  private func write(_ bitmap: NSBitmapImageRep, _ name: String) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name + ".png"))
  }

  private func bitmap(_ size: NSSize, scale: CGFloat) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    bitmap.size = size
    return bitmap
  }

  /// The window with its title bar, never ordered on screen.
  private func snapshot(_ window: NSWindow, _ name: String, _ appearance: NSAppearance.Name) async throws {
    window.appearance = NSAppearance(named: appearance)
    // SwiftUI lays out on the next turns of the run loop.
    for _ in 0..<5 {
      window.contentView?.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(60))
    }
    let view = window.contentView!.superview!
    let image = bitmap(view.bounds.size, scale: 2)
    view.cacheDisplay(in: view.bounds, to: image)
    try write(image, name)
  }

  /// One row for each layout: Ukrainian, English, another one. The last row is switched off.
  @Test func statusIcons() throws {
    let counts = [0, 1, 7, 9, 10, 42, 99, 100]
    let rows: [(Language?, Bool)] = [(.ukrainian, true), (.english, true), (nil, true), (.english, false)]
    let step = StatusIcon.side + 8
    for scale in [1.0, 2.0, 8.0] {
      for (mode, appearance) in appearances {
        let size = NSSize(width: CGFloat(counts.count) * step + 8, height: CGFloat(rows.count) * step + 8)
        let sheet = bitmap(size, scale: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
        NSColor(white: mode == "dark" ? 0.15 : 0.96, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
          for (row, (layout, isEnabled)) in rows.enumerated() {
            for (column, count) in counts.enumerated() {
              StatusIcon.image(count: count, active: layout, isEnabled: isEnabled).draw(in: NSRect(
                x: 8 + CGFloat(column) * step, y: size.height - CGFloat(row + 1) * step,
                width: StatusIcon.side, height: StatusIcon.side
              ))
            }
          }
        }
        NSGraphicsContext.restoreGraphicsState()
        try write(sheet, "menubar-\(mode)-\(Int(scale))x")
      }
    }
  }

  /// The Dock icon at 128 pt on a 2x screen, the same rows as above without the switched off one.
  @Test func dockIcons() throws {
    let counts = [0, 1, 9, 10, 99, 100]
    let layouts: [Language?] = [.ukrainian, .english, nil]
    let file = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Sources/MovaSwitch/Resources/GlassTile.png")
    let tile = NSImage(contentsOf: file)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    let size = NSSize(width: counts.count * 128, height: layouts.count * 128)
    let sheet = bitmap(size, scale: 2)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
    NSColor(white: 0.5, alpha: 1).setFill()
    NSRect(origin: .zero, size: size).fill()
    for (row, layout) in layouts.enumerated() {
      for (column, count) in counts.enumerated() {
        let image = GlassIcon.image(on: tile, count: count, active: layout)!
        NSImage(cgImage: image, size: .zero).draw(in: NSRect(
          x: column * 128, y: (layouts.count - 1 - row) * 128, width: 128, height: 128
        ))
      }
    }
    NSGraphicsContext.restoreGraphicsState()
    try write(sheet, "dock-2x")
  }

  @Test func about() async throws {
    for (mode, appearance) in appearances {
      for tag in [nil, "v0.0.3"] {
        let about = AboutWindow(version: version, icon: icon, showUpdates: {}, open: { _ in })
        about.update(availableTag: tag)
        try await snapshot(about.window, "about-\(tag == nil ? "plain" : "update")-\(mode)", appearance)
      }
    }
  }

  @Test func settings() async throws {
    for (mode, appearance) in appearances {
      for granted in [true, false] {
        let model = SettingsModel()
        model.isEnabled = true
        model.launchesAtLogin = granted
        model.canListen = granted
        model.canPost = granted
        model.recordsWords = !granted
        model.hasHistory = !granted
        model.exceptions = granted ? [] : ["ghbdsn", "wt", "руддщ"]
        model.hasExceptions = !granted
        let window = SettingsWindow.make(model: model)
        try await snapshot(window, "settings-\(granted ? "default" : "not-allowed")-\(mode)", appearance)
      }
    }
  }

  @Test func updates() async throws {
    let answers: [(String, UpdateMethod, String?, Int)] = [
      ("available", .homebrew, "v0.0.3", 200), ("available-clone", .clone("/Users/me/mova-switch"), "v0.0.3", 200),
      ("available-unknown", .unknown, "v0.0.3", 200), ("current", .homebrew, "v0.0.1", 200),
      ("limited", .homebrew, "v0.0.1", 403), ("offline", .homebrew, nil, 0),
    ]
    for (mode, appearance) in appearances {
      for (name, method, tag, status) in answers + [("checking", .homebrew, "", 0)] {
        let updater = Updater(version: version, icon: icon, method: method, fetch: { url in
          if name == "checking" { try await Task.sleep(for: .seconds(60)) }
          guard let tag else { throw URLError(.notConnectedToInternet) }
          return (Data(#"{"tag_name":"\#(tag)","draft":false,"prerelease":false}"#.utf8),
                  HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }, open: { _ in }, prepare: { _, _ in false })
        updater.check()
        if name != "checking" { await updater.task?.value }
        try await snapshot(updater.window, "updates-\(name)-\(mode)", appearance)
        updater.task?.cancel()
      }
    }
  }

  /// Menus cannot be drawn offscreen; this lists the rows the real menu holds.
  @Test func menuRows() throws {
    let menu = StatusMenu(actions: MenuActions())
    menu.update(MenuState(version: version.full, correctionCount: 127, canListen: true, canPost: true, isTapRunning: true))
    let rows = menu.menu.items.filter { $0.view == nil }.map {
      $0.isSeparatorItem ? "---" : "\($0.state == .on ? "✓ " : "")\($0.title)  \($0.keyEquivalent)"
    }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try rows.joined(separator: "\n").write(to: folder.appendingPathComponent("menu.txt"), atomically: true, encoding: .utf8)
  }
}
