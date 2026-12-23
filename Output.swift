import CoreGraphics
import Foundation
import ImageIO
import zlib

extension Data {
  fileprivate mutating func put(_ s: String) { append(contentsOf: s.utf8) }
  fileprivate mutating func number(_ n: UInt32) {
    var be = n.bigEndian
    Swift.withUnsafeBytes(of: &be) { append(contentsOf: $0) }
  }
  fileprivate mutating func chunk(_ tag: String, _ body: Data) {
    number(UInt32(body.count))
    let start = count
    put(tag)
    append(body)
    let crc: uLong = withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
      crc32(
        0, bytes.baseAddress!.advanced(by: start).assumingMemoryBound(to: UInt8.self),
        uInt(body.count + 4))
    }
    number(UInt32(crc))
  }
  fileprivate func packed() throws -> Data {
    var capacity = compressBound(uLong(count))
    var encoded = Data(count: Int(capacity))
    let result = withUnsafeBytes { (input: UnsafeRawBufferPointer) in
      encoded.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
        compress2(
          out.bindMemory(to: UInt8.self).baseAddress, &capacity,
          input.bindMemory(to: UInt8.self).baseAddress, uLong(count), 3)
      }
    }
    guard result == Z_OK else { throw Issue("无损压缩失败，已停止。") }
    encoded.count = Int(capacity)
    var actual = uLong(count)
    var check = Data(count: count)
    let err = encoded.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
      check.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
        uncompress(
          out.bindMemory(to: UInt8.self).baseAddress, &actual,
          input.bindMemory(to: UInt8.self).baseAddress, capacity)
      }
    }
    guard err == Z_OK, actual == count, check == self else { throw Issue("压缩数据与核对画面不一致，已停止。") }
    return encoded
  }
}

// All serialization depends only on approved, opaque pixels and dimensions.
// No user strings, document objects, padding, per-file IDs or timestamps are accepted.
struct PackedPage {
  let w: Int, h: Int, paper: CGSize, bytes: Data
  let image: Bool
  init(_ p: Raster, paper: CGSize, image: Bool) throws {
    w = p.width
    h = p.height
    self.paper = paper
    self.image = image
    if image {
      let stride = p.width * 3
      var lines = Data(count: (stride + 1) * p.height)
      lines.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
        p.rgb.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
          for i in 0..<p.height {
            // Filter 0. Only RGB triplets are copied.
            memcpy(
              out.baseAddress! + i * (stride + 1) + 1, src.baseAddress! + i * stride,
              stride)
          }
        }
      }
      bytes = try lines.packed()
    } else {
      bytes = try p.rgb.packed()
    }
  }
  func png() throws -> Data {
    guard image else { throw Issue("输出格式不匹配。") }
    var out = Data([137, 80, 78, 71, 13, 10, 26, 10])
    var header = Data()
    header.number(UInt32(w))
    header.number(UInt32(h))
    header.append(contentsOf: [8, 2, 0, 0, 0])
    out.chunk("IHDR", header)
    out.chunk("IDAT", bytes)
    out.chunk("IEND", Data())
    guard let check = CGImageSourceCreateWithData(out as CFData, nil),
      CGImageSourceGetCount(check) == 1,
      let im = CGImageSourceCreateImageAtIndex(check, 0, nil), im.width == w, im.height == h
    else {
      throw Issue("新图片未通过结构检查，已停止。")
    }
    return out
  }
  static func pdf(_ items: [PackedPage]) throws -> Data {
    guard !items.isEmpty, items.allSatisfy({ !$0.image }) else { throw Issue("没有可输出的页面。") }
    var out = Data("%PDF-1.4\n%".utf8)
    out.append(contentsOf: [0xE2, 0xE3, 0xCF, 0xD3, 10])
    var offsets = [Int]()
    func begin() {
      offsets.append(out.count)
      out.put("\(offsets.count) 0 obj\n")
    }
    func end() { out.put("\nendobj\n") }
    begin()
    out.put("<< /Type /Catalog /Pages 2 0 R >>")
    end()
    let children = items.indices.map { "\(3+3*$0) 0 R" }.joined(separator: " ")
    begin()
    out.put("<< /Type /Pages /Count \(items.count) /Kids [\(children)] >>")
    end()
    for (i, p) in items.enumerated() {
      let id = 3 + 3 * i
      let width = String(format: "%.3f", Double(p.paper.width))
      let height = String(format: "%.3f", Double(p.paper.height))
      begin()
      out.put(
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(width) \(height)] /Resources << /XObject << /I \(id+1) 0 R >> >> /Contents \(id+2) 0 R >>"
      )
      end()
      begin()
      out.put(
        "<< /Type /XObject /Subtype /Image /Width \(p.w) /Height \(p.h) /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length \(p.bytes.count) >>\nstream\n"
      )
      out.append(p.bytes)
      out.put("\nendstream")
      end()
      let cmd = "q \(width) 0 0 \(height) 0 0 cm /I Do Q"
      begin()
      out.put("<< /Length \(cmd.utf8.count) >>\nstream\n\(cmd)\nendstream")
      end()
    }
    let xref = out.count
    out.put("xref\n0 \(offsets.count+1)\n0000000000 65535 f \n")
    for offset in offsets { out.put(String(format: "%010d 00000 n \n", Int32(offset))) }
    out.put("trailer\n<< /Size \(offsets.count+1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n")
    guard let provider = CGDataProvider(data: out as CFData), let check = CGPDFDocument(provider),
      check.numberOfPages == items.count, !check.isEncrypted,
      items.indices.allSatisfy({ check.page(at: $0 + 1) != nil })
    else { throw Issue("新 PDF 未通过结构检查，已停止。") }
    return out
  }
}

struct Review {
  private(set) var queue: [Int]
  private(set) var packed = [PackedPage]()
  private(set) var preview: Raster
  let image: Bool
  let finish: Finish
  private let source: Source
  private let plans: [Plan]

  init(_ doc: Source, _ changes: [Plan], finish: Finish = .solid) throws {
    self.finish = finish
    guard changes.count == doc.pages.count else { throw Issue("页数有变化，请重新核对。") }
    if let i = changes.indices.first(where: {
      changes[$0].conflict(doc.pages[$0].raster.size) != nil
    }) {
      throw Issue("第 \(i+1) 页的必留区被遮挡或跳过。请调整选区，或明确移除必留标记。")
    }
    let selection = changes.indices.filter { !changes[$0].omit }
    guard let first = selection.first, changes.contains(where: { $0.omit || !$0.boxes.isEmpty })
    else {
      throw Issue("请先框选要处理的区域，或移除不公开的页面。")
    }
    guard selection.allSatisfy({ !changes[$0].reveal || !changes[$0].boxes.isEmpty }) else {
      throw Issue("有页面选择了「只公开框内」却没有画框。请补画选区或移除该页。")
    }
    source = doc
    plans = changes
    image = doc.image
    queue = selection
    preview = try doc.pages[first].raster.applying(changes[first], finish: finish)
  }
  var page: Int { queue[packed.count] }
  var reviewMasks: [Box] { plans[page].reveal ? [] : plans[page].boxes }
  var unmarked: Bool {
    let plan = plans[page]
    if !plan.reveal { return plan.boxes.isEmpty }
    let pageBox = Box(x0: 0, y0: 0, x1: preview.width, y1: preview.height)
    return plan.coversRequired(pageBox, size: preview.size)
  }
  var last: Bool { packed.count + 1 == queue.count }
  // A review can only advance in order. Confirmation packs the exact bytes shown.
  mutating func confirm(shareWhole: Bool) throws -> Data? {
    guard !unmarked || shareWhole else { throw Issue("本页没有遮挡。请明确确认是否公开整页。") }
    let item = try PackedPage(preview, paper: source.pages[page].paper, image: image)
    if !plans[page].boxes.isEmpty {
      let alt = try Coverage.challenge(
        source.pages[page].raster, plans[page], preview, finish: finish)
      let check = try PackedPage(
        alt.applying(plans[page], finish: finish), paper: item.paper, image: image)
      guard check.bytes == item.bytes, check.w == item.w, check.h == item.h,
        check.paper == item.paper
      else { throw Issue("替换隐藏像素后输出发生变化，已阻止导出。") }
    }
    if last {
      if image { return try item.png() }
      return try PackedPage.pdf(packed + [item])
    }
    let next = queue[packed.count + 1]
    let newPreview = try source.pages[next].raster.applying(plans[next], finish: finish)
    packed.append(item)
    preview = newPreview
    return nil
  }
}

enum Disk {
  static func save(_ data: Data, to url: URL, image: Bool) throws {
    guard url.isFileURL, url.pathExtension.lowercased() == (image ? "png" : "pdf") else {
      throw Issue("请保留建议的文件扩展名。")
    }
    do {
      try data.write(to: url, options: [.withoutOverwriting])
    } catch {
      throw Issue("未能新建文件。请换用一个未占用的文件名，确认有写入权限和足够空间。")
    }
    do {
      let check = try Data(contentsOf: url)
      guard check == data else { throw Issue("校验不一致") }
    } catch { throw Issue("文件已写入但未通过回读校验，请勿分享。") }
  }
}
