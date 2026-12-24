import AppKit
import MovaSwitchCore

/// About: icon, name, version, release date, a line for a known update, links, license.
final class AboutWindow: NSObject {
  static let repository = URL(string: "https://github.com/ihororlovskyi/mova-switch")!

  let window = AppWindow.make(title: "About MovaSwitch")
  private let version: AppVersion
  private let icon: NSImage
  private let showUpdates: () -> Void
  private let open: (URL) -> Void

  init(
    version: AppVersion,
    icon: NSImage,
    showUpdates: @escaping () -> Void,
    open: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }
  ) {
    self.version = version
    self.icon = icon
    self.showUpdates = showUpdates
    self.open = open
    super.init()
    update(availableTag: nil)
  }

  /// The page of this version; a release candidate has none, so it gets the release list.
  var releaseNotes: URL {
    version.prerelease == nil && !version.number.isEmpty
      ? Self.repository.appendingPathComponent("releases/tag/v" + version.number)
      : Self.repository.appendingPathComponent("releases")
  }

  /// `availableTag` comes from the last manual check; nil hides the line.
  func update(availableTag: String?) {
    let image = NSImageView(image: icon)
    image.imageScaling = .scaleProportionallyUpOrDown
    image.setAccessibilityElement(false)

    let name = label("MovaSwitch", font: .boldSystemFont(ofSize: 18))
    var views: [NSView] = [image, name]
    if let line = version.line { views.append(label(line, font: .systemFont(ofSize: 13, weight: .semibold))) }
    if let released = version.releaseLine {
      views.append(label(released, font: .systemFont(ofSize: 12), color: .secondaryLabelColor))
    }
    if let availableTag {
      let update = link("Update available \(availableTag)", #selector(openUpdates), size: 13)
      views.append(update)
    }
    let links = NSStackView(views: [
      link("Release Notes", #selector(openReleaseNotes)), dot(),
      link("GitHub", #selector(openRepository)), dot(),
      link("Report an Issue", #selector(openIssues)),
    ])
    links.spacing = 4
    views += [
      links,
      label("MIT License", font: .systemFont(ofSize: 11), color: .secondaryLabelColor),
      label("© 2026 Ihor Orlovskyi", font: .systemFont(ofSize: 11), color: .secondaryLabelColor),
    ]

    let stack = NSStackView(views: views)
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 8
    stack.setCustomSpacing(2, after: name)
    stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 18, right: 24)
    NSLayoutConstraint.activate([
      image.widthAnchor.constraint(equalToConstant: 96), image.heightAnchor.constraint(equalToConstant: 96),
      stack.widthAnchor.constraint(equalToConstant: 340),
    ])
    window.contentView = stack
    window.setContentSize(stack.fittingSize)
  }

  private func label(_ text: String, font: NSFont, color: NSColor = .labelColor) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = font
    field.textColor = color
    return field
  }

  private func dot() -> NSTextField {
    label("·", font: .systemFont(ofSize: 12), color: .secondaryLabelColor)
  }

  private func link(_ title: String, _ action: Selector, size: CGFloat = 12) -> NSButton {
    let button = NSButton(title: title, target: self, action: action)
    button.isBordered = false
    button.attributedTitle = NSAttributedString(string: title, attributes: [
      .foregroundColor: NSColor.linkColor, .font: NSFont.systemFont(ofSize: size),
    ])
    return button
  }

  @objc private func openUpdates() { showUpdates() }
  @objc private func openReleaseNotes() { open(releaseNotes) }
  @objc private func openRepository() { open(Self.repository) }
  @objc private func openIssues() { open(Self.repository.appendingPathComponent("issues/new")) }
}
