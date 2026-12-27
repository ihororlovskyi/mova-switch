import CoreGraphics
import MovaSwitchCore

/// The A and Ї keys, the count and the switch arrows on the glass tile of the app icon. The key of
/// the current layout and the count are raised, everything else is cut into the glass.
///
/// The app icon file and the live Dock icon are both drawn here.
enum GlassIcon {
  /// The width of the outlines and of the gap around the count, in units of the menu bar icon.
  private static let line: CGFloat = 4.125 / 5.6
  private static let badgeHeight: CGFloat = 46.275 / 5.6
  private static let side: CGFloat = 22
  /// The mark is 246.4 wide on a tile of 290, which is 824 of 1024 on the canvas.
  private static let scale: CGFloat = 246.4 / 290 * 824 / 1024

  /// `tile` is the empty glass with its shadow; the result has the same size.
  static func image(on tile: CGImage, count: Int, active: Language?) -> CGImage? {
    guard let context = CGContext(
      data: nil, width: tile.width, height: tile.height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    let canvas = CGFloat(tile.width)
    context.draw(tile, in: CGRect(x: 0, y: 0, width: canvas, height: canvas))
    let unit = canvas * scale / side
    context.translateBy(x: canvas * (1 - scale) / 2, y: canvas * (1 + scale) / 2)
    context.scaleBy(x: unit, y: -unit)
    draw(Relief(context: context, unit: unit), count: count, active: active)
    return context.makeImage()
  }

  private static func draw(_ relief: Relief, count: Int, active: Language?) {
    let text = count > 0 ? BadgeText.text(for: count) : ""
    let badge = badgePlate(text, margin: 0)
    let gap = badgePlate(text, margin: line)
    let keyA = Key(origin: 0, letter: StatusIcon.letterA), keyYi = Key(origin: 9, letter: StatusIcon.letterYi)
    // The front key covers the other one where they overlap.
    let (front, back) = active == .ukrainian ? (keyYi, keyA) : (keyA, keyYi)

    var grooves = [back.outline.subtracting(front.plate)]
    if active == nil { grooves.append(front.outline) }
    relief.engrave(union(grooves).subtracting(gap).union(arrows(two: text.isEmpty)))
    if active != nil {
      relief.raise(front.plate.subtracting(gap), around: badge, marks: front.mark.subtracting(gap))
    }
    if !text.isEmpty {
      relief.raise(badge, around: CGMutablePath(), marks: digits(text))
    }
  }

  // MARK: - Shapes

  private struct Key {
    let plate, mark, outline: CGPath

    init(origin: CGFloat, letter: String) {
      plate = roundedRect(CGRect(x: origin, y: origin, width: 13, height: 13), radius: 3.35)
      mark = stroke(path(letter, x: origin + 6.5, y: origin + 6.5), 1.2)
      let inner = CGRect(x: origin, y: origin, width: 13, height: 13).insetBy(dx: line, dy: line)
      outline = plate.subtracting(roundedRect(inner, radius: 3.35 - line)).union(mark)
    }
  }

  private static func badgeWidth(_ text: String) -> CGFloat {
    switch text.count {
    case 1: badgeHeight
    case 2: 10.5
    default: 15
    }
  }

  /// Keeps its right edge, whatever the number.
  private static func badgePlate(_ text: String, margin: CGFloat) -> CGPath {
    guard !text.isEmpty else { return CGMutablePath() }
    let width = badgeWidth(text)
    let rect = CGRect(x: side - width, y: 0, width: width, height: badgeHeight).insetBy(dx: -margin, dy: -margin)
    return roundedRect(rect, radius: badgeHeight * (text.count == 1 ? 0.5 : 0.3) + margin)
  }

  private static func digits(_ text: String) -> CGPath {
    let left = side - badgeWidth(text)
    return union(zip(text, StatusIcon.offsets(text, width: badgeWidth(text))).map { character, x in
      // Taller than in the menu bar: the plate is higher and its margins are narrower.
      let height = character == "+" ? 1 : ((badgeHeight - 2 * line) - 1) / 5
      return stroke(path(StatusIcon.glyphs[character] ?? "", x: left + x, y: badgeHeight / 2, height: height), 1)
    })
  }

  /// The tips end one outline away from the keys.
  private static func arrows(two: Bool) -> CGPath {
    let arrow = stroke(path(
      "M2 13.895V16Q2 20 6 20H8.105M0.75 15.145L2 13.895L3.25 15.145M6.855 18.75L8.105 20L6.855 21.25", x: 0, y: 0
    ), line)
    guard two else { return arrow }
    var turn = CGAffineTransform(translationX: side, y: side).rotated(by: .pi)
    return arrow.union(arrow.copy(using: &turn)!)
  }

  private static func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
  }

  private static func stroke(_ path: CGPath, _ width: CGFloat) -> CGPath {
    path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10).normalized(using: .winding)
  }

  private static func union(_ paths: [CGPath]) -> CGPath {
    paths.reduce(CGMutablePath()) { $0.union($1) }
  }

  /// The subset of SVG path data the marks are written in: absolute M, L, H, V, C, Q and Z.
  private static func path(_ data: String, x: CGFloat, y: CGFloat, height: CGFloat = 1) -> CGPath {
    let result = CGMutablePath()
    let transform = CGAffineTransform(a: 1, b: 0, c: 0, d: height, tx: x, ty: y)
    var last = CGPoint.zero
    var rest = Substring(data)
    while let command = rest.popFirst() {
      let arguments = rest.prefix { !$0.isLetter }
      rest = rest.dropFirst(arguments.count)
      let numbers = arguments.split(separator: " ").compactMap { Double($0) }.map { CGFloat($0) }
      let points = stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
      switch command {
      case "M": result.move(to: points[0], transform: transform)
      case "L": result.addLine(to: points[0], transform: transform)
      case "H": result.addLine(to: CGPoint(x: numbers[0], y: last.y), transform: transform)
      case "V": result.addLine(to: CGPoint(x: last.x, y: numbers[0]), transform: transform)
      case "C": result.addCurve(to: points[2], control1: points[0], control2: points[1], transform: transform)
      case "Q": result.addQuadCurve(to: points[1], control: points[0], transform: transform)
      default: result.closeSubpath()
      }
      switch command {
      case "H": last.x = numbers[0]
      case "V": last.y = numbers[0]
      default: last = points.last ?? last
      }
    }
    return result
  }

  // MARK: - Light

  /// Draws in units of the mark, with y down.
  private struct Relief {
    let context: CGContext
    let unit: CGFloat

    private struct Shade {
      let dx, dy, blur: CGFloat
      let color: CGColor
    }

    private static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
      CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    /// The edges of a groove lit from above; a raised plate has the same ones turned over.
    /// Distances are in 1/5.6 of a unit.
    private static let edges = [
      Shade(dx: 0.79, dy: 1.18, blur: 1.02, color: color(0x1b3047, 0.77)),
      Shade(dx: -0.36, dy: -0.92, blur: 0.75, color: color(0xe9f3fb, 0.56)),
      Shade(dx: 0.19, dy: 0.53, blur: 0.34, color: color(0x061831, 0.95)),
      Shade(dx: -0.08, dy: -0.46, blur: 0.3, color: color(0xffffff, 0.9)),
    ]
    private static let shadow = Shade(dx: 0.79, dy: 1.18, blur: 1.02, color: color(0x102c44, 0.68))
    private static let milk = CGGradient(
      colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
      colors: [color(0xaabed0), color(0xaec3d6), color(0xa7c3db), color(0xa4c7df)] as CFArray,
      locations: [0, 0.5, 0.88, 1]
    )!
    private static let everything = CGPath(rect: CGRect(x: -10, y: -10, width: 42, height: 42), transform: nil)

    func engrave(_ shape: CGPath) {
      // The first part of the gradient only: the grooves have nearly one color.
      fill(shape, gradientHeight: side * 5.6)
      shadeEdges(of: shape, within: shape, depth: 1)
    }

    /// A plate above the glass with `marks` cut through it. Its shadow does not fall on `around`.
    func raise(_ plate: CGPath, around: CGPath, marks: CGPath) {
      cast(plate, Self.shadow, depth: 1, within: Self.everything.subtracting(plate).subtracting(around))
      let face = plate.subtracting(marks)
      fill(face, gradientHeight: side)
      shadeEdges(of: plate, within: face, depth: -1)
      shadeEdges(of: marks, within: marks, depth: 1)
    }

    private func fill(_ shape: CGPath, gradientHeight: CGFloat) {
      context.saveGState()
      context.addPath(shape)
      context.clip()
      context.drawLinearGradient(
        Self.milk, start: .zero, end: CGPoint(x: 0, y: gradientHeight),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
      )
      context.restoreGState()
    }

    private func shadeEdges(of shape: CGPath, within area: CGPath, depth: CGFloat) {
      let outside = Self.everything.subtracting(shape)
      for shade in Self.edges { cast(outside, shade, depth: depth, within: area) }
    }

    /// Only the shadow of the shape: the shape itself is drawn far outside the canvas.
    private func cast(_ shape: CGPath, _ shade: Shade, depth: CGFloat, within area: CGPath) {
      guard !area.isEmpty else { return }
      let away: CGFloat = 100
      let step = unit / 5.6
      context.saveGState()
      context.addPath(area)
      context.clip()
      // Shadows ignore the transform of the context: pixels, y up.
      context.setShadow(
        offset: CGSize(width: shade.dx * depth * step - away * unit, height: -shade.dy * depth * step),
        blur: 2 * shade.blur * step, color: shade.color
      )
      context.translateBy(x: away, y: 0)
      context.addPath(shape)
      context.setFillColor(CGColor(gray: 0, alpha: 1))
      context.fillPath()
      context.restoreGState()
    }
  }
}
