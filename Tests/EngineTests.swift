import Foundation

@main struct EngineTests {
  static func main() throws {
    let base = URL(fileURLWithPath: CommandLine.arguments[1])
    func file(_ name: String) -> URL { base.appendingPathComponent(name) }
    func read(_ name: String) throws -> Source { try Source.load(file(name)) }
    func check(_ yes: Bool, _ desc: String) {
      if !yes {
        print("FAIL", desc)
        exit(1)
      }
      print("PASS", desc)
    }
    func rejects(_ desc: String, _ task: () throws -> Void) {
      do {
        try task()
        check(false, desc)
      } catch { check(true, desc) }
    }
    for x in [
      "bad.tiff", "bad.png", "fake.docx", "lock.pdf", "corrupt.pdf", "corrupt.png", "invalid.txt",
    ] {
      rejects("reject " + x) { _ = try read(x) }
    }
    for x in ["rot.jpg", "rot.pdf", "web.webp", "single.tiff", "text.txt", "0.png", "0.pdf"] {
      let doc = try read(x)
      let r = doc.pages[0].raster
      check(
        r.width > 0 && (x != "text.txt" || doc.pages.count > 1),
        "decode \(x) \(r.width)x\(r.height) \(doc.pages.count) pages")
      if x.hasPrefix("rot") {
        print(
          "RGB",
          Array(
            r.rgb[3 * (r.width * 10 + r.width - 10)..<3 * (r.width * 10 + r.width - 10) + 3])
        )
        try PackedPage(r, paper: r.size, image: true).png().write(to: file(x + ".png"))
        check(
          r.width < r.height && r.rgb[3 * (r.width * 10 + r.width - 10)] > 200
            && r.rgb[3 * (r.width * 10 + r.width - 10) + 1] < 50, "normalize rotation " + x)
      }
    }
    let doc = try read("0.png")
    let orig = doc.pages[0].raster
    let blank = Plan()
    rejects("never silently copy entire document") { _ = try Review(doc, [blank]) }
    rejects("no visible region") { _ = try Review(doc, [Plan(reveal: true)]) }
    rejects("bounds") { _ = try orig.applying(Plan(boxes: [Box(x0: -1, y0: 0, x1: 3, y1: 5)])) }
    check(
      Box.make(CGPoint(x: 3.1, y: 7.4), CGPoint(x: 1.1, y: 1.1), size: orig.size, reveal: true)
        == Box(x0: 2, y0: 2, x1: 3, y1: 7), "round inward")
    check(
      Box.make(CGPoint(x: 401, y: 262), .zero, size: orig.size, reveal: false)
        == Box(x0: 0, y0: 0, x1: 400, y1: 260), "clamp reverse drag")
    for i in 0...1 {
      let image = try read("\(i).png")
      let a = Box.make(
        CGPoint(x: 80, y: 74), CGPoint(x: 244, y: 128), size: orig.size, reveal: false)!
      var review = try Review(image, [Plan(boxes: [a])])
      let bytes = try review.confirm(shareWhole: false)!
      try bytes.write(to: file("out\(i).png"))
      var whitelist = try Review(
        image,
        [
          Plan(
            reveal: true,
            boxes: [
              Box(x0: 0, y0: 0, x1: 44, y1: 45), Box(x0: 290, y0: 193, x1: 400, y1: 260),
            ])
        ])
      try whitelist.confirm(shareWhole: false)!.write(to: file("only\(i).png"))
      let pdf = try read("\(i).pdf")
      check(pdf.warning != nil, "annotation alert")
      var test = try Review(
        pdf, [Plan(boxes: [Box(x0: 160, y0: 145, x1: 662, y1: 300)]), Plan(omit: true), blank])
      check(test.page == 0 && test.queue.count == 2, "skip excluded page")
      let next = try test.confirm(shareWhole: false)
      check(next == nil && test.page == 2 && test.unmarked, "ordered review")
      rejects("unmarked page requires confirmation") { _ = try test.confirm(shareWhole: false) }
      try test.confirm(shareWhole: true)!.write(to: file("out\(i).pdf"))
    }
    for f in ["out@.png", "out@.pdf", "only@.png"] {
      let x = try Data(contentsOf: file(f.replacingOccurrences(of: "@", with: "0")))
      let y = try Data(contentsOf: file(f.replacingOccurrences(of: "@", with: "1")))
      check(x == y, "byte equality " + f)
    }
    let whole = Plan(
      reveal: true,
      boxes: [Box(x0: 0, y0: 0, x1: 200, y1: 260), Box(x0: 200, y0: 0, x1: 400, y1: 260)])
    var full = try Review(doc, [whole], finish: .frost)
    rejects("whole page through multiple reveal boxes requires explicit consent") {
      _ = try full.confirm(shareWhole: false)
    }
    check(
      try Source.picture(full.confirm(shareWhole: true)!).pages[0].raster.rgb == orig.rgb,
      "fully confirmed reveal retains all pixels")
    let required = Box(x0: 0, y0: 0, x1: 40, y1: 30)
    let joined = Plan(
      reveal: true, boxes: [Box(x0: 0, y0: 0, x1: 20, y1: 30), Box(x0: 20, y0: 0, x1: 40, y1: 30)],
      keep: [required])
    var gap = joined
    gap.boxes[1] = Box(x0: 20, y0: 0, x1: 40, y1: 29)
    rejects("one pixel gap in pinned reveal blocks review") { _ = try Review(doc, [gap]) }
    var valid = try Review(doc, [joined])
    let kept = try valid.confirm(shareWhole: false)!
    var baseline = try Review(doc, [Plan(reveal: true, boxes: [required])])
    check(
      try baseline.confirm(shareWhole: false) == kept,
      "adjoining reveals preserve keep area with no overlay")
    let pin = Plan(boxes: [Box(x0: 39, y0: 29, x1: 42, y1: 34)], keep: [required])
    rejects("one pixel overlap in blackout rejects before output") { _ = try Review(doc, [pin]) }
    let pdf = try read("0.pdf")
    rejects("omitted pinned page blocked") {
      _ = try Review(pdf, [blank, Plan(omit: true, keep: [required]), blank])
    }
    let merged = try Coverage.restrict(joined, to: pin, size: orig.size)
    check(
      merged.keep == [required] && merged.conflict(orig.size) != nil,
      "restoring prior coverage never drops keep instructions")
    let save = file("disk-\(UUID().uuidString).png")
    let png = try Data(contentsOf: file("out0.png"))
    try Disk.save(png, to: save, image: true)
    rejects("no overwrite") { try Disk.save(Data([0]), to: save, image: true) }
    check(try Data(contentsOf: save) == png, "disk readback")
    let multi = try read("text.txt")
    var plans = multi.pages.map { _ in Plan() }
    plans[0].boxes = [Box(x0: 75, y0: 65, x1: 800, y1: 230)]
    var t = try Review(multi, plans)
    while !t.last { _ = try t.confirm(shareWhole: true) }
    try t.confirm(shareWhole: true)!.write(to: file("text.pdf"))
    try extra(base)
    print("OK")
  }
}
