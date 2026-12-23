// Reproducible style review on synthetic material. Rectangles here are
// intentional selections, not OCR results. Render only the reviewed output.
import AppKit

@main struct Scenes {
  static func main() throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let out = URL(fileURLWithPath: CommandLine.arguments[1])
    let ink = NSColor(0x1c2025)
    let muted = NSColor(0x676965)
    let paper = NSColor(0xfcfbf7)
    let accent = NSColor(0xec5836)
    let photo = NSImage(contentsOfFile: "Alpine.png")!
    let styles: [Finish] = [
      .paper, .frost.tinted(Ink.palette[1]), .solid, .tape.tinted(Ink.palette[2]),
      .brush.tinted(Ink.palette[3]), .tiles.tinted(Ink.palette[1]),
    ]
    let labels = ["聊天截图", "行程分享", "报销凭证", "包裹面单", "活动手记", "照片水印"]
    var cases = [Plan]()
    let original = try Raster.draw(1512, 1084) { c in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      c.translateBy(x: 0, y: 1084)
      c.scaleBy(x: 1, y: -1)
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> CGRect {
        CGRect(x: x, y: y, width: w, height: h)
      }
      func label(
        _ a: String, _ x: Int, _ y: Int, _ w: Int, _ sz: CGFloat = 19,
        _ weight: NSFont.Weight = .regular, _ col: NSColor = ink, _ align: NSTextAlignment = .left
      ) {
        text(a, rect(x, y, w, Int(sz * 1.6)), sz, weight, col, align)
      }
      func horizon(_ y: Int) { plate(rect(33, y, 384, 1), NSColor(0xc8c7c2)) }
      func landscape() {
        photo.draw(
          in: rect(0, 0, 450, 300), from: .zero, operation: .sourceOver, fraction: 1,
          respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
      }
      plate(rect(0, 0, 1512, 1084), NSColor(0xedece8))
      wordmark(59, 54, size: 64, color: ink)
      label("场合不同，遮挡也有分寸。", 762, 64, 690, 31, .semibold, ink, .right)
      plate(rect(60, 151, 1392, 1), NSColor(0xbbbcb9))
      for i in styles.indices {
        let x = 60 + (i % 3) * 471
        let y = 195 + (i / 3) * 402
        func cover(_ left: Int, _ top: Int, _ w: Int, _ h: Int) {
          cases.append(
            Plan(boxes: [Box(x0: x + left, y0: y + top, x1: x + left + w, y1: y + top + h)]))
        }
        transformed(CGFloat(x), CGFloat(y)) {
          plate(rect(0, 0, 450, 300), paper)
          switch i {
          case 0:
            label("周六的读书会", 29, 22, 260, 21, .semibold)
            label("10:21", 296, 27, 124, 16, .medium, muted, .right)
            horizon(72)
            plate(rect(177, 92, 245, 49), NSColor(0xe5ecee), 22)
            label("可以留个联系方式吗？", 198, 102, 219, 19)
            plate(rect(31, 160, 213, 46), NSColor(0xefece9), 21)
            label("可以，发到这个邮箱", 50, 168, 193, 18)
            label("one@example.org", 50, 227, 310, 20)
            cover(20, 213, 248, 60)
          case 1:
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: rect(0, 0, 450, 113)).addClip()
            photo.draw(
              in: rect(0, -71, 450, 300), from: .zero, operation: .sourceOver, fraction: 1,
              respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
            NSGraphicsContext.restoreGraphicsState()
            label("山湖旅舍", 30, 139, 240, 27, .semibold)
            label("08.16 – 18", 254, 145, 164, 19, .medium, muted, .right)
            label("预订人    林小舟", 34, 218, 255, 20)
            cover(26, 200, 273, 65)
          case 2:
            plate(rect(0, 0, 450, 300), .white)
            label("差旅报销单", 32, 26, 255, 25, .semibold)
            label("Nº 0024", 272, 33, 147, 18, .medium, muted, .right)
            horizon(85)
            label("出差日期", 33, 106, 151, 18, .regular, muted)
            label("08.16 – 08.18", 226, 106, 190, 19, .medium, ink, .right)
            label("申请人", 33, 159, 145, 18, .regular, muted)
            label("林小舟", 225, 158, 190, 20, .medium, ink, .right)
            cover(257, 153, 160, 42)
            horizon(220)
            label("合计", 33, 240, 96, 20, .medium)
            label("¥ 860.00", 194, 233, 225, 28, .semibold, ink, .right)
          case 3:
            label("EXPRESS", 32, 26, 285, 29, .heavy)
            label("次日达", 250, 36, 166, 17, .semibold, muted, .right)
            plate(rect(32, 86, 385, 3), ink)
            label("收件人   138 0000 0000", 32, 118, 364, 19)
            cover(22, 104, 304, 60)
            label("工作室前台代收", 33, 182, 360, 22, .medium)
            for j in 0..<73 {
              plate(rect(33 + 5 * j, 241, 1 + ((j * 13 + j * j / 3) % 4), 32), ink)
            }
            cases[cases.count - 1].boxes.append(
              Box(x0: x + 22, y0: y + 224, x1: x + 409, y1: y + 287))
          case 4:
            for j in 0..<6 { plate(rect(0, 47 * (j + 1), 450, 1), NSColor(0xdadfdf)) }
            plate(rect(43, 0, 1, 300), NSColor(0xe7bcb2))
            label("8 月 16 日    /    晴", 66, 10, 360, 17, .medium, NSColor(0xb14731))
            label("夏末的放映会", 66, 49, 364, 27, .semibold)
            label("特别来宾    林小舟", 67, 110, 325, 20)
            cover(60, 97, 254, 59)
            label("天暗下来，就在湖边铺上毯子。", 67, 187, 350, 19)
            label("带两杯冰茶，坐到散场。", 67, 234, 350, 19)
          default:
            landscape()
            label("@example_01", 27, 246, 232, 19, .medium, .white)
            cover(19, 238, 177, 48)
          }
          label(String(format: "%02d", i + 1), 0, 318, 46, 17, .medium, muted)
          label(styles[i].caption, 46, 313, 238, 23, .semibold)
          label(labels[i], 262, 318, 188, 18, .regular, muted, .right)
        }
      }
      plate(rect(60, 998, 1392, 1), NSColor(0xbbbcb9))
      label("虚构样例   /   手动选区   /   实际渲染", 60, 1020, 720, 17, .medium, muted)
      plate(rect(1365, 1029, 10, 10), accent, 5)
      label("5.1", 1380, 1018, 72, 19, .semibold, ink, .right)
    }
    var sheet = original
    for (plan, finish) in zip(cases, styles) {
      let s = Source(pages: [.init(raster: sheet, paper: sheet.size)], image: true, warning: nil)
      var r = try Review(s, [plan], finish: finish)
      guard let data = try r.confirm(shareWhole: false) else { throw Issue("No output") }
      sheet = try Source.picture(data).pages[0].raster
    }
    try PackedPage(sheet, paper: sheet.size, image: true).png().write(
      to: out, options: .withoutOverwriting)
  }
}
