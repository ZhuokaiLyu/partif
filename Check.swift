import Foundation

// An independent representation of the selection, using horizontal bands of
// integer intervals rather than the per-scanline byte mask used for rendering.
enum Coverage {
  static func edges(_ p: Plan) -> [Int] { p.boxes.flatMap { [$0.y0, $0.y1] } }
  static func publicSpans(_ p: Plan, y: Int, width: Int) -> IndexSet {
    if p.omit { return [] }
    var included = IndexSet()
    for b in p.boxes where b.y0 <= y && y < b.y1 {
      included.insert(integersIn: b.x0..<b.x1)
    }
    if p.reveal { return included }
    return IndexSet(integersIn: 0..<width).subtracting(included)
  }
  static func changes(from old: Plan?, to new: Plan, size: CGSize) -> [CGRect] {
    guard let old = old, old != new else { return [] }
    let w = Int(size.width)
    let boundaries = Set(edges(old) + edges(new) + [0, Int(size.height)]).sorted()
    var result = [CGRect]()
    for (top, bottom) in zip(boundaries, boundaries.dropFirst()) {
      let more = publicSpans(new, y: top, width: w).subtracting(publicSpans(old, y: top, width: w))
      for x in more.rangeView {
        result.append(CGRect(x: x.lowerBound, y: top, width: x.count, height: bottom - top))
      }
    }
    return result
  }
  // Meet of two disclosure policies. Never reopen anything hidden by either.
  static func restrict(_ plan: Plan, to old: Plan, size: CGSize) throws -> Plan {
    var merged = try intersection(plan, old, size)
    merged.keep = plan.keep
    merged.initialDisclosure = plan.initialDisclosure
    return merged
  }
  private static func intersection(_ plan: Plan, _ old: Plan, _ size: CGSize) throws -> Plan {
    if old.omit || plan.omit { return Plan(omit: true) }
    if !old.reveal && !plan.reveal {
      let combined = plan.boxes + old.boxes.filter { !plan.boxes.contains($0) }
      if combined.count <= 512 { return Plan(boxes: combined) }
    }
    let w = Int(size.width)
    let h = Int(size.height)
    let boundaries = Set(edges(old) + edges(plan) + [0, h]).sorted()
    var pieces = [Box]()
    for (top, bottom) in zip(boundaries, boundaries.dropFirst()) {
      let both = publicSpans(plan, y: top, width: w).intersection(
        publicSpans(old, y: top, width: w))
      for x in both.rangeView {
        guard pieces.count < 512 else { throw Issue("交集过于复杂，请返回编辑手动修改。") }
        pieces.append(Box(x0: x.lowerBound, y0: top, x1: x.upperBound, y1: bottom))
      }
    }
    if pieces.isEmpty { return Plan(boxes: [Box(x0: 0, y0: 0, x1: w, y1: h)]) }
    return Plan(reveal: true, boxes: pieces)
  }
  // Only runs on a validated plan. Change EVERY private channel, keep the
  // rest unchanged. Test the exact reviewed pixels as well as the second encoding.
  static func challenge(_ original: Raster, _ plan: Plan, _ shown: Raster, finish: Finish = .solid)
    throws -> Raster
  {
    let w = original.width
    guard shown.size == original.size, shown.rgb.count == original.rgb.count else {
      throw Issue("预览尺寸不符。")
    }
    // Independently reconstruct each private pixel from normalized coordinates.
    let full = Box(x0: 0, y0: 0, x1: w, y1: original.height)
    let masks = plan.reveal ? [full] : plan.boxes
    let pigments = masks.map { finish.material($0, layers: masks.count) }
    var other = original.rgb
    let boundaries = Set(edges(plan) + [0, original.height]).sorted()
    try other.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
      try shown.rgb.withUnsafeBytes { (data: UnsafeRawBufferPointer) in
        let values = buffer.baseAddress!.assumingMemoryBound(to: UInt8.self)
        let preview = data.baseAddress!.assumingMemoryBound(to: UInt8.self)
        for (top, bottom) in zip(boundaries, boundaries.dropFirst()) {
          let kept = publicSpans(plan, y: top, width: w)
          let hidden = IndexSet(integersIn: 0..<w).subtracting(kept)
          for y in top..<bottom {
            for x in kept.rangeView {
              let i = (w * y + x.lowerBound) * 3
              guard memcmp(values + i, preview + i, x.count * 3) == 0 else {
                throw Issue("公开区域与底图不符。")
              }
            }
            for x in hidden.rangeView {
              let start = (w * y + x.lowerBound) * 3
              if finish == .solid {
                for i in start..<(start + x.count * 3) {
                  guard preview[i] == 0 else { throw Issue("遮挡区存在非黑像素，已阻止导出。") }
                  values[i] ^= 0xff
                }
              } else {
                let layers = masks.indices.filter { masks[$0].y0 <= y && y < masks[$0].y1 }
                var boundaries = Set([x.lowerBound, x.upperBound])
                for index in layers {
                  let b = masks[index]
                  if x.contains(b.x0) { boundaries.insert(b.x0) }
                  if x.contains(b.x1) { boundaries.insert(b.x1) }
                }
                let cuts = boundaries.sorted()
                for (left, right) in zip(cuts, cuts.dropFirst()) {
                  guard
                    let index = layers.last(where: { masks[$0].x0 <= left && masks[$0].x1 >= right }
                    )
                  else { throw Issue("遮挡位置异常。") }
                  let b = masks[index]
                  let pigment = pigments[index]
                  try pigment.rgb.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
                    let expected = p.baseAddress!.assumingMemoryBound(to: UInt8.self)
                    let row = (y - b.y0) * pigment.height / (b.y1 - b.y0)
                    for column in left..<right {
                      let col = (column - b.x0) * pigment.width / (b.x1 - b.x0)
                      let offset = (row * pigment.width + col) * 3
                      let i = (y * w + column) * 3
                      for k in 0..<3 {
                        guard preview[i + k] == expected[offset + k] else {
                          throw Issue("遮挡材质与预览不符，已阻止导出。")
                        }
                        values[i + k] ^= 0xff
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
    return Raster(width: w, height: original.height, rgb: other)
  }
}
