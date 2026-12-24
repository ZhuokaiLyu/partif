import Foundation
import Vision

enum Kind: String, CaseIterable {
  case phone = "电话"
  case mail = "邮箱"
  case numbers = "证件及长号码"
  case field = "姓名与地址标签"
  case credential = "账号与密钥"
  case ip = "IPv4"
  case face = "人脸"
  case code = "二维码及条码"
  case word = "自定义词"
  case layout = "固定位置"
  // Narrower selectors for explicit agent tasks. The original general rule
  // remains unchanged for the default and manual workflows.
  case name = "姓名"
  case address = "地址"
  case path = "路径"
  case quote = "引用昵称"
}

struct LayoutMask {
  let size: CGSize
  let boxes: [Box]
  func mapped(to other: CGSize) throws -> [Box] {
    // Do not stretch templates to fit different forms or orientations.
    guard size == other else { throw Issue("模板尺寸不符") }
    return boxes
  }
}

struct Policy {
  var kinds = Set(Kind.allCases.prefix(8))
  var words: [String] = []
  var layout: LayoutMask?
  var batchFinish: Finish = .solid
  var empty: Bool { kinds.isEmpty && words.isEmpty && layout == nil }
  static func normalized(_ s: String) -> String {
    s.precomposedStringWithCompatibilityMapping.lowercased()
      .replacingOccurrences(of: #"[‐‑‒–—−]"#, with: "-", options: .regularExpression)
      .filter { !$0.isWhitespace && $0 != "\u{200b}" && $0 != "\u{feff}" }
  }
  static func parse(_ input: String) throws -> [String] {
    let list = Set(
      input.components(separatedBy: CharacterSet(charactersIn: ",，;；\r\n"))
        .map(normalized).filter { !$0.isEmpty })
    guard list.count <= 500, list.allSatisfy({ $0.count <= 150 }) else {
      throw Issue("最多 500 个词，每个不超过 150 个字符。")
    }
    return list.sorted()
  }
  static let nameLabel =
    #"(?:姓名|收件人|寄件人|收货人|联系人|签收人|经办人|申请人|收信人|收货方|受益人|入住人(?!数)|住客姓名|预订人|取件人|寄件方|乘客姓名|旅客姓名|(?:^|[^a-z])(?:full[. ]?name|name|attn|recipient|contact)[:=])"#
  static let addressLabel = #"(?:地址|住址|address[:=])"#
  static let phoneLabel =
    #"(?:电话|手机(?:号(?:码)?)?|座机|热线|联系号码|联系方式|(?:备用|备选|其他)(?:联系|号码)|紧急联络|tel[:=]|phone[:=]|mobile[:=])"#
  // A room number can survive after an address label has been covered.
  // Match structural fragments even in the flattened copy, without a label.
  static let unitNumber =
    #"^(?:[\p{Han}a-z0-9]{1,15}(?:幢|栋|座|楼|单元|大厦|公寓)|(?:房间号?|房号|门牌号?)[:=]?|room[:#]?|apt\.?|suite|unit)[-#]?[a-z]?\d{1,6}(?:(?:f|层|楼)?[-#]?\d{1,5})?(?:室|号|房|[a-z])?$"#
  static let expressions: [(Kind, NSRegularExpression)] =
    [
      (Kind.numbers, #"(?:\d[-.]?){12,}|\b[a-z]{1,2}\d{7,9}\b|\d{3}-\d\d-\d{4}"#),
      (
        Kind.phone,
        #"(?:\+?86[-.]?)?1[3-9](?:[-.]?\d){9}|(?<!\d)0\d{9,11}(?!\d)|(?:\+?\d{1,3}[-.]?)?\(?\d{3,4}(?:\)[-.]?|[-.])\d{3,4}[-.]?\d{4}|\+\d(?:[-.]?\d){7,14}|(?<!\d)(?:400|800)[-.]?\d{3}[-.]?\d{4}(?!\d)"#
      ),
      (Kind.mail, #"[^\s@]+@[^@\s]+\.[a-z]{2,}"#),
      (
        Kind.field,
        #"\#(nameLabel)|\#(addressLabel)|身份证|护照号|联系电话|手机号|银行卡|开户行|车牌|出生日期|学号|病历号|fullname:|address:|passport:|dob:"#
      ),
      (
        Kind.credential,
        #"密码|口令|微信号|账号|帐号|帐户|账户|密钥|验证码|password[:=]|passcode[:=]|token[:=]|secret[:=]|bearer[a-z0-9._-]{6}|api[_-]?key[:=]|sk-[a-z0-9_-]{8}|gh[pousr]_[a-z0-9]{10}|github_pat_|akia[a-z0-9]{16}|eyj[a-z0-9_-]{8,}\."#
      ),
      // Opt-in. A Windows drive or a home-directory root is evidence even
      // when Vision misreads a later separator. Never infer from a filename alone.
      // Vision may drop the U after a leading slash. Require an account
      // component and another path segment before accepting this variant.
      // Vision can read the initial slash as a letter. Require a known
      // root at the start of a row and two more segments in that case.
      (Kind.path, #"(?:文件)?路径|(?:^|[:=])path[:=]|/(?:users|home|opt|var|tmp|private|etc)/|^[li1|](?:opt|users|home|var|tmp|private|etc)/[^/]{1,64}/[^/]|^/sers/[^/]{1,64}/[^/]|~/|(?<![a-z])[a-z]:[\\/]"#),
      (Kind.name, nameLabel),
      (Kind.address, addressLabel),
      (Kind.ip, #"(?:\d{1,3}\.){3}\d{1,3}"#),
    ].map { ($0.0, try! NSRegularExpression(pattern: $0.1)) } as [(Kind, NSRegularExpression)]

  func reason(_ input: String) -> Kind? {
    reasons(input).first
  }
  func reasons(_ input: String) -> [Kind] {
    let s = Self.normalized(input)
    var matches: [Kind] = words.contains(where: { s.contains($0) }) ? [.word] : []
    for (kind, rx) in Self.expressions where kinds.contains(kind) {
      if rx.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil {
        matches.append(kind)
      }
    }
    return matches
  }
}

struct Hit {
  let box: Box
  let kind: Kind
  var also = [Kind]()
  // Only for human review of repeated notification rows. Never used for export.
  var noticeGroup = false
  var repeatedName = false
  var smallSenderRisk = false
  var touchesRow = false
  var suggestion: Box?
  var categories: [Kind] { [kind] + also }
}

struct ScanConcern: LocalizedError {
  let kind: Kind
  var errorDescription: String? { "\(kind.rawValue)疑似断行或缺值，请对照原件手动框选" }
}

// Ephemeral hints to reject row swaps. Neither text nor layout hints go
// into the agent receipt. A matching prefix never authorizes disclosure.
struct LayoutMark {
  let box: Box
  let prefix: Int?
  let delimited: Bool
  init(_ box: Box, text: String?) {
    self.box = box
    let normalized = (text ?? "").precomposedStringWithCompatibilityMapping.lowercased()
      .trimmingCharacters(in:.whitespacesAndNewlines)
    let token = normalized.prefix { $0.isLetter || $0.isNumber }
    // Prefer a short delimited label. When Vision joins label and value,
    // only compare the beginning. Shared prefixes can't prove equivalence.
    delimited = token.count < normalized.count && token.count <= 8 && token.allSatisfy(\.isLetter)
    let n = delimited ? token.count : 2
    prefix = token.count >= 2 ? token.prefix(n).hashValue : nil
  }

  enum Agreement { case matching, uncertain, conflict }
  static func compare(_ source:[LayoutMark], _ target:[LayoutMark], in box:Box,
                      dx:Int = 0, dy:Int = 0) -> Agreement {
    func marks(_ list:[LayoutMark], _ x:Int, _ y:Int) -> [LayoutMark] {
      let region = box.rect.offsetBy(dx:-CGFloat(x),dy:-CGFloat(y))
      return list.filter { region.intersects($0.box.rect) }.sorted { a,b in
        let p = a.box, q = b.box
        return (p.y0,p.x0,p.y1,p.x1) < (q.y0,q.x0,q.y1,q.x1)
      }
    }
    let old = marks(source,dx,dy), new = marks(target,0,0)
    guard old.count == new.count else { return .conflict }
    var certain = !old.isEmpty
    for (a,b) in zip(old,new) {
      let p = a.box, q = b.box
      guard box.rect.contains(p.rect.offsetBy(dx:CGFloat(dx),dy:CGFloat(dy))),
        box.rect.contains(q.rect), abs(p.x0+dx-q.x0) <= 8,
        abs(p.y0+dy-q.y0) <= 8, abs(p.y1+dy-q.y1) <= 8 else { return .conflict }
      if let left = a.prefix, let right = b.prefix {
        if left != right {
          // A value may vary. A moved prefix or a different label is stronger evidence.
          if a.delimited || b.delimited || target.contains(where: { $0.prefix == left }) {
            return .conflict
          }
          certain = false
        }
      } else { certain = false }
    }
    return certain ? .matching : .uncertain
  }
}

// Parse normalized, adjacent values only. A match is evidence of readable
// syntax. It cannot establish who owns a bill or which transaction it is for.
enum FieldValue {
  static func valid(_ label: String, suffix: String, isolated: Bool) -> Bool {
    let pattern: String
    switch label {
    case "错误码", "错误代码", "发票号":
      if isolated {
        pattern = label == "发票号"
          ? #"^[:=#]?(?:[a-z]{1,8}[-_]?[0-9]{2,8}|[0-9]{8,9}|[0-9]{20})"#
          : #"^[:=#]?[a-z]{0,8}[-_]?[0-9]{2,6}"#
      } else {
        pattern = #"^[:=#]?[a-z]{0,10}[-_]?[0-9][a-z0-9_-]{1,31}"#
      }
    case "金额":
      pattern = #"^[:=]?(?:rmb|cny|usd|[¥$€])?[+-]?[0-9]{1,9}(?:\.[0-9]{1,2})?元?"#
    case "日期":
      let year = isolated ? #"[0-9]{4}[-./年]"# : #"(?:[0-9]{4}[-./年])?"#
      pattern = "^[:=]?" + year + #"[0-9]{1,2}[-./月][0-9]{1,2}日?"#
    default: return !isolated && suffix.contains { $0.isLetter || $0.isNumber }
    }
    let end = isolated ? "$" : #"(?![a-z0-9_@.,:/%-])"#
    guard let range = suffix.range(of:pattern + end, options:.regularExpression) else { return false }
    if label != "日期" { return true }
    var parts = suffix[range].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    if parts.count == 2 { parts.insert(2000, at:0) }
    guard parts.count == 3, parts[0] > 0 else { return false }
    let date = DateComponents(year:parts[0], month:parts[1], day:parts[2])
    return date.isValidDate(in:Calendar(identifier:.gregorian))
  }
}

struct KeepProof {
  private var pending = [(String, Box)]()
  var boxes: [Box] { pending.map { $0.1 } }
  var complete: Bool { pending.isEmpty }
  // Large opaque bars can suppress an unrelated line in full-page OCR.
  // Only retry one well-formed English error row, at its original coordinates.
  // Require unchanged pixels including its border AND an exact OCR match.
  mutating func retryErrorRow(original: Raster, copy: Raster) throws {
    guard pending.count == 1, let (line, box) = pending.first,
      line.hasPrefix("errorcode"),
      FieldValue.valid("错误码", suffix:String(line.dropFirst(9)), isolated:true),
      original.size == copy.size, box.rect.width <= 1800, box.rect.height <= 200 else { return }
    let area = box.rect.insetBy(dx:-16, dy:-16).intersection(CGRect(origin:.zero,size:copy.size))
    guard !area.isEmpty else { return }
    let x = Int(area.minX), y = Int(area.minY), w = Int(area.width), h = Int(area.height)
    var rgb = Data(capacity:w*h*3)
    for row in y..<(y+h) {
      let start = 3 * (row * copy.width + x)
      let range = start..<(start + 3*w)
      guard original.rgb[range] == copy.rgb[range] else { return }
      rgb.append(copy.rgb[range])
    }
    try Scanner.retryRows(Raster(width:w,height:h,rgb:rgb)) { text, found in
      observe(text,Box(x0:found.x0+x,y0:found.y0+y,x1:found.x1+x,y1:found.y1+y))
    }
  }
  mutating func require(_ line: String, _ box: Box) {
    if pending.last?.1 != box { pending.append((line, box)) }
  }
  mutating func observe(_ line: String, _ box: Box) {
    let center = CGPoint(x: box.rect.midX, y: box.rect.midY)
    if let i = pending.firstIndex(where: { $0.0 == line && $0.1.rect.contains(center) }) {
      pending.remove(at: i)
    }
  }
}

// Owned by a single document scan. Never used for automatic placement,
// persisted in a receipt or passed to another item in the batch.
final class PriorHeaders {
  private var previous = Set<String>()
  func include(_ current: Set<String>) -> Set<String> {
    previous.formUnion(current)
    return previous
  }
}

enum Scanner {
  static func residual(_ raster: Raster, policy: Policy, stop: StopFlag? = nil, masks:[Box] = [], inspectRow: ((String, Box) -> Void)? = nil)
    throws -> [Hit]
  {
    var check = policy
    check.layout = nil
    if check.empty { return [] }
    let hits = try find(raster, policy: check, reviewing: true, stop: stop, masks:masks, inspectRow: inspectRow)
    guard hits.isEmpty, raster.isLong || !check.kinds.subtracting([.face, .code]).isEmpty || !check.words.isEmpty
    else { return hits }
    // Change OCR settings on the flattened copy. This is still Vision, not an
    // independent recognizer or a guarantee of complete detection.
    if !raster.isLong { check.kinds.subtract([.face, .code]) }
    return try find(raster, policy: check, reviewing: true, alternate: true, stop: stop, masks:masks)
  }
  static func region(_ r: CGRect, _ size: CGSize, kind: Kind) -> Box? {
    let rect = CGRect(
      x: r.minX * size.width, y: (1 - r.maxY) * size.height,
      width: r.width * size.width, height: r.height * size.height)
    let extra: CGFloat
    switch kind {
    case .face: extra = max(rect.width, rect.height) * 0.40
    case .code: extra = max(rect.width, rect.height) * 0.15
    default: extra = rect.height * 0.16
    }
    return Box.make(
      rect.origin, CGPoint(x: rect.maxX, y: rect.maxY), size: size,
      reveal: false, margin: max(Box.padding, Int(ceil(extra))))
  }
  private static func configure(_ ocr: VNRecognizeTextRequest, alternate: Bool) throws {
    ocr.recognitionLevel = .accurate
    ocr.usesLanguageCorrection = alternate
    if alternate { ocr.minimumTextHeight = 0.005 }
    let supported = try ocr.supportedRecognitionLanguages()
    let want = ["zh-Hans", "en-US", "zh-Hant"].filter { supported.contains($0) }
    if !want.isEmpty { ocr.recognitionLanguages = want }
  }
  private static func grouped(_ observations: [VNRecognizedTextObservation])
    -> [[(CGRect, VNRecognizedText)]]
  {
    // Group adjacent fragments on one baseline. For labelled fields also cover a
    // separate value column to the right. Never persist OCR text or barcode payloads.
    let lines = observations.compactMap { obs -> (CGRect, VNRecognizedText)? in
      guard let s = obs.topCandidates(1).first else { return nil }
      return (obs.boundingBox, s)
    }.sorted { $0.0.midY > $1.0.midY }
    var rows = [[(CGRect, VNRecognizedText)]]()
    for pair in lines {
      if let last = rows.last?.first?.0,
        abs(pair.0.midY - last.midY) < 0.45 * min(last.height, pair.0.height)
      {
        rows[rows.count - 1].append(pair)
      } else {
        rows.append([pair])
      }
    }
    return rows.map { $0.sorted { $0.0.minX < $1.0.minX } }
  }
  private static func rawBox(_ r: CGRect, _ size: CGSize) -> Box? {
    Box.make(
      CGPoint(x: r.minX * size.width, y: (1 - r.maxY) * size.height),
      CGPoint(x: r.maxX * size.width, y: (1 - r.minY) * size.height),
      size: size, reveal: false, margin: 0)
  }

  // Only collect evidence for keep constraints. Never discard a hit or replace
  // the mandatory residual scans. Bound peak memory on high-resolution pages.
  static func retryRows(_ raster: Raster, observe: (String, Box) -> Void) throws {
    let w = raster.width * 2, h = raster.height * 2
    guard w <= 8192, h <= 8192, w * h <= 12_000_000,
      let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          | CGBitmapInfo.byteOrder32Big.rawValue)
    else { return }
    ctx.interpolationQuality = .high
    ctx.draw(raster.cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
    guard let image = ctx.makeImage() else { return }
    let request = VNRecognizeTextRequest()
    try configure(request, alternate: false)
    try VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
    for parts in grouped(request.results ?? []) {
      let bounds = parts.reduce(CGRect.null) { $0.union($1.0) }
      if let row = rawBox(bounds, raster.size) {
        observe(Policy.normalized(parts.map { $0.1.string }.joined()), row)
      }
    }
  }

  // Deliberately narrow grammar. Without an explicit keep request retain
  // only the original 金额…电话 exception. Never decide by character count.
  private static func splitField(
    _ parts: [(CGRect, VNRecognizedText)], _ line: String, _ row: Box, _ bounds: CGRect,
    _ raster: Raster, _ kind: Kind, _ policy: Policy, _ keep: [String]
  ) -> (prefix: String, visible: Box, hidden: Box)? {
    let tagText: String, pattern: String
    switch kind {
    case .phone: (tagText, pattern) = ("电话", #"1[3-9][0-9]{9}"#)
    case .name: (tagText, pattern) = ("姓名", #"\p{Han}{2,5}"#)
    case .mail: (tagText, pattern) = ("邮箱", #"[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}"#)
    case .credential: (tagText, pattern) = ("账号", #"[a-z0-9][a-z0-9_.-]{2,40}"#)
    default: return nil
    }
    guard let label = line.range(of: tagText),
      String(line[label.upperBound...]).range(of: "^[:=]?" + pattern + "$",
        options: .regularExpression) != nil,
      let full = region(bounds, raster.size, kind: kind)
    else { return nil }
    let prefix = String(line[..<label.lowerBound])
    let allowed = #"^(?:(?:金额|合计金额|合计|总计|单价)[:=]?[¥￥]?[0-9]{1,8}(?:[.][0-9]{1,2})?元|日期[:=]?20\d\d[-./]\d\d?[-./]\d\d?|订单号[:=]?[a-z]?\d{4,9}|错误(?:代)?码[:=]?[a-z]{0,3}\d{3,6}|版本[:=]?v?\d{1,3}(?:\.\d{1,3}){1,2})$"#
    guard prefix.range(of: allowed, options: .regularExpression) != nil,
      policy.reasons(prefix).isEmpty,
      (policy.kinds == [.phone] && prefix.hasPrefix("金额"))
        || keep.contains(where: { prefix.hasPrefix(Policy.normalized($0)) })
    else { return nil }
    for (_, candidate) in parts {
      guard let range = candidate.string.range(of: tagText),
        let rect = try? candidate.boundingBox(for: range),
        // Character boxes are local to the full-width strip. Only their x
        // coordinates are needed; take y from the mapped row.
        let tag = rawBox(CGRect(x: rect.boundingBox.minX, y: bounds.minY,
          width: rect.boundingBox.width, height: bounds.height), raster.size)
      else { continue }
      let margin = max(Box.padding, Int(ceil(bounds.height * raster.size.height * 0.16)))
      let radius = max(3, (row.y1 - row.y0) / 2)
      let lo = max(row.x0 + margin + 2, tag.x0 - radius)
      let hi = min(row.x1 - 1, tag.x0 + radius)
      guard lo <= hi, tag.x1 < row.x1 else { return nil }
      func blank(_ x: Int) -> Bool {
        for y in row.y0..<row.y1 {
          let i = (y * raster.width + x) * 3
          if min(raster.rgb[i], raster.rgb[i + 1], raster.rgb[i + 2]) < 245 { return false }
        }
        return true
      }
      guard let edge = (lo...hi).first(where: { !blank($0) && (($0 - margin - 2)..<$0).allSatisfy(blank) })
      else { return nil }
      let cut = edge - margin
      guard cut > row.x0, cut < full.x1 else { return nil }
      return (prefix,
        Box(x0: row.x0, y0: row.y0, x1: cut, y1: row.y1),
        Box(x0: cut, y0: full.y0, x1: full.x1, y1: full.y1))
    }
    return nil
  }

  private static func layoutMarks(_ data:Readout, size:CGSize) -> [LayoutMark]? {
    let total = data.rows.reduce(data.marks.count) { $0 + $1.count }
    guard total <= 512 else { return nil }
    var marks = [LayoutMark]()
    for row in data.rows {
      for (rect, text) in row {
        if let b = rawBox(rect,size) { marks.append(LayoutMark(b,text:text.string)) }
      }
    }
    for (rect, _) in data.marks {
      if let b = rawBox(rect,size) { marks.append(LayoutMark(b,text:nil)) }
    }
    return marks.count == total ? marks : nil
  }

  static func templateMarks(_ raster:Raster, policy:Policy, flag:StopFlag) throws -> [LayoutMark] {
    let data = try observe(raster,policy:policy,alternate:false,text:true,stop:flag)
    guard let marks = layoutMarks(data,size:raster.size) else {
      throw Issue("参考页内容过多，无法核对位置")
    }
    return marks
  }

  static func find(
    _ raster: Raster, policy: Policy, reviewing: Bool = false, alternate: Bool = false,
    protectPrefix: ((String, Box) -> Void)? = nil, keep: [String] = [],
    stop: StopFlag? = nil, onIncomplete: (([Hit]) -> Void)? = nil,
    masks:[Box] = [], priorHeaders: PriorHeaders? = nil, smallRows: (([Box]) -> Void)? = nil,
    inspectRow: ((String, Box) -> Void)? = nil, captureLayout: (([LayoutMark]) -> Void)? = nil,
    collectForRepair: Bool = false
  )
    throws -> [Hit]
  {
    guard !policy.empty else { throw Issue("请至少选择一种识别方式。") }
    let size = raster.size
    var hits = try policy.layout?.mapped(to: size).map { Hit(box: $0, kind: .layout) } ?? []
    let needsText = !policy.kinds.subtracting([.face, .code]).isEmpty
      || !policy.words.isEmpty || inspectRow != nil || (policy.layout != nil && captureLayout != nil)
    let observed = try observe(raster, policy: policy, alternate: alternate, text: needsText, stop: stop)
    func add(_ r: CGRect, _ k: Kind, _ also: [Kind] = []) {
      if let b = region(r, size, kind: k), !hits.contains(where: { $0.box == b }) {
        hits.append(Hit(box: b, kind: k, also: also))
      }
    }
    for (rect, kind) in observed.marks { add(rect, kind) }
    // Join strip results before matching, so a label and its value can be
    // neighbours even when they belong to different strips.
    let sorted = observed.rows
    if let captureLayout, let marks = layoutMarks(observed,size:size) {
      captureLayout(marks)
    }
    let text = sorted.map { Policy.normalized($0.map { $0.1.string }.joined()) }
    let bounds = sorted.map { $0.reduce(CGRect.null) { $0.union($1.0) } }
    let labels = policy.kinds.contains(.field)
    // Sender anchors live on this page only. They are never written to a
    // receipt, file, clipboard, log or cross-document matching database.
    var named = Set<String>()
    let quotes = policy.kinds.contains(.quote)
    if labels || policy.kinds.contains(.name) || quotes {
      for line in text where line.hasPrefix("姓名") {
        if let value = line.range(of: #"(?<=^姓名)[:=]?\p{Han}{2,4}$"#, options: .regularExpression) {
          named.insert(String(line[value].filter { $0 != ":" && $0 != "=" }))
        }
      }
    }
    let senderTask = quotes || policy.kinds.contains(.name) || labels
    let shortRows = senderTask && raster.isLong ? Dictionary(grouping:
      text.filter { (2...16).contains($0.count) }, by: { $0 }).mapValues(\.count) : [:]
    let files = quotes
      ? attachments(text, bounds:bounds, size:size, named:named, masks:reviewing ? masks : [])
      : AttachmentRows()
    var anchorCount = 0
    if quotes && raster.isLong && sorted.count <= 2048 {
      for j in text.indices where !files.publicRows.contains(j) && !files.privateRows.contains(j)
        && !publicHeading(text[j]) && senderPrefix(text[j],named:named,explicit:true) != nil {
        anchorCount += 1
        if anchorCount == 3 { break }
      }
    }
    // Do not apply notification exceptions on a page with speaker cues.
    let noticeCandidates = quotes && raster.isLong && text.count <= 2048
      ? noticeRows(text, bounds:bounds, size:size) : []
    let notices = anchorCount == 0 && named.isEmpty ? noticeCandidates : []
    // A name seen as a speaker anywhere on this page must remain an individual decision.
    let speakerTokens = reviewing && !noticeCandidates.isEmpty ? Set(text.compactMap {
      senderPrefix($0, named:named, explicit:true)?.trimmingCharacters(
        in: CharacterSet(charactersIn:"@「」『』:;"))
    }) : Set<String>()
    var replies = [Int:Box]()
    var ambiguousCards = [Box]()
    if quotes && !reviewing && raster.isLong && sorted.count <= 2048 {
      let masks = try replyMasks(raster,text:text,bounds:bounds,named:named,stop:stop)
      replies = masks.rows
      ambiguousCards = masks.inspect
      for mask in masks.extra { hits.append(Hit(box:mask,kind:.quote,repeatedName:true)) }
    }
    var smallUncertain = [Int]()
    var hints = [Box]()
    var held: ScanConcern?
    var continuation = [Int: Kind]()
    func near(_ i: Int) -> Bool {
      guard i + 1 < bounds.count else { return false }
      let a = bounds[i]
      let b = bounds[i + 1]
      return a.midY - b.midY <= 4.5 * max(a.height, b.height) && abs(a.minX - b.minX) < 0.30
    }
    func has(_ line: String, _ pattern: String) -> Bool {
      line.range(of: pattern, options: .regularExpression) != nil
    }
    for i in sorted.indices {
      let line = text[i]
      let box = bounds[i]
      var reasons = policy.reasons(line)
      func doubt(_ kind: Kind) throws {
        // An explicit quote task is always held back, even with zero sender
        // hits. Preserve ambiguous rows and continue collecting other authors
        // instead of losing the rest of the draft at a mail-like @mention.
        if !reviewing && !quotes {
          // A blocked desktop picture can still use later, unambiguous
          // locations for manual repair. Never mask a doubtful row by guess.
          if collectForRepair, !raster.isLong, keep.isEmpty, onIncomplete != nil {
            if held == nil { held = ScanConcern(kind:kind) }
            if hints.count < 512, let row = rawBox(box, size) { hints.append(row) }
            return
          }
          onIncomplete?(hits)
          throw ScanConcern(kind: kind)
        }
        // Mark unresolved labels too, but finish checking all other rows.
        add(box, kind)
      }
      func mark(_ k: Kind) { if !reasons.contains(k) { reasons.append(k) } }
      let hasField = !reasons.isEmpty
      // A repeated message is not by itself a sender. A bare nickname
      // typically sits above a nearby, left-aligned line of quoted text.
      let follows = i+1 < bounds.count && box.midY-bounds[i+1].midY < 2.0*min(box.height,bounds[i+1].height)
        && abs(box.minX-bounds[i+1].minX)*raster.size.width < box.height*raster.size.height
      let repeatRow = shortRows[line,default:0] >= 2 && follows
      var sender = senderTask ? senderPrefix(line, named:named, explicit:quotes, repeated:repeatRow) : nil
      if quotes, sender == nil, follows, raster.isLong, (2...12).contains(line.count),
        line.range(of:#"^[|丨]?[\p{L}\p{N}_.-]+$"#,options:.regularExpression) != nil,
        !nonSenders.contains(line), !line.hasPrefix("姓名"),
        !hasField && !line.contains("邮箱") && !line.contains("电话") {
        // A separate author is often just above the quoted message. Do
        // not promote a line in the middle of a continuous paragraph.
        let separate = i == 0 || bounds[i-1].midY-box.midY > 2.6*box.height
        if separate { sender = line }
      }
      // Whitespace can separate an @mention from the message. Keep the
      // normalized policy independent of it. Refine only CJK @mentions.
      if sender == line, line.first == "@" {
        let words = sorted[i].map { $0.1.string }.joined(separator:" ").split { $0.isWhitespace }
        if words.count > 1, let first = words.first {
          let name = Policy.normalized(String(first))
          if name.range(of:#"^@\p{Han}{2,6}$"#,options:.regularExpression) != nil {
            sender = name
          }
        }
      }
      if quotes, !hasField, !named.contains(line) {
        if files.publicRows.contains(i) || notices.contains(i) {
          sender = nil
          replies.removeValue(forKey:i)
        } else if files.privateRows.contains(i) {
          // An unrecognised attachment name can itself identify someone.
          // Don't mistake the field label for the entire sender.
          sender = line
          replies.removeValue(forKey:i)
        } else if sender == nil, anchorCount >= 2, i > 0, follows,
          possibleStandalone(line, previous:bounds[i-1], row:box, next:bounds[i+1], size:size) {
          sender = line
        }
      }
      // A guessed split must never shorten an already recognised name.
      if !reviewing, sender == nil, !hasField, anchorCount >= 3, i > 0,
        permitsInlineGuess(line),
        replies[i] == nil, !files.publicRows.contains(i), !files.privateRows.contains(i),
        !follows || line.count >= 8, let parent = rawBox(bounds[i-1],size),
        let row = rawBox(box,size), let split = plainSplit(raster,parent:parent,row:row) {
        replies[i] = split
      }
      if reviewing, quotes, !hasField, !named.contains(line), !masks.isEmpty,
        let raw = rawBox(box,size), coveredMarker(line, row:raw, masks:masks) {
        sender = nil
      }
      if quotes, !reviewing, !hasField, publicHeading(line), !named.contains(line) {
        sender = nil
      }
      if senderTask, raster.isLong, !reviewing {
        // A compressed @ can turn into an arbitrary glyph. Look at the
        // line's position as well as its OCR, without masking body text.
        let marked = box.height * size.height <= 22 && (2...8).contains(line.count)
          && !line.contains(":") && (follows || line.first.map { "@「®◎".contains($0) } == true)
        let paired = !hasField && i > 0 && possibleSmallReply(
          line, box: box, previous: bounds[i-1], size: size)
        // A compressed closing quote, colon or dash can disappear. If
        // the boundary is unclear, show the row for manual review only.
        let unresolved = anchorCount >= 3 && sender == nil && replies[i] == nil &&
          i > 0 && !follows && unresolvedCaption(line,previous:bounds[i-1],row:box,size:size)
        if (marked || paired || unresolved) && !files.publicRows.contains(i) {
          smallUncertain.append(i)
          if smallRows != nil, sender == nil, !hasField, hints.count < 512,
            let row = rawBox(box, size) { hints.append(row) }
        }
      }
      if replies[i] != nil && !hasField { sender = sender ?? line }
      if sender != nil { mark(quotes ? .quote : labels ? .field : .name) }
      if let k = continuation[i] { mark(k) }
      let next = near(i) ? text[i + 1] : ""
      if reasons.contains(.path) {
        // Incomplete roots, dangling labels and apparent wrapped tails cannot
        // be confirmed as covered. A second absolute path is a distinct row.
        if has(line, #"(?:路径|path)[:=]*$|[\\/]$"#)
          || (!next.isEmpty && !policy.reasons(next).contains(.path)
            && has(next, #"^(?:[./\\~]|[^:=]{1,96}[\\/]|[a-z0-9_-]+\.[a-z]{2,6}$)"#))
        {
          try doubt(.path)
          continue
        }
      }
      // Do not count an empty label as a protected value. A free-form
      // identifier/secret can span several rows or a page boundary. Its end
      // cannot safely be inferred from the appearance of the next token.
      if policy.kinds.contains(.credential),
        has(line, #"(?:密码|口令|微信号|帐户|账户|帐号|账号|密钥|验证码|password|passcode|token|secret|bearer|api[_-]?key)(?:\(必填\)|\*)?[:=]*$"#)
      {
        try doubt(.credential)
        continue
      }
      if labels || policy.kinds.contains(.numbers),
        has(line, #"(?:身份证(?:号码?)?|护照号?|银行卡号?|开户行|车牌号?|出生日期|学号|病历号|passport|dob)[:=]*$"#)
      {
        try doubt(labels ? .field : .numbers)
        continue
      }
      if policy.kinds.contains(.mail) && !(quotes && sender != nil && line.first == "@"
        && !line.dropFirst().contains("@") && !line.contains(".") && !line.contains("邮箱")) {
        let emailLabel = has(line, #"(?:邮箱|邮件地址|电子邮件|e-?mail)[:=]"#)
        if has(line, #"(?:邮箱|邮件地址|电子邮件|e-?mail)[:=]*$|@$|^@"#)
          || ((line.contains("@") || emailLabel) && !reasons.contains(.mail))
        {
          try doubt(.mail)
          continue
        }
      }
      if labels || policy.kinds.contains(.name) {
        if has(line, Policy.nameLabel + #"(?:\(?(?:必填|选填|required)\)?|\*)?[:=]*$"#) {
          guard has(next, #"^(?:\p{Han}{2,6}|[a-z][a-z.'-]{1,50})$"#),
            !has(next, #"^(?:姓名|电话|地址|日期|金额|部门|谢谢|备注|编号|签收人|经办人|联系人|收件人)"#)
          else {
            try doubt(.name)
            continue
          }
          continuation[i + 1] = labels ? .field : .name
        }
      }
      if labels || policy.kinds.contains(.address) {
        let k: Kind = labels ? .field : .address
        if has(line, Policy.unitNumber) { mark(k) }
        if has(line, #"^(?:房间号?|房号|门牌号?|room|apt\.?|suite|unit)[:=#]?$"#) {
          guard has(next, #"^[a-z0-9][-a-z0-9#]{0,12}(?:室|号|房)?$"#) else {
            try doubt(.address)
            continue
          }
          mark(k)
          continuation[i + 1] = k
        }
        if has(line, Policy.addressLabel)
          || continuation[i] == k && has(line, #"楼|街|路|巷|室|区|层|号|市|镇|村|栋|座|单元|省"#)
        {
          if has(next, Policy.unitNumber)
            || has(next, #"^(?:[a-z0-9]{1,3}[-#])?\d{2,5}(?:室|号|房)?$"#)
            || has(
              next,
              #"^(?:楼层|门牌|单元|房号|房间|栋号|街道|apt|suite|unit)|^[^:=]{0,24}(?:号楼|单元|街道|小区|大厦|[0-9一二三四五六七八九十]+[号层室楼栋座]|[市区路巷镇村])"#
            )
          {
            continuation[i + 1] = k
          } else if has(line, Policy.addressLabel + #"[:=]*$"#) {
            try doubt(.address)
            continue
          }
        }
      }
      if policy.kinds.contains(.phone) {
        // An extension remains sensitive after the main phone is gone.
        let ext = #"^(?:分机(?:号码?)?|转接号?|ext\.?|extension)[:=#-]?"#
        if has(line, ext + #"[0-9]{1,8}$"#) {
          mark(.phone)
        } else if has(line, ext + "$") {
          guard has(next, #"^[0-9]{1,8}$"#) else {
            try doubt(.phone)
            continue
          }
          mark(.phone)
          continuation[i + 1] = .phone
        }
        let labeled = has(line, Policy.phoneLabel)
        let digits =
          labeled
          ? line.replacingOccurrences(
            of: #"(?:转|分机|ext\.?)[:=]?\d{1,6}$"#, with: "", options: .regularExpression
          ).replacingOccurrences(of: "/", with: "") : line
        let tail = String(
          digits.reversed().prefix { $0.isNumber || "+-().".contains($0) }.reversed())
        let count = tail.filter(\.isNumber).count
        let fragment = has(next, #"^[+()0-9.-]{1,8}$"#) && (1...10).contains(count)
        if labeled && (7...15).contains(count) && !fragment { mark(.phone) }
        if has(line, #"^(?:订单号|订单编号|流水号|单号)[:=]?0\d{9,11}$"#) {
          reasons.removeAll { $0 == .phone }
        }
        if !reasons.contains(.phone) && continuation[i] != .phone {
          let plausible = has(tail, #"^(?:1[3-9]|0|\+|\(|400|800)"#)
          if labeled
            || (plausible && (3...10).contains(count) && !has(line, #"金额|日期|订单|编号|流水|总计|合计"#))
          {
            var joined = tail
            var j = i
            while j < i + 3 && near(j) && has(text[j + 1], #"^[+()0-9.-]+(?:转\d+)?$"#) {
              j += 1
              joined += text[j]
              let n = joined.filter(\.isNumber).count
              if policy.reasons(joined).contains(.phone)
                || labeled && (7...15).contains(n)
                  && (!near(j) || !has(text[j + 1], #"^[0-9]{1,6}$"#))
              {
                mark(.phone)
                for part in (i + 1)...j { continuation[part] = .phone }
                break
              }
            }
            if !reasons.contains(.phone) && (labeled || j != i) {
              try doubt(.phone)
              continue
            }
          }
        }
      }
      if (protectPrefix != nil || inspectRow != nil), let row = rawBox(box, size) {
        if let protectPrefix, !reviewing, policy.words.isEmpty, continuation[i] == nil,
          reasons.count == 1, let kind = reasons.first,
          let part = splitField(sorted[i], line, row, box, raster, kind, policy, keep)
        {
          protectPrefix(part.prefix, part.visible)
          hits.append(Hit(box: part.hidden, kind: kind))
          continue
        }
        inspectRow?(line, row)
      }
      guard let reason = reasons.first else { continue }
      if let prefix = sender, !hasField, let row = rawBox(box,size), reasons.count == 1,
        [.name,.quote,.field].contains(reason), continuation[i] == nil {
        let selection = replies[i] ?? senderBox(raster,row:row,prefix:prefix,line:line,
          following:follows ? rawBox(bounds[i+1],size) : nil)
        let notice = reviewing && reason == .quote && noticeCandidates.contains(i)
          && !named.contains(line) && !speakerTokens.contains(line)
          && !text.contains(where: { $0 != line && $0.contains(line) })
        hits.append(Hit(box:selection, kind:reason, noticeGroup:notice, repeatedName:true))
        continue
      }
      let before = hits.count
      add(box, reason, Array(reasons.dropFirst()))
      // One unlabelled match means other mentions can defeat both OCR
      // passes once labels are covered. Require inspection of the draft.
      if hits.count > before && sender != nil { hits[before].repeatedName = true }
      // Distinct columns can share a baseline. A complete email in one
      // column is not permission to discard a distant, unclassified column.
      // Keep the full protection in the draft and request a human split.
      if raster.isLong, !reviewing, hits.count > before, reasons == [.mail],
        sorted[i].count > 1 {
        let parts = sorted[i]
        for j in 1..<parts.count {
          let gap = (parts[j].0.minX - parts[j-1].0.maxX) * size.width
          guard gap > CGFloat(Box.padding * 2) else { continue }
          let left = Policy.normalized(parts[..<j].map { $0.1.string }.joined())
          let right = Policy.normalized(parts[j...].map { $0.1.string }.joined())
          let other = policy.reason(left) == .mail ? right : left
          if (policy.reason(left) == .mail || policy.reason(right) == .mail),
            policy.reason(other) == nil, !["邮箱","邮箱:","电子邮件","邮件地址","email","email:"].contains(other) {
            hits[before].touchesRow = true
            break
          }
        }
      }
    }
    // Only add review evidence. A near match must not silently black out a public status.
    var nameWarnings = [Box]()
    let reviewNames = !reviewing && !quotes && policy.kinds.contains(.name)
      ? (priorHeaders?.include(named) ?? named) : named
    if !reviewing, !quotes, raster.isLong, policy.kinds.contains(.name),
      !reviewNames.isEmpty, !hits.contains(where: \.repeatedName) {
      var retries = 0
      for j in text.indices where nameWarnings.count < 32 {
        let line = text[j], rect = bounds[j]
        guard !line.hasPrefix("姓名"), rect.height * size.height <= 36,
          let row = rawBox(rect, size) else { continue }
        if possibleMention(line, named:reviewNames) {
          nameWarnings.append(row)
        } else if retries < 8, rect.minX >= 0.55,
          listTag(title:"",column:line) != nil {
          // Sometimes only the right-hand number survives the first OCR.
          try stop?.check()
          retries += 1
          if let missing = try missingCaption(raster, row:row, named:reviewNames) {
            nameWarnings.append(missing)
          }
        }
      }
      ambiguousCards += nameWarnings
    }
    // Small, unlabelled lines in a conversation can be OCR mistakes. A
    // clear header alone cannot safely vouch for the rest of such a page.
    if smallRows != nil && !ambiguousCards.isEmpty {
      for card in ambiguousCards where hints.count < 512 {
        if !hints.contains(where:{ $0.rect.intersects(card.rect) }) &&
          !hits.contains(where:{ $0.box.rect.intersects(card.rect) }) {
          hints.append(card)
        }
      }
      hints.sort { $0.y0 < $1.y0 }
    }
    if !hints.isEmpty { smallRows?(hints) }
    if let held {
      try stop?.check()
      onIncomplete?(hits)
      throw held
    }
    if smallUncertain.count >= 2, !hits.contains(where: \.repeatedName),
      let i = hits.firstIndex(where: {
        $0.categories.contains(.name) || (!named.isEmpty && $0.categories.contains(.field))
      }) {
      var numbers = [Int:ListTag]()
      if policy.kinds == [.name], policy.words.isEmpty, !named.isEmpty, sorted.count <= 1024 {
        for j in sorted.indices {
          let parts = sorted[j]
          var column: String?
          if parts.count >= 2, let last = parts.last {
            guard last.0.minX >= 0.55, last.0.minX - parts[parts.count-2].0.maxX >= 0.14
            else { continue }
            column = Policy.normalized(last.1.string)
          }
          numbers[j] = listTag(title:text[j],column:column)
        }
      }
      hits[i].smallSenderRisk = !numberedCaptions(
        smallUncertain, lines: text, boxes: bounds, numbers: numbers, size: size)
    }
    if !nameWarnings.isEmpty, let i = hits.firstIndex(where: { $0.categories.contains(.name) }) {
      hits[i].smallSenderRisk = true
    }
    guard hits.count <= 512 else { throw Issue("单页超过 512 个选区，请分段处理。") }
    if raster.isLong && !reviewing {
      checkNeighbours(raster, rows: bounds.compactMap { rawBox($0, size) }, hits: &hits)
    }
    return hits
  }
}

// Full-width, overlapping input strips. All outgoing rectangles use Vision's
// bottom-left normalized coordinates on the *whole* upright image. Only the
// detector sees crops; pixels for the final copy always come from one Raster.
struct ScanStrip {
  let height: Int
  let start: Int
  let end: Int
  let top: Int
  let bottom: Int
  var single: Bool { top == 0 && bottom == height }

  static func make(_ raster: Raster, alternate: Bool) -> [ScanStrip] {
    let h = raster.height
    let step = raster.isLong ? (alternate ? 1104 : 1408) : h
    let count = (h + step - 1) / step
    // Distribute the tail to avoid tiny final images. The second pass changes
    // its boundaries even when both scans need the same number of strips.
    let inset = alternate && count > 1 ? 128 : 0
    func edge(_ n: Int) -> Int {
      n == 0 ? 0 : n == count ? h : n * h / count - inset
    }
    return (0..<count).map { n in
      let lo = edge(n), hi = edge(n + 1)
      return ScanStrip(height: h, start: lo, end: hi, top: max(0, lo - 240), bottom: min(h, hi + 240))
    }
  }

  func global(_ r: CGRect) -> CGRect {
    if single { return r }
    let scale = CGFloat(bottom - top) / CGFloat(height)
    return CGRect(x: r.minX, y: CGFloat(height - bottom) / CGFloat(height) + r.minY * scale,
      width: r.width, height: r.height * scale)
  }

  func owns(_ r: CGRect) -> Bool {
    let mid = (1 - r.midY) * CGFloat(height)
    // Independent OCR passes can put the same centre just to either side
    // of a boundary. Avoid rejecting it twice; deduplicate after mapping.
    let tolerance = min(4, r.height * CGFloat(height) * 0.2)
    return mid >= CGFloat(start) - tolerance && mid < CGFloat(end) + tolerance
  }
}

extension Raster {
  var isLong: Bool { height >= 2400 && height >= 2 * width }

  // Independent pixel veto for the narrow single-line disclosure presets.
  // Vision can include a small neighbouring ID in the same rectangle on both
  // reads. Reject busy backgrounds, clipped ink and suspect trailing marks.
  // Never grow the proposal to get a better OCR result.
  func isolatedLine(_ b: Box, text: String, idLabel: String?, amountGaps: Int? = nil) -> Box? {
    let w = b.x1-b.x0, h = b.y1-b.y0
    guard w >= 16, h >= 12, h <= 220, w <= 2800,
      b.x0 > 1, b.y0 > 1, b.x1+1 < width, b.y1+1 < height else { return nil }
    return rgb.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) -> Box? in
      let bg = ((b.y0-2)*width + b.x0-2)*3
      var top = h, bottom = -1, left = w, right = -1
      var high = [Int](repeating:h,count:w), low = [Int](repeating:-1,count:w)
      var columnRuns = [Int](repeating:0,count:w+4)
      var faintLeft = w, faintRight = -1, faintTop = h, faintBottom = -1
      for y in -2..<(h+2) {
        var rowRun = 0
        for x in -2..<(w+2) {
          let start = ((y+b.y0)*width + x+b.x0)*3
          let distance = max(abs(Int(bytes[start])-Int(bytes[bg])),
            abs(Int(bytes[start+1])-Int(bytes[bg+1])),abs(Int(bytes[start+2])-Int(bytes[bg+2])))
          // Count contiguous strokes, not isolated JPEG speckles.
          let faint = distance >= 20 && distance < 46
          columnRuns[x+2] = faint ? columnRuns[x+2]+1 : 0
          rowRun = faint ? rowRun+1 : 0
          if columnRuns[x+2] >= 3 || rowRun >= 3 {
            faintLeft = min(faintLeft,x-rowRun+1)
            faintRight = max(faintRight,x)
            faintTop = min(faintTop,y-columnRuns[x+2]+1)
            faintBottom = max(faintBottom,y)
          }
          if distance < 46 { continue }
          guard x >= 1, y >= 1, x < w-1, y < h-1 else { return nil }
          high[x] = min(high[x],y)
          low[x] = max(low[x],y)
          left = min(left,x)
          right = max(right,x)
          top = min(top,y)
          bottom = max(bottom,y)
        }
      }
      let inkHeight = bottom-top+1
      guard inkHeight >= 10, right > left, inkHeight*2 >= h-10 else { return nil }
      // A faint neighbour can fall entirely below the ink threshold. Leave
      // one column/row for antialiasing and reject clusters beyond the edge.
      guard faintLeft >= left-1, faintRight <= right+1, faintTop >= top-1, faintBottom <= bottom+1
      else { return nil }
      if let amountGaps {
        // Vision can concatenate "248" and a separate "83" as "24883"
        // even on readback. An additional word break vetoes this suggestion.
        var gaps = 0, previous = left
        for x in left...right where low[x] >= 0 {
          if (x-previous-1)*40 >= inkHeight*9 {
            gaps += 1
            guard gaps <= amountGaps else { return nil }
          }
          previous = x
        }
      }
      if let idLabel {
        // "Invoice number" and "Error code" need room for one inter-word
        // space plus the gap before the value. Other labels are one word.
        let twoWords = idLabel == "invoicenumber" || idLabel == "errorcode"
        var gaps = 0
        var previous = left
        for x in left...right where low[x] >= 0 {
          // Latin labels lack the taller Han glyphs. Leave room for the
          // side bearings of a narrow 1 in a proportional Latin font.
          if (x-previous-1)*20 >= inkHeight*(twoWords && gaps >= 2 ? 9 : 8) {
            gaps += 1
            if !twoWords && (previous-left)*2 > 9*inkHeight { return nil }
            guard gaps <= (twoWords ? 2 : 1) else { return nil }
          }
          previous = x
        }
        if twoWords && gaps != 2 { return nil }
      }
      var start = right
      while start > left && low[start-1] >= 0 { start -= 1 }
      let finalHeight = low[start...right].max()! - high[start...right].min()! + 1
      // Supported fields end in a full-size digit or a Chinese unit.
      guard finalHeight*5 >= inkHeight*3, (right-start+1)*7 >= inkHeight else { return nil }
      // Check the final group of digits separately from spaces in the label,
      // separators in a date, and a trailing unit. OCR may join two adjacent
      // numbers on both passes. A narrow 1 needs extra side bearings, but
      // should still sit on approximately the same pitch as its neighbours.
      let digits = text.reversed().prefix { $0.isNumber }
      if digits.count >= 2 {
        var end = right, shortest = Int.max, longest = 0
        for _ in digits.dropFirst() {
          let currentWidth = end-start+1
          // Touching glyphs don't expose their individual positions.
          if currentWidth >= inkHeight { break }
          var previousEnd = start-1
          while previousEnd >= left && low[previousEnd] < 0 { previousEnd -= 1 }
          guard previousEnd >= left else { return nil }
          var previousStart = previousEnd
          while previousStart > left && low[previousStart-1] >= 0 { previousStart -= 1 }
          let width = previousEnd-previousStart+1
          let gap = start-previousEnd-1
          let narrow = min(currentWidth,width)*5 < inkHeight*2
          guard gap*20 < inkHeight*(narrow ? 9 : 4) else { return nil }
          if width >= inkHeight { break }
          let pitch = currentWidth + width + 2*gap
          shortest = min(shortest,pitch)
          longest = max(longest,pitch)
          guard longest*5 <= shortest*7 else { return nil }
          start = previousStart
          end = previousEnd
        }
      }
      return Box(x0:b.x0+max(0,left-5), y0:b.y0+max(0,top-5),
        x1:b.x0+min(w,right+6), y1:b.y0+min(h,bottom+6))
    }
  }
}

extension Scanner {
  private typealias Line = [(CGRect, VNRecognizedText)]
  // Opt-in, single-picture suggestions. Keep observations separate even on
  // the same baseline. Never use the union of a label and a distant value.
  enum Disclosure {
    case errorCode, invoice
    // Keep the CLI/MCP grammar separate. These aliases are only used when
    // proposing small isolated regions to a person in the manual editor.
    var fields: [[String]] {
      switch self {
      case .errorCode: return [["错误码","错误代码"]]
      case .invoice: return [["发票号"],["金额"],["日期"]]
      }
    }
    private func labels(for primary: String) -> [String] {
      switch primary {
      case "错误码": return ["错误代码","错误码","errorcode"]
      case "发票号": return ["发票号码","发票号","invoicenumber","invoice"]
      case "金额": return ["扣款金额","金额","chargeamount","amount"]
      case "日期": return ["扣款日期","日期","chargedate","date"]
      default: return []
      }
    }
    func locate(_ parts: [(String, Box)], size: CGSize) -> [(String, String, Box)]? {
      var boxes = [(String,String,Box)]()
      for group in fields {
        let labels = labels(for:group[0])
        let hits = parts.indices.filter { i in labels.contains { parts[i].0.contains($0) } }
        guard hits.count == 1, let i = hits.first else { return nil }
        let (text, raw) = parts[i]
        guard let key = labels.first(where: { text.hasPrefix($0) }),
          FieldValue.valid(group[0],suffix:String(text.dropFirst(key.count)),isolated:true),
          raw.rect.width <= 20 * raw.rect.height else { return nil }
        let b = Box(x0: max(0, raw.x0-4), y0: max(0, raw.y0-4),
          x1: min(Int(size.width), raw.x1+4), y1: min(Int(size.height), raw.y1+4))
        guard !parts.indices.contains(where: {
          $0 != i && parts[$0].1.rect.intersects(b.rect.insetBy(dx:-5,dy:-5))
        }) else { return nil }
        boxes.append((key,text,b))
      }
      return boxes
    }
  }
  static func suggest(_ fields: Disclosure, on raster: Raster, finish: Finish) throws -> Plan? {
    func read(_ page: Raster) throws -> [(String, Box)] {
      let data = try observe(page, policy: Policy(kinds:[.face,.code]), alternate:false,
        text:true, stop:nil)
      // Faces and machine-readable codes veto a candidate in the same area.
      let parts = data.rows.flatMap { $0 }.map { bounds, text -> (CGRect,String) in
        let value = text.string.precomposedStringWithCompatibilityMapping
        // Preserve numeric token breaks through normalization. The strict
        // field grammar cannot consume the separator as part of the value.
        let separated = value.replacingOccurrences(of:#"(?<=[0-9])\s+(?=[a-zA-Z0-9])"#,
          with:"·", options:.regularExpression)
        return (bounds, Policy.normalized(separated))
      }
        + data.marks.map { ($0.0, "") }
      return try parts.map { rect, text in
        guard let box = rawBox(rect, page.size) else { throw Issue("无法确认文字范围") }
        return (text, box)
      }
    }
    let parts = try read(raster)
    guard let identified = fields.locate(parts, size:raster.size) else { return nil }
    let candidates = identified.map(\.2)
    let boxes = identified.enumerated().compactMap { index, item in
      let (label, text, box) = item
      var amountGaps: Int?
      if index == 1 && fields == .invoice {
        let unit = text.hasSuffix("元")
        amountGaps = (label == "chargeamount" ? 2 : 1) + (unit ? 1 : 0)
      }
      return raster.isolatedLine(box, text:text, idLabel:index == 0 ? label : nil, amountGaps:amountGaps)
    }
    guard boxes.count == candidates.count else { return nil }
    let plan = Plan(reveal:true, boxes:boxes, keep:boxes, initialDisclosure:boxes)
    var proof = KeepProof()
    for (text, box) in parts where candidates.contains(where: { $0.rect.contains(box.rect) }) {
      proof.require(text, box)
    }
    guard proof.boxes.count == boxes.count else { return nil }
    let reread = try read(raster.applying(plan, finish:finish))
    guard reread.count == boxes.count else { return nil }
    for (text, box) in reread { proof.observe(text, box) }
    return proof.complete ? plan : nil
  }
  private struct Readout {
    var rows = [Line]()
    var marks = [(CGRect, Kind)]()

    // Merge repeated observations of one face/code from neighbouring strips.
    // Union preserves both edges. Do not merge distinct side-by-side subjects.
    mutating func record(_ r: CGRect, as kind: Kind, merge: Bool) throws {
      if merge, let i = marks.firstIndex(where: { prev, k in
        guard k == kind else { return false }
        let shared = prev.intersection(r)
        return !shared.isNull && shared.width * shared.height >=
          0.65 * max(r.width * r.height, prev.width * prev.height)
      }) {
        marks[i].0 = marks[i].0.union(r)
      } else {
        guard marks.count < 512 else { throw Issue("单页超过 512 个选区，请分段处理。") }
        marks.append((r, kind))
      }
    }
  }

  private static func observe(_ raster: Raster, policy: Policy, alternate: Bool,
    text: Bool, stop: StopFlag?) throws -> Readout {
    let faces = policy.kinds.contains(.face), codes = policy.kinds.contains(.code)
    var result = Readout()
    guard faces || codes || text else { return result }
    try stop?.check()
    let image = raster.cgImage
    let strips = ScanStrip.make(raster, alternate: alternate)
    // Preserve a whole-frame pass for faces and barcodes larger than the overlap.
    func scan(_ input: CGImage, _ strip: ScanStrip?, includeText: Bool) throws {
      try stop?.check()
      var requests = [VNRequest]()
      let face = VNDetectFaceRectanglesRequest()
      let code = VNDetectBarcodesRequest()
      let ocr = VNRecognizeTextRequest()
      if faces { requests.append(face) }
      if codes { requests.append(code) }
      if includeText {
        try configure(ocr, alternate: alternate)
        if strips.count > 1 { ocr.minimumTextHeight = 0.004 }
        requests.append(ocr)
      }
      try VNImageRequestHandler(cgImage: input, orientation: .up).perform(requests)
      try stop?.check()
      for f in face.results ?? [] {
        try result.record(strip?.global(f.boundingBox) ?? f.boundingBox, as: .face, merge: strips.count > 1)
      }
      for c in code.results ?? [] {
        try result.record(strip?.global(c.boundingBox) ?? c.boundingBox, as: .code, merge: strips.count > 1)
      }
      guard let strip, includeText else { return }
      for parts in grouped(ocr.results ?? []) {
        if strip.single { result.rows.append(parts); continue }
        let row = parts.map { (strip.global($0.0), $0.1) }
        let bounds = row.reduce(CGRect.null) { $0.union($1.0) }
        guard strip.owns(bounds) else { continue }
        // A seam can shift the same baseline by a pixel in opposite directions.
        // Never count an identical line twice. Keep separate repeated messages.
        if let previous = result.rows.last {
          let prev = previous.reduce(CGRect.null) { $0.union($1.0) }
          if abs(prev.midY - bounds.midY) < 0.35 * min(prev.height, bounds.height),
            prev.intersects(bounds),
            previous.map({ $0.1.string }) == row.map({ $0.1.string }) { continue }
        }
        result.rows.append(row)
      }
    }
    if strips.count > 1 && !alternate && (faces || codes) {
      try autoreleasepool { try scan(image, nil, includeText: false) }
    }
    for strip in strips {
      try autoreleasepool {
        let rect = CGRect(x: 0, y: strip.top, width: raster.width, height: strip.bottom - strip.top)
        guard let part = strip.single ? image : image.cropping(to: rect) else {
          throw Issue("长图分段失败，请检查原图。")
        }
        try scan(part, strip, includeText: text)
      }
    }
    return result
  }
}

extension Scanner {
  // A 24px safety margin can cross an adjacent row on a dense screenshot.
  // Never narrow it automatically. Offer an edit only at a flat separator,
  // keeping >= 12 solid rows *inside* the proposed mask. This is a visual
  // aid, not a claim about compression artefacts or the identity of the row.
  static func checkNeighbours(_ raster: Raster, rows: [Box], hits: inout [Hit]) {
    guard raster.isLong, !rows.isEmpty, !hits.isEmpty else { return }
    let masks = hits.map(\.box)
    let exposed = rows.filter { line in
      let center = CGPoint(x: line.rect.midX, y: line.rect.midY)
      return !masks.contains { $0.rect.contains(center) }
    }
    for i in hits.indices where ![.code, .face, .layout].contains(hits[i].kind) {
      let b = masks[i]
      var upper = false, lower = false
      for line in exposed where line.x0 < b.x1 && line.x1 > b.x0 {
        if line.y0 < b.y0 && line.y1 >= b.y0 { upper = true }
        if line.y1 > b.y1 && line.y0 <= b.y1 { lower = true }
      }
      guard upper || lower else { continue }
      hits[i].touchesRow = true
      guard b.y1 - b.y0 > Box.padding * 2 else { continue }
      func separator(_ y: Int, toward step: Int) -> Int? {
        // Work strictly within the existing rectangle. Require some actual
        // ink at the edge before suggesting a narrower selection.
        var flat = 0, previous = -1, ink = false
        for delta in 0..<Box.padding {
          let row = y + delta * step
          let start = (row * raster.width + b.x0) * 3
          let end = (row * raster.width + b.x1) * 3
          let color = Int(raster.rgb[start]) << 16 | Int(raster.rgb[start + 1]) << 8 | Int(raster.rgb[start + 2])
          let uniform = stride(from: start, to: end, by: 3).allSatisfy {
            raster.rgb[$0] == raster.rgb[start] && raster.rgb[$0+1] == raster.rgb[start+1]
              && raster.rgb[$0+2] == raster.rgb[start+2]
          }
          if !uniform { ink = true; flat = 0; continue }
          flat = previous == color ? flat + 1 : 1
          previous = color
          if flat == 12 && ink { return delta + 1 - flat }
        }
        return nil
      }
      let dy0 = upper ? separator(b.y0, toward: 1) ?? 0 : 0
      let dy1 = lower ? separator(b.y1 - 1, toward: -1) ?? 0 : 0
      if dy0 + dy1 > 0 {
        hits[i].suggestion = Box(x0: b.x0, y0: b.y0 + dy0, x1: b.x1, y1: b.y1 - dy1)
      }
    }
  }
}

// Match only the sender portion of a reply. This is a review aid. No name,
// quoted text or signature is stored in a receipt or returned to the agent.
extension Scanner {
  // Return only locations. A missing OCR row may still have a visible
  // author inside a repeated message/card layout. Only the explicitly
  // requested, always-paused quote draft calls this routine.
  private static func replyMasks(
    _ raster: Raster, text: [String], bounds: [CGRect], named: Set<String>,
    stop: StopFlag?
  ) throws -> (rows: [Int:Box], extra: [Box], inspect: [Box]) {
    let size = raster.size
    var replies = [Int:Box]()
    var extra = [Box]()
    var panels = [(Int?,ReplyCard)]()
    var anchored = 0
    var recognised = 0
    for i in bounds.indices {
      try stop?.check()
      guard let parent = rawBox(bounds[i],size) else { continue }
      var plain: Box?
      if i+1 < bounds.count, let row = rawBox(bounds[i+1],size),
        !publicHeading(text[i+1]),
        let name = senderPrefix(text[i+1],named:named,explicit:true),
        name.count < text[i+1].count || text[i+1].hasPrefix("@") {
        // When the OCR row ends after the sender, its only gap may be
        // between a reply marker and the name. Keep the existing row.
        plain = row
      }
      guard let card = ReplyCard.read(raster,below:parent,plain:plain) else { continue }
      if i+1 < bounds.count, let row = rawBox(bounds[i+1],size),
        card.ink.rect.intersects(row.rect) {
        let key = text[i+1]
        recognised += 1
        guard !publicHeading(key), !nonSenders.contains(String(key.prefix { !":;".contains($0) })),
          !key.hasPrefix("姓名") else { continue }
        if senderPrefix(key,named:named,explicit:true) != nil { anchored += 1 }
        panels.append((i+1,card))
      } else if i+1 == bounds.count || (1-bounds[i+1].maxY)*size.height > CGFloat(card.ink.y1) {
        panels.append((nil,card))
      }
    }
    // A stacked quote accounts for an extra body row. Avoid requiring
    // punctuation on every card when titles consistently sit above replies.
    let bodies = panels.filter { $0.1.stacked }.count
    // A feed of notification cards can also look like a conversation.
    // If neither inline nor stacked layout is consistent, require explicit
    // sender evidence. Offer ambiguous locations for inspection instead.
    let consistent = min(bodies,panels.count-bodies)*4 <= panels.count
    let repeatedLayout = panels.count >= 6 && panels.count*3 + bodies >= bounds.count
    if anchored < 2 && repeatedLayout && !consistent {
      return ([:],[],panels.map { $0.1.ink })
    }
    if panels.count >= 3 && (anchored >= 2 || repeatedLayout) {
      for (index,card) in panels {
        let line = index.map { text[$0] } ?? ""
        // No measurable separation: keep the whole line only if other
        // cards on this page establish a consistent speaker pattern.
        if !card.stacked && card.split == nil &&
          (anchored < 3 || anchored*2 < recognised || line.count < 4) { continue }
        let inline = !line.hasPrefix("引用") && (line.hasPrefix("@") ||
          line.range(of:#"[:;」』].{2,}$"#,options:.regularExpression) != nil)
        let mask = card.mask(inline:inline, mention:line.hasPrefix("@"))
        guard mask.x1 <= raster.width, mask.y1 <= raster.height else { continue }
        if let index { replies[index] = mask }
        else { extra.append(mask) }
      }
    }
    return (replies,extra,[])
  }

  // Unknown author + body requires evidence of prose on the right.
  // Reject compact field rows even if OCR corrupted the heading or colon.
  static func permitsInlineGuess(_ line:String) -> Bool {
    guard (6...32).contains(line.count),
      line.range(of:#"[:;=%]"#,options:.regularExpression) == nil,
      !nonSenders.contains(where: { line.hasPrefix($0) }),
      !line.hasPrefix("附件"), !line.hasPrefix("回复"), !line.hasPrefix("引用"),
      !publicHeading(line), !statusCaption(line) else { return false }
    return line.suffix(3).filter { $0.isLetter }.count >= 2
  }

  static func unresolvedCaption(_ line:String, previous:CGRect, row:CGRect, size:CGSize) -> Bool {
    let h = row.height
    guard (5...36).contains(line.count), (9...44).contains(h*size.height),
      h <= previous.height*1.15, previous.midY-row.midY > 1.8*h,
      previous.midY-row.midY < 6*h, abs(previous.minX-row.minX)*size.width <= 1.35*h*size.height,
      !publicHeading(line), !statusCaption(line), !line.hasPrefix("回复内容")
      else { return false }
    if ["「","『","回复","回覆","引用"].contains(where:line.hasPrefix) { return true }
    guard permitsInlineGuess(line) else { return false }
    // Small, aligned Chinese replies can lose their separator. Suggest a
    // location only, never guess a name boundary from a surname dictionary.
    return line.range(of:#"^[a-z0-9_.-]{3,14}\p{Han}{2}"#,options:.regularExpression) != nil ||
      (h < previous.height * 0.92 &&
       line.range(of:#"^\p{Han}{6,13}$"#,options:.regularExpression) != nil)
  }

  private static func plainSplit(_ raster:Raster, parent:Box, row:Box) -> Box? {
    let h = parent.y1-parent.y0
    let small = row.y1-row.y0
    guard small <= h, row.y0-parent.y1 >= h/2, row.y0-parent.y1 < 3*h,
      abs(parent.x0-row.x0) <= h, row.x1-row.x0 >= small*3,
      let card = ReplyCard.read(raster,below:parent,plain:row,plainOnly:true),
      !card.stacked,
      card.ink.rect.intersects(row.rect), let cut=card.split,
      cut-card.ink.x0 >= small, card.ink.x1-cut >= small,
      card.gapWidth >= max(5,small/4) else { return nil }
    let mask = card.mask(inline:true,mention:false)
    guard mask.x1 <= raster.width, mask.y1 <= raster.height else { return nil }
    return mask
  }

  // Only an isolated marker immediately before an actual reviewed
  // redaction. A visible name or a standalone black patch is insufficient.
  static func coveredMarker(_ line:String, row:Box, masks:[Box]) -> Bool {
    guard ["引用","回复","回覆","回復","@"].contains(line) else { return false }
    let h = row.y1-row.y0
    return masks.contains { b in
      // OCR may include the left portion of a dark bar in its row.
      b.x0 >= row.x0+h/2 && b.x0 <= row.x1+h && b.x1 >= row.x1-h/4 &&
        b.x1-b.x0 >= h && b.y0 <= row.y0+h/4 && b.y1 >= row.y1-h/4
    }
  }

  // In an otherwise unmarked notification feed, a repeated call to
  // action can look like the message under a display name. Exempt only
  // a closed set of labels next to that footer, never an arbitrary title.
  static func noticeRows(_ lines:[String], bounds:[CGRect], size:CGSize) -> Set<Int> {
    guard lines.count == bounds.count, lines.count >= 8 else { return [] }
    let footer = #"^(?:(?:点击|轻触|点此|查看|更多|展开)(?:详情|明细|内容|全文|记录)|(?:详情请|请及时|点击|轻触|点此)(?:查看|打开|查收))$"#
    let label = #"^(?:(?:今日|明日|本周|每日)(?:安排|计划|提醒|行程|任务)"# +
      #"|来自(?:电脑|手机|平板|网页)|(?:文件|资料|消息|数据)(?:同步|更新|齐全|已收到)"# +
      #"|(?:详情|内容)(?:如下|见下|见上)"# +
      #"|(?:已完成|待处理|已发送|已接收|已确认|未完成)"# +
      #"|(?:准备|等待|正在|开始)(?:装车|发货|运输|上传|下载|同步|接收|处理)"# +
      #"|(?:上午|下午|晚上|中午)[一二两三四五六七八九十]{1,2}点半?)$"#
    var groups = [String:[Int]]()
    for i in lines.indices.dropFirst() where (3...8).contains(lines[i].count) {
      guard lines[i].range(of:footer, options:.regularExpression) != nil,
        lines[i-1].range(of:label, options:.regularExpression) != nil else { continue }
      let a = bounds[i-1], b = bounds[i], h = a.height
      guard h > 0, b.height >= h*0.65, b.height <= h*1.5,
        a.midY-b.midY >= h*0.85, a.midY-b.midY <= h*2.7,
        abs(a.minX-b.minX)*size.width <= h*size.height*0.65 else { continue }
      groups[lines[i],default:[]].append(i)
    }
    var result = Set<Int>()
    for indices in groups.values where indices.count >= 4 && Set(indices.map { lines[$0-1] }).count >= 3 {
      for i in indices { result.insert(i-1); result.insert(i) }
    }
    return result
  }

  struct AttachmentRows {
    var publicRows = Set<Int>()
    var privateRows = Set<Int>()
  }

  // A label alone also occurs as a nickname. Require a second, aligned
  // status line, with a file size, before distinguishing file and speaker.
  static func attachments(_ lines:[String], bounds:[CGRect], size:CGSize,
    named:Set<String>, masks:[Box] = []) -> AttachmentRows {
    var result = AttachmentRows()
    guard lines.count == bounds.count else { return result }
    let ext = #"(?:pdf|docx?|x[li]sx?|pptx?|png|jpe?g|log|txt|csv|zip|md)"#
    let neutral = #"^(?:(?:启动|啟動|运行|運行|系统|调试|错误|更新|安装|应用|操作|崩溃|设备|网络)日[志誌]"# +
      #"|会议(?:纪要|记录|资料)|使用说明|安装指南|更新说明|预算清单|项目清单|测试报告|产品手册|操作指南"# +
      #"|版本说明|错误报告|问题截图|系统截图|readme|changelog|debug|report|screenshot|install|crash|startup)(?:"# +
      #"(?:[_-]?v[0-9]{1,2}(?:\.[0-9]{1,2}){0,2})?[.,;]?"# + ext + ")?$"
    for j in lines.indices.dropFirst() {
      let title = lines[j-1], detail = lines[j]
      guard (4...96).contains(title.count), (3...36).contains(detail.count) else { continue }
      let a = bounds[j-1], b = bounds[j], h = max(a.height,b.height)
      guard h > 0, b.height <= a.height*1.6, a.midY-b.midY >= h*0.7,
        a.midY-b.midY <= h*2.8, abs(a.minX-b.minX)*size.width <= h*size.height
      else { continue }
      // Damaged size digits, separators or extensions can only ADD a
      // review target. Do not use noisy metadata to whitelist any row.
      let damagedSize = detail.range(of:#"^[ilt][0-9]{1,4}[kmgt]i?b$"#,options:.regularExpression) != nil
      let exactSize = detail.range(of:#"^[0-9]{1,5}(?:[.,][0-9]{1,3})?[kmgt]i?b[.]?(?:已保存|已下载|已接收|已发送)?$"#,options:.regularExpression) != nil
      if (damagedSize || exactSize),
        title.range(of:#"^[\p{L}\d:._-]{1,54}[\p{L}\d][_-][\p{L}\d]{1,18}[.,、:]?(?:docx?|dlocx|xlsx?|pptx?|pdf|csv|csy|zip|txt)$"#,options:.regularExpression) != nil,
        title.range(of:#"[_-]v\d"#,options:.regularExpression) == nil {
        result.privateRows.insert(j-1)
      }
      guard let unit = detail.range(of:#"^[0-9]{1,5}(?:[.,][0-9]{0,3})?(?:[kmgt]i?[b8]|b)[.。,:;•·、*|~\-]{0,3}"#,options:.regularExpression)
      else { continue }
      let label = title.range(of:#"^(?:文件名(?:称|稱)?|文件|档名|檔名|附件(?:名称|名稱)?|filename|file|attachment)[:;,。]?"#,options:.regularExpression)
      // Many transfer cards display only the filename. Require the actual
      // extension separator (Vision sometimes reads a comma) and suffix
      // in that case, in addition to size and alignment.
      let hasExtension = title.range(of:#"^.+[.,]"# + ext + "$",options:.regularExpression) != nil
      guard label != nil || hasExtension else { continue }
      let state = String(detail[unit.upperBound...])
      // With no status, a damaged file separator must not spare a
      // possible person. A label, filename tail and exact size can
      // trigger review, but only a real extension can exempt the row.
      let sizeOnly = state.isEmpty &&
        detail.range(of:#"^[0-9]{1,5}(?:[.,][0-9]{1,3})?[kmgt]i?b[.]?$"#,options:.regularExpression) != nil
      let damaged = sizeOnly && !hasExtension && label != nil &&
        title.range(of:"[_-].{1,20}" + ext + "$",options:.regularExpression) != nil
      let known = (sizeOnly && hasExtension) || ["下载完成","下載完成","已下载","已下載","已保存","已接收","已发送",
        "已过期","已失效","点击下载","打开","downloaded","saved"].contains(state)
      // A garbled status is not exempt. Its size can still corroborate
      // a fully recognised, non-personal document type on the line above.
      guard known || damaged || ((2...8).contains(state.count) && detail[unit].count >= 3) else { continue }
      let value = label.map { String(title[$0.upperBound...]) } ?? title
      guard !value.isEmpty else { continue }
      if damaged {
        result.privateRows.insert(j-1)
        continue
      }
      if known && !named.contains(where:{ detail.contains($0) }) { result.publicRows.insert(j) }
      // Only literal document categories, never an arbitrary stem.
      let category = #"(?:活动|采购|会议|任务|服务|项目|测试|产品|安装|系统|培训|值班|库存|设计|工作|发货|施工|预算|操作|验收)(?:清单|记录|说明|方案|计划|手册|指南|报告|明细|安排)"#
      let generic = known && hasExtension && (
        value.range(of:"^" + category + "[.,]" + ext + "$",options:.regularExpression) != nil ||
        value.range(of:#"^(?:交接|排班|考勤|签到|对照)表[.,]xlsx?$"#,options:.regularExpression) != nil)
      // A manual edit can leave an extension or a short document suffix.
      // Do not infer a completed edit from a dark area in the original.
      let editedSuffix = known && label != nil && !masks.isEmpty &&
        value.range(of:"^(?:[_的-](?:资料|说明|附件|清单|记录|文件|报告|材料|截图|报价|明细|反馈|合同))?[.,]?" + ext + "$",
                    options:.regularExpression) != nil &&
        rawBox(a,size).map { row in
          let height = row.y1-row.y0
          return masks.contains { m in
            m.x0 >= row.x0+height && m.x1 < row.x1 && m.x1-m.x0 >= height &&
              m.y0 <= row.y0+height/3 && m.y1 >= row.y1-height/3
          }
        } == true
      if (generic || editedSuffix || value.range(of:neutral,options:.regularExpression) != nil) &&
        !named.contains(where:{ title.contains($0) }) {
        result.publicRows.insert(j-1)
      } else {
        result.privateRows.insert(j-1)
      }
    }
    result.publicRows.subtract(result.privateRows)
    return result
  }

  // In a conversation with established speakers, a bare signature can
  // sit closer to the parent than a separate paragraph would. Require a
  // much smaller gap below the signature than above it.
  static func possibleStandalone(_ line:String, previous:CGRect, row:CGRect,
    next:CGRect, size:CGSize) -> Bool {
    let h = row.height
    guard (2...12).contains(line.count), (9...40).contains(h*size.height),
      !publicHeading(line), !nonSenders.contains(line), !statusCaption(line),
      !line.hasPrefix("姓名"), !line.hasPrefix("文件"), !line.hasPrefix("附件"),
      line.range(of:#"^[\p{L}\p{N}_.-]+$"#,options:.regularExpression) != nil,
      previous.height >= h*0.85, previous.midY-row.midY >= h*1.65,
      previous.minY-row.maxY > max(h*0.38,(row.minY-next.maxY)*1.38),
      row.midY-next.midY <= h*1.72, next.height >= h*0.65,
      abs(next.minX-row.minX)*size.width <= h*size.height*0.48,
      abs(previous.minX-row.minX)*size.width <= h*size.height*1.5
    else { return false }
    return true
  }

  // Public headings may occur inside an attachment card as well as outside.
  // Do not suppress a known person's name, a tagged user or a field match.
  static func publicHeading(_ line: String) -> Bool {
    let token = String(line.prefix { !":;,".contains($0) })
    if line.range(of:#"^((周|星期)[一二三四五六日天]|今天|昨天|明天)?(上午|下午|晚上)?([01]?[0-9]|2[0-3]):[0-5][0-9]$"#, options:.regularExpression) != nil { return true }
    if ["主题","主題","费用","費用","狀態","回复内容","回复內容","回覆內容","回覆内容","回復內容"].contains(token) { return true }
    if token.count == 4 && (token.hasSuffix("內容") || token.hasSuffix("内容")) && ["回","复","覆"].contains(where:token.contains) { return true }
    return line.range(of:#"^(订单|文件|消息|交易|任务|系统|活动|更新|会议|使用|提醒|付款|物流|下载|操作)(通知|状态|事项|记录|说明|详情|进度|时间|提醒)([:;,]?(查看详情|打开|详情))?$"#,
      options:.regularExpression) != nil
  }

  private static let nonSenders: Set<String> = [
    "姓名", "项目", "时间", "进度", "日期", "金额", "备注", "提示", "任务", "状态", "消息", "电话", "地址",
    "订单号", "错误码", "合计", "编号", "账号", "版本", "更新", "链接", "文件", "内容", "收件人", "邮箱",
    "https", "http", "操作说明", "收到", "好的", "谢谢", "明白", "同意", "可以", "已完成", "已读", "未读",
  ]
  // A cue for local review only. Adjacent short captions also fit this
  // geometry. These coordinates are never converted into masks by a click.
  static func possibleSmallReply(
    _ line: String, box: CGRect, previous: CGRect, size: CGSize
  ) -> Bool {
    let h = box.height * size.height
    let offset = (previous.midY - box.midY) * size.height
    // Require two small lines. A normal-size body followed by a small
    // timestamp or progress caption is common and insufficient on its own.
    guard (6...25).contains(h), (6...25).contains(previous.height * size.height),
      (2...16).contains(line.count),
      abs(previous.minX - box.minX) * size.width <= h,
      offset >= 1.4 * h, offset <= 4.8 * h,
      !nonSenders.contains(String(line.prefix { !":;".contains($0) })),
      line.contains(where: { $0.isLetter }) else { return false }
    return true
  }

  // Positive evidence for a work status or itinerary. A repeated short
  // string alone may also be a display name. Unknown phrases stay flagged.
  private static func statusCaption(_ s: String) -> Bool {
    let action = #"^(等待|正在|准备|开始|继续|停止|暂停|取消|计划|已完成|未完成|部分|尚未|已经|办理|前往|抵达|返回|离开|参观|送至|故障|预计|需要|安排|提交|检查|完成|已通过)"#
    return s.range(of:action, options:.regularExpression) != nil ||
      s.range(of:#"(已收|已付|已签收|已发货|已到达|已入库|待审核|处理中|待确认)$"#,options:.regularExpression) != nil
  }

  struct ListTag: Equatable {
    let value: Int
    let series: String
    var inline: Bool { series.hasPrefix("serial") }
  }

  static func listTag(title: String, column: String?) -> ListTag? {
    if let tag = column {
      if tag.range(of: #"^第[0-9]{1,5}[项条件站步批]$"#, options: .regularExpression) != nil,
        let n = Int(tag.dropFirst().dropLast()) {
        return ListTag(value:n,series:String(tag.suffix(1)))
      }
      if tag.range(of: #"^#[0-9]{2,6}$"#, options:.regularExpression) != nil,
        let n = Int(tag.dropFirst()) { return ListTag(value:n,series:"#") }
      if tag.range(of: #"^[0-9]{1,4}/[0-9]{1,4}$"#, options:.regularExpression) != nil {
        let parts = tag.split(separator:"/")
        if let n = Int(parts[0]), let end = Int(parts[1]), n <= end {
          return ListTag(value:n,series:"/"+String(end))
        }
      }
      // Dates alone are common in chats. Require an independent ascending
      // serial as well, with a constant day-to-serial offset.
      if tag.range(of:#"^(0?[1-9]|1[0-2])月(0?[1-9]|[12][0-9]|3[01])日$"#,
          options:.regularExpression) != nil, title.hasSuffix(tag),
        let serial = listTag(title:String(title.dropLast(tag.count)),column:nil) {
        let parts = tag.dropLast().split(separator:"月")
        if let day = Int(parts[1]) {
          return ListTag(value:serial.value,series:"serial/\(parts[0])/\(serial.value-day)")
        }
      }
      return nil
    }
    // Inline serials must belong to a short, recurring title family. A
    // timestamp, a bare number, or a name alone cannot establish a list.
    guard title.range(of: #"^\p{Han}{2,10}[0-9]{3,6}$"#,options:.regularExpression) != nil,
      let n = Int(title.drop(while:{ !$0.isNumber })) else { return nil }
    return ListTag(value:n,series:"serial")
  }

  // Only a complete, regularly numbered list can explain away
  // a small-line warning. Keep the original hints, hits and all other gates.
  static func numberedCaptions(
    _ candidates: [Int], lines: [String], boxes: [CGRect], numbers: [Int: ListTag],
    size: CGSize
  ) -> Bool {
    guard let first = numbers.keys.min(), numbers.count >= 6,
      (0...4).contains(first), boxes.count == lines.count, lines.count == first + numbers.count * 2,
      let start = numbers[first],
      candidates.allSatisfy({ lines.indices.contains($0) && $0 >= first && (start.inline || ($0 - first) % 2 == 1) })
    else { return false }
    let left = boxes[first].minX
    let right = boxes[first].maxX
    let pitch = boxes[first].midY - boxes[first+2].midY
    var frequency = [String:Int]()
    var titles = [String:Int]()
    for i in stride(from: first, to: lines.count, by: 2) {
      let title = boxes[i], caption = boxes[i+1]
      let h = caption.height
      let line = lines[i+1]
      let item = numbers[i]
      guard item?.series == start.series, item?.value == start.value + (i-first)/2,
        lines[i].range(of:#"[@「『:;]|回复|引用|转发"#, options:.regularExpression) == nil,
        abs(title.minX-left) <= 0.02, start.inline || abs(title.maxX-right) <= 0.06,
        abs(title.minX-caption.minX) * size.width <= h * size.height,
        (start.inline ? caption.width < 0.25 : caption.maxX < title.midX), title.midY-caption.midY >= h,
        title.midY-caption.midY <= h*3.5, pitch >= h*3,
        i == first || abs(boxes[i-2].midY-title.midY-pitch) <= pitch*0.15,
        (4...12).contains(line.count),
        line.range(of: #"^\p{Han}+$"#, options: .regularExpression) != nil,
        !["回复","回覆","引用","转发"].contains(where: { line.hasPrefix($0) })
      else { return false }
      if start.inline { titles[String(lines[i].prefix(while: { !$0.isNumber })),default:0] += 1 }
      frequency[line,default:0] += 1
    }
    // A single OCR variation of an established status can occur in JPEGs.
    // Even then require a matching action and the same title on another row.
    let statuses = Set(frequency.filter { $0.value >= 2 && statusCaption($0.key) }.keys)
    guard statuses.count >= 3 else { return false }
    if start.inline {
      return titles.values.allSatisfy { $0 >= 2 } && statuses.count == frequency.count
    }
    for i in candidates {
      let s = lines[i]
      if statuses.contains(s) { continue }
      guard statusCaption(s), let title = lines[i-1].lastIndex(of:"第"),
        stride(from:first+1,to:lines.count,by:2).contains(where: { j in
          let other = lines[j]
          return statuses.contains(other) && other.count == s.count &&
            lines[j-1].hasPrefix(String(lines[i-1][...title])) &&
            zip(s,other).filter { $0 != $1 }.count == 1
        }) else { return false }
    }
    return true
  }

  // Exact known names inside a status, or one OCR error after a mention
  // marker. A single matching Han character never establishes identity.
  static func possibleMention(_ line: String, named: Set<String>) -> Bool {
    guard (2...64).contains(line.count), !line.hasPrefix("姓名") else { return false }
    if named.contains(where: { line.contains($0) }) { return true }
    guard let marker = line.firstIndex(where: { "@◎ⓐ®".contains($0) }) ??
      (line.first?.isNumber == true ? line.startIndex : nil) else { return false }
    let tail = line[line.index(after: marker)...]
    return named.contains { name in
      guard name.count >= 3, tail.count >= name.count else { return false }
      return zip(name,tail).filter { $0 != $1 }.count == 1
    }
  }

  private static func missingCaption(_ raster: Raster, row: Box, named: Set<String>) throws -> Box? {
    let pad = max(4,Int(row.rect.height * 0.30))
    let top = max(0,row.y0-pad), bottom = min(raster.height,row.y1+pad)
    let w = min(1024,row.x0-pad), h = bottom-top
    guard w > 0, h > 0, h <= 72,
      let slice = raster.cgImage.cropping(to:CGRect(x:0,y:top,width:w,height:h)),
      let ctx = CGContext(data:nil,width:w*3,height:h*3,bitsPerComponent:8,bytesPerRow:0,
        space:sRGB,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.interpolationQuality = .high
    ctx.draw(slice,in:CGRect(x:0,y:0,width:w*3,height:h*3))
    guard let image = ctx.makeImage() else { return nil }
    let request = VNRecognizeTextRequest()
    try configure(request,alternate:true)
    try VNImageRequestHandler(cgImage:image,orientation:.up).perform([request])
    for parts in grouped(request.results ?? []) {
      let text = Policy.normalized(parts.map { $0.1.string }.joined())
      if possibleMention(text,named:named) {
        return Box.make(CGPoint(x:0,y:top),CGPoint(x:w,y:bottom),size:raster.size,reveal:false,margin:0)
      }
    }
    return nil
  }

  static func senderPrefix(
    _ text: String, named: Set<String>, explicit: Bool,
    repeated: Bool = false
  ) -> String? {
    guard !text.isEmpty, text.count <= 1024, !text.hasPrefix("姓名") else { return nil }
    if named.contains(text) { return text }
    let openers = ["回复@", "回复", "引用", "回覆", "回復", "replyto", "转发", "@", "「", "『", "“", ">"]
    var op = openers.first(where: { text.hasPrefix($0) }) ?? ""
    // OCR can confuse an at sign for a round glyph. A plain letter alone
    // never qualifies as a marker without a nearby matching anchor.
    if op.isEmpty, let first = text.first, "◎○ⓐq".contains(first),
      explicit || !named.isEmpty
    {
      op = String(first)
    }
    let rest = String(text.dropFirst(op.count))
    if explicit, op.isEmpty, let dash = rest.lastIndex(where: { "-~".contains($0) }) {
      let name = rest[..<dash]
      let message = rest[rest.index(after: dash)...]
      // A tilde may be a misread separator after a transfer size, e.g.
      // 84kb~下载完成. Limit this new guess to Chinese name shapes.
      let plausible = rest[dash] != "~" ||
        String(name).range(of:#"^\p{Han}{2,5}$"#,options:.regularExpression) != nil
      if plausible, (2...14).contains(name.count), message.count >= 2,
        !nonSenders.contains(String(name)), message.contains(where: { $0.isLetter && !$0.isASCII }),
        name.allSatisfy({ $0.isLetter || $0.isNumber || "._-".contains($0) })
      {
        return String(name) + String(rest[dash])
      }
    }
    let punctuation = explicit ? ":;」』”" : ":」』”"
    let token = String(rest.prefix { !punctuation.contains($0) })
    let suffix = rest.dropFirst(token.count)
    let end = String(suffix.prefix { punctuation.contains($0) })
    // A noun such as “文件” may be the chosen display name. Only a
    // marked and delimited sender outranks an ordinary UI label here.
    let markedSender = explicit && !end.isEmpty && !publicHeading(text) &&
      ["回复", "回复@", "引用", "回覆", "回復", "「", "『", "“", "@"].contains(op)
    guard !token.isEmpty, markedSender || !nonSenders.contains(token) else { return nil }
    // A one-character disagreement is only a suggestion. Require structural
    // evidence in addition to the page-local name, particularly for two glyphs.
    if !named.isEmpty {
      if op.isEmpty && token.count <= 7 && token.dropFirst().first == "用" {
        let name = String(token.dropFirst(2))
        if named.contains(name) { return token + end }
      }
      for length in stride(from: 4, through: 2, by: -1) where token.count >= length {
        let key = String(token.prefix(length))
        let bare = op.isEmpty && suffix.isEmpty && token.count == length
        let same = named.contains(key)
        let agrees =
          (!op.isEmpty || !suffix.isEmpty && token.count == length || bare && repeated)
          && named.contains { n in n.count == length && zip(n, key).filter { $0 != $1 }.count == 1 }
        if same || agrees {
          if token.count == length { return op + key + end }
          if !op.isEmpty || same && suffix.isEmpty {
            return op + key + String(token.dropFirst(length).prefix { ";,。.".contains($0) })
          }
        }
      }
    }
    if op.isEmpty && !suffix.isEmpty {
      let body = suffix.dropFirst(end.count)
      if !body.isEmpty
        && (body.allSatisfy({ $0.isNumber || "%:./-".contains($0) })
          || body.count <= 2 && body.allSatisfy({ "iIl®0123456789".contains($0) }))
      {
        return nil
      }
    }
    if explicit && repeated && op.isEmpty && suffix.isEmpty && (2...16).contains(token.count)
      && token.range(of: #"^[|丨]?[\p{L}\p{N}_.-]+$"#, options: .regularExpression) != nil
    {
      return token
    }
    if op.isEmpty && token.contains("@") { return nil }
    if ["「", "『", "“"].contains(op) && suffix.isEmpty && token.count >= 5 { return nil }
    let reply =
      ["回复", "回复@", "引用", "回覆", "回復", "replyto"].contains(op)
      && (!suffix.isEmpty || op == "引用" && token.count <= 5)
    guard explicit || reply, token.count <= 24,
      explicit && (3...14).contains(token.count) && token.allSatisfy(\.isNumber)
        || token.contains(where: {
          $0.isLetter || $0.unicodeScalars.contains { $0.properties.isEmojiPresentation }
        }),
      !op.isEmpty || !suffix.isEmpty && token.count <= 12
    else { return nil }
    return op + token + end
  }

  // Locate a gap near the name/body boundary. If no clear gap exists
  // retain the full row and allow the user to trim it in the editor.
  private static func senderBox(
    _ raster: Raster, row: Box, prefix: String, line: String, following: Box?
  ) -> Box {
    let w = row.x1 - row.x0
    let h = row.y1 - row.y0
    let extra = min(12, max(5, h / 3))
    var end = row.x1 + extra
    let mention = ["@", "◎", "q", "回复", "回覆"].contains { line.hasPrefix($0) }
    let unknownSplit =
      mention && prefix == line && line.count >= 5
      && !line.contains(":") && !line.contains(";")
    if (prefix.count < line.count || unknownSplit) && w > h && h >= 8 && h <= 160 {
      func units(_ s: String) -> CGFloat {
        s.reduce(CGFloat.zero) { $0 + ($1.isASCII && $1 != ":" ? 0.56 : 1) }
      }
      let expected = Int(CGFloat(w) * units(prefix) / units(line))
      let radius = max(6, h * 2 / 3)
      let start = unknownSplit ? max(h, w / 5) : max(1, expected - radius)
      let stop = unknownSplit ? w - h : min(w - 1, expected + radius)
      if start < stop {
        var gap = 0
        var best = 0
        var cut: Int?
        raster.rgb.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
          for x in start...stop {
            var low = 255
            var high = 0
            for y in (row.y0 + h / 8)..<(row.y1 - h / 8) {
              let i = 3 * (y * raster.width + row.x0 + x)
              let gray = (Int(bytes[i]) + 2 * Int(bytes[i + 1]) + Int(bytes[i + 2])) / 4
              low = min(low, gray)
              high = max(high, gray)
            }
            gap = high - low <= 24 ? gap + 1 : 0
            let mid = x - gap / 2
            let rank = gap * 2 - (unknownSplit ? 0 : abs(expected - mid))
            if gap >= max(7, h / 4), rank > best {
              cut = mid
              best = rank
            }
          }
        }
        if let cut { end = row.x0 + cut + max(3, min(6, h / 6)) }
      }
    }
    let bottom = following.map { max(row.y1 + 3, min(row.y1 + extra, $0.y0 - 2)) } ?? row.y1 + extra
    return Box(
      x0: max(0, row.x0 - Box.padding), y0: max(0, row.y0 - extra),
      x1: min(raster.width, end), y1: min(raster.height, bottom))
  }
}

// Draft-only geometry for a message bubble followed by a smaller inset reply.
// Sample a quiet strip to the right of the main text. Require three transitions
// (bubble -> gutter -> card -> gutter), then measure ink inside the card.
// No colour, image fragment or inferred identity survives the call to find().
private struct ReplyCard {
  let ink: Box
  let split: Int?
  let left: Int
  let stacked: Bool
  let gapWidth: Int

  static func read(_ image: Raster, below parent: Box, plain: Box?, plainOnly: Bool = false) -> ReplyCard? {
    let h = parent.y1-parent.y0
    let x = parent.x0
    let y = (parent.y0+parent.y1)/2
    let step = min(32, max(2, image.width/64))
    let probe = x + 14*step
    let limit = min(image.height, y+8*h)
    guard (12...96).contains(h), x >= 8, probe+8*step < image.width,
      parent.x1 < probe+3*step, limit-y >= h*2 else { return nil }
    return image.rgb.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> ReplyCard? in
      func value(_ x: Int, _ y: Int) -> Int {
        let i = 3*(image.width*y+x)
        return (Int(bytes[i])+2*Int(bytes[i+1])+Int(bytes[i+2]))/4
      }
      func shade(_ y: Int) -> Int {
        (0...8).map { value(probe+step*$0, y) }.sorted()[4]
      }
      func edge(_ from: Int, _ color: Int, _ until: Int) -> Int? {
        var run = 0
        for k in from..<min(limit, max(from,until)) {
          run = abs(shade(k)-color) >= 9 ? run+1 : 0
          if run == 5 { return k-4 }
        }
        return nil
      }
      guard let bottom = edge(y,shade(y),y+2*h), bottom >= parent.y1-2,
        bottom+6 < limit else { return nil }
      let gutter = shade(bottom+5)
      let top, end, card, left, right, marginStart: Int
      if let entry = edge(bottom+6,gutter,bottom+2*h), entry >= bottom+8,
        entry+13 < limit, abs(shade(entry+6)-gutter) >= 9,
        let exit = (entry+8..<(limit-4)).first(where: { py in
          (py...py+4).allSatisfy { abs(shade($0)-gutter) <= 6 }
        }), exit-entry >= h {
        guard !plainOnly else { return nil }
        top = entry; end = exit; card = shade(entry+6)
        left = x-3; right = min(image.width,x+27*step)
        marginStart = left
      } else if let row = plain, abs(row.x0-x) <= h, row.y0 > bottom+6,
        row.y0-bottom <= 2*h, row.y1 < limit, row.y1-row.y0 <= h*2,
        row.x1-row.x0 <= step*27 {
        // Plain rows require a recognised sender or a separately verified
        // conversation layout and a measurable inline break.
        top = row.y0-4; end = min(image.height,row.y1+4); card = gutter
        left = max(0,row.x0-5); right = min(image.width,row.x1+8)
        // Plain rows lack an independent upper bubble edge for the author.
        // Preserve the normal left margin if OCR dropped the first glyph.
        marginStart = row.x0-Box.padding+5
      } else { return nil }
      // Ignore JPEG ringing. Scan the first text band only. Require several
      // ink pixels per scanline so isolated flecks cannot start a second row.
      var first = -1, last = -1, next = -1
      for py in (top+1)..<end {
        var count = 0
        for px in left..<right where abs(value(px,py)-card) >= 44 {
          count += 1
          if count == 3 { break }
        }
        if count < 3 { continue }
        if first < 0 { first = py }
        if last >= 0 && py-last >= 6 { next = py; break }
        last = py
      }
      let height = last-first+1
      guard first > top, first-top <= h, (7...64).contains(height),
        height <= h+5 else { return nil }
      var start = -1, finish = -1
      var gaps = [(Int,Int)]()
      for px in left..<right {
        let painted = (first...last).contains { abs(value(px,$0)-card) >= 44 }
        if painted {
          if start < 0 { start = px }
          if finish >= 0 && px-finish > max(4,height/6) { gaps.append((finish+1,px)) }
          finish = px
        }
      }
      guard start >= left, start-left <= h, finish-start >= height, finish < right-3
      else { return nil }
      let stacked = next >= 0 && next-last <= height*2
      let ink = Box(x0:start, y0:first, x1:finish+1, y1:last+1)

      let spaces = gaps.filter { a,b in
        a-start >= height && finish-b >= height && b-a <= 4*height
      }
      // Prefer the far side of short punctuation or a separator with similar
      // spacing on both sides. Do not walk across a full word.
      guard var gap = spaces.max(by: { $0.1-$0.0 < $1.1-$1.0 }) else {
        return ReplyCard(ink:ink,split:nil,left:marginStart,stacked:stacked,gapWidth:0)
      }
      if let after = spaces.first(where: { $0.0 > gap.1 }),
        after.0-gap.1 < height*2/3, after.1-after.0 >= gap.1-gap.0-3 {
        gap = after
      }
      // Full-width punctuation owns some whitespace. With no extra gap
      // protect up to the start of the next glyph, allowing for its bearing.
      let width = gap.1-gap.0
      let tail = max(left,gap.0-max(2,height/4))
      let inkRows = (first...last).filter { py in
        (tail..<gap.0).contains { abs(value($0,py)-card) >= 44 }
      }.count
      let tight = width*5 >= height*2 && width*10 <= height*7 && inkRows*4 <= height*3
      let cut = gap.1 - (tight ? 1 : min(5,max(3,width/5)))
      return ReplyCard(ink:ink,split:cut,left:marginStart,stacked:stacked,gapWidth:width)
    }
  }

  func mask(inline: Bool, mention: Bool) -> Box {
    let weak = mention && gapWidth*4 < ink.y1-ink.y0
    return Box(x0:max(0,left-5),y0:max(0,ink.y0-5),
      x1:weak || stacked && !inline ? ink.x1+7 : (split ?? ink.x1+7),y1:ink.y1+5)
  }
}
