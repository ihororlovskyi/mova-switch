import AppKit
import MovaSwitchCore

/// The menu bar icon: the A and Ї keys, the one of the current layout filled, and the session's
/// correction count. Not a template image: the switch arrows are gray in both themes, so the image
/// picks its colors from the appearance it is drawn in.
enum StatusIcon {
  static let side: CGFloat = 22

  private struct Palette {
    let ink, arrow: String
    static let light = Palette(ink: "#000", arrow: "#919191")
    static let dark = Palette(ink: "#fff", arrow: "#6c6c6c")
    /// The whole mark in the gray of the arrows, for a switched off app.
    var off: Palette { Palette(ink: arrow, arrow: arrow) }
  }

  /// `active` is nil for a layout of another language: then no key is filled.
  /// A switched off app shows no count.
  static func image(count: Int, active: Language?, isEnabled: Bool = true) -> NSImage {
    func theme(_ colors: Palette) -> [Layer] {
      layers(count: isEnabled ? count : 0, active: active, isEnabled ? colors : colors.off)
    }
    let light = theme(.light)
    let dark = theme(.dark)
    let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      // The cuts must not reach what is behind the icon.
      context.beginTransparencyLayer(auxiliaryInfo: nil)
      for layer in isDark ? dark : light {
        layer.image?.draw(in: rect, from: .zero, operation: layer.isCut ? .destinationOut : .sourceOver, fraction: 1)
      }
      context.endTransparencyLayer()
      return true
    }
    let layout = active.map { ", \(String(describing: $0).capitalized) layout" } ?? ""
    let state = isEnabled ? "\(layout), \(count) \(count == 1 ? "correction" : "corrections")" : ", off\(layout)"
    image.accessibilityDescription = "MovaSwitch\(state)"
    return image
  }

  /// A cut makes what is under it transparent. An SVG mask would do the same, but AppKit
  /// renders masks at 1x.
  private struct Layer {
    let image: NSImage?
    let isCut: Bool

    init(_ shapes: String, _ color: String, isCut: Bool = false) {
      image = NSImage(data: Data("""
        <svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 22 22">\
        <g color="\(color)" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round">\(shapes)</g></svg>
        """.utf8))
      self.isCut = isCut
    }

    static func cut(_ shapes: String) -> Layer { Layer(shapes, "#000", isCut: true) }
  }

  private static func layers(count: Int, active: Language?, _ colors: Palette) -> [Layer] {
    let keyA = key(letterA, at: 0, isActive: active == .english, colors)
    let keyYi = key(letterYi, at: 9, isActive: active == .ukrainian, colors)
    let arrow = "<path d=\"M2 14.308V16Q2 20 6 20H7.692M0.75 15.558L2 14.308L3.25 15.558M6.442 18.75L7.692 20L6.442 21.25\"/>"
    let arrows = count > 0 ? arrow : arrow + "<g transform=\"rotate(180 11 11)\">\(arrow)</g>"
    return (active == .ukrainian ? keyA + keyYi : keyYi + keyA)
      + (count > 0 ? badge(BadgeText.text(for: count), colors) : [])
      + [Layer(arrows, colors.arrow)]
  }

  /// Center lines around the middle of the key.
  static let letterA = "M-3.168 3.9L0 -3.9L3.168 3.9M-2.281 1.677H2.281"
  static let letterYi = "M-1.128 -3.9H-1.128M1.128 -3.9H1.128M-1.937 -2.04H1.937M0 -2.04V3.9M-1.937 3.9H1.937"

  /// Covers the key drawn before it where they overlap.
  private static func key(_ letter: String, at origin: CGFloat, isActive: Bool, _ colors: Palette) -> [Layer] {
    let plate = plate(x: origin, y: origin, width: 13, height: 13, radius: 3.35)
    let frame = "<rect x=\"\(origin + 0.5)\" y=\"\(origin + 0.5)\" width=\"12\" height=\"12\" rx=\"2.85\"/>"
    let mark = "<g transform=\"translate(\(origin + 6.5) \(origin + 6.5))\" stroke-width=\"1.2\"><path d=\"\(letter)\"/></g>"
    return isActive
      ? [Layer(plate, colors.ink), .cut(mark)]
      : [.cut(plate), Layer(frame + mark, colors.ink)]
  }

  /// The plate keeps its right edge and is cut out of the keys with a margin of 1 pt.
  private static func badge(_ text: String, _ colors: Palette) -> [Layer] {
    let width: CGFloat, radius: CGFloat
    switch text.count {
    case 1: (width, radius) = (8, 4)
    case 2: (width, radius) = (10.5, 2.4)
    default: (width, radius) = (15, 2.4)
    }
    let left = side - width
    let marks = zip(text, offsets(text, width: width)).map { character, x in
      "<path transform=\"translate(\(left + x) 4)\" d=\"\(glyphs[character] ?? "")\"/>"
    }.joined()
    return [
      .cut(plate(x: left - 1, y: -1, width: width + 2, height: 10, radius: radius + 1)),
      Layer(plate(x: left, y: 0, width: width, height: 8, radius: radius), colors.ink),
      .cut(marks),
    ]
  }

  /// The middle of each character, from the left edge of the plate.
  static func offsets(_ text: String, width: CGFloat) -> [CGFloat] {
    switch text.count {
    case 1: [width / 2]
    case 2: [width / 2 - 2.001, width / 2 + 2.001]
    // "99+": the plus moves the digits to the left.
    default: [5.1 - 2.001, 5.1 + 2.001, 12.35]
    }
  }

  /// Filled with the color of the layer.
  private static func plate(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, radius: CGFloat) -> String {
    "<rect x=\"\(x)\" y=\"\(y)\" width=\"\(width)\" height=\"\(height)\" rx=\"\(radius)\" fill=\"currentColor\" stroke=\"none\"/>"
  }

  /// Center lines around the middle of the character; a digit is 2.28 wide and 5 high.
  static let glyphs: [Character: String] = [
    "0": "M0 -2.5C0.844 -2.5 1.14 -1.507 1.14 0C1.14 1.507 0.844 2.5 0 2.5C-0.844 2.5 -1.14 1.507 -1.14 0C-1.14 -1.507 -0.844 -2.5 0 -2.5Z",
    "1": "M-1.056 -1.627L0.056 -2.5V2.5M-1.14 2.5H1.14",
    "2": "M-1.14 -1.446C-1.056 -2.109 -0.611 -2.5 0 -2.5C0.667 -2.5 1.14 -2.025 1.14 -1.302C1.14 -0.121 -0.667 0.844 -1.14 2.5H1.14",
    "3": "M-1.111 -1.808C-0.889 -2.254 -0.5 -2.5 -0.022 -2.5C0.611 -2.5 1.033 -2.073 1.033 -1.41C1.033 -0.723 0.556 -0.265 -0.222 -0.265C0.667 -0.265 1.14 0.241 1.14 1.085C1.14 1.953 0.667 2.5 -0.056 2.5C-0.556 2.5 -0.944 2.254 -1.14 1.748",
    "4": "M0.556 2.5V-2.5L-1.14 1.145H1.14",
    "5": "M0.967 -2.5H-0.833L-1 -0.362C-0.722 -0.627 -0.389 -0.747 -0.022 -0.747C0.667 -0.747 1.14 -0.145 1.14 0.844C1.14 1.868 0.667 2.5 -0.089 2.5C-0.556 2.5 -0.911 2.29 -1.14 1.868",
    "6": "M-1.14 0.55C-0.627 -0.9 1.14 -0.75 1.14 1.1C1.14 2 0.673 2.5 0 2.5C-0.878 2.5 -1.14 1.65 -1.14 0.55C-1.14 -1.35 -0.707 -2.5 0.205 -2.5Q0.752 -2.5 1.003 -2.075",
    "7": "M-1.14 -2.5H1.14L-0.333 2.5",
    "8": "M0 -0.301C-0.611 -0.301 -1 -0.747 -1 -1.386C-1 -2.049 -0.611 -2.5 0 -2.5C0.611 -2.5 1 -2.049 1 -1.386C1 -0.747 0.611 -0.301 0 -0.301C0.689 -0.301 1.14 0.241 1.14 1.085C1.14 1.929 0.689 2.5 0 2.5C-0.689 2.5 -1.14 1.929 -1.14 1.085C-1.14 0.241 -0.689 -0.301 0 -0.301Z",
    "9": "M1.14 -0.55C0.627 0.9 -1.14 0.75 -1.14 -1.1C-1.14 -2 -0.673 -2.5 0 -2.5C0.878 -2.5 1.14 -1.65 1.14 -0.55C1.14 1.35 0.707 2.5 -0.205 2.5Q-0.752 2.5 -1.003 2.075",
    "+": "M-1.15 0H1.15M0 -1.15V1.15",
  ]
}
