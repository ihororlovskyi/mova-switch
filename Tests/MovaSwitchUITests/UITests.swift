import AppKit
import MovaSwitchCore
import Testing

private let info: [String: Any] = [
  "CFBundleShortVersionString": "0.0.2", "AppPrerelease": "rc1",
  "AppCommit": "abc1234", "AppBuildDate": "2026-12-24",
]

private func answer(_ tag: String, status: Int = 200) -> (Data, URLResponse) {
  (Data(#"{"tag_name":"\#(tag)","draft":false,"prerelease":false}"#.utf8),
   HTTPURLResponse(url: UpdateCheck.endpoint, statusCode: status, httpVersion: nil, headerFields: nil)!)
}

/// The window is built but never shown, and nothing reaches the network or a terminal.
@MainActor
private func makeUpdater(
  method: UpdateMethod = .homebrew,
  opened: @escaping (URL) -> Void = { _ in },
  fetch: @escaping @MainActor (URL) async throws -> (Data, URLResponse)
) -> Updater {
  Updater(
    version: AppVersion(info: info), icon: NSImage(), method: method,
    fetch: fetch, open: opened, prepare: { _, _ in false }
  )
}

@MainActor
struct UpdaterTests {
  @Test func noRequestBeforeTheUserAsks() {
    var requests = 0
    let updater = makeUpdater { _ in
      requests += 1
      return answer("v0.0.3")
    }
    _ = updater.window
    #expect(requests == 0)
    #expect(updater.availableTag == nil)
  }

  @Test func newReleaseEnablesAllThreeButtons() async {
    var opened: URL?
    let updater = makeUpdater(opened: { opened = $0 }) { _ in answer("0.0.3") }
    updater.check()
    #expect(updater.status.stringValue == "Checking")
    #expect(!updater.checkButton.isEnabled)
    await updater.task?.value
    #expect(updater.availableTag == "0.0.3")
    #expect(updater.status.stringValue == "Available")
    #expect(updater.details.stringValue == "MovaSwitch v0.0.3 is ready to install.")
    #expect(updater.checkButton.title == "Check Again")
    #expect(updater.releaseButton.isEnabled && updater.runButton.isEnabled && updater.checkButton.isEnabled)
    #expect(updater.command.stringValue == "brew update && brew upgrade --cask mova-switch")
    #expect(!updater.warning.isHidden)
    for button in [updater.releaseButton, updater.checkButton, updater.runButton] {
      #expect(button.keyEquivalent.isEmpty)
    }
    updater.releaseButton.performClick(nil)
    #expect(opened?.absoluteString == "https://github.com/ihororlovskyi/mova-switch/releases/tag/0.0.3")
  }

  @Test func copyStaysAvailableAfterTypingIntoTheTerminal() async throws {
    var prepared: [String] = []
    let updater = Updater(
      version: AppVersion(info: info), icon: NSImage(), method: .homebrew,
      fetch: { _ in answer("v0.0.3") }, open: { _ in },
      prepare: { command, _ in
        prepared.append(command)
        return true
      }
    )
    updater.check()
    await updater.task?.value
    #expect(updater.copyRow.isHidden)
    updater.runButton.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(prepared == ["brew update && brew upgrade --cask mova-switch"])
    #expect(!updater.copyRow.isHidden && !updater.hint.isHidden)
  }

  @Test(arguments: [true, false])
  func repeatedClicksNeverOpenASecondTerminal(launcherSucceeds: Bool) async throws {
    var prepared = 0
    var focused: [String] = []
    var launched: [String] = []
    var targets: [String?] = []
    var preferred = "com.googlecode.iterm2"
    let updater = Updater(
      version: AppVersion(info: info), icon: NSImage(), method: .homebrew,
      fetch: { _ in answer("v0.0.3") }, open: { _ in },
      prepare: { _, terminal in
        targets.append(terminal)
        prepared += 1
        return launcherSucceeds
      },
      terminalID: { preferred }, focus: { focused.append($0) }, launch: {
        launched.append($0)
        return true
      }
    )
    updater.check()
    await updater.task?.value
    // A double click: the second arrives before the terminal is ready.
    updater.runInTerminal()
    updater.runInTerminal()
    try await Task.sleep(for: .milliseconds(100))
    #expect(prepared == 1)
    #expect(focused.isEmpty)
    // Another default terminal chosen since: the one that got the command comes forward.
    preferred = "com.apple.Terminal"
    updater.runButton.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(prepared == 1)
    #expect(focused == ["com.googlecode.iterm2"])
    #expect(launched.isEmpty)
    #expect(targets == ["com.googlecode.iterm2"])
    // The fallback opens that terminal once, however often it is clicked, and never prepares.
    let openTerminal = try #require(updater.copyRow.views.last as? NSButton)
    openTerminal.performClick(nil)
    preferred = "com.example.other"
    openTerminal.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(launched == ["com.googlecode.iterm2"])
    #expect(focused == ["com.googlecode.iterm2", "com.googlecode.iterm2"])
    #expect(prepared == 1)
    // A new check result may prepare again.
    updater.check()
    await updater.task?.value
    updater.runButton.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(prepared == 2)
  }

  @Test(arguments: [false, true])
  func failedOpenCanBeTriedAgain(isTyped: Bool) async throws {
    var launches = 0
    let updater = Updater(
      version: AppVersion(info: info), icon: NSImage(), method: .homebrew,
      fetch: { _ in answer("v0.0.3") }, open: { _ in },
      prepare: { _, _ in isTyped }, terminalID: { "com.apple.Terminal" }, focus: { _ in },
      launch: { _ in
        launches += 1
        return launches > 1
      }
    )
    updater.check()
    await updater.task?.value
    updater.runInTerminal()
    try await Task.sleep(for: .milliseconds(100))
    let before = updater.hint.stringValue
    #expect(before.hasPrefix(isTyped ? "The command is typed" : "Copy the command"))
    let openTerminal = try #require(updater.copyRow.views.last as? NSButton)
    openTerminal.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(updater.hint.stringValue.hasPrefix("The terminal did not open"))
    openTerminal.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(updater.hint.stringValue == before)
    openTerminal.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    #expect(launches == 2)
  }

  @Test func lateFailureDoesNotTouchANewerCheck() async throws {
    var pending: [CheckedContinuation<Bool, Never>] = []
    var focused = 0
    let updater = Updater(
      version: AppVersion(info: info), icon: NSImage(), method: .homebrew,
      fetch: { _ in answer("v0.0.3") }, open: { _ in },
      prepare: { _, _ in false }, terminalID: { "com.apple.Terminal" }, focus: { _ in focused += 1 },
      launch: { _ in await withCheckedContinuation { pending.append($0) } }
    )
    let openTerminal = try #require(updater.copyRow.views.last as? NSButton)
    updater.check()
    await updater.task?.value
    openTerminal.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    updater.check()
    await updater.task?.value
    openTerminal.performClick(nil)
    try await Task.sleep(for: .milliseconds(100))
    try #require(pending.count == 2)
    pending[0].resume(returning: false)
    pending[1].resume(returning: true)
    try await Task.sleep(for: .milliseconds(100))
    #expect(!updater.hint.stringValue.hasPrefix("The terminal did not open"))
    openTerminal.performClick(nil)
    #expect(pending.count == 2)
    #expect(focused == 1)
  }

  @Test func runStaysBusyWhileAnEarlierAttemptIsStillPreparing() async throws {
    var finish: CheckedContinuation<Bool, Never>?
    let updater = Updater(
      version: AppVersion(info: info), icon: NSImage(), method: .homebrew,
      fetch: { _ in answer("v0.0.3") }, open: { _ in },
      prepare: { _, _ in await withCheckedContinuation { finish = $0 } },
      terminalID: { nil }, focus: { _ in }, launch: { _ in true }
    )
    updater.check()
    await updater.task?.value
    updater.runInTerminal()
    try await Task.sleep(for: .milliseconds(100))
    updater.check()
    await updater.task?.value
    #expect(!updater.runButton.isEnabled)
    try #require(finish).resume(returning: true)
    try await Task.sleep(for: .milliseconds(100))
    #expect(updater.runButton.isEnabled)
    #expect(updater.copyRow.isHidden)
  }

  /// Return to stable: what a release candidate sees before and after its release is out.
  @Test func releaseCandidateIsOfferedTheStableOfItsNumber() async {
    var latest = "v0.0.1"
    let candidate = AppVersion(info: info)
    let method = UpdateMethod.detect(
      bundlePath: UpdateMethod.application, sourceDirectory: nil, version: candidate, isPublished: false
    ) { _ in true }
    var opened: URL?
    let updater = Updater(
      version: candidate, icon: NSImage(), method: method,
      fetch: { _ in answer(latest) }, open: { opened = $0 }, prepare: { _, _ in false }, launch: { _ in true }
    )
    updater.check()
    await updater.task?.value
    #expect(updater.availableTag == nil)
    latest = "0.0.2"
    updater.check()
    await updater.task?.value
    #expect(updater.availableTag == "0.0.2")
    #expect(!updater.runButton.isEnabled)
    updater.releaseButton.performClick(nil)
    #expect(opened?.lastPathComponent == "0.0.2")
  }

  @Test func unknownInstallSuggestsNoCommand() async {
    let updater = makeUpdater(method: .unknown) { _ in answer("v0.0.3") }
    updater.check()
    await updater.task?.value
    #expect(!updater.runButton.isEnabled)
    #expect(updater.command.stringValue.isEmpty)
    #expect(!updater.hint.isHidden)
  }

  @Test func failureStaysInTheWindowAndCanBeRepeated() async {
    var fails = true
    let updater = makeUpdater { _ in
      if fails { throw URLError(.notConnectedToInternet) }
      return answer("v0.0.1")
    }
    updater.check()
    await updater.task?.value
    #expect(updater.status.stringValue == "Update Failed")
    #expect(updater.details.stringValue.hasPrefix("Couldn’t reach GitHub"))
    #expect(updater.checkButton.isEnabled)
    #expect(!updater.releaseButton.isEnabled && !updater.runButton.isEnabled)
    fails = false
    updater.check()
    await updater.task?.value
    #expect(updater.status.stringValue == "Up to date")
  }
}

@MainActor
struct MenuTests {
  private func titles(_ menu: NSMenu) -> [String] {
    menu.items.filter { $0.view == nil }.map { $0.isSeparatorItem ? "-" : $0.title }
  }

  @Test func orderFollowsTheAppStandard() {
    let menu = StatusMenu(actions: MenuActions())
    menu.update(MenuState(version: "0.0.2", correctionCount: 127, canListen: true, canPost: true, isTapRunning: true))
    #expect(titles(menu.menu) == [
      "About MovaSwitch", "-", "Enabled", "Corrections this session: 127", "-",
      "Input Monitoring: allowed", "Accessibility: allowed", "-",
      "Settings…", "Check for Updates…", "-", "Quit MovaSwitch",
    ])
  }

  @Test func rebuildingKeepsTheSameRows() {
    let menu = StatusMenu(actions: MenuActions())
    menu.update(MenuState(canListen: true, canPost: true, isTapRunning: true))
    let first = titles(menu.menu)
    menu.update(MenuState(canListen: true, canPost: true, isTapRunning: true))
    #expect(titles(menu.menu) == first)
    #expect(menu.menu.items.filter { $0.view != nil }.count == 1)
  }

  @Test func aSwitchedOffAppCanBeSwitchedOnAgain() throws {
    var toggles = 0
    let menu = StatusMenu(actions: MenuActions(toggleEnabled: { toggles += 1 }))
    menu.update(MenuState(isEnabled: false, canListen: true, canPost: true))
    let enabled = try #require(menu.menu.items.first { $0.title == "Enabled" })
    #expect(enabled.state == .off && enabled.isEnabled)
    menu.menu.performActionForItem(at: menu.menu.index(of: enabled))
    #expect(toggles == 1)
    // The keyboard tap is stopped on purpose.
    #expect(!titles(menu.menu).contains { $0.hasPrefix("Keyboard tap") })
  }

  @Test func theDockAppHasTheServiceItems() {
    let main = StatusMenu(actions: MenuActions()).makeMainMenu()
    #expect(main.items.count == 1)
    #expect(titles(main.items[0].submenu!) == [
      "About MovaSwitch", "-", "Settings…", "Check for Updates…", "-", "Quit MovaSwitch",
    ])
  }

  @Test func missingPermissionsAreNamed() {
    let menu = StatusMenu(actions: MenuActions())
    menu.update(MenuState(missingDictionaries: ["Ukrainian"]))
    let all = titles(menu.menu)
    #expect(all.contains("Input Monitoring: not allowed"))
    #expect(all.contains("Open Privacy Settings..."))
    #expect(all.contains("No Ukrainian spelling dictionary: fixes are off"))
  }
}

@MainActor
struct SettingsTests {
  @Test func aLongListOfExceptionsScrolls() async throws {
    let model = SettingsModel()
    model.exceptions = (1...30).map { "слово\($0)" }
    model.hasExceptions = true
    let window = SettingsWindow.make(model: model)
    for _ in 0..<5 {
      window.contentView?.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(60))
    }
    func tables(_ view: NSView) -> [NSTableView] {
      (view as? NSTableView).map { [$0] } ?? view.subviews.flatMap(tables)
    }
    let list = try #require(tables(window.contentView!).first { $0.numberOfRows == 30 })
    let scroll = try #require(list.enclosingScrollView?.superview?.enclosingScrollView)
    #expect(scroll.hasVerticalScroller && scroll.contentView.bounds.height < 100)
    // Nothing is cut off at the end of the list.
    #expect(list.rect(ofRow: 29).maxY <= scroll.documentView!.frame.height)
    let wheel = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -3, wheel2: 0, wheel3: 0))
    scroll.scrollWheel(with: try #require(NSEvent(cgEvent: wheel)))
    try await Task.sleep(for: .milliseconds(300))
    #expect(scroll.contentView.bounds.minY > 0)
  }
}

@MainActor
struct AboutTests {
  private func texts(_ view: NSView) -> [String] {
    if let button = view as? NSButton { return [button.title] }
    if let field = view as? NSTextField { return [field.stringValue] }
    return view.subviews.flatMap(texts)
  }

  @Test func updateLineAppearsOnlyForAKnownUpdate() {
    let about = AboutWindow(version: AppVersion(info: info), icon: NSImage(), showUpdates: {}, open: { _ in })
    #expect(texts(about.window.contentView!) == [
      "MovaSwitch", "Version v0.0.2-rc1 (abc1234)", "Released 24 Dec 2026",
      "Release Notes", "·", "GitHub", "·", "Report an Issue", "© 2026 Ihor Orlovskyi",
    ])
    about.update(availableTag: "0.0.3")
    #expect(texts(about.window.contentView!).contains("Update available v0.0.3"))
    #expect(about.releaseNotes.absoluteString == "https://github.com/ihororlovskyi/mova-switch/releases")
  }

  @Test func releaseNotesOpenTheTagWithoutV() {
    let release = AppVersion(info: ["CFBundleShortVersionString": "0.0.4"])
    let about = AboutWindow(version: release, icon: NSImage(), showUpdates: {}, open: { _ in })
    #expect(about.releaseNotes.absoluteString == "https://github.com/ihororlovskyi/mova-switch/releases/tag/0.0.4")
  }
}

@MainActor
struct StatusIconTests {
  private static let scale = 10

  /// The colors of the image where it is drawn in the given theme.
  private func colors(_ image: NSImage, _ theme: NSAppearance.Name, at points: [(Double, Double)]) -> [String] {
    let side = Int(StatusIcon.side) * Self.scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!.retagging(with: .sRGB)!
    bitmap.size = image.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSAppearance(named: theme)!.performAsCurrentDrawingAppearance {
      image.draw(in: NSRect(origin: .zero, size: image.size))
    }
    NSGraphicsContext.restoreGraphicsState()
    return points.map { x, y in
      var pixel = [Int](repeating: 0, count: 4)
      bitmap.getPixel(&pixel, atX: Int(x * Double(Self.scale)), y: Int(y * Double(Self.scale)))
      return pixel[3] == 0 ? "clear" : pixel[..<3].map { String(format: "%02x", $0) }.joined()
    }
  }

  @Test func theActiveKeyIsFilledInBothThemes() {
    // Inside the A key and inside the Ї key, beside the letters.
    let keys = [(6.5, 1.5), (11.0, 15.0)]
    let ukrainian = StatusIcon.image(count: 0, active: .ukrainian)
    #expect(colors(ukrainian, .aqua, at: keys) == ["clear", "000000"])
    #expect(colors(ukrainian, .darkAqua, at: keys) == ["clear", "ffffff"])
    #expect(colors(StatusIcon.image(count: 0, active: .english), .aqua, at: keys) == ["000000", "clear"])
    #expect(colors(StatusIcon.image(count: 0, active: nil), .aqua, at: keys) == ["clear", "clear"])
  }

  /// Without an active key the A key is in front: the frame of the Ї key does not cross it.
  @Test func theKeysNeverCross() {
    #expect(colors(StatusIcon.image(count: 0, active: nil), .aqua, at: [(9.5, 11.5)]) == ["clear"])
  }

  @Test func aSwitchedOffAppShowsTheGrayMarkWithoutTheCount() {
    // The filled A key, the frame of the Ї key, both arrows; then the plate of the count.
    let marks = [(6.5, 1.5), (9.5, 17.0), (2.0, 15.5), (20.0, 6.5), (18.0, 7.5)]
    for count in [0, 1, 10, 100] {
      let icon = StatusIcon.image(count: count, active: .english, isEnabled: false)
      #expect(colors(icon, .aqua, at: marks) == ["919191", "919191", "919191", "919191", "clear"])
      #expect(colors(icon, .darkAqua, at: marks) == ["6c6c6c", "6c6c6c", "6c6c6c", "6c6c6c", "clear"])
      #expect(icon.accessibilityDescription == "MovaSwitch, off, English layout")
    }
  }

  @Test func theArrowStaysGrayWhenTheThemeChanges() {
    let icon = StatusIcon.image(count: 5, active: .english)
    let arrow = [(2.0, 15.5)]
    #expect(colors(icon, .aqua, at: arrow) == ["919191"])
    #expect(colors(icon, .darkAqua, at: arrow) == ["6c6c6c"])
    #expect(colors(icon, .vibrantDark, at: arrow) == ["6c6c6c"])
    #expect(colors(icon, .aqua, at: arrow) == ["919191"])
  }

  /// The second arrow gives way to the count, and comes back when the only fix is undone.
  @Test func theCountReplacesTheSecondArrow() {
    let arrow = [(20.0, 6.5)]
    // Parts of the plate: for "99+" only, from two digits, for any number, its right edge.
    let plate = [(8.3, 1.6), (13.2, 7.2), (18.0, 7.5), (21.8, 4.0)]
    let expected = [
      (0, "    "), (1, "  ##"), (0, "    "), (9, "  ##"), (10, " ###"), (99, " ###"), (100, "####"),
    ]
    for active in [Language.english, .ukrainian, nil] {
      for (count, wanted) in expected {
        let icon = StatusIcon.image(count: count, active: active)
        #expect((colors(icon, .aqua, at: arrow) == ["919191"]) == (count == 0), "count \(count)")
        // The filled A key is under the left end of the widest plate.
        let points = active == .english ? Array(plate.dropFirst()) : plate
        let shown = colors(icon, .aqua, at: points).map { $0 == "000000" ? "#" : " " }.joined()
        #expect(shown == String(wanted.suffix(points.count)), "count \(count)")
      }
    }
    // The digit is a hole in the plate.
    #expect(colors(StatusIcon.image(count: 1, active: nil), .aqua, at: [(18.0, 4.0)]) == ["clear"])
  }

  @Test func theSizeNeverChanges() {
    for count in [0, 1, 9, 10, 99, 100, 12345] {
      #expect(StatusIcon.image(count: count, active: nil).size == NSSize(width: 22, height: 22))
    }
    let image = StatusIcon.image(count: 100, active: .ukrainian)
    #expect(!image.isTemplate)
    #expect(image.accessibilityDescription == "MovaSwitch, Ukrainian layout, 100 corrections")
    #expect(StatusIcon.image(count: 1, active: nil).accessibilityDescription == "MovaSwitch, 1 correction")
  }
}

struct GlassIconTests {
  private let tile: CGImage = {
    let file = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Sources/MovaSwitch/Resources/GlassTile.png")
    return NSImage(contentsOf: file)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
  }()

  /// The brightness at points given in units of the mark, 0 to 22 from its upper left corner.
  private func brightness(_ image: CGImage, at points: [(Double, Double)]) -> [Double] {
    let bitmap = NSBitmapImageRep(cgImage: image)
    let mark = Double(image.width) * 824 / 1024 * 246.4 / 290
    let origin = (Double(image.width) - mark) / 2
    return points.map { x, y in
      let color = bitmap.colorAt(x: Int(origin + x * mark / 22), y: Int(origin + y * mark / 22))!
      return Double(color.redComponent + color.greenComponent + color.blueComponent) / 3
    }
  }

  @Test func theKeyOfTheLayoutIsRaised() throws {
    // Inside the A key and inside the Ї key, beside the letters.
    let keys = [(2.5, 5.0), (11.5, 17.0)]
    let glass = brightness(tile, at: keys)
    let raised = { (active: Language?) in
      zip(brightness(try #require(GlassIcon.image(on: tile, count: 0, active: active)), at: keys), glass).map { $0 - $1 > 0.1 }
    }
    #expect(try raised(.english) == [true, false])
    #expect(try raised(.ukrainian) == [false, true])
    #expect(try raised(nil) == [false, false])
  }

  @Test func theCountIsThePlateOfTheMenuBarIcon() throws {
    // Parts of the plate: for "99+" only, from two digits, for any number.
    let plate = [(8.0, 3.0), (12.1, 4.5), (21.0, 3.0)]
    let glass = brightness(tile, at: plate)
    for (count, wanted) in [(0, "   "), (1, "  #"), (9, "  #"), (10, " ##"), (99, " ##"), (100, "###")] {
      let icon = try #require(GlassIcon.image(on: tile, count: count, active: .ukrainian))
      let shown = zip(brightness(icon, at: plate), glass).map { $0 - $1 > 0.1 ? "#" : " " }.joined()
      #expect(shown == wanted, "count \(count)")
    }
  }

  @Test func theSizeIsTheSizeOfTheTile() throws {
    let icon = try #require(GlassIcon.image(on: tile, count: 100, active: nil))
    #expect(icon.width == 512 && icon.height == 512)
  }
}
