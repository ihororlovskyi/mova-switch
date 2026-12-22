#!/usr/bin/env swift
// Draws the temporary app icon: scripts/generate-icon.swift [preview.png]
import AppKit

let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().appendingPathComponent("Sources/MovaSwitch/Resources/AppIcon.icns")
let background = NSGradient(
  starting: NSColor(srgbRed: 0.09, green: 0.22, blue: 0.55, alpha: 1),
  ending: NSColor(srgbRed: 0.20, green: 0.47, blue: 0.90, alpha: 1)
)!

func drawKey(_ letter: String, in rect: NSRect, fill: NSColor, text: NSColor) {
  fill.setFill()
  NSBezierPath(roundedRect: rect, xRadius: 80, yRadius: 80).fill()
  let label = NSAttributedString(string: letter, attributes: [
    .font: NSFont(name: "Helvetica-Bold", size: 270)!, .foregroundColor: text,
  ])
  let size = label.size()
  label.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
}

func drawSymbol() {
  let blue = NSColor(srgbRed: 0.09, green: 0.22, blue: 0.55, alpha: 1)
  drawKey("A", in: NSRect(x: 190, y: 454, width: 380, height: 380), fill: .white, text: blue)
  let yellow = NSColor(srgbRed: 1, green: 0.84, blue: 0.2, alpha: 1)
  drawKey("Ї", in: NSRect(x: 454, y: 190, width: 380, height: 380), fill: yellow, text: blue)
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
  let tile = NSBezierPath(
    roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185
  )
  background.draw(in: tile, angle: 90)
  drawSymbol()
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
