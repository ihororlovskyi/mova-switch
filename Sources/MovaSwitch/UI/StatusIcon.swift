import AppKit
import MovaSwitchCore

/// The menu bar icon: the A / Ї switch with the session's correction count in a corner badge.
/// A template image, so macOS inverts it for dark menu bars.
enum StatusIcon {
  static let height: CGFloat = 22

  private static let capsule = NSRect(x: 0, y: 0.5, width: 34, height: 18)
  private static let badgeLeft: CGFloat = 30
  private static let badgeHeight: CGFloat = 10.5
  private static let gap: CGFloat = 1.3

  static func image(count: Int) -> NSImage {
    let text = BadgeText.text(for: count)
    let badge = badgeRect(for: text)
    let size = NSSize(width: ceil(badge.maxX), height: height)
    let image = NSImage(size: size, flipped: false) { _ in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      // Knockouts must cut through this image only, not through what is behind it.
      context.beginTransparencyLayer(auxiliaryInfo: nil)
      defer { context.endTransparencyLayer() }
      draw(text: text, badge: badge, context: context)
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "MovaSwitch, \(count) \(count == 1 ? "correction" : "corrections")"
    return image
  }

  private static var badgeFont: NSFont { .monospacedDigitSystemFont(ofSize: 8.5, weight: .bold) }

  private static func badgeRect(for text: String) -> NSRect {
    let textWidth = (text as NSString).size(withAttributes: [.font: badgeFont]).width
    let width = max(badgeHeight, ceil(textWidth) + 5)
    return NSRect(x: badgeLeft, y: height - badgeHeight - 0.25, width: width, height: badgeHeight)
  }

  private static func draw(text: String, badge: NSRect, context: CGContext) {
    NSColor.black.set()
    let line: CGFloat = 1.4
    let outline = NSBezierPath(
      roundedRect: capsule.insetBy(dx: line / 2, dy: line / 2), xRadius: 8.3, yRadius: 8.3
    )
    outline.lineWidth = line
    outline.stroke()

    let knob = NSRect(x: 18.7, y: capsule.midY - 6.4, width: 12.8, height: 12.8)
    NSBezierPath(ovalIn: knob).fill()
    let letter = NSFont.systemFont(ofSize: 12, weight: .bold)
    ("A" as NSString).draw(
      at: NSPoint(x: 9.7 - ("A" as NSString).size(withAttributes: [.font: letter]).width / 2,
                  y: capsule.midY - letter.capHeight / 2 + letter.descender),
      withAttributes: [.font: letter, .foregroundColor: NSColor.black]
    )

    // Ї is drawn as shapes, so its two dots stay apart at this size.
    context.setBlendMode(.clear)
    context.fill(NSRect(x: knob.midX - 1, y: capsule.midY - 4.6, width: 2, height: 6.2))
    for x in [knob.midX - 2.3, knob.midX + 0.6] {
      context.fill(NSRect(x: x, y: capsule.midY + 2.6, width: 1.7, height: 1.8))
    }
    // The break in the outline around the badge.
    let hole = badge.insetBy(dx: -gap, dy: -gap)
    NSBezierPath(roundedRect: hole, xRadius: hole.height / 2, yRadius: hole.height / 2).fill()

    context.setBlendMode(.normal)
    NSBezierPath(roundedRect: badge, xRadius: badge.height / 2, yRadius: badge.height / 2).fill()
    let attributes: [NSAttributedString.Key: Any] = [.font: badgeFont, .foregroundColor: NSColor.black]
    let textSize = (text as NSString).size(withAttributes: attributes)
    context.setBlendMode(.destinationOut)
    (text as NSString).draw(
      at: NSPoint(x: badge.midX - textSize.width / 2,
                  y: badge.midY - badgeFont.capHeight / 2 + badgeFont.descender),
      withAttributes: attributes
    )
    context.setBlendMode(.normal)
  }
}
