import CoreGraphics
import CoreText
import Foundation
import ImageIO
import zlib

struct Issue: LocalizedError {
  let errorDescription: String?
  init(_ s: String) { errorDescription = s }
}
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
struct Box: Equatable {
  let x0: Int, y0: Int, x1: Int, y1: Int
  var rect: CGRect { CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0) }
  static let padding = 24
  static func make(
    _ a: CGPoint, _ b: CGPoint, size: CGSize, reveal: Bool, margin: Int = Box.padding
  )
    -> Box?
  {
    // Coordinates are always in pixels, measured from the top left of the rendered page.
    let p = CGRect(
      x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(a.y - b.y)
    )
    .intersection(CGRect(origin: .zero, size: size))
    guard !p.isNull, p.width >= 1, p.height >= 1 else { return nil }
    let r =
      reveal
      ? Box(
        x0: Int(ceil(p.minX)), y0: Int(ceil(p.minY)), x1: Int(floor(p.maxX)),
        y1: Int(floor(p.maxY)))
      : Box(
        x0: max(0, Int(floor(p.minX)) - margin), y0: max(0, Int(floor(p.minY)) - margin),
        x1: min(Int(size.width), Int(ceil(p.maxX)) + margin),
        y1: min(Int(size.height), Int(ceil(p.maxY)) + margin))
    return r.x1 > r.x0 && r.y1 > r.y0 ? r : nil
  }
}
struct Plan: Equatable {
  var reveal = false
  var boxes = [Box]()
  var omit = false
  var keep = [Box]()
  // A limited disclosure starts with both a floor (the pins) and a ceiling.
  // Unlike pins the initial perimeter stays fixed when the user drags a box.
  var initialDisclosure = [Box]()
  // Keep marks never open pixels. They are constraints on a separate disclosure plan.
  func coversRequired(_ b: Box, size: CGSize) -> Bool {
    guard !omit, b.x0 >= 0, b.y0 >= 0, b.x1 <= Int(size.width), b.y1 <= Int(size.height),
      b.x0 < b.x1, b.y0 < b.y1
    else { return false }
    if !reveal {
      return !boxes.contains { $0.x0 < b.x1 && $0.x1 > b.x0 && $0.y0 < b.y1 && $0.y1 > b.y0 }
    }
    let bands = Set([b.y0] + Coverage.edges(self).filter { $0 > b.y0 && $0 < b.y1 })
    return bands.allSatisfy { y in
      Coverage.publicSpans(self, y: y, width: Int(size.width)).contains(integersIn: b.x0..<b.x1)
    }
  }
  func conflict(_ size: CGSize) -> Box? { keep.first { !coversRequired($0, size: size) } }
  // A mark across a current redaction must never override the redaction.
  func onlyKept(_ size: CGSize) -> Plan? {
    guard !omit, !keep.isEmpty, keep.count <= 32, conflict(size) == nil,
      keep != boxes || !reveal else { return nil }
    return Plan(reveal:true, boxes:keep, keep:keep,
      initialDisclosure:initialDisclosure.isEmpty ? keep : initialDisclosure)
  }
}

struct Raster {
  let width: Int, height: Int, rgb: Data
  var size: CGSize { CGSize(width: width, height: height) }
  var cgImage: CGImage {
    CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 24,
      bytesPerRow: width * 3, space: sRGB,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
      provider: CGDataProvider(data: rgb as CFData)!, decode: nil, shouldInterpolate: true,
      intent: .defaultIntent)!
  }
  static func draw(_ w: Int, _ h: Int, _ body: (CGContext) -> Void) throws -> Raster {
    guard w > 0, h > 0, w <= 40000, h <= 40000, w * h <= 52_000_000,
      let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          | CGBitmapInfo.byteOrder32Big.rawValue),
      let bytes = c.data?.assumingMemoryBound(to: UInt8.self)
    else { throw Issue("无法创建画布。单张图最多 5200 万像素，单边不超过 40000 像素。") }
    c.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    body(c)
    c.flush()
    var rgb = Data(count: w * h * 3)
    rgb.withUnsafeMutableBytes { (buf: UnsafeMutableRawBufferPointer) in
      let out = buf.baseAddress!.assumingMemoryBound(to: UInt8.self)
      for i in 0..<(w * h) {
        out[3 * i] = bytes[4 * i]
        out[3 * i + 1] = bytes[4 * i + 1]
        out[3 * i + 2] = bytes[4 * i + 2]
      }
    }
    return Raster(width: w, height: h, rgb: rgb)
  }

  func applying(_ p: Plan, finish: Finish = .solid) throws -> Raster {
    guard !p.omit, !p.reveal || !p.boxes.isEmpty, p.boxes.count <= 512,
      p.boxes.allSatisfy({
        $0.x0 >= 0 && $0.y0 >= 0 && $0.x1 <= width && $0.y1 <= height && $0.x1 > $0.x0
          && $0.y1 > $0.y0
      })
    else { throw Issue("选区无效。请返回修改，或移除此页。") }
    // A zero-filled destination only receives permitted RGB spans. No alpha or row padding survives.
    var out = Data(count: width * height * 3)
    try rgb.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
      try out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
        var allow = [UInt8](repeating: 0, count: width)
        for y in 0..<height {
          allow.withUnsafeMutableBufferPointer { line in
            memset(line.baseAddress!, p.reveal ? 0 : 1, width)
            for b in p.boxes where b.y0 <= y && y < b.y1 {
              memset(line.baseAddress! + b.x0, p.reveal ? 1 : 0, b.x1 - b.x0)
            }
          }
          let base = y * width * 3
          var x = 0
          while x < width {
            let start = x
            let ok = allow[x]
            repeat { x += 1 } while x < width && allow[x] == ok
            let i = base + 3 * start
            let n = (x - start) * 3
            if ok == 1 {
              memcpy(dst.baseAddress! + i, src.baseAddress! + i, n)
            } else if memchrNonzero(dst.baseAddress! + i, n) {
              throw Issue("遮挡区校验失败，已取消导出。")
            }
          }
        }
      }
    }
    return finish.decorate(Raster(width: width, height: height, rgb: out), p)
  }
}
private func memchrNonzero(_ ptr: UnsafeRawPointer, _ count: Int) -> Bool {
  let p = ptr.assumingMemoryBound(to: UInt8.self)
  for i in 0..<count where p[i] != 0 { return true }
  return false
}

struct Source {
  struct Page {
    let raster: Raster
    let paper: CGSize  // PDF points after rotation
  }
  let pages: [Page]
  let image: Bool
  let warning: String?
  static let suffixes = ["png", "jpg", "jpeg", "heic", "heif", "webp", "tif", "tiff", "pdf", "txt"]
  static let maxBytes = 150 * 1024 * 1024

  static func load(_ url: URL) throws -> Source {
    guard url.isFileURL, suffixes.contains(url.pathExtension.lowercased()) else {
      throw Issue("请使用 PNG、JPEG、HEIC、WebP、单页 TIFF、PDF 或 UTF-8 TXT。Office 文件请先在本机另存为 PDF。")
    }
    let meta = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
    guard meta.isRegularFile == true, let n = meta.fileSize, n > 0, n <= maxBytes else {
      throw Issue("只接受非空的本地文件，大小上限为 150 MB。")
    }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    guard let data = try handle.read(upToCount: maxBytes + 1), data.count == n else {
      throw Issue("读取期间文件大小改变，或文件尚未下载到本地。")
    }
    switch url.pathExtension.lowercased() {
    case "pdf": return try pdf(data)
    case "txt": return try plain(data)
    default: return try picture(data)
    }
  }
  static func picture(_ data: Data) throws -> Source {
    let off = [kCGImageSourceShouldCache: false] as CFDictionary
    guard let source = CGImageSourceCreateWithData(data as CFData, off),
      let type = CGImageSourceGetType(source) as String?,
      [
        "public.jpeg", "public.png", "public.heic", "public.heif", "org.webmproject.webp",
        "public.tiff",
      ].contains(type),
      CGImageSourceGetCount(source) == 1, CGImageSourceGetStatus(source) == .statusComplete,
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, off) as? [CFString: Any],
      let w = props[kCGImagePropertyPixelWidth] as? Int,
      let h = props[kCGImagePropertyPixelHeight] as? Int
    else { throw Issue("不支持动图、多页图片或损坏的图片。请先在本机转为单张 PNG。") }
    guard w > 0, h > 0, w <= 40000, h <= 40000, w * h <= 52_000_000 else {
      throw Issue("图像过大。单张最多 5200 万像素，单边不超过 40000 像素。")
    }
    // Ignore embedded thumbnails. Decode the primary pixels and normalize all EXIF orientations.
    let opt =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: max(w, h),
        kCGImageSourceShouldCacheImmediately: true,
      ] as CFDictionary
    guard let im = CGImageSourceCreateThumbnailAtIndex(source, 0, opt),
      im.width * im.height == w * h,
      CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
    else { throw Issue("无法完整解码这张图片，请先转换为 PNG。") }
    let pixels = try Raster.draw(im.width, im.height) { c in
      c.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height))
    }
    return Source(pages: [Page(raster: pixels, paper: pixels.size)], image: true, warning: nil)
  }
  static func pdf(_ data: Data) throws -> Source {
    guard let prov = CGDataProvider(data: data as CFData), let doc = CGPDFDocument(prov) else {
      throw Issue("无法读取 PDF。请检查文件是否完整。")
    }
    guard !doc.isEncrypted else { throw Issue("不处理加密或受限 PDF。请使用你有权处理的未加密副本。") }
    let count = doc.numberOfPages
    guard (1...60).contains(count) else { throw Issue("一次可处理 1 至 60 页 PDF。更长的文档请先分段。") }
    var sizes = [CGSize]()
    var hasAnnots = false
    for i in 1...count {
      guard let p = doc.page(at: i) else { throw Issue("无法读取第 \(i) 页。") }
      let b = p.getBoxRect(.cropBox).intersection(p.getBoxRect(.mediaBox))
      guard !b.isNull, b.width.isFinite, b.height.isFinite, b.width >= 1, b.height >= 1,
        b.width <= 14400, b.height <= 14400,
        p.rotationAngle % 90 == 0
      else { throw Issue("第 \(i) 页的尺寸或方向异常。") }
      var annotations: CGPDFArrayRef?
      if let d = p.dictionary, CGPDFDictionaryGetArray(d, "Annots", &annotations) {
        hasAnnots = true
      }
      sizes.append(p.rotationAngle % 180 == 0 ? b.size : CGSize(width: b.height, height: b.width))
    }
    let total = sizes.reduce(0.0) { $0 + $1.width * $1.height }
    let scale = min(2.5, sqrt(94_000_000 / total))
    var pages = [Page]()
    for (k, sz) in sizes.enumerated() {
      try autoreleasepool {
        guard let page = doc.page(at: k + 1) else { throw Issue("无法读取 PDF 页面。") }
        let s = min(
          scale, sqrt(10_000_000 / (sz.width * sz.height)), 8000 / max(sz.width, sz.height))
        let w = max(1, Int((sz.width * s).rounded()))
        let h = max(1, Int((sz.height * s).rounded()))
        let r = try Raster.draw(w, h) { c in
          c.scaleBy(x: CGFloat(w) / sz.width, y: CGFloat(h) / sz.height)
          c.concatenate(
            page.getDrawingTransform(
              .cropBox, rect: CGRect(origin: .zero, size: sz), rotate: 0,
              preserveAspectRatio: true))
          c.drawPDFPage(page)
        }
        pages.append(Page(raster: r, paper: sz))
      }
    }
    let note = hasAnnots ? "此 PDF 含批注、链接或表单。工具只读取页面底图，原有遮盖可能消失，签名和填写内容也可能缺失。请以画布为准，重新遮挡并逐页核对。" : nil
    return Source(pages: pages, image: false, warning: note)
  }
  static func plain(_ data: Data) throws -> Source {
    guard data.count <= 400_000, let text = String(data: data, encoding: .utf8),
      !text.contains("\0"), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      throw Issue("只支持不超过 400 KB 的非空 UTF-8 纯文本。")
    }
    let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, 26, nil)
    // A vertical gutter keeps the padding of a mask off the next line.
    var minimum: CGFloat = 68
    let style = withUnsafePointer(to: &minimum) { pointer in
      var setting = CTParagraphStyleSetting(
        spec: .minimumLineHeight,
        valueSize: MemoryLayout<CGFloat>.size, value: pointer)
      return CTParagraphStyleCreate(&setting, 1)
    }
    let attr = NSAttributedString(
      string: text,
      attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style,
      ])
    let layout = CTFramesetterCreateWithAttributedString(attr)
    let path = CGPath(rect: CGRect(x: 84, y: 84, width: 1022, height: 1516), transform: nil)
    var pos = 0
    var pages = [Page]()
    while pos < attr.length {
      guard pages.count < 45 else { throw Issue("文本排版后超过 45 页，请先分段。") }
      let frame = CTFramesetterCreateFrame(layout, CFRange(location: pos, length: 0), path, nil)
      let n = CTFrameGetVisibleStringRange(frame).length
      guard n > 0 else { throw Issue("文本排版失败，请先另存为 PDF。") }
      let r = try Raster.draw(1190, 1684) { CTFrameDraw(frame, $0) }
      pages.append(Page(raster: r, paper: CGSize(width: 595, height: 842)))
      pos += n
    }
    return Source(pages: pages, image: false, warning: nil)
  }
}
