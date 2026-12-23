import Foundation

// Colours describe opaque RGB pigment, never alpha or a colour from the source.
struct Ink: Equatable, Hashable {
  let value: Int
  var hex: String { String(format: "#%06X", value) }
  var name: String { Self.names.first(where: { $0.1 == value })?.0 ?? hex }
  static let names: [(String, Int)] = [
    ("黑色", 0), ("海蓝", 0x2055a1), ("松绿", 0x107066),
    ("朱红", 0xd3482a), ("鸢紫", 0x7452ad), ("琥珀", 0xd98c16), ("白色", 0xffffff),
  ]
  static let palette = names.map { Ink(value: $0.1) }
  static let black = Ink(value: 0)
  init(value: Int) { self.value = value & 0xffffff }
  init?(hex: String) {
    guard hex.first == "#", hex.utf8.count == 7,
      hex.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }),
      let code = Int(hex.dropFirst(), radix: 16)
    else { return nil }
    self.init(value: code)
  }
}

enum Texture: String, CaseIterable {
  case solid = "纯黑"
  case tape = "胶带"
  case frost = "雾墨"
  case brush = "飞白"
  case paper = "素笺"
  case tiles = "像素"
}
struct Finish: Equatable, CaseIterable {
  let texture: Texture
  let ink: Ink
  static let solid = Finish(.solid), tape = Finish(.tape), frost = Finish(.frost),
    brush = Finish(.brush), paper = Finish(.paper), tiles = Finish(.tiles)
  static var allCases: [Finish] { Texture.allCases.map { Finish($0) } }
  init(_ texture: Texture, _ ink: Ink = .black) {
    self.texture = texture
    self.ink = ink
  }
  func tinted(_ color: Ink) -> Finish { Finish(texture, color) }
  var rawValue: String { texture == .solid && ink != .black ? "纯色" : texture.rawValue }
  var caption: String { (ink == .black ? "" : ink.name) + rawValue }
  var scene: String {
    switch texture {
    case .solid: return "正式文件"
    case .tape: return "纪实剪贴"
    case .frost: return "影像画报"
    case .brush: return "随笔手札"
    case .paper: return "浅色版面"
    case .tiles: return "社交分享"
    }
  }
  var guidance: String {
    switch texture {
    case .solid: return "整块用指定颜色填满。白色的编辑辅助线不导出。"
    case .tape: return "撕边和纸底一起覆盖整个选区。"
    case .frost: return "雾面和墨痕均为合成效果，不透出底图。"
    case .brush: return "笔触间的留白也是不透明底色。"
    case .paper: return "固定三点，数量与原文字数无关。"
    case .tiles: return "色块由指定颜色生成，不采样原图。"
    }
  }
  func sample(width: Int, height: Int, variant: Int = 0, layers: Int = 1) -> Raster {
    Paint.render(self, width, height, variant, layers)
  }
  func material(_ box: Box, layers: Int) -> Raster {
    sample(
      width: box.x1 - box.x0, height: box.y1 - box.y0, variant: (box.x0 * 7 + box.y0 * 11) % 23,
      layers: layers)
  }
  // Call only on an already blacked-out raster. In keep-only mode copy
  // approved rectangles from that raster onto the synthetic background.
  func decorate(_ base: Raster, _ plan: Plan) -> Raster {
    guard self != .solid, !plan.boxes.isEmpty else { return base }
    let w = base.width
    let h = base.height
    var out = base.rgb
    out.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
      let target = raw.baseAddress!.assumingMemoryBound(to: UInt8.self)
      func paint(_ b: Box) {
        let tile = material(b, layers: plan.reveal ? 1 : plan.boxes.count)
        tile.rgb.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
          let colors = src.baseAddress!.assumingMemoryBound(to: UInt8.self)
          let bw = b.x1 - b.x0
          let bh = b.y1 - b.y0
          for y in b.y0..<b.y1 {
            let row = (y - b.y0) * tile.height / bh * tile.width
            var i = 3 * (y * w + b.x0)
            for x in 0..<bw {
              let j = 3 * (row + x * tile.width / bw)
              target[i] = colors[j]
              target[i + 1] = colors[j + 1]
              target[i + 2] = colors[j + 2]
              i += 3
            }
          }
        }
      }
      if plan.reveal {
        paint(Box(x0: 0, y0: 0, x1: w, y1: h))
        base.rgb.withUnsafeBytes { (allowed: UnsafeRawBufferPointer) in
          for b in plan.boxes {
            for y in b.y0..<b.y1 {
              let i = 3 * (y * w + b.x0)
              memcpy(target + i, allowed.baseAddress! + i, 3 * (b.x1 - b.x0))
            }
          }
        }
      } else {
        for b in plan.boxes { paint(b) }
      }
    }
    return Raster(width: w, height: h, rgb: out)
  }
}
private enum Paint {
  // Only built-in material and explicit pigment enter this cache. Keep it
  // bounded when an agent tries a series of custom colours.
  private final class Tile: NSObject {
    let raster: Raster
    init(_ raster: Raster) { self.raster = raster }
  }
  private static let pigments: NSCache<NSString, Tile> = {
    let c = NSCache<NSString, Tile>()
    c.countLimit = 24
    return c
  }()
  // Nothing in this function has access to source pixels. Use real aspect ratios,
  // not a single stock texture distorted across differently sized rectangles.
  static func render(_ finish: Finish, _ width: Int, _ height: Int, _ v: Int, _ layers: Int)
    -> Raster
  {
    let kind = finish.texture
    let hex = finish.ink.value
    let pigment = SIMD3<Double>(Double(hex >> 16), Double((hex >> 8) & 255), Double(hex & 255))
    if kind == .solid {
      return Raster(
        width: 1, height: 1, rgb: Data([UInt8(pigment.x), UInt8(pigment.y), UInt8(pigment.z)]))
    }
    let limit = min(300000, 5_000_000 / max(layers, 1))
    let scale = min(
      1, sqrt(Double(limit) / Double(max(1, width * height))),
      1800 / Double(max(1, max(width, height))))
    let w = max(1, Int(Double(width) * scale))
    let h = max(1, Int(Double(height) * scale))
    let key = "\(kind.rawValue)/\(hex)/\(w)/\(h)/\(v)" as NSString
    if let old = pigments.object(forKey: key) { return old.raster }
    var data = Data(count: w * h * 3)
    typealias RGB = SIMD3<Double>
    let warm = RGB(252, 251, 247)
    let white = RGB(repeating: 255)
    let carbon = RGB(22, 26, 31)
    func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a + (b - a) * min(1, max(0, t)) }
    let c = hex == 0 ? carbon : mix(pigment, RGB(78, 85, 92), 0.19)
    let light = (c.x * 0.21 + c.y * 0.72 + c.z * 0.07) > 189
    let outline = light ? mix(c, carbon, 0.56) : c
    // Lay directional marks along the long axis, then rotate into the box.
    let vertical = h > w && kind != .tiles
    let cols = vertical ? h : w
    let rows = vertical ? w : h
    let W = Double(cols)
    let H = Double(rows)
    let short = min(W, H)
    let alt = Double(v) / 23
    func noise(_ i: Int, _ j: Int) -> Double {
      var n =
        UInt32(truncatingIfNeeded: i) &* 0x9e37_79b9 &+ UInt32(truncatingIfNeeded: j + v * 117)
        &* 0x7f4a_7c15
      n = (n ^ (n >> 16)) &* 0x7feb_352d
      n = (n ^ (n >> 15)) &* 0x846c_a68b
      return Double((n ^ (n >> 16)) & 65535) / 65535 - 0.5
    }
    func value(_ u: Double, _ k: Int) -> Double {
      let i = Int(floor(u))
      let t = u - Double(i)
      return noise(i, k) * (1 - t) + noise(i + 1, k) * t
    }
    func ramp(_ k: Double) -> Double { min(1, max(0, k + 0.5)) }
    func capsule(_ x: Double, _ y: Double, _ halfW: Double, _ halfH: Double, _ radius: Double)
      -> Double
    {
      let dx = abs(x) - halfW + radius
      let dy = abs(y) - halfH + radius
      return hypot(max(0, dx), max(0, dy)) + min(0, max(dx, dy)) - radius
    }
    let side = max(2, (short / 5).rounded())
    let tilesX = max(1, Int((W / side).rounded()))
    let tilesY = max(1, Int((H / side).rounded()))
    let tape = mix(c, RGB(92, 99, 98), hex == 0 ? 0.035 : 0.09)
    let stroke = light ? mix(pigment, white, 0.12) : mix(c, carbon, 0.045)
    let paper = light ? RGB(61, 77, 92) : mix(warm, c, 0.124)
    let compact = min(1, max(0, (2.25 - W / H) / 1.25))
    let backing = light ? RGB(88, 103, 119) : warm
    let tint = hex == 0 ? RGB(48, 66, 87) : mix(c, carbon, light ? 0.62 : 0.13)
    let tileLight = light ? white : mix(c, warm, 0.90)
    // Bound the visual weight on panoramic strips and full-page masks.
    let band = min(H, 0.52 * W)
    let dotSpacing = min(W * 0.165, H * 0.273, 28)
    data.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
      let p = raw.bindMemory(to: UInt8.self)
      for y in 0..<rows {
        let b = (Double(y) + 0.5) / H
        let dy = Double(y) + 0.5 - H * 0.5
        let torn = (value(b * 19, 3) * 0.048 + value(b * 47, 22) * 0.027 + value(b * 6, 7) * 0.055)
        let torn2 = value(b * 36, 47) * 0.052 + value(b * 12, 33) * 0.07
        for x in 0..<cols {
          let a = (Double(x) + 0.5) / W
          let dx = Double(x) + 0.5 - W * 0.5
          let n = noise(x, y)
          let pix: RGB
          switch kind {
          case .solid: pix = pigment
          case .paper:
            // An ellipsis has constant length, regardless of the field value.
            let d = capsule(dx, dy, W * 0.46, H * 0.366, min(0.36 * H, 0.22 * W))
            let base = mix(warm, paper, ramp(-d))
            let center = max(-1, min(1, (dx / dotSpacing).rounded())) * dotSpacing
            let mark = ramp(max(0.82, dotSpacing * 0.244) - hypot(dx - center, dy))
            pix = mix(base, light ? stroke : mix(outline, carbon, 0.14), mark)
          case .tiles:
            // Constant pigment per cell. Balance the last row and column.
            let ix = x * tilesX / cols
            let iy = y * tilesY / rows
            let u = (Double(ix) + 0.5) / Double(tilesX)
            let t = (Double(iy) + 0.5) / Double(tilesY)
            let wave = 0.12 * sin(5.6 * u + 2.7 * t + alt * 2)
            let tone = 0.45 + 0.15 * (u - t) + wave + 0.43 * noise(ix, iy)
            pix = mix(tint, tileLight, (tone * 9).rounded() / 9)
          case .tape:
            let slope = (0.5 - a) * (0.040 + alt * 0.043)
            let edge = (0.389 - abs(b - slope - 0.50)) * H
            let d = min(edge, min(Double(x) - short * (0.075 + torn),
              W - Double(x) - short * (0.078 + torn2)))
            let thread = noise(x / 8, y) * 7 + noise(x / 2, y / 2) * 3 + n * 5
            let sheen = 3 * sin(a * 13 + b * 2) + 1.6 * sin(b * 14 + alt)
            let border = mix(backing, carbon, 0.19 * ramp(d + 1.65))
            let edgeLight = max(0, 1 - abs(d - 1.12) / 1.65) * (b < 0.5 ? 24.0 : -10.0)
            let color = light ? stroke : tape
            pix = mix(border, color + RGB(repeating: thread + sheen + edgeLight), ramp(d))
          case .frost:
            let rim = capsule(dx, dy, W * 0.5 - short * 0.017, H * 0.473, short * 0.214)
            let glint = max(0, 1 - abs(a + b * 0.19 - 0.39) * 4.6)
            let depth = 0.25 + 0.13 * cos(a * 6 + alt * 1.8 + b * 1.9) + 0.16 * b - 0.15 * glint
            let tone = light ? RGB(41, 56, 72) : mix(outline, RGB(110, 151, 186), 0.35)
            var ice = mix(RGB(246, 249, 251), tone, depth + (light ? 0.28 : 0))
            ice = mix(ice, RGB(249, 203, 171), 0.30 * max(0, 1 - abs(a - 0.74) * 4.1) * b)
            ice += RGB(repeating: n * 6 + 2.7 * cos(a * 20 + b * 6 + alt))
            ice = mix(ice, white, 0.78 * max(0, 1 - abs(rim + 1.5) / 1.5))
            var pane = mix(warm, mix(ice, outline, 0.22), ramp(-rim))
            pane = mix(pane, ice, ramp(-rim - 1))
            // One continuous, rounded ink stroke, distinct from torn tape.
            let cy = dy + dx / W * 0.078 * band + 0.014 * band * sin(a * 6 + alt)
            let nib = max(1, band * (0.175 - 0.035 * (a - 0.5)))
            let d = capsule(dx + cy * 0.24, cy, W * 0.36, nib, nib * 0.84)
            let ink = mix(stroke, white, 0.09 * (1 - a) + 0.025 * glint)
            pix = mix(pane, ink + RGB(repeating: n * 3 + noise(x / 29, y) * 3), ramp(-d))
          case .brush:
            // Curved strands share an opaque body and taper into dry tips.
            let axis = 0.52 + (0.48 - a) * (0.14 + alt * 0.10) + 0.034 * sin(a * 5 + alt)
            let line = (b - axis) * (1 + 0.22 * compact)
            let z = line * min(112, max(9, H * 0.82)) + 0.62 * sin(a * 3 + line * 6 + alt)
            let bristle = value(z, 9)
            let height = 0.291 - 0.126 * a + 0.015 * sin(5 * a + alt)
            let left = 0.060 + 0.040 * bristle + 0.54 * line * line
            let right = 0.904 + 0.149 * bristle - 0.28 * abs(line) + 0.15 * line
            let dist = min((height - abs(line) + bristle * 0.052) * H, min(a - left, right - a) * W)
            let fringe = max((abs(line) / height - 0.58) * 1.9, (a - 0.62) * 3.6)
            let dry = ramp((fringe - 0.74 + value(z * 1.51, 71)) * 5)
            let ink = stroke + RGB(repeating: bristle * 24 + n * 3)
            var layer = mix(backing, ink, (1 - 0.87 * dry) * ramp(dist))
            let blade = abs(b - (0.845 - a * 0.235 + 0.022 * sin(a * 5 + alt))) - 0.035 * (1 - a)
            let lower = min(-blade * H, min(a - 0.118 - 0.065 * bristle, 0.88 - a) * W)
            layer = mix(layer, stroke, ramp(lower) * 0.87)
            pix = layer
          }
          let i = (vertical ? x * w + (w - 1 - y) : y * w + x) * 3
          for k in 0..<3 { p[i + k] = UInt8(clamping: Int(pix[k].rounded())) }
        }
      }
    }
    let tile = Raster(width: w, height: h, rgb: data)
    pigments.setObject(Tile(tile), forKey: key)
    return tile
  }
}
