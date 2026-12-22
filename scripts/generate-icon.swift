#!/usr/bin/env swift
// Draws the temporary app icon: scripts/generate-icon.swift [preview.png]
import AppKit

let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().appendingPathComponent("Sources/MovaSwitch/Resources/AppIcon.icns")
let background = NSGradient(
  starting: NSColor(srgbRed: 0.83, green: 0.835, blue: 0.847, alpha: 1), ending: .white
)!
let dark = NSGradient(
  starting: NSColor(srgbRed: 0.063, green: 0.067, blue: 0.078, alpha: 1),
  ending: NSColor(srgbRed: 0.224, green: 0.227, blue: 0.243, alpha: 1)
)!
let ink = NSColor(srgbRed: 0.153, green: 0.157, blue: 0.169, alpha: 1)

func drawKey(_ letter: String, in rect: NSRect, fill: NSGradient, text: NSColor) {
  let key = NSBezierPath(roundedRect: rect, xRadius: 80, yRadius: 80)
  fill.draw(in: key, angle: 90)
  ink.setStroke()
  key.lineWidth = 24
  key.stroke()
  let label = NSAttributedString(string: letter, attributes: [
    .font: NSFont(name: "Helvetica-Bold", size: 240)!, .foregroundColor: text,
  ])
  let size = label.size()
  label.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
}

func drawSymbol() {
  drawKey("A", in: NSRect(x: 190, y: 484, width: 350, height: 350), fill: dark, text: .white)
  let light = NSGradient(starting: .white, ending: .white)!
  drawKey("Ї", in: NSRect(x: 484, y: 190, width: 350, height: 350), fill: light, text: ink)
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
