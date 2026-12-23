import AppKit
// Generated fixtures only. Draft output bypasses manual review for pixel scoring.
// The two rechecks are on pre-labelled variants, including a deliberate leak.
@main struct ReviewBench {
  static func main() throws {
    let args = CommandLine.arguments
    guard args.count == 6 else { throw Issue("expected test fixture paths") }
    func load(_ index: Int) throws -> Source {
      try Source.load(URL(fileURLWithPath:args[index]))
    }
    let doc = try load(1)
    let policy = try Brief.parse("遮住引用昵称").policy
    func arr(_ b: Box) -> [Int] { [b.x0,b.y0,b.x1,b.y1] }
    var hints = [Box]()
    let hits = try Scanner.find(doc.pages[0].raster, policy:policy, smallRows:{ hints=$0 })
    if !hits.isEmpty {
      var review = try Review(doc, [Plan(boxes:hits.map(\.box))])
      if let png = try review.confirm(shareWhole:false) {
        try png.write(to:URL(fileURLWithPath:args[4]),options:.withoutOverwriting)
      }
    }
    let masks = try JSONDecoder().decode([[[Int]]].self,
      from: Data(contentsOf:URL(fileURLWithPath:args[5])))
    guard masks.count == 2, masks.joined().allSatisfy({ $0.count == 4 }) else {
      throw Issue("invalid test mask list")
    }
    func recheck(_ index: Int) throws -> [[Int]] {
      let boxes = masks[index-2].map { Box(x0:$0[0],y0:$0[1],x1:$0[2],y1:$0[3]) }
      return try Scanner.residual(load(index).pages[0].raster,policy:policy,masks:boxes).map { arr($0.box) }
    }
    let result: [String:Any] = ["clean":try recheck(2),"leak":try recheck(3),
        "boxes":hits.count,"stop":policy.kinds.contains(.quote),"hints":hints.map(arr)]
    print(String(decoding:try JSONSerialization.data(withJSONObject:result),as:UTF8.self))
  }
}
