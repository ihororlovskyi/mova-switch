#!/usr/bin/env swift
// Draws the app icon, an A / Ї switch: scripts/generate-icon.swift [preview.png]
import AppKit

let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().appendingPathComponent("Sources/MovaSwitch/Resources/AppIcon.icns")

func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
  NSColor(srgbRed: white, green: white, blue: white, alpha: alpha)
}

/// Fills a shape with a vertical gradient, casting a soft shadow. `scale` converts the
/// shadow, which Core Graphics measures in pixels.
func drawShape(_ path: NSBezierPath, top: CGFloat, bottom: CGFloat, shadow: (CGFloat, CGFloat, CGFloat)?,
               scale: CGFloat) {
  if let (offset, blur, alpha) = shadow {
    NSGraphicsContext.saveGraphicsState()
    let cast = NSShadow()
    cast.shadowOffset = NSSize(width: 0, height: -offset * scale)
    cast.shadowBlurRadius = blur * scale
    cast.shadowColor = gray(0, alpha)
    cast.set()
    gray(bottom).setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
  }
  NSGradient(starting: gray(bottom), ending: gray(top))!.draw(in: path, angle: 90)
}

func capsule(_ rect: NSRect) -> NSBezierPath {
  NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
}

func drawIcon(scale: CGFloat) {
  let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
  drawShape(tile, top: 0.26, bottom: 0.07, shadow: (12, 28, 0.35), scale: scale)

  // The track: a rim that catches light from below, then the recess.
  let track = NSRect(x: 156, y: 307, width: 712, height: 410)
  drawShape(capsule(track.insetBy(dx: -10, dy: -10)), top: 0.05, bottom: 0.38, shadow: nil, scale: scale)
  drawShape(capsule(track), top: 0.04, bottom: 0.11, shadow: nil, scale: scale)

  let knob = NSRect(x: 510, y: 342, width: 340, height: 340)
  drawShape(NSBezierPath(ovalIn: knob), top: 0.98, bottom: 0.74, shadow: (14, 30, 0.6), scale: scale)
  drawShape(NSBezierPath(ovalIn: knob.insetBy(dx: 14, dy: 14)), top: 0.9, bottom: 0.82, shadow: nil, scale: scale)

  let font = NSFont.systemFont(ofSize: 236, weight: .bold)
  let letter = NSAttributedString(string: "A", attributes: [.font: font, .foregroundColor: gray(1)])
  letter.draw(at: NSPoint(x: 334 - letter.size().width / 2, y: 512 - font.capHeight / 2 + font.descender))

  // Ї as shapes: the stem and the two square dots.
  gray(0.1).setFill()
  NSBezierPath(rect: NSRect(x: knob.midX - 23, y: 427, width: 46, height: 122)).fill()
  for x in [knob.midX - 55, knob.midX + 15] {
    NSBezierPath(rect: NSRect(x: x, y: 567, width: 40, height: 40)).fill()
  }
}

func render(_ pixels: Int) -> Data {
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
  )!
  NSGraphicsContext.saveGraphicsState()
  defer { NSGraphicsContext.restoreGraphicsState() }
  let context = NSGraphicsContext(bitmapImageRep: bitmap)!
  NSGraphicsContext.current = context
  let scale = CGFloat(pixels) / 1024
  context.cgContext.scaleBy(x: scale, y: scale)
  drawIcon(scale: scale)
  return bitmap.representation(using: .png, properties: [:])!
}

let files = FileManager.default
let iconset = files.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: false)
defer { try? files.removeItem(at: iconset) }
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let png = render(size * scale)
    try png.write(to: iconset.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    if size * scale == 1024, let preview = CommandLine.arguments.dropFirst().first {
      try png.write(to: URL(fileURLWithPath: preview))
    }
  }
}
try files.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
let process = try Process.run(
  URL(fileURLWithPath: "/usr/bin/iconutil"),
  arguments: ["-c", "icns", iconset.path, "-o", output.path]
)
process.waitUntilExit()
guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
