import Foundation
import ImageIO

extension EngineTests {
  static func extra(_ base: URL) throws {
    func u(_ name: String) -> URL { base.appendingPathComponent(name) }
    let raw = try Source.load(u("0.png")).pages[0].raster
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, "public.heic" as CFString, 1, nil)
    else {
      throw Issue("No HEIC destination")
    }
    CGImageDestinationAddImage(dest, raw.cgImage, nil)
    if CGImageDestinationFinalize(dest) {
      let heic = try Source.picture(data as Data)
      precondition(heic.pages[0].raster.width == 400)
      print("PASS HEIC")
    } else {
      print("SKIP HEIC encode not supported")
    }
    for margin in [8, Box.padding, 38] {
      var outputs = [Data]()
      for i in 0...1 {
        let r = try Source.load(u("bleed\(i).jpg")).pages[0].raster
        let box = Box.make(
          CGPoint(x: 78, y: 62), CGPoint(x: 113, y: 109), size: r.size, reveal: false,
          margin: margin)!
        let m = try r.applying(Plan(boxes: [box]))
        let out = try PackedPage(m, paper: m.size, image: true).png()
        try out.write(to: u("margin\(margin)_\(i).png"))
        outputs.append(out)
      }
      if margin == Box.padding { precondition(outputs[0] == outputs[1]) }
      print("JPEG pair margin", margin, "bytes identical", outputs[0] == outputs[1])
    }
    let allFinishes = Ink.palette.flatMap { ink in Finish.allCases.map { $0.tinted(ink) } }
    for finish in allFinishes {
      // A one-pixel or portrait selection must still be independent of its contents.
      for (w, h) in [(1, 1), (2, 61), (103, 4), (21, 92), (93, 93)] {
        let size = (w + 2) * (h + 2) * 3
        let src = Raster(width: w + 2, height: h + 2, rgb: Data(repeating: 73, count: size))
        let plan = Plan(boxes: [Box(x0: 1, y0: 1, x1: w + 1, y1: h + 1)])
        let picture = try src.applying(plan, finish: finish)
        let changed = try Coverage.challenge(src, plan, picture, finish: finish)
        let again = try changed.applying(plan, finish: finish)
        guard picture.rgb == again.rgb else { throw Issue("small mask leaked pixels") }
      }
      let a = Box(x0: 71, y0: 62, x1: 259, y1: 140)
      let b = Box(x0: 190, y0: 78, x1: 291, y1: 131)
      let matte = Plan(boxes: [a, b])
      let window = Plan(reveal: true, boxes: [Box(x0: 0, y0: 0, x1: 70, y1: 260)])
      for plan in [matte, window] {
        var pair = [Data]()
        for j in 0...1 {
          let doc = try Source.load(u("\(j).png"))
          var rev = try Review(doc, [plan], finish: finish)
          let result = try rev.confirm(shareWhole: false)!
          guard try Source.picture(result).pages[0].raster.rgb == rev.preview.rgb else {
            throw Issue("roundtrip")
          }
          pair.append(result)
          if !plan.reveal && j == 0 { try result.write(to: u("style-\(finish.caption).png")) }
          var pdf = try Review(
            try Source.load(u("\(j).pdf")),
            [Plan(boxes: [Box(x0: 130, y0: 119, x1: 670, y1: 350)]), Plan(omit: true), Plan()],
            finish: finish)
          _ = try pdf.confirm(shareWhole: false)
          let pdfBytes = try pdf.confirm(shareWhole: true)!
          if j == 0 {
            try pdfBytes.write(to: u("style-\(finish.caption).pdf"))
          } else if try Data(contentsOf: u("style-\(finish.caption).pdf")) != pdfBytes {
            throw Issue("styled PDF mismatch")
          }
        }
        guard pair[0] == pair[1] else { throw Issue("style pair mismatch") }
      }
      var damaged = try raw.applying(matte, finish: finish).rgb
      damaged[3 * (90 * 400 + 120)] ^= 1
      var rejected = false
      do {
        _ = try Coverage.challenge(
          raw, matte, Raster(width: 400, height: 260, rgb: damaged), finish: finish)
      } catch { rejected = true }
      guard rejected else { throw Issue("one corrupt channel passed") }
      print("PASS", finish.caption, "overlap + reveal + PDF, RGB roundtrip and tamper rejection")
    }
    var state = UInt64(145)
    func rand(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1
      return Int(state >> 32) % bound
    }
    let W = 39
    let H = 51
    let orig = Raster(
      width: W, height: H, rgb: Data((0..<(3 * W * H)).map { _ in UInt8(1 + rand(255)) }))
    for j in 0..<160 {
      let n = 1 + rand(12)
      var p = Plan(reveal: j % 2 == 1)
      for _ in 0..<n {
        let x = rand(W)
        let y = rand(H)
        p.boxes.append(Box(x0: x, y0: y, x1: x + 1 + rand(W - x), y1: y + 1 + rand(H - y)))
      }
      let after = try orig.applying(p)
      for y in 0..<H {
        for x in 0..<W {
          let covered = p.boxes.contains {
            $0.rect.contains(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5))
          }
          for k in 0..<3 {
            let slot = (y * W + x) * 3 + k
            precondition(after.rgb[slot] == (covered == p.reveal ? orig.rgb[slot] : 0))
          }
        }
      }
    }
    print("PASS 160 overlapping/edge-aligned selections, independent pixel check")
  }
}
