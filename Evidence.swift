import AppKit
import CryptoKit
import zlib

enum StrictPNG {
  static let bad = Issue("只支持完整、单帧、非交错的 8 位 RGB / RGBA PNG，最长边 4096，最多 800 万像素。")
  static func read(_ url: URL, limit: Int = 40 << 20) throws -> Data {
    guard url.isFileURL else { throw bad }
    let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else { throw bad }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? file.close() }
    var info = stat()
    guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
      info.st_size > 0, info.st_size <= limit,
      let data = try file.read(upToCount: limit + 1), data.count == info.st_size else { throw bad }
    return data
  }

  // Discard ancillary chunks BEFORE ImageIO. Never honor thumbnails, orientation,
  // resolution, profiles, or text as instructions. Reject APNG and keyed transparency.
  static func decode(_ bytes: Data, output: Bool = false) throws -> Raster {
    guard bytes.count <= 40 << 20, bytes.starts(with: [137,80,78,71,13,10,26,10]) else { throw bad }
    var safe = Data(bytes.prefix(8)), cursor = 8, w = 0, h = 0, channels = 0, compressed = Data()
    var ended = false, tags = [String]()
    func word(_ i: Int) -> Int { bytes[i..<i+4].reduce(0) { ($0 << 8) | Int($1) } }
    while cursor + 12 <= bytes.count && !ended {
      let n = word(cursor), i = cursor+8, next = i+n+4
      guard next <= bytes.count, tags.count < 4096 else { throw bad }
      let name = String(decoding: bytes[(i-4)..<i], as: UTF8.self)
      let crc = bytes.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) in
        crc32(0, ptr.bindMemory(to: UInt8.self).baseAddress!+i-4, uInt(n+4))
      }
      guard crc == word(i+n), w > 0 || name == "IHDR" else { throw bad }
      tags.append(name)
      switch name {
      case "IHDR":
        guard n == 13, w == 0, bytes[i+8] == 8, [2,6].contains(bytes[i+9]),
          bytes[i+10..<i+13].allSatisfy({ $0 == 0 }) else { throw bad }
        w = word(i)
        h = word(i+4)
        channels = bytes[i+9] == 2 ? 3 : 4
        guard (1...4096).contains(w), (1...4096).contains(h), w*h <= 8_000_000 else { throw bad }
      case "IDAT": compressed.append(bytes[i..<i+n])
      case "IEND": guard n == 0 else { throw bad }; ended = true
      case "sRGB","iCCP","gAMA","cHRM","tEXt","iTXt","zTXt","pHYs","eXIf","tIME","bKGD","sBIT":
        cursor = next
        continue
      default: throw bad
      }
      safe.append(bytes[cursor..<next])
      cursor = next
    }
    guard ended, cursor == bytes.count, !compressed.isEmpty,
      !output || (tags == ["IHDR","IDAT","IEND"] && channels == 3) else { throw bad }
    let stride = 1+w*channels
    var raw = Data(count: stride*h), len = uLong(raw.count), src = uLong(compressed.count)
    let rc = raw.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
      compressed.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
        uncompress2(dst.bindMemory(to: UInt8.self).baseAddress, &len, p.bindMemory(to: UInt8.self).baseAddress, &src)
      }
    }
    guard rc == Z_OK, len == raw.count, src == compressed.count,
      (0..<h).allSatisfy({ raw[$0*stride] <= (output ? 0 : 4) }) else { throw bad }
    let r = try Source.picture(safe).pages[0].raster
    guard r.width == w, r.height == h else { throw bad }
    return r
  }
  static func encode(_ r: Raster) throws -> Data {
    try PackedPage(r, paper: r.size, image: true).png()
  }
  static func hash(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
}

enum LayoutKind: Int, CaseIterable {
  case card, capsule, ink
  var title: String { [T("极简证据卡"),T("信息胶囊"),T("隐私墨迹")][rawValue] }
}
struct DisclosureChoice: Equatable {
  var layout = LayoutKind.card
  var category = 0
  static let categories = ["不标类别","错误码","错误描述","流程状态","对话片段"]
  func validate() throws {
    guard Self.categories.indices.contains(category), category == 0 || layout == .capsule else { throw StrictPNG.bad }
  }
}

struct EvidenceResult {
  let png: Data
  let shown: Raster
  let choice: DisclosureChoice
  var digest: String { StrictPNG.hash(png) }
}
enum EvidenceRenderer {
  static func draw(_ w: Int, _ h: Int, _ paint: () -> Void) throws -> Raster {
    try Raster.draw(w,h) { c in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      c.translateBy(x:0,y:CGFloat(h)); c.scaleBy(x:1,y:-1)
      NSGraphicsContext.current = NSGraphicsContext(cgContext:c,flipped:true)
      paint()
    }
  }
  static func render(_ original: Raster, _ boxes: [Box], _ choice: DisclosureChoice) throws -> EvidenceResult {
    try choice.validate()
    guard (1...4).contains(boxes.count), original.rgb.count == original.width*original.height*3,
      boxes.allSatisfy({ b in b.x0 >= 0 && b.y0 >= 0 && b.x1 <= original.width && b.y1 <= original.height && b.x1>b.x0 && b.y1>b.y0 }) else { throw Issue("请先框出允许公开的片段。") }
    let plan = Plan(reveal:true, boxes:boxes)
    let publicArea = (0..<original.height).reduce(0) { $0 + Coverage.publicSpans(plan,y:$1,width:original.width).count }
    guard publicArea < original.width*original.height else { throw Issue("请缩小范围。严格模式不允许公开整张图。") }
    let ink = choice.layout == .ink, capsule = choice.layout == .capsule
    let margin = ink ? 0 : (capsule ? 40 : 24)
    let gap = capsule ? 44 : 20
    let header = capsule ? 88 : margin
    let w = max(capsule ? 560 : 0, ink ? original.width : boxes.map{$0.x1-$0.x0}.max()! + 2*margin)
    let body = ink ? original.height : header+margin+boxes.reduce(0){$0+$1.y1-$1.y0}+gap*(boxes.count-1)
    let h = body
    guard w<=4096, h<=4096, w*h<=8_000_000 else { throw Issue("成品太大，请减少选区。") }
    var offsets = [(Int,Int)](), y = header
    for b in boxes {
      offsets.append(ink ? (b.x0,b.y0) : (margin,y))
      y += b.y1-b.y0+gap
    }
    // These backdrops take geometry and authorized labels only, never a source pixel.
    let backdrop = try draw(w,h) {
      if ink {
        plate(CGRect(x:0,y:0,width:w,height:h),NSColor(0x13282c))
        for line in stride(from:0,to:h,by:6) {
          for x in stride(from:0,to:w,by:24) {
            let k = (x*17+line*53+x*line*7)%23
            plate(CGRect(x:x+k/4,y:line,width:4+k/2,height:1),NSColor(k<10 ? 0x1c3437 : 0x243d40))
          }
        }
        for b in boxes { plate(b.rect.offsetBy(dx:0,dy:0).insetBy(dx:-3,dy:-3),NSColor(0x98dfc8)) }
      } else if capsule {
        plate(CGRect(x:0,y:0,width:w,height:h),NSColor(0xf2efe7))
        plate(CGRect(x:24,y:20,width:174,height:44),NSColor(0x184338),22)
        text(choice.category == 0 ? "已选内容" : DisclosureChoice.categories[choice.category],
          CGRect(x:24,y:20,width:174,height:44),22,.semibold,.white,.center)
        for (b,pos) in zip(boxes,offsets) {
          let r = CGRect(x:pos.0,y:pos.1,width:b.x1-b.x0,height:b.y1-b.y0)
          plate(r.insetBy(dx:-16,dy:-16),.white,16,NSColor(0x336758),2)
        }
      } else {
        for pos in offsets { plate(CGRect(x:8,y:pos.1,width:4,height:12),NSColor(0x13614f)) }
      }
    }
    var rgb = backdrop.rgb
    let base = rgb
    // Reuse the existing integer keep-only compositor. Layout never resamples pixels.
    let clean = try original.applying(plan)
    _ = try Coverage.challenge(original,plan,clean)
    for (b,pos) in zip(boxes,offsets) {
      for i in 0..<(b.y1-b.y0) {
        let from = ((b.y0+i)*original.width+b.x0)*3, to = ((pos.1+i)*w+pos.0)*3
        let n = (b.x1-b.x0)*3
        rgb.replaceSubrange(to..<to+n,with:clean.rgb[from..<from+n])
      }
    }
    let bytes = try StrictPNG.encode(Raster(width:w,height:h,rgb:rgb))
    let shown = try StrictPNG.decode(bytes,output:true)
    // Independently check decoded output against the source spans and untouched background.
    for row in 0..<h {
      var other = IndexSet(integersIn:0..<w)
      for (b,pos) in zip(boxes,offsets) {
        let sy = b.y0 + row-pos.1
        guard (b.y0..<b.y1).contains(sy) else { continue }
        let a = (sy*original.width+b.x0)*3, d = (row*w+pos.0)*3, n = (b.x1-b.x0)*3
        guard shown.rgb[d..<d+n] == original.rgb[a..<a+n] else { throw Issue("选区校验未通过。") }
        other.remove(integersIn:pos.0..<pos.0+n/3)
      }
      for r in other.rangeView {
        let span = ((row*w+r.lowerBound)*3)..<((row*w+r.upperBound)*3)
        guard shown.rgb[span] == base[span] else { throw Issue("背景校验未通过。") }
      }
    }
    return EvidenceResult(png:bytes,shown:shown,choice:choice)
  }
}

struct EvidenceInput {
  let raster: Raster
  private let file: URL?
  private let snapshot: Data?
  init(_ synthetic: Raster) { raster = synthetic; file = nil; snapshot = nil }
  init(files: [URL]) throws {
    guard files.count == 1, files[0].pathExtension.lowercased() == "png" else { throw StrictPNG.bad }
    let bytes = try StrictPNG.read(files[0])
    raster = try StrictPNG.decode(bytes)
    snapshot = bytes
    file = files[0]
  }
  func check() throws {
    if let file, try StrictPNG.read(file) != snapshot { throw Issue("原图已变化，请重新选择。") }
  }
}

final class EvidenceSession {
  private(set) var input: EvidenceInput?
  private(set) var boxes = [Box]()
  private(set) var choice = DisclosureChoice()
  private(set) var preview: EvidenceResult?
  private(set) var approved = false
  private(set) var revision = UUID()
  let feedback = SessionFeedback(fragments:true)
  private var exported: (digest:String, saved:URL?, clipboard:(NSPasteboard,Int)?)?
  var canList: Bool { exported != nil && approved }
  static let hidden = ["联系人姓名","联系方式","客户编号","文件路径","账号信息"]
  static let kept = ["所选片段","报错信息","流程状态","对话片段"]
  static let reasons = ["不写理由","仅提供排障所需内容","减少个人信息披露"]
  func checklist(_ id: UUID, categories: Set<Int>, kept: Int, reason: Int) throws -> String {
    let r = try checked(id)
    guard let exported, r.digest == exported.digest, categories.allSatisfy(Self.hidden.indices.contains),
      Self.kept.indices.contains(kept), Self.reasons.indices.contains(reason) else { throw Issue("请先保存或复制图片。") }
    if let (board,count) = exported.clipboard, board.changeCount != count {
      self.exported = nil
      throw Issue("剪贴板已变化。请先重新保存或复制图片。")
    }
    if let file = exported.saved {
      guard let bytes = try? StrictPNG.read(file), bytes == r.png else {
        invalidate()
        throw Issue("副本已变更，请重新核对。")
      }
    }
    let names = categories.sorted().map { Self.hidden[$0] }.joined(separator:"、")
    let label = r.choice.category == 0 ? Self.kept[kept] : DisclosureChoice.categories[r.choice.category]
    if AppLanguage.isEnglish {
      let hidden = categories.sorted().map { T(Self.hidden[$0]) }.joined(separator: ", ")
      var lines = ["Kept: " + T(label) + ".", hidden.isEmpty ? "Hidden: all other areas." : "Hidden: all other areas, including " + hidden + "."]
      if reason > 0 { lines.append("Reason: " + T(Self.reasons[reason]) + ".") }
      return lines.joined(separator:"\n")
    }
    var lines = ["已保留：" + label + "。", names.isEmpty ? "已隐藏：其余区域。" : "已隐藏：其余区域，包括" + names + "。"]
    if reason > 0 { lines.append("原因：" + Self.reasons[reason] + "。") }
    return lines.joined(separator:"\n")
  }
  func copyList(_ id: UUID, categories:Set<Int>, kept:Int, reason:Int, preview:String, board:NSPasteboard) throws {
    let current = try checklist(id,categories:categories,kept:kept,reason:reason)
    guard current == preview else { throw StrictPNG.bad }
    let item = NSPasteboardItem()
    guard item.setString(current,forType:.string), item.setString("",forType:.init("org.nspasteboard.ConcealedType")) else { throw StrictPNG.bad }
    board.prepareForNewContents(with:[.currentHostOnly])
    guard board.writeObjects([item]) else { throw Issue("未复制。") }
    if exported?.clipboard != nil { exported = nil }
  }
  func invalidate() {
    exported = nil
    revision = UUID()
    preview = nil
    approved = false
  }
  func replace(_ new: EvidenceInput?) {
    invalidate()
    input = new
    boxes = []
    choice = DisclosureChoice()
  }
  func load(_ files: [URL]) throws {
    replace(nil)
    replace(try EvidenceInput(files:files))
  }
  func select(_ values: [Box]) {
    invalidate()
    boxes = values
  }
  func configure(_ value: DisclosureChoice) {
    invalidate()
    choice = value
  }
  func prepare() throws {
    invalidate()
    guard let input else { throw StrictPNG.bad }
    try input.check()
    let start = feedback.startTime()
    do {
      preview = try EvidenceRenderer.render(input.raster,boxes,choice)
      feedback.completed(start,ready:1,blocked:0)
    } catch {
      feedback.completed(start,ready:0,blocked:1)
      throw error
    }
  }
  func confirm(_ id: UUID) throws {
    guard revision == id, preview != nil, let input else { throw Issue("请重新预览。") }
    do { try input.check() } catch { invalidate(); throw error }
    approved = true
  }
  func checked(_ id: UUID) throws -> EvidenceResult {
    guard id == revision, approved, let preview, let input else { throw Issue("请先核对实际成品。") }
    do { try input.check() } catch { invalidate(); throw error }
    return preview
  }
  func copyPNG(_ id: UUID, board: NSPasteboard) throws {
    exported = nil
    let result = try checked(id)
    let item = NSPasteboardItem()
    guard item.setData(result.png,forType:.png),
      item.setString("",forType:.init("org.nspasteboard.ConcealedType")) else { throw StrictPNG.bad }
    board.prepareForNewContents(with:[.currentHostOnly])
    guard board.writeObjects([item]) else { throw Issue("未复制，请勿直接粘贴。") }
    exported = (result.digest,nil,(board,board.changeCount))
  }
  func save(_ id: UUID, parent: URL) throws -> URL {
    exported = nil
    let r = try checked(id)
    let fm = FileManager.default
    guard parent.isFileURL, try parent.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else { throw StrictPNG.bad }
    let suffix = String(UUID().uuidString.prefix(8))
    let dir = parent.appendingPathComponent(".partif-" + suffix)
    let dest = parent.appendingPathComponent("Partif-" + suffix)
    let files = [("evidence.png",r.png)]
    try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    do {
      for (name,bytes) in files {
        let next = dir.appendingPathComponent(name)
        try bytes.write(to:next,options:.withoutOverwriting)
        guard try StrictPNG.read(next) == bytes else { throw StrictPNG.bad }
      }
      guard Set(try fm.contentsOfDirectory(atPath:dir.path)) == Set(files.map{$0.0}) else { throw StrictPNG.bad }
      _ = try checked(id)
      guard renamex_np(dir.path,dest.path,UInt32(RENAME_EXCL)) == 0 else { throw StrictPNG.bad }
      exported = (r.digest,dest.appendingPathComponent("evidence.png"),nil)
      return dest
    } catch {
      try fm.removeItem(at:dir)
      throw error
    }
  }
}
