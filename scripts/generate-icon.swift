#!/usr/bin/env -S swift -O
// Draws the app icon, blue glass with the A and Ї keys, a count and a switch arrow:
// scripts/generate-icon.swift [preview.png]
// The keys come from icon-relief.svg, the glass is a gradient mesh, and the light on the
// keys is computed, so nothing here depends on a bitmap.
import AppKit

typealias Color = SIMD3<Float>

let scripts = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let output = scripts.deletingLastPathComponent()
  .appendingPathComponent("Sources/MovaSwitch/Resources/AppIcon.icns")

// MARK: - Canvas

/// Rendered once at twice the largest size; every smaller size is an average of its pixels.
let side = 2048
/// The drawing uses the units of icon-relief.svg: a 324 pt square with a 290 pt tile in the middle.
/// On the icon that tile is 824 of 1024.
let tileSide: Float = 290
let pixelsPerUnit = Float(side) * 824 / 1024 / tileSide
let tileRadius = tileSide * 185 / 824
let sheetSide: Float = 324

/// The position of a pixel in the units of icon-relief.svg.
func unit(_ pixel: Int) -> Float {
  (Float(pixel) + 0.5 - Float(side) / 2) / pixelsPerUnit + sheetSide / 2
}

func eachRow(_ body: (Int) -> Void) {
  DispatchQueue.concurrentPerform(iterations: side, execute: body)
}

func mix(_ from: Color, _ to: Color, _ amount: Float) -> Color { from + (to - from) * amount }
func clamp(_ value: Float) -> Float { min(1, max(0, value)) }
func positive(_ value: Float) -> Float { max(0, value) }
func bell(_ value: Float) -> Float { exp(-value * value) }

func color(_ hex: Substring) -> Color {
  let value = Int(hex, radix: 16)!
  return Color(Float(value >> 16), Float(value >> 8 & 255), Float(value & 255))
}

func colors(_ table: String) -> [[Color]] {
  table.split(separator: "\n").map { $0.split(separator: " ").map(color) }
}

// MARK: - Glass

/// Distances from the edge of the tile, one for each column of `rim`.
let rimDepths: [Float] = [0, 1, 2, 3.5, 5, 7, 9.5, 13, 18, 25, 34]
/// The rim and its highlights. Each row is a direction from the center, clockwise from the right.
let rim = colors("""
  b5cad7 87adbd 86a6b8 8194ac 7a88a9 769ab7 82a2bb 7c9ab7 7393b0 6f90ae 739bba
  b8cbda 84b2c2 85a9be 8195af 7888a7 7398b5 7ea1bc 799ab8 7394b2 6e92b1 749dbe
  c0d1de 87bac8 81afc3 7d9ab5 788aac 7798b9 81a7c3 7c9fbe 7598b7 6f95b4 729fc2
  c6d4dd 8fbdc7 83b1c5 7d9ebc 7d8ab1 809fbb 7fafcb 7ca4c5 759dbd 6f98b9 74a5c8
  b8c8d2 aabfc3 9abbc3 86abc0 7e9cbc 8f99b6 9cc3c6 85b2d4 79a6c7 6f9dc0 6f9dc0
  d1dae0 cbe3df b2dedc 8fbdca 8aabc8 b5aaba b0cfcc 86c0e0 7ab4d5 6fa6cb 6896b8
  e8f3f5 eef7f9 eef8fa e2f3f1 e0ecd7 dde8dc fdfeff cef2fa 8fd9f0 75bbde 67a7cf
  e3eef3 ddf1f8 ddf6f9 d2eee7 dee6c6 bedbe5 d2f5fc b0eafa 8fdff4 74c2e5 6ab3d9
  c6dce9 bde1ee 94deea 83ceda 92acbb 91c7df 80c7e9 7bc6e9 76c6e9 6fbbe1 6bb4db
  cdf4fc add2e1 8cdef1 81bbd7 91b7d3 8acdee 81c5e9 7ac7eb 73c4e9 6cbbe2 6ab2d9
  f3ffff bce9f1 9cf6fd 8bcae9 9bc8e8 a0e6f9 8ddcf7 87d8f5 7bcff1 6fc2e8 6bb9df
  e9ffff fffbfd d4feff a4e3fa bdecfc d5fcff aaf1fd 99e9fc 84dcf8 74c8ed 71c0e5
  f7fffd fdf9fd edfffe a6f0fd cbf5fe e0fefe a9f3fe 97e9fc 82dbf7 74c6eb 72c2e9
  d5fdff fbfafb acf9ff 91d6f3 a6d4ef a7e8fc 91daf7 85d7f4 78caed 6fbae1 70b7dc
  d4f5fa b9e0ec 8ee3f7 7fbada 89b3d1 8bc6e8 7fc0e6 76bee3 6fb7de 6aadd6 68a7ce
  b6e3ed bfced8 87d9ea 79adcc 81a4bc 81b6d8 75acd4 70acd2 6ba7cf 67a1c9 629dc6
  b1c6d5 a1b8d2 8abbd5 8ab2c1 7b8eb2 80a6c5 7bb1d8 6fa8d1 6aa2c9 659ac1 679ac0
  c5cfdf b6d2dc ccebdb d5e8c6 b6b5b0 9695bb 91d7eb 7cb9e7 6fa6cd 6799bf 6194bb
  c6d8e2 b9d4ce bed3bd bdc1b3 a9a5ae a18da0 95c2cc 7eb8e2 71a4c9 6897bc 6791b1
  b2c7cc adc8c3 98b4bd 8599b7 7c91ba 9582a6 9ebaaf 82aed3 769fc0 6a93b5 6589a8
  b6c6cc b4c8c2 94b2bb 8299b8 7887bf bd8da1 bccfac 90abc8 7d9cb6 6f91b0 6b92b0
  ced9df aec7c4 8da5b9 708fbd 9a81b7 bab89a 92b7bf 879bb7 7897b1 6f8fad 779dba
  c8d6e0 a2b8bc 859fb6 718db8 8f8aaf 9eb1aa 8cacbb 7f99b3 7391ad 6d8daa 7b9ab9
  c5d6df 9db7be 83a0b9 748bb7 8a8cac 8eadaf 83a2ba 7995b0 6f8eab 6d8ca9 7e9db8
  bfd6df 97b5bf 829eb6 7787b5 7e8dae 83aab2 829fb8 7794af 6e8daa 6d8ba8 809db7
  bad3dc 98b5be 839cb6 7586b1 7988ab 81a9b2 809fb7 7794af 6d8ca9 6c8ba7 839eb5
  bed5e0 97b2bd 849db1 798aaf 788eaa 7fa0b3 829eb5 7895af 6f8da9 6e8ba7 809cb2
  c6d0dc a7b5bc 8e9faf 798dab 89859d 8ea9a9 7e9eba 7e97b0 7390ab 708ca7 849cb4
  c8d2d7 acbac4 99a9bc 94a4b9 8898bb ab939e adbeab 8aa0b9 849bb1 7690aa 738da5
  dee6ec cddbe3 bdd3e4 a2bed8 a4b9d0 b4b5bb cbceb0 9db1c4 94a7bb 859db4 708aa1
  f4f4f7 f1f3fa f6fbff bfeeef bbeae2 d2e8db d7d9d6 b0bfcf eaf0f5 a2b5c8 93a8bc
  f7f8fa eaf0f8 f6f7fc ecf8fe c6eaf5 bae1ed c8e0ea bccbdb ffffff c3d1df 8ea3b9
  f5fafc ddebf8 dceef9 e7fbfd ddf9fd b1e3f0 aacee7 9fb7cf e7eef5 aabdcf a1b2c5
  ffffff dcedf9 ddeff9 f6fbfd f0f9fe a0cceb 93b2d0 95b0ca 9db5ca 8ea5bd 829cb5
  ffffff cdeaf8 bfe8f5 def8fb c1eafc 86b4dc 8eadcd 8aa9c7 8faac4 859eb8 7c9bb6
  ffffff cae6f6 bfe4f3 ddf6fb c0e7f8 85aed6 88a9cc 87a8c8 85a3bf 7c99b4 7b97b3
  ffffff cae7f6 bfe3f3 e1f6fa c3e7fa 84afd6 85a8ca 84a9c9 7e9ebc 7695b1 7796b3
  ffffff bcddee b1deef b3e6f6 9bd7f4 7fa9d3 82a6c9 82a6c6 7b9bba 7392af 7090af
  ffffff b4d6e7 9ed1ea 95ceeb 89c8ed 77a0ce 7fa2c4 81a5c6 7a99b7 7290ad 718dab
  ffffff bad5e3 a4cddf 92c0dd 86bce1 789ccb 7ba0bf 84abc9 7997b6 718fac 6f8caa
  e4ecf0 b3ceda 8db7cf 84aece 80a2c7 7d91be 7a8db3 89b2cf 7d9aba 718eab 6c8ba9
  e9f5f7 c2d7da dce6cf c7bdb6 a69cae 9692b3 8799b9 9dd6ea 7f9dc3 718fa9 6e83a7
  dfe6ee aad5d4 b1cebf 9f9a9d 8d8896 847b91 7888ad 76a7da 7192b3 6a87a4 68829e
  bcc5cb 9bb3b6 7d9faa 69839b 6d7b94 6e7795 858890 7ea6b9 718dac 6a86a0 6780a1
  b4bdc6 a6afaf 95aba4 7993a1 6c8aa3 8a72a1 c9b88e 8daabc 7c92ab 6f89a2 6e839f
  bccbd2 96b1b2 859cad 7b8ba9 7b73a5 ae9d96 99c0ad 8898b5 7d94a8 728aa5 6d90a9
  bdced6 8eaeb7 89a2b4 7e8ca6 7a80a1 779fb1 89a8b8 8099b1 7891a9 718ca7 6e92b0
  bacdd6 8aadba 85a4b5 7e91a9 7984a5 7b9bb4 85a6ba 7e99b4 7592ae 708eab 7196b4
  """)
/// The middle of the tile: a square grid that begins `coreInset` from the edge.
let coreInset: Float = 26
let core = colors("""
  c8d7e6 96acc1 758faa 6a86a3 68839f 6183a1
  7690aa 65829e 5e7d9b 5d7e9c 607e9b 67829d
  6d8da9 6182a1 5e83a3 5e85a6 6084a3 698aa7
  698cab 5e84a4 5d89ac 5e8cb0 5f8aad 6a92b3
  658dae 5c86a8 5d8fb4 5e93ba 5e91b7 6a9cc0
  619ac3 6193bb 67aad4 69b8e2 68b2dd 74c9f4
  """)
let rimAngles = (-1...rim.count + 1).map { Float($0) * 360 / Float(rim.count) }
let coreNodes = core.indices.map { coreInset + (tileSide - 2 * coreInset) * Float($0) / Float(core.count - 1) }

/// A smooth curve through the values at the nodes.
func spline(_ nodes: [Float], at x: Float, _ value: (Int) -> Color) -> Color {
  let last = nodes.count - 1
  let x = min(max(x, nodes[0]), nodes[last])
  var i = 0
  while i < last - 1, x >= nodes[i + 1] { i += 1 }
  func slope(_ j: Int) -> Color {
    let a = max(j - 1, 0), b = min(j + 1, last)
    return (value(b) - value(a)) / (nodes[b] - nodes[a])
  }
  let step = nodes[i + 1] - nodes[i], t = (x - nodes[i]) / step
  let rise = t * t * (3 - 2 * t)
  let ends = value(i) * (1 - rise) + value(i + 1) * rise
  return ends + (slope(i) * (t * (1 - t) * (1 - t)) - slope(i + 1) * (t * t * (1 - t))) * step
}

/// The distance to the edge of the tile, measured along contours with the same corner radius.
func depth(_ x: Float, _ y: Float) -> Float {
  let a = abs(x - tileSide / 2) - tileSide / 2 + tileRadius
  let b = abs(y - tileSide / 2) - tileSide / 2 + tileRadius
  let root = 2 * tileRadius * tileRadius - (a - b) * (a - b)
  if root > 0 {
    let corner = (root.squareRoot() - a - b) / 2
    if a + corner > 0, b + corner > 0 { return corner }
  }
  return tileRadius - max(a, b)
}

func glass(_ x: Float, _ y: Float) -> Color {
  let x = x - (sheetSide - tileSide) / 2, y = y - (sheetSide - tileSide) / 2
  let depth = depth(x, y)
  let t = clamp((depth - coreInset) / (rimDepths.last! - coreInset))
  var result = Color.zero
  if t < 1 {
    var angle = atan2(y - tileSide / 2, x - tileSide / 2) * 180 / .pi
    if angle < 0 { angle += 360 }
    result = spline(rimAngles, at: angle) { row in
      let stops = rim[(row - 1 + rim.count) % rim.count]
      return spline(rimDepths, at: depth) { stops[$0] }
    }
  }
  if t > 0 {
    let middle = spline(coreNodes, at: y) { row in spline(coreNodes, at: x) { core[row][$0] } }
    result = mix(result, middle, t * t * (3 - 2 * t))
  }
  return result.clamped(lowerBound: .zero, upperBound: Color(repeating: 255))
}

// MARK: - Relief

/// A value for every pixel of the canvas, top row first.
struct Field {
  var values: [Float]

  /// The nearest value to a point given in units, 0 outside the canvas.
  func at(_ column: Int, _ row: Int) -> Float {
    guard column >= 0, row >= 0, column < side, row < side else { return 0 }
    return values[row * side + column]
  }

  func filled(_ value: @escaping (Int, Int) -> Float) -> Field {
    var result = self
    result.values.withUnsafeMutableBufferPointer { pixels in
      nonisolated(unsafe) let pixels = pixels
      eachRow { row in for column in 0..<side { pixels[row * side + column] = value(column, row) } }
    }
    return result
  }

  /// Gaussian blur; `sigma` is in units.
  func blurred(_ sigma: Float) -> Field {
    let sigma = sigma * pixelsPerUnit
    let reach = Int((sigma * 3).rounded(.up))
    var kernel = (-reach...reach).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
    let sum = kernel.reduce(0, +)
    kernel = kernel.map { $0 / sum }
    // Each pass blurs the rows and transposes, so two passes blur both ways.
    func pass(_ source: [Float]) -> [Float] {
      var result = source
      source.withUnsafeBufferPointer { source in
        result.withUnsafeMutableBufferPointer { result in
          nonisolated(unsafe) let source = source, result = result
          eachRow { row in
            for column in 0..<side {
              var total: Float = 0
              for k in max(-reach, -column)...min(reach, side - 1 - column) {
                total += kernel[k + reach] * source[row * side + column + k]
              }
              result[column * side + row] = total
            }
          }
        }
      }
      return result
    }
    return Field(values: pass(pass(values)))
  }
}

/// White on black: the outline of the A key, the letters, the arrow and the two filled plates.
let drawing: Field = {
  var bytes = [UInt8](repeating: 0, count: side * side)
  let context = CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
  let size = CGFloat(sheetSide * pixelsPerUnit), origin = (CGFloat(side) - size) / 2
  NSImage(contentsOf: scripts.appendingPathComponent("icon-relief.svg"))!
    .draw(in: NSRect(x: origin, y: origin, width: size, height: size))
  context.flush()
  return Field(values: bytes.map { Float($0) / 255 })
}()

/// A plate with round corners: its center, the half size of the box between the corner centers.
struct Plate {
  let x, y, halfWidth, halfHeight, radius: Float

  /// Positive inside.
  func depth(_ px: Float, _ py: Float) -> Float {
    radius - hypot(positive(abs(px - x) - halfWidth), positive(abs(py - y) - halfHeight))
  }
}
let activeKey = Plate(x: 220.24, y: 220.24, halfWidth: 30.24, halfHeight: 30.24, radius: 34.72)
let badge: Plate = {
  let unit: Float = 11.2 * 9.4 / 10.5
  return Plate(x: 285.2 - 5.25 * unit, y: 38.8 + 3.75 * unit, halfWidth: 3 * unit, halfHeight: 1.5 * unit, radius: 2.25 * unit)
}()

let ink = Color(8, 34, 64), ice = Color(225, 245, 255), light = Color(249, 255, 255)
/// The light falls from the upper left.
let sun = SIMD2<Float>(0.47, 0.882)

/// The slopes and shades of a shape cut into the glass, at three widths of blur.
struct Relief {
  let shape: Field
  let edge, soft, wide: Field

  init(_ shape: Field) {
    self.shape = shape
    edge = shape.blurred(0.49)
    soft = shape.blurred(1.296)
    wide = shape.blurred(2.698)
  }

  struct Sample {
    var shape, edge, soft, wide: Float
    /// How much the surface faces the light; negative where it turns away.
    var edgeTilt, softTilt, wideTilt: Float
  }

  func sample(_ column: Int, _ row: Int) -> Sample {
    func tilt(_ field: Field, _ reach: Float, _ gain: Float) -> Float {
      let h = Int((reach * pixelsPerUnit).rounded())
      let dx = field.at(column + h, row) - field.at(column - h, row)
      let dy = field.at(column, row + h) - field.at(column, row - h)
      return -(sun.x * dx + sun.y * dy) * pixelsPerUnit / Float(2 * h) * gain
    }
    return Sample(
      shape: shape.at(column, row), edge: edge.at(column, row), soft: soft.at(column, row), wide: wide.at(column, row),
      edgeTilt: tilt(edge, 0.2, 1.08), softTilt: tilt(soft, 0.4, 3.16), wideTilt: tilt(wide, 0.6, 6.8)
    )
  }
}

/// A surface with a groove pressed into it, down to a floor of another color.
func groove(_ surface: Color, _ floor: Color, _ s: Relief.Sample) -> Color {
  let shade = clamp(0.83 * (0.39 * (1 - s.soft) + 0.14 * (1 - s.wide) + 0.14 * positive(-s.edgeTilt)
    + 0.7 * positive(-s.softTilt) + 0.49 * positive(-s.wideTilt)))
  let glint = clamp(1.07 * (0.62 * positive(s.edgeTilt) + 0.58 * positive(s.softTilt) + 0.26 * positive(s.wideTilt)))
  let corner = clamp((0.88 - s.soft) * 1.6) * (0.89 - 0.6 * abs(s.softTilt))
  let line = clamp(0.75 - 3 * abs(s.edge - 0.58)) * (0.44 - 0.27 * abs(s.softTilt))
  let shaded = mix(floor, ink, clamp(shade + 0.48 * corner))
  let lit = mix(mix(shaded, light, glint), light, line)
  let lip = clamp(positive(s.edgeTilt) + 0.1 * positive(-s.edgeTilt))
  return mix(mix(surface, light, lip), lit, s.shape)
}

/// The keys and the arrow: grooves, except Ї, which stands on the milky floor of the active key.
func keys(_ glass: Color, _ x: Float, _ y: Float, _ column: Int, _ row: Int, _ relief: Relief) -> Color {
  let s = relief.sample(column, row)
  let depth = activeKey.depth(x, y)
  let sheen = bell((0.18 * (x - activeKey.x) + y - activeKey.y) / 26)
  let milk = 0.76 + 0.14 * sheen - 0.0012 * (y - activeKey.y)
  let plain = 0.47 + 0.09 * bell((0.18 * x + y - 205) / 21) + 0.052 * (1 - y / 162)
  let result = groove(glass, mix(glass, ice, plain + (milk - plain) * clamp(depth / 12)), s)
  let inside = clamp((depth - 5) / 6)
  guard inside > 0 else { return result }

  func offset(_ field: Field, _ dx: Float, _ dy: Float) -> Float {
    field.at(column - Int((dx * pixelsPerUnit).rounded()), row - Int((dy * pixelsPerUnit).rounded()))
  }
  let shadow = clamp(0.44 * (0.6 * (1 - offset(relief.soft, 1, 2.4)) + 0.2 * (1 - offset(relief.edge, 0.6, 1.4))
    + 0.32 * (1 - s.soft) + 0.15 * (1 - s.wide)))
  let bright = clamp(0.96 * (0.65 * positive(s.edgeTilt) + 0.54 * positive(s.softTilt) + 0.18 * positive(s.wideTilt)))
  let dark = clamp(0.85 * (0.65 * positive(-s.edgeTilt) + 0.54 * positive(-s.softTilt) + 0.25 * positive(-s.wideTilt)))
  let floor = mix(mix(glass, ice, milk), ink, shadow)
  let letter = mix(mix(mix(glass, ice, 0.035 + 0.085 * sheen), light, bright), ink, dark)
  return mix(result, mix(letter, floor, s.shape), inside)
}

/// The shadow of the badge on the glass around it.
func badgeShadow(_ x: Float, _ y: Float) -> Float {
  let reach: Float = 0.36
  func distance(_ dx: Float, _ dy: Float) -> Float { positive(-badge.depth(x - dx * reach, y - dy * reach)) / reach }
  if distance(0.65, 2.8) == 0 { return 0.18 }
  return 0.247 * bell(distance(1.6, 5) / 5.8) + 0.2 * bell(distance(0.7, 2.4) / 2)
}

/// The count: a low plate on the glass with the digits cut into it.
func count(_ glass: Color, _ x: Float, _ y: Float, _ column: Int, _ row: Int, _ digits: Relief) -> Color {
  let depth = badge.depth(x, y)
  let cover = clamp(depth * pixelsPerUnit + 0.5)
  let around = mix(glass, ink, badgeShadow(x, y))
  guard cover > 0 else { return around }
  let u = x - min(max(x, badge.x - badge.halfWidth), badge.x + badge.halfWidth)
  let v = y - min(max(y, badge.y - badge.halfHeight), badge.y + badge.halfHeight)
  let tilt = -(sun.x * u + sun.y * v) / max(0.0001, hypot(u, v))
  let milk = 0.78 + 0.11 * bell((0.18 * (x - badge.x) + y - badge.y) / 21) - 0.0012 * (y - badge.y)
  var face = mix(glass, ice, milk)
  if tilt < 0 {
    face = mix(face, ink, -tilt * (0.39 * bell((depth - 0.4) / 1.14) + 0.06 * bell(depth / 2.45)))
    face = mix(face, light, 0.42 * bell(depth / 0.45))
  } else {
    face = mix(face, light, tilt * (0.8 * bell((depth - 0.55) / 1.9) + 0.2 * bell(depth / 4.5)))
  }
  face = groove(face, mix(glass, ice, 0.14), digits.sample(column, row))
  return mix(around, face, cover)
}

// MARK: - Icon

/// Premultiplied pixels of the master.
let master: [SIMD4<Float>] = {
  func isBadge(_ column: Int, _ row: Int) -> Bool { unit(column) > 169.12 && unit(row) < 154.95 }
  let keysRelief = Relief(drawing.filled { isBadge($0, $1) ? 0 : drawing.at($0, $1) })
  let digits = Relief(drawing.filled { badge.depth(unit($0), unit($1)) > 2 ? 1 - drawing.at($0, $1) : 0 })
  let margin = (sheetSide - tileSide) / 2
  let tile = drawing.filled { clamp(depth(unit($0) - margin, unit($1) - margin) * pixelsPerUnit + 0.5) }
  let shadow = tile.blurred(14 * tileSide / 824)
  let drop = side * 12 / 1024

  var pixels = [SIMD4<Float>](repeating: .zero, count: side * side)
  pixels.withUnsafeMutableBufferPointer { buffer in
    nonisolated(unsafe) let pixels = buffer
    eachRow { row in
      let y = unit(row)
      for column in 0..<side {
        let x = unit(column)
        let cover = tile.at(column, row)
        var paint = Color.zero
        if cover > 0 {
          let base = glass(x, y)
          paint = isBadge(column, row) ? count(base, x, y, column, row, digits) : keys(base, x, y, column, row, keysRelief)
          paint = paint.clamped(lowerBound: .zero, upperBound: Color(repeating: 255)) * cover
        }
        pixels[row * side + column] = SIMD4(paint, 255 * (cover + 0.35 * shadow.at(column, row - drop) * (1 - cover)))
      }
    }
  }
  return pixels
}()

func render(_ size: Int) -> Data {
  let block = side / size
  var bytes = [UInt8](repeating: 0, count: size * size * 4)
  for row in 0..<size {
    for column in 0..<size {
      var total = SIMD4<Float>.zero
      for y in row * block..<(row + 1) * block {
        for x in column * block..<(column + 1) * block { total += master[y * side + x] }
      }
      let pixel = (total / Float(block * block)).rounded(.toNearestOrAwayFromZero)
      for channel in 0..<4 { bytes[(row * size + column) * 4 + channel] = UInt8(pixel[channel]) }
    }
  }
  let image = CGImage(
    width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
    provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent
  )!
  return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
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
