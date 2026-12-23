// Test-only synthetic-image harness. This file is excluded from all products.
// Export here simulates accepting the *entire draft*, without human correction.
// No OCR text is printed. The real task and agent gates are tested separately.
import AppKit

@main struct ChatBench {
  static func main() throws {
    let a = CommandLine.arguments
    let doc = try Source.load(URL(fileURLWithPath: a[1]))
    let raster = doc.pages[0].raster
    let coord = a[2].split(separator: ",").compactMap { Int($0) }
    guard coord.count == 4 else { throw Issue("missing anchor") }
    let pad = Box.padding
    let anchor = Box(x0: coord[0] - pad, y0: coord[1] - pad, x1: coord[2] + pad, y1: coord[3] + pad)
    let plan = Plan(boxes: [anchor])
    var result = [String: Any]()
    func arr(_ b: Box) -> [Int] { [b.x0, b.y0, b.x1, b.y1] }
    let exact = (try? raster.repetitions(of: anchor, plan: plan)) ?? []
    result["exact"] = exact.map(arr)
    let time = Date()
    var similar = [Box]()
    do { similar = try raster.similarPatterns(to: anchor, plan: plan) } catch {
      result["error"] = error.localizedDescription
    }
    result["similar"] = similar.map(arr)
    result["ms"] = Int(-time.timeIntervalSinceNow * 1000)
    if a[3] != "avatar" {
      let policy = try Brief.parse(a[3]).policy
      var partial = [Hit]()
      var hints = [Box]()
      let hits: [Hit]
      do {
        hits = try Scanner.find(raster, policy: policy, onIncomplete: { partial = $0 },
          smallRows: { hints = $0 })
      } catch let concern as ScanConcern {
        // Keep a stopped page in the denominator. As in an editable task,
        // score only boxes actually accumulated before the stop.
        result["incomplete"] = concern.kind.rawValue
        hits = partial
      }
      result["hints"] = hints.map(arr)
      let queue = SmallRowOrder(hints, boxes: hits.map(\.box))
      result["ordered"] = queue.rows.map(arr)
      result["firstCount"] = queue.firstCount
      result["text"] = hits.map { arr($0.box) }
      result["stop"] =
        result["incomplete"] != nil || policy.kinds.contains(.quote)
        || hits.contains { $0.touchesRow || $0.repeatedName || $0.smallSenderRisk }
      if a.count >= 5 {
        var icons = [anchor] + exact
        icons += similar.filter { b in
          !exact.contains { abs($0.y0 - b.y0) <= 4 && abs($0.x0 - b.x0) <= 4 }
        }
        if a.contains("--tight") { icons = icons.map(raster.reducedPatternMargin) }
        let choices = hits.map(\.box) + icons
        var review = try Review(doc, [Plan(boxes: choices)])
        guard let png = try review.confirm(shareWhole: false) else { throw Issue("missing png") }
        try png.write(to: URL(fileURLWithPath: a[4]), options: .withoutOverwriting)
      }
    }
    print(String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self))
  }
}
