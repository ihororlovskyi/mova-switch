import AppKit
import MovaSwitchCore

/// The menu bar icon: the A and Ї keys, the one of the current layout filled, and the session's
/// correction count. Not a template image: the switch arrow is gray in both themes, so the image
/// picks its colors from the appearance it is drawn in.
enum StatusIcon {
  static let side: CGFloat = 22

  private struct Palette {
    let ink, paper, arrow: String
    static let light = Palette(ink: "#000", paper: "#fff", arrow: "#919191")
    static let dark = Palette(ink: "#fff", paper: "#000", arrow: "#6c6c6c")
    /// The whole mark in the gray of the arrow, for a switched off app.
    var off: Palette { Palette(ink: arrow, paper: paper, arrow: arrow) }
  }

  /// `active` is nil for a layout of another language: then no key is filled.
  static func image(count: Int, active: Language?, isEnabled: Bool = true) -> NSImage {
    func theme(_ colors: Palette) -> NSImage? {
      NSImage(data: Data(svg(count: count, active: active, isEnabled ? colors : colors.off).utf8))
    }
    let light = theme(.light)
    let dark = theme(.dark)
    let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
      let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      (isDark ? dark : light)?.draw(in: rect)
      return true
    }
    let layout = active.map { ", \(String(describing: $0).capitalized) layout" } ?? ""
    let off = isEnabled ? "" : ", off"
    image.accessibilityDescription = "MovaSwitch\(off)\(layout), \(count) \(count == 1 ? "correction" : "corrections")"
    return image
  }

  private static func svg(count: Int, active: Language?, _ colors: Palette) -> String {
    let arrow = """
      <path d="M2.3183 12.6964V16.295A3.3867 3.3867 0 0 0 5.705 19.6817H9.1696M1.0125 14.0022L2.3183 12.6964\
      L3.6241 14.0022M7.8638 18.3759L9.1696 19.6817L7.8638 20.9875" stroke="\(colors.arrow)" stroke-width="1"/>
      """
    let letterA = """
      <path d="M-2.3453 2.9L0 -2.9L2.3453 2.9M-1.6026 1.1985H1.6026"/>
      """
    let letterYi = """
      <path d="M-0.7962 -2.9H-0.7962M0.7962 -2.9H0.7962M-1.3728 -1.4939H1.3728M0 -1.4939V2.9M-1.3728 2.9H1.3728"/>
      """
    return """
      <svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 22 22">\
      <g fill="none" stroke-linecap="round" stroke-linejoin="round">\
      \(arrow)\
      \(count > 0 ? badge(BadgeText.text(for: count), colors) : "<g transform=\"matrix(0 1 1 0 0 0)\">\(arrow)</g>")\
      \(key(letterA, at: 5.8, isActive: active == .english, colors))\
      \(key(letterYi, at: 16.2, isActive: active == .ukrainian, colors))\
      </g></svg>
      """
  }

  private static func key(_ letter: String, at center: CGFloat, isActive: Bool, _ colors: Palette) -> String {
    """
    <g transform="translate(\(center) \(center))"><rect x="-5.3" y="-5.3" width="10.6" height="10.6" rx="2.6" \
    stroke="\(colors.ink)" stroke-width="1" fill="\(isActive ? colors.ink : "none")"/>\
    <g stroke="\(isActive ? colors.paper : colors.ink)" stroke-width="1.2">\(letter)</g></g>
    """
  }

  // The badge is drawn in its own units: 10.5 of them are 9.4 pt.
  private static let badgeScale: CGFloat = 9.4 / 10.5
  /// From an edge of the plate to the center of the nearest digit, and between two digits.
  private static let digitInset: CGFloat = 3.149
  private static let digitStep: CGFloat = 4.202

  /// The plate keeps its right edge and its margins, so one digit makes it narrower.
  private static func badge(_ text: String, _ colors: Palette) -> String {
    let width, stroke: CGFloat
    let marks: String
    if text.count > 2 {
      // "99+" has the room of two digits, so its strokes are thinner and its nines narrower.
      (width, stroke) = (10.5, 0.95)
      marks = """
        <path transform="translate(2.25 4.125)" d="\(narrowNine)"/><path transform="translate(5.4 4.125)" d="\(narrowNine)"/>\
        <path transform="translate(8.4 4.125)" d="M-0.7 0H0.7M0 -0.7V0.7"/>
        """
    } else {
      (width, stroke) = (2 * digitInset + CGFloat(text.count - 1) * digitStep, 1 / badgeScale)
      marks = text.enumerated().map { index, digit in
        "<path transform=\"translate(\(digitInset + CGFloat(index) * digitStep) 4.125)\" d=\"\(digits[digit] ?? "")\"/>"
      }.joined()
    }
    return """
      <g transform="translate(\(side - width * badgeScale) 0) scale(\(badgeScale))">\
      <rect width="\(width)" height="8.25" rx="2.25" fill="\(colors.ink)"/>\
      <g stroke="\(colors.paper)" stroke-width="\(stroke)">\(marks)</g></g>
      """
  }

  /// Center lines around the middle of the digit, 2.05 wide and 4.15 high.
  private static let digits: [Character: String] = [
    "0": "M0 -2.074C0.76 -2.074 1.026 -1.25 1.026 0C1.026 1.25 0.76 2.074 0 2.074C-0.76 2.074 -1.026 1.25 -1.026 0C-1.026 -1.25 -0.76 -2.074 0 -2.074Z",
    "1": "M-0.95 -1.35L0.05 -2.074V2.074M-1.026 2.074H1.026",
    "2": "M-1.026 -1.2C-0.95 -1.75 -0.55 -2.074 0 -2.074C0.6 -2.074 1.026 -1.68 1.026 -1.08C1.026 -0.1 -0.6 0.7 -1.026 2.074H1.026",
    "3": "M-1 -1.5C-0.8 -1.87 -0.45 -2.074 -0.02 -2.074C0.55 -2.074 0.93 -1.72 0.93 -1.17C0.93 -0.6 0.5 -0.22 -0.2 -0.22C0.6 -0.22 1.026 0.2 1.026 0.9C1.026 1.62 0.6 2.074 -0.05 2.074C-0.5 2.074 -0.85 1.87 -1.026 1.45",
    "4": "M0.5 2.074V-2.074L-1.026 0.95H1.026",
    "5": "M0.87 -2.074H-0.75L-0.9 -0.3C-0.65 -0.52 -0.35 -0.62 -0.02 -0.62C0.6 -0.62 1.026 -0.12 1.026 0.7C1.026 1.55 0.6 2.074 -0.08 2.074C-0.5 2.074 -0.82 1.9 -1.026 1.55",
    "6": "M-1.026 0.4563C-0.9542 -0.1244 -0.4104 -0.3526 0 -0.3526C0.6361 -0.3526 1.026 0.1037 1.026 0.8296C1.026 1.6384 0.5951 2.0739 0 2.0739C-0.7593 2.0739 -1.026 1.4932 -1.026 0.3526C-1.026 -1.2443 -0.5849 -2.0739 0.1231 -2.0739Q0.5643 -2.0739 0.8824 -1.7006",
    "7": "M-1.026 -2.074H1.026L-0.3 2.074",
    "8": "M0 -0.25C-0.55 -0.25 -0.9 -0.62 -0.9 -1.15C-0.9 -1.7 -0.55 -2.074 0 -2.074C0.55 -2.074 0.9 -1.7 0.9 -1.15C0.9 -0.62 0.55 -0.25 0 -0.25C0.62 -0.25 1.026 0.2 1.026 0.9C1.026 1.6 0.62 2.074 0 2.074C-0.62 2.074 -1.026 1.6 -1.026 0.9C-1.026 0.2 -0.62 -0.25 0 -0.25Z",
    "9": "M1.026 -0.4563C0.9542 0.1244 0.4104 0.3526 0 0.3526C-0.6361 0.3526 -1.026 -0.1037 -1.026 -0.8296C-1.026 -1.6384 -0.5951 -2.0739 0 -2.0739C0.7593 -2.0739 1.026 -1.4932 1.026 -0.3526C1.026 1.2443 0.5849 2.0739 -0.1231 2.0739Q-0.5643 2.0739 -0.8824 1.7006",
  ]
  private static let narrowNine = "M0.8 -0.4563C0.744 0.1244 0.32 0.3526 0 0.3526C-0.496 0.3526 -0.8 -0.1037 -0.8 -0.8296C-0.8 -1.6384 -0.464 -2.0739 0 -2.0739C0.592 -2.0739 0.8 -1.4932 0.8 -0.3526C0.8 1.2443 0.456 2.0739 -0.096 2.0739Q-0.44 2.0739 -0.688 1.7006"
}
