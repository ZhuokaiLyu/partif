import Foundation

// Synthetic fixtures only. A declined suggestion should leave no output.
@main struct DisclosureTests {
  static func main() throws {
    let root = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
    for stem in CommandLine.arguments.dropFirst(2) {
      try autoreleasepool {
        let input = root.appendingPathComponent(stem + ".png")
        let source = try Source.load(input)
        let kind: Scanner.Disclosure = stem.hasPrefix("bill") ? .invoice : .errorCode
        guard let plan = try Scanner.suggest(kind,on:source.pages[0].raster,finish:.solid) else { return }
        guard plan.reveal, plan.boxes.count == kind.fields.count, plan.keep == plan.boxes,
          plan.initialDisclosure == plan.boxes else { throw Issue("invalid field plan") }
        var preview = try Review(source,[plan])
        guard let bytes = try preview.confirm(shareWhole:false) else { throw Issue("missing preview") }
        try Disk.save(bytes, to:root.appendingPathComponent(stem + "-out.png"),image:true)
      }
    }
  }
}
