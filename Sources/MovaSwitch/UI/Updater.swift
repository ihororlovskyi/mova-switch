import AppKit
import MovaSwitchCore

/// The Check for Updates window. The network is touched only when the user asks for a check.
@MainActor
final class Updater: NSObject {
  enum State: Equatable {
    case idle, checking, current, ahead, available(String), failed(UpdateCheck.Failure)
  }

  private static let releases = URL(string: "https://github.com/ihororlovskyi/mova-switch/releases")!

  private(set) var state: State = .idle {
    didSet { onStateChange?(state) }
  }
  var onStateChange: ((State) -> Void)?
  /// The tag of the newer release found by the last check.
  var availableTag: String? {
    if case .available(let tag) = state { return tag }
    return nil
  }

  private let version: AppVersion
  private let icon: NSImage
  private let method: UpdateMethod
  private let fetch: @MainActor (URL) async throws -> (Data, URLResponse)
  private let open: (URL) -> Void
  private let prepare: @MainActor (String, String?) async -> Bool
  private let terminalID: @MainActor () -> String?
  private let focus: @MainActor (String) -> Void
  private let launch: @MainActor (String) async -> Bool
  private(set) var task: Task<Void, Never>?
  /// The command already handed to the terminal for the current check result.
  private var sentCommand: String?
  /// The one terminal used for the current check result.
  private var usedTerminal: String?
  private var didLaunch = false
  /// Whether the command of the current check result reached the prompt.
  private var isTyped = false
  /// Counts the checks, so an answer that arrives late cannot change a newer result.
  private var checkNumber = 0
  private static let typedHint =
    "The command is typed into the terminal. Press Return there to run it, or copy it if it is not at the prompt."
  private static let pasteHint = "Copy the command, paste it in the terminal and press Return."
  private static let launchFailedHint =
    "The terminal did not open. Try again, or open it yourself and paste the command."
  private var isPreparing = false

  init(
    version: AppVersion,
    icon: NSImage,
    method: UpdateMethod,
    fetch: @escaping @MainActor (URL) async throws -> (Data, URLResponse) = Updater.download,
    open: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
    prepare: @escaping @MainActor (String, String?) async -> Bool = { await TerminalLauncher.prepare($0, in: $1) },
    terminalID: @escaping @MainActor () -> String? = { TerminalLauncher.preferredID },
    focus: @escaping @MainActor (String) -> Void = { TerminalLauncher.focus($0) },
    launch: @escaping @MainActor (String) async -> Bool = { await TerminalLauncher.open($0) }
  ) {
    self.version = version
    self.icon = icon
    self.method = method
    self.fetch = fetch
    self.open = open
    self.prepare = prepare
    self.terminalID = terminalID
    self.focus = focus
    self.launch = launch
    super.init()
  }

  static func download(_ url: URL) async throws -> (Data, URLResponse) {
    let config = URLSessionConfiguration.ephemeral
    config.urlCredentialStorage = nil
    config.httpCookieStorage = nil
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.timeoutIntervalForResource = 15
    let session = URLSession(configuration: config)
    defer { session.finishTasksAndInvalidate() }
    return try await session.data(from: url)
  }

  /// Opens the window at once; a known newer release is kept, anything else is checked again.
  func show() {
    if availableTag == nil { check() } else { render() }
    window.present()
  }

  @objc func check() {
    guard state != .checking else { return }
    state = .checking
    sentCommand = nil
    usedTerminal = nil
    didLaunch = false
    isTyped = false
    checkNumber += 1
    copyRow.isHidden = true
    render()
    task = Task {
      do {
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await fetch(UpdateCheck.endpoint) } catch { throw UpdateCheck.Failure.offline }
        guard let http = response as? HTTPURLResponse else { throw UpdateCheck.Failure.response }
        switch try UpdateCheck.result(data: data, status: http.statusCode, url: http.url, installed: version) {
        case .current: state = .current
        case .ahead: state = .ahead
        case .available(let tag): state = .available(tag)
        }
      } catch {
        state = .failed(error as? UpdateCheck.Failure ?? .response)
      }
      render()
    }
  }

  @objc private func viewRelease() {
    guard let availableTag else { return }
    // Never open a URL supplied by the response.
    open(Self.releases.appendingPathComponent("tag/" + availableTag))
  }

  /// Only places the command at the prompt. The user starts it with Return. A repeated click
  /// brings that same terminal forward: one check result never opens a second window.
  @objc func runInTerminal() {
    guard availableTag != nil, let command = method.command, !isPreparing else { return }
    if sentCommand == command {
      if let usedTerminal { focus(usedTerminal) }
      return
    }
    sentCommand = command
    let terminal = usedTerminal ?? terminalID()
    usedTerminal = terminal
    isPreparing = true
    runButton.isEnabled = false
    Task {
      let prepared = await prepare(command, terminal)
      isPreparing = false
      runButton.isEnabled = availableTag != nil
      // A check started meanwhile has its own result to show.
      guard availableTag != nil, sentCommand == command else { return }
      // Kept after a successful try too: a shell may still be reading something else.
      copyRow.isHidden = false
      isTyped = prepared
      hint.stringValue = preparedHint
      hint.isHidden = false
      fit()
    }
  }

  /// Never asks to paste a command that is already at the prompt.
  private var preparedHint: String { isTyped ? Self.typedHint : Self.pasteHint }

  @objc private func copyCommand() {
    guard let command = method.command else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(command, forType: .string)
  }

  /// Opens the terminal once per check result, then only brings it forward.
  @objc private func openTerminal() {
    usedTerminal = usedTerminal ?? terminalID()
    guard let usedTerminal else { return }
    if didLaunch {
      focus(usedTerminal)
    } else {
      // Set before the answer, so a double click opens it once.
      didLaunch = true
      let number = checkNumber
      Task {
        let opened = await launch(usedTerminal)
        guard number == checkNumber else { return }
        if opened {
          // Takes back the message of an earlier failed try.
          guard hint.stringValue == Self.launchFailedHint else { return }
          hint.stringValue = preparedHint
        } else {
          didLaunch = false
          hint.stringValue = Self.launchFailedHint
          hint.isHidden = false
        }
        fit()
      }
    }
  }

  private(set) lazy var releaseButton = button("View Release on GitHub", #selector(viewRelease))
  private(set) lazy var checkButton = button("Check for Updates", #selector(check))
  private(set) lazy var runButton = button("Run in Terminal", #selector(runInTerminal))
  private(set) lazy var copyRow = NSStackView(views: [
    button("Copy Command", #selector(copyCommand)), button("Open Terminal", #selector(openTerminal)),
  ])
  private(set) lazy var warning = Self.text("Allow Accessibility and Input Monitoring again after updating.")
  private(set) lazy var command = Self.text("")
  /// The rounded field behind the command.
  private lazy var commandBox: NSBox = {
    let box = NSBox()
    box.boxType = .custom
    box.borderWidth = 0
    box.cornerRadius = 8
    box.fillColor = .quaternarySystemFill
    box.contentViewMargins = NSSize(width: 0, height: 10)
    box.contentView = command
    command.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      command.centerXAnchor.constraint(equalTo: box.centerXAnchor),
      command.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
      command.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
      box.widthAnchor.constraint(equalToConstant: Self.textWidth),
    ])
    return box
  }()
  private(set) lazy var hint = Self.text("")
  private(set) lazy var status = Self.text("")
  private(set) lazy var details = Self.text("")

  // No key equivalent: a default button would turn blue.
  private func button(_ title: String, _ action: Selector) -> NSButton {
    NSButton(title: title, target: self, action: action)
  }

  private static let textWidth: CGFloat = 440

  private static func text(_ string: String) -> NSTextField {
    let field = NSTextField(wrappingLabelWithString: string)
    field.alignment = .center
    field.textColor = .secondaryLabelColor
    field.isSelectable = false
    field.widthAnchor.constraint(equalToConstant: textWidth).isActive = true
    field.preferredMaxLayoutWidth = textWidth
    return field
  }

  private(set) lazy var window: AppWindow = {
    let window = AppWindow.make(title: "Check for Updates")
    let image = NSImageView(image: icon)
    image.imageScaling = .scaleProportionallyUpOrDown
    image.setAccessibilityElement(false)
    let name = NSTextField(labelWithString: "MovaSwitch")
    name.font = .boldSystemFont(ofSize: 18)
    let installed = NSTextField(labelWithString: version.number.isEmpty
      ? "The installed version is unavailable." : "Installed version: v\(version.full)")
    installed.textColor = .secondaryLabelColor
    command.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
    command.textColor = .labelColor
    command.isSelectable = true
    status.font = .boldSystemFont(ofSize: 14)
    let line = NSBox()
    line.boxType = .separator
    let stack = NSStackView(views: [
      image, name, installed, warning, commandBox,
      NSStackView(views: [releaseButton, checkButton, runButton]),
      hint, copyRow, line, status, details,
    ])
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 12
    stack.setCustomSpacing(4, after: name)
    stack.setCustomSpacing(16, after: installed)
    stack.setCustomSpacing(4, after: status)
    stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 22, right: 24)
    NSLayoutConstraint.activate([
      image.widthAnchor.constraint(equalToConstant: 80), image.heightAnchor.constraint(equalToConstant: 80),
      line.widthAnchor.constraint(equalToConstant: Self.textWidth),
    ])
    window.contentView = stack
    window.setContentSize(stack.fittingSize)
    return window
  }()

  private func fit() {
    guard let content = window.contentView else { return }
    let top = window.frame.maxY
    window.setContentSize(content.fittingSize)
    if window.isVisible { window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: top)) }
  }

  private func render() {
    _ = window
    let tag = availableTag
    checkButton.isEnabled = state != .checking
    releaseButton.isEnabled = tag != nil
    runButton.isEnabled = tag != nil && method.command != nil && !isPreparing
    warning.isHidden = tag == nil
    command.stringValue = method.command ?? ""
    commandBox.isHidden = tag == nil || method.command == nil
    if tag == nil { copyRow.isHidden = true }
    hint.isHidden = copyRow.isHidden
    if tag != nil, method.command == nil {
      hint.stringValue = "MovaSwitch cannot tell how this copy was installed, so it suggests no command."
      hint.isHidden = false
    }
    status.textColor = .labelColor
    switch state {
    case .idle:
      status.stringValue = ""
      details.stringValue = ""
    case .checking:
      status.stringValue = "Checking"
      details.stringValue = "Checking GitHub for updates…"
    case .current:
      status.stringValue = "Up to date"
      details.stringValue = "MovaSwitch is up to date."
    case .ahead:
      status.stringValue = "Up to date"
      details.stringValue = "This version is newer than the latest stable release."
    case .available(let tag):
      status.stringValue = "Available"
      details.stringValue = "MovaSwitch \(tag) is ready to install."
    case .failed(let failure):
      status.stringValue = "Update Failed"
      status.textColor = .systemRed
      switch failure {
      case .offline: details.stringValue = "Couldn’t reach GitHub. Check your internet connection."
      case .limited: details.stringValue = "GitHub is limiting requests from this network. Try again later."
      case .response: details.stringValue = "GitHub sent an unexpected answer. Try again later."
      case .version: details.stringValue = "MovaSwitch could not read its own version. Reinstall the app."
      }
    }
    fit()
    NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
      .announcement: status.stringValue + ". " + details.stringValue,
      .priority: NSAccessibilityPriorityLevel.medium.rawValue,
    ])
  }
}
