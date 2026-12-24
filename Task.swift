import Foundation
import CryptoKit

// This grammar is shared between the screen and the command-line tool.
// Never run an unrecognised constraint as a weaker request.
struct Brief {
  var targets: [Kind]  // empty means the standard broad scan
  var finish: Finish
  var keep = [String]()
  static let labels = [
    "姓名", "电话", "日期", "时间", "金额", "合计", "总计", "入住", "房型", "订单号", "错误码", "错误代码", "版本", "项目", "数量",
    "单价", "合计金额", "Total", "Date", "Error", "发票号",
  ]
  static let englishLabels: [String: String] = [
    "name": "姓名", "names": "姓名", "phone": "电话", "phone number": "电话", "phone numbers": "电话",
    "date": "日期", "dates": "日期", "time": "时间", "times": "时间", "amount": "金额", "amounts": "金额",
    "total": "合计", "totals": "合计", "check-in": "入住", "check in": "入住", "room type": "房型",
    "order number": "订单号", "order numbers": "订单号", "error code": "错误码", "error codes": "错误码",
    "version": "版本", "versions": "版本", "item": "项目", "items": "项目", "quantity": "数量",
    "quantities": "数量", "unit price": "单价", "unit prices": "单价", "total amount": "合计金额",
    "total amounts": "合计金额", "invoice number": "发票号", "invoice numbers": "发票号"
  ]
  var keepSuffix: String { keep.isEmpty ? "" : "，保留" + keep.joined(separator: "、") }
  var request: String { "遮住" + scope + keepSuffix }

  // Reject mismatching duplicates rather than letting one channel replace the other.
  mutating func acceptKeep(_ value: Any?) -> Bool {
    guard let value else { return true }
    guard let supplied = value as? [String], supplied.count <= 8 else { return false }
    let names = supplied.map { Self.labels.contains($0) ? $0 : (Self.englishLabels[$0.lowercased()] ?? $0) }
    guard Set(names).count == names.count, Set(names).isSubset(of: Set(Self.labels)),
      keep.isEmpty || Set(keep) == Set(names)
    else { return false }
    keep = names
    return true
  }
  static func hasValue(_ label: String, in line: String) -> Bool {
    let key = Policy.normalized(label)
    if let range = line.range(of:key),
      FieldValue.valid(label,suffix:String(line[range.upperBound...]),isolated:false) { return true }
    // Keep the original OCR row for the post-redaction proof. Only treat an
    // English prefix as a label, never a substring in an unrelated word.
    return englishKeys(label).contains { prefix in
      line.hasPrefix(prefix) && FieldValue.valid(label, suffix:String(line.dropFirst(prefix.count)), isolated:false)
    }
  }
  static func englishKeys(_ label: String) -> [String] {
    if label == "发票号" { return ["invoicenumber","invoiceno.","invoice#","invoice:","invoice="] }
    return englishLabels.filter { $0.value == label }.keys.map(Policy.normalized).sorted { $0.count > $1.count }
  }
  static func isRevision(_ text: String) -> Bool {
    guard let canonical = try? canonical(text) else { return false }
    return ["换成", "改成", "再遮住"].contains(where: Policy.normalized(canonical).hasPrefix)
  }
  var policy: Policy { targets.isEmpty ? Policy() : Policy(kinds: Set(targets)) }
  var scope: String { targets.isEmpty ? "常规隐私" : targets.map(\.rawValue).joined(separator: "、") }
  var command: String { "用" + finish.caption + request }
  static func englishName(_ kind: Kind) -> String {
    switch kind {
    case .phone: return "phone numbers"; case .mail: return "email addresses"
    case .numbers: return "long ID numbers"; case .field: return "names and addresses"
    case .credential: return "accounts and secrets"; case .ip: return "IPv4 addresses"
    case .face: return "faces"; case .code: return "QR codes and barcodes"
    case .word: return "custom terms"; case .layout: return "fixed positions"
    case .name: return "names"; case .address: return "addresses"; case .path: return "file paths"
    case .quote: return "quoted display names"
    }
  }
  var scopeEnglish: String { targets.isEmpty ? "standard private data" : targets.map(Self.englishName).joined(separator: ", ") }
  var keepEnglish: [String] { keep.map { value in
    value == "入住" ? "check-in" : Self.englishLabels.keys.sorted().first(where: { Self.englishLabels[$0] == value }) ?? value
  } }
  var commandEnglish: String {
    let color = englishUI[finish.ink.name] ?? finish.ink.hex
    let texture = englishUI[finish.texture.rawValue] ?? "Solid"
    let verb = finish == .solid ? "Hide " : "Use " + color + " " + texture + " to hide "
    return verb + scopeEnglish + (keepEnglish.isEmpty ? "" : ", keep " + keepEnglish.joined(separator: ", ")) + "."
  }
  static let supportExample = "遮住邮箱和路径，保留错误码"
  static let example = "用海蓝雾墨遮住姓名和电话"
  static let englishSupportExample = "Hide emails and paths, keep error codes."

  static let englishKinds: [String: String] = [
    "standard private data": "常规隐私", "standard privacy": "常规隐私",
    "name": "姓名", "names": "姓名", "person names": "姓名",
    "quoted display name": "引用昵称", "quoted display names": "引用昵称", "reply names": "引用昵称",
    "address": "地址", "addresses": "地址", "postal address": "地址", "postal addresses": "地址",
    "phone": "电话", "phones": "电话", "phone number": "电话", "phone numbers": "电话",
    "email": "邮箱", "emails": "邮箱", "email address": "邮箱", "email addresses": "邮箱",
    "file path": "路径", "file paths": "路径", "path": "路径", "paths": "路径",
    "face": "人脸", "faces": "人脸", "qr code": "二维码", "qr codes": "二维码", "barcode": "二维码", "barcodes": "二维码",
    "long id numbers": "长号码", "long number": "长号码", "long numbers": "长号码", "id number": "长号码", "id numbers": "长号码",
    "account": "账号", "accounts": "账号", "account and secret": "账号", "accounts and secrets": "账号",
    "credential": "账号", "credentials": "账号", "secret": "账号", "secrets": "账号",
    "ipv4": "ipv4", "ipv4 address": "ipv4", "ipv4 addresses": "ipv4"
  ]
  private static let englishStyles: [String: String] = [
    "black": "黑色", "ocean blue": "海蓝", "pine green": "松绿", "vermilion": "朱红",
    "iris purple": "鸢紫", "amber": "琥珀", "white": "白色", "solid": "纯色",
    "solid fill": "纯色", "tape": "胶带", "frosted ink": "雾墨", "dry brush": "飞白",
    "paper": "素笺", "pixels": "像素", "pixel": "像素"
  ]
  private static func englishList(_ source: String, table: [String: String]) throws -> [String] {
    let normalized = source.lowercased().replacingOccurrences(of: "&", with: " and ")
      .replacingOccurrences(of:"accounts and secrets",with:"credentials")
      .replacingOccurrences(of:"qr codes and barcodes",with:"qr codes")
    let tokens = normalized.replacingOccurrences(of: ", and ", with: ", ")
      .replacingOccurrences(of: " and ", with: ",").components(separatedBy: ",")
      .map { $0.trimmingCharacters(in: .whitespaces) }
    guard !tokens.isEmpty else { throw Issue("Unsupported or incomplete English instruction.") }
    let values = tokens.compactMap { table[$0] }
    guard values.count == tokens.count else { throw Issue("Unsupported or incomplete English instruction.") }
    return values
  }
  private static func englishStyle(_ source: String) throws -> [String] {
    var rest = source.lowercased().trimmingCharacters(in: .whitespaces)
    var values = [String]()
    while !rest.isEmpty && values.count < 2 {
      if values.isEmpty, rest.hasPrefix("#"), let ink = Ink(hex:String(rest.prefix(7))) {
        values.append(ink.hex)
        rest = String(rest.dropFirst(7)).trimmingCharacters(in:.whitespaces)
        continue
      }
      guard let key = englishStyles.keys.sorted(by: { $0.count > $1.count }).first(where: {
        rest == $0 || rest.hasPrefix($0 + " ")
      }), let value = englishStyles[key] else {
        throw Issue("Specify one supported color and one supported texture only.")
      }
      values.append(value)
      rest.removeFirst(key.count)
      rest = rest.trimmingCharacters(in: .whitespaces)
    }
    guard rest.isEmpty, !values.isEmpty else {
      throw Issue("Specify one supported color and one supported texture only.")
    }
    return values
  }
  private static func canonicalEnglish(_ input: String) throws -> String? {
    guard input.utf8.count <= 512 else { throw Issue("Instruction too long.") }
    var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard s.unicodeScalars.allSatisfy({ $0.value < 128 }) else { return nil }
    while s.last == "." || s.last == "!" { s.removeLast() }
    s = s.lowercased().replacingOccurrences(of: "  ", with: " ")
    if s.hasPrefix("change to ") || s.hasPrefix("switch to ") {
      let raw = String(s.dropFirst(10))
      let parts = try englishStyle(raw)
      guard parts.count <= 2 else { throw Issue("Specify one color and one texture only.") }
      return "换成" + parts.joined()
    }
    var revision = false
    if s.hasPrefix("also ") { revision = true; s.removeFirst(5) }
    var style = ""
    if s.hasPrefix("use "), let range = s.range(of: " to ") {
      guard !revision, range.lowerBound > s.index(s.startIndex, offsetBy: 4) else {
        throw Issue("Specify a style separately from an addition.")
      }
      let raw = String(s[s.index(s.startIndex, offsetBy: 4)..<range.lowerBound])
      let parts = try englishStyle(raw)
      guard parts.count <= 2 else { throw Issue("Specify one color and one texture only.") }
      style = parts.joined()
      s = String(s[range.upperBound...])
    }
    let verbs = ["hide ", "redact ", "cover ", "mask "]
    guard let verb = verbs.first(where: { s.hasPrefix($0) }) else {
      throw Issue("Use 'Hide …' or 'Redact …'. Unsupported conditions are never ignored.")
    }
    s.removeFirst(verb.count)
    var keep: String?
    for separator in [", keep ", ", preserve ", " and keep ", " and preserve "] {
      if let range = s.range(of: separator) {
        keep = String(s[range.upperBound...]); s = String(s[..<range.lowerBound]); break
      }
    }
    let targets = try englishList(s, table: englishKinds)
    guard targets.count == 1 || !targets.contains("常规隐私") else {
      throw Issue("Do not combine standard private data with specific categories.")
    }
    var result = (revision ? "再遮住" : (style.isEmpty ? "遮住" : "用" + style + "遮住")) + targets.joined(separator: "和")
    if let keep {
      let labels = try englishList(keep, table: englishLabels)
      result += "，保留" + labels.joined(separator: "和")
    }
    return result
  }
  static func canonical(_ text: String) throws -> String {
    try canonicalEnglish(text) ?? text
  }
  // The 用 in 引用昵称 is part of the category, never a finish directive.
  static func styleSyntax(_ text: String) -> String {
    Policy.normalized(text).replacingOccurrences(of:"引用昵称",with:"回复昵称")
  }
  static let aliases: [String: Kind] = [
    "路径": .path, "文件路径": .path, "姓名": .name, "名字": .name, "地址": .address, "住址": .address,
    "电话": .phone, "电话号码": .phone, "手机号": .phone, "手机号码": .phone, "手机": .phone,
    "邮箱": .mail, "邮件地址": .mail, "电子邮箱": .mail,
    "引用昵称": .quote, "回复昵称": .quote, "人脸": .face, "面孔": .face, "二维码": .code, "条码": .code, "条形码": .code,
    "证件及长号码": .numbers, "长号码": .numbers, "身份证号": .numbers,
    "账号与密钥": .credential, "账号": .credential, "密钥": .credential, "密码": .credential, "ipv4": .ip,
  ]
  // Revisions can only add scope or replace the finish. Never interpret a
  // request to exclude content or remove a category implicitly.
  static func resolve(_ text: String, previous: Brief?) throws -> Brief {
    let text = try canonical(text)
    guard let previous, text.utf8.count <= 512 else { return try parse(text) }
    let s = Policy.normalized(text)
    if s.hasPrefix("换成") || s.hasPrefix("改成") {
      let suffix = String(s.dropFirst(2))
      let replacement = try parse("用" + suffix + "遮住" + previous.scope)
      guard replacement.keep.isEmpty, replacement.targets == previous.targets else { throw Issue("请仅指定新的样式。") }
      var ink = replacement.finish.ink
      var texture = replacement.finish.texture
      if Texture.allCases.contains(where: { $0 != .solid && $0.rawValue == suffix })
        || suffix == "纯色"
      {
        ink = previous.finish.ink
      } else if !Texture.allCases.contains(where: { suffix.hasSuffix($0.rawValue) })
        && !suffix.hasSuffix("纯色")
      {
        texture = previous.finish.texture
      }
      return Brief(targets: previous.targets, finish: Finish(texture, ink), keep: previous.keep)
    }
    if s.hasPrefix("再遮住") && !previous.targets.isEmpty && !styleSyntax(s).contains("用") {
      let extra = try parse(String(s.dropFirst()))
      guard extra.keep.isEmpty, !extra.targets.isEmpty else { throw Issue("请提供具体类别。") }
      return Brief(
        targets: previous.targets + extra.targets.filter { !previous.targets.contains($0) },
        finish: previous.finish, keep: previous.keep)
    }
    return try parse(text)
  }
  static func parse(_ text: String) throws -> Brief {
    let text = try canonical(text)
    let bad = Issue("请按示例写完整指令，暂不支持的条件不会自动跳过。")
    guard text.utf8.count <= 512 else { throw bad }
    var s = Policy.normalized(text)
    if s.hasSuffix("。") { s.removeLast() }
    let parts = s.components(separatedBy: ",保留")
    guard parts.count <= 2 else { throw bad }
    var result = try parseMask(parts[0])
    if parts.count == 2 {
      let tokens = parts[1].components(separatedBy: CharacterSet(charactersIn: "、,和及与+"))
      let names = tokens.compactMap { token in labels.first { Policy.normalized($0) == token } }
      guard names.count == tokens.count, result.acceptKeep(names) else { throw bad }
    }
    return result
  }
  private static func parseMask(_ text: String) throws -> Brief {
    let bad = Issue("指令不完整或存在不支持的条件。")
    var s = text
    for prefix in ["请", "帮我", "把", "将"] where s.hasPrefix(prefix) { s.removeFirst(prefix.count) }
    // Accept either "用海蓝雾墨遮住电话" or "遮住电话，用海蓝雾墨".
    for verb in ["打码", "遮挡", "隐藏", "遮盖", "盖住"] { s = s.replacingOccurrences(of: verb, with: "遮住") }
    let halves = s.components(separatedBy: "遮住")
    guard halves.count == 2 else { throw bad }
    var expression = halves.joined().replacingOccurrences(of: ",用", with: "用")
    var finish = Finish.solid
    let parts = styleSyntax(expression).components(separatedBy: "用")
    guard parts.count <= 2 else { throw bad }
    if parts.count == 2 {
      var material = parts[1]
      var ink: Ink?
      if material.first == "#" {
        guard let v = Ink(hex: String(material.prefix(7))) else { throw bad }
        ink = v
        material.removeFirst(7)
      } else {
        let colors =
          Ink.names + [
            ("蓝色", 0x2055a1), ("绿色", 0x107066), ("红色", 0xd3482a), ("紫色", 0x7452ad),
            ("橙色", 0xd98c16),
          ]
        if let (token, value) = colors.first(where: { material.hasPrefix($0.0) }) {
          ink = Ink(value: value)
          material.removeFirst(token.count)
          if material.hasPrefix("色") && !token.hasSuffix("色") { material.removeFirst() }
        }
      }
      var texture: Texture?
      if material.hasPrefix("纯色") {
        texture = .solid
        material.removeFirst(2)
      } else if let t = Texture.allCases.first(where: { material.hasPrefix($0.rawValue) }) {
        if t == .solid && ink != nil && ink != .black { throw bad }
        texture = t
        material.removeFirst(t.rawValue.count)
      }
      guard texture != nil || ink != nil else { throw bad }
      finish = Finish(texture ?? .solid, ink ?? .black)
      expression = parts[0] + material
    }
    if expression == "常规隐私" { return Brief(targets: [], finish: finish) }
    expression = expression.replacingOccurrences(of: "证件及长号码", with: "长号码").replacingOccurrences(
      of: "账号与密钥", with: "账号")
    let pieces = expression.replacingOccurrences(of: "以及", with: "和")
      .components(separatedBy: CharacterSet(charactersIn: "、,和及与+"))
    var targets = [Kind]()
    for word in pieces {
      guard let kind = aliases[word] else { throw bad }
      if !targets.contains(kind) { targets.append(kind) }
    }
    guard !targets.isEmpty else { throw bad }
    return Brief(targets: targets, finish: finish)
  }
}

enum LocalInput {
  case file(URL)
  case memory(Source)
  case snapshot(Data, String)
  func load() throws -> Source {
    switch self {
    case .memory(let doc): return doc
    case .snapshot(let bytes, let ext):
      if ext == "pdf" { return try Source.pdf(bytes) }
      if ext == "txt" { return try Source.plain(bytes) }
      return try Source.picture(bytes)
    case .file(let url):
      let flags = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard flags.isRegularFile == true, flags.isSymbolicLink != true else { throw Issue("无效输入") }
      return try Source.load(url)
    }
  }
}
// Opt-in for the desktop only. Store geometry and a content check, never OCR strings,
// file names or a second decoded copy of a document. Never serialize this state.
struct EditSeed {
  // A fingerprint is held only in this editable receipt, never in a file or
  // in a CLI / agent response. Equality suggests where to look, not consent.
  struct Example: Equatable {
    let area: Box
    private let digest: SHA256.Digest
    init?(_ box: Box, in image: Raster) {
      guard box.x0 >= 0, box.y0 >= 0, box.x1 <= image.width, box.y1 <= image.height,
        box.x1 > box.x0, box.y1 > box.y0,
        box.x1 - box.x0 <= 540, box.y1 - box.y0 <= 112 else { return nil }
      area = box
      var hash = SHA256()
      image.rgb.withUnsafeBytes { (data: UnsafeRawBufferPointer) in
        for y in box.y0..<box.y1 {
          let start = (y * image.width + box.x0) * 3
          hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing:
            data[start..<(start + (box.x1 - box.x0) * 3)]))
        }
      }
      digest = hash.finalize()
    }
  }
  var released = [Example]()
  func examples(after plan: Plan, preview: Raster) -> [Example] {
    guard singlePictureSize == preview.size, !plan.reveal, !plan.omit,
      !plan.boxes.isEmpty else { return [] }
    return Array(original[0].boxes.lazy.filter { plan.coversRequired($0, size: preview.size) }
      .compactMap { Example($0, in: preview) }.prefix(32))
  }
  func matching(_ doc: Source, other: [Example]) -> [Box] {
    guard !other.isEmpty, let raster = doc.pages.first?.raster,
      singlePictureSize == raster.size else { return [] }
    return original[0].boxes.filter { box in
      other.contains(where: { $0.area == box }) &&
        Example(box, in: raster).map(other.contains) == true
    }
  }
  struct PageKey: Equatable {
    let pixels: CGSize
    let paper: CGSize
    let digest: SHA256.Digest
    init(_ page: Source.Page) {
      pixels = page.raster.size
      paper = page.paper
      digest = SHA256.hash(data: page.raster.rgb)
    }
  }
  private let keys: [PageKey]
  private let image: Bool
  var original: [Plan]
  var staged: [Plan]?
  var confirmed: [Plan]?
  var page = 0
  var reason = ""
  var olderCopy = false
  var selection: Int?
  var smallRows = [Int: [Box]]()
  var edgeEdits = [Int: [Int: Box]]()
  var singlePictureSize: CGSize? { image && keys.count == 1 ? keys.first?.pixels : nil }
  var borrowedFrom: Int?
  var layoutMarks = [LayoutMark]()
  init(_ doc: Source) {
    keys = doc.pages.map(PageKey.init)
    image = doc.image
    original = doc.pages.map { _ in Plan() }
  }
  func matches(_ doc: Source) -> Bool {
    doc.warning == nil && image == doc.image && keys.count == doc.pages.count
      && keys.indices.allSatisfy { keys[$0] == PageKey(doc.pages[$0]) }
  }
}

struct Draft {
  let index: Int
  var pages = 0, masks = 0
  var counts = [String: Int]()
  var code = "blocked", detail = "读取或识别失败"
  var verifiedPages = 0, verifiedRows = 0
  var checks: [String: Int] { ["verified_pages": verifiedPages, "preserved_rows": verifiedRows] }
  var image = false
  var edit: EditSeed?
  var manual: Bool { code == "manual_review" }
  var paused: Bool { code == "editing" }
  var bytes: Data?
  var output: String { String(format: manual ? "partif-manual-%04d" : "partif-%04d", index) + (image ? ".png" : ".pdf") }
}
struct Workset {
  let brief: Brief
  var items = [Draft]()
  var ready: [Draft] { items.filter { $0.bytes != nil } }
  var blocks: Int { items.count - ready.count }
  var masks: Int { ready.reduce(0) { $0 + $1.masks } }
  var summary: String { "\(ready.count) 份待复核 · \(blocks) 份拦截 · \(masks) 处遮挡" }
  static let limit = 192 * 1024 * 1024
  static func prepare(
    _ inputs: [LocalInput], brief: Brief, stop: StopFlag, editable: Bool = false,
    update: (Int, Int) -> Void = { _, _ in }
  ) throws -> Workset {
    guard !inputs.isEmpty, inputs.count <= 100 else { throw Issue("每次可处理 1 到 100 份文件。") }
    let keep = brief.keep
    var set = Workset(brief: brief)
    var left = limit
    for (offset, input) in inputs.enumerated() {
      try stop.check()
      let n = offset + 1
      update(n, 0)
      let item = try autoreleasepool { () throws -> Draft in
        var result = Draft(index: n)
        var currentPage = 1
        func blocked(_ id: String, _ reason: String) -> Draft {
          result.edit?.page = currentPage - 1
          result.edit?.reason = reason
          result.code = id
          result.detail = reason
          return result
        }
        let source: Source
        do { source = try input.load() } catch { return blocked("input_error", "文件不可用或格式不支持") }
        guard source.warning == nil else { return blocked("annotations", "存在批注或表单") }
        result.image = source.image
        result.pages = source.pages.count
        if editable { result.edit = EditSeed(source) }
        do {
          var requiredRows = [KeepProof]()
          var plans = [Plan]()
          var seen = Set<String>()
          var invoicePage: Int?
          var ambiguous = false
          var distinct = [String:(page:Int,line:String)]()
          var uniqueFields = [[String]]()
          if keep.contains("错误码") || keep.contains("错误代码") { uniqueFields += Scanner.Disclosure.errorCode.fields }
          if keep.contains("发票号") { uniqueFields += Scanner.Disclosure.invoice.fields.filter { keep.contains($0[0]) } }
          func inspectLabels(_ line: String, _ page: Int, _ groups: [[String]]) {
            for group in groups {
              let count = group.reduce(0) { $0 + line.components(separatedBy:$1).count - 1 }
                + group.filter { label in Brief.englishKeys(label).contains(where: line.hasPrefix) }.count
              guard count > 0 else { continue }
              if count > 1 { ambiguous = true }
              if let first = distinct[group[0]] {
                // A repeated, standalone error code is common in long support
                // screenshots. Require identical rows and prove each location.
                let same = group[0] == "错误码" && first.page == page && first.line == line
                  && group.contains { key in
                    line.hasPrefix(key) && FieldValue.valid(key,
                      suffix:String(line.dropFirst(key.count)),isolated:true)
                  }
                if !same { ambiguous = true }
              } else {
                distinct[group[0]] = (page,line)
              }
            }
          }
          func record(_ label: String, _ page: Int) {
            // The invoice preset is a single record. Never assemble it from
            // different pages or silently pick one of two candidate amounts.
            let invoice = keep.contains("发票号") && ["发票号", "金额", "日期"].contains(label)
            if invoice {
              if let other = invoicePage, other != page { ambiguous = true }
              invoicePage = page
            }
            seen.insert(label)
          }
          let previous = source.pages.count > 1 ? PriorHeaders() : nil
          for (page, frame) in source.pages.enumerated() {
            try stop.check()
            currentPage = page + 1
            update(n, currentPage)
            var originals = KeepProof()
            let inspect: ((String, Box) -> Void)? =
              keep.isEmpty
              ? nil
              : { line, box in
                // Count labels even when one occurrence has an invalid value.
                inspectLabels(line,page,uniqueFields)
                for label in keep where Brief.hasValue(label, in: line) {
                  record(label, page)
                  originals.require(line, box)
                }
              }
            // A retained prefix must be re-read at its original position.
            // Never split a field the user also asked to keep.
            let protect: ((String, Box) -> Void)? =
              source.image && !brief.targets.isEmpty && !keep.contains(where: { label in
                brief.targets.contains { $0.rawValue == label }
              })
              ? { prefix, box in
                inspect?(prefix, box)
                originals.require(prefix, box)
              } : nil
            let onIncomplete: (([Hit]) -> Void)? = editable ? { hits in
              guard hits.count <= 512, originals.boxes.count <= 32 else {
                result.edit = nil
                return
              }
              result.edit?.original[page] = Plan(boxes: hits.map(\.box), keep: originals.boxes)
              result.masks += hits.count
            } : nil
            let smallRows: (([Box]) -> Void)? = editable ? { rows in
              result.edit?.smallRows[page] = rows
            } : nil
            let layout: (([LayoutMark]) -> Void)? = editable && inputs.count > 1 && source.image
              ? { result.edit?.layoutMarks = $0 } : nil
            let hits = try autoreleasepool {
              try Scanner.find(frame.raster, policy: brief.policy,
                protectPrefix: protect, keep: keep, stop: stop, onIncomplete: onIncomplete,
                priorHeaders: previous, smallRows: smallRows, inspectRow: inspect, captureLayout:layout,
                collectForRepair: editable && source.image && source.pages.count == 1)
            }
            for hit in hits {
              for k in hit.categories { result.counts[k.rawValue, default: 0] += 1 }
            }
            result.masks += hits.count
            // Only add missing constraints. Existing original rows must still
            // match exactly, including their values and original positions.
            let missingLabels = keep.filter { !seen.contains($0) }
            if source.image && !missingLabels.isEmpty {
              // Count the enlarged pass separately, only for unresolved fields.
              let retryGroups = uniqueFields.filter { $0.contains(where: missingLabels.contains) }
              for group in retryGroups { distinct.removeValue(forKey:group[0]) }
              try autoreleasepool {
                try Scanner.retryRows(frame.raster) { line, box in
                  inspectLabels(line,page,retryGroups)
                  for label in missingLabels where Brief.hasValue(label, in: line) {
                    record(label, page)
                    originals.require(line, box)
                  }
                }
              }
            }
            let required = originals.boxes
            let plan = Plan(boxes: hits.map(\.box), keep: required)
            // Keep already-computed masks even if a later check stops this item.
            if required.count <= 32 {
              result.edit?.original[page] = plan
            } else {
              result.edit = nil
            }
            guard !hits.isEmpty else { return blocked("empty_page", "第 \(page+1) 页无匹配") }
            if let first = hits.firstIndex(where: \.repeatedName) {
              result.edit?.selection = first
              return blocked("repeated_name", "第 \(currentPage) 页请核对昵称、引用和正文边界")
            }
            if hits.contains(where: \.smallSenderRisk) {
              return blocked("small_sender", "第 \(currentPage) 页小字可能漏认，请逐屏查找昵称")
            }
            // A mailbox, barcode or another hit cannot vouch for a missed sender.
            if brief.policy.kinds.contains(.quote) {
              return blocked("quote_review", "第 \(currentPage) 页未定位引用昵称，请逐屏补查")
            }
            if let first = hits.firstIndex(where: \.touchesRow) {
              if result.edit != nil {
                result.edit?.selection = first
                for (i, hit) in hits.enumerated() {
                  if let proposal = hit.suggestion { result.edit?.edgeEdits[page, default: [:]][i] = proposal }
                }
              }
              return blocked("adjacent_row", "第 \(currentPage) 页遮挡可能压到邻行或邻列，请核对")
            }
            guard required.count <= 32, plan.conflict(frame.raster.size) == nil else {
              return blocked("keep_conflict", "第 \(currentPage) 页必留行与遮挡冲突或过多")
            }
            requiredRows.append(originals)
            plans.append(plan)
          }
          let missing = brief.targets.filter { result.counts[$0.rawValue] == nil }
          if !missing.isEmpty {
            return blocked("missing_target", "未找到" + missing.map(\.rawValue).joined(separator: "、"))
          }
          guard !ambiguous else {
            return blocked("keep_ambiguous", "必留字段重复或分散在不同页，请手动核对")
          }
          guard keep.allSatisfy(seen.contains) else { return blocked("keep_missing", "未找到必留标签或可识别的值") }
          var review = try Review(source, plans, finish: brief.finish)
          while true {
            try stop.check()
            currentPage = review.page + 1
            var pending = requiredRows[review.page]
            let residual = try autoreleasepool {
              try Scanner.residual(review.preview, policy: brief.policy, stop: stop) { line, box in
                pending.observe(line, box)
              }
            }
            if source.image && !pending.complete && residual.isEmpty {
              try autoreleasepool {
                try Scanner.retryRows(review.preview) { line, box in pending.observe(line, box) }
                if keep.contains("错误码") && !pending.complete {
                  try pending.retryErrorRow(original:source.pages[review.page].raster, copy:review.preview)
                }
              }
            }
            if !pending.complete {
              return blocked("keep_unverified", "第 \(currentPage) 页必留行复读不一致，请检查")
            }
            if !residual.isEmpty { return blocked("residual", "第 \(review.page+1) 页复扫仍有疑点") }
            let completed = try review.confirm(shareWhole: false)
            result.verifiedPages += 1
            result.verifiedRows += requiredRows[currentPage - 1].boxes.count
            if let bytes = completed {
              guard bytes.count <= left else { return blocked("size_limit", "本轮副本占用过大，请拆分任务") }
              left -= bytes.count
              result.bytes = bytes
              result.code = "review"
              result.detail = "待复核"
              return result
            }
          }
        } catch let error as ScanConcern {
          return blocked(
            "ambiguous_field", "第 \(currentPage) 页" + (error.errorDescription ?? "字段不确定"))
        } catch {
          try stop.check()
          return blocked("check_failed", "第 \(currentPage) 页识别或像素核验未完成")
        }
      }
      set.items.append(item)
    }
    try stop.check()
    return set
  }
  // Never pass a destination from document text. The caller selects the parent.
  // A new directory is required, even on retry. Report every failed write.
  func saveNewFolder(_ url: URL) throws -> [Int] {
    guard !ready.isEmpty, url.isFileURL else { throw Issue("没有可保存的副本。") }
    let manager = FileManager.default
    try manager.createDirectory(
      at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    var saved = [Int]()
    for item in ready {
      guard let data = item.bytes else { continue }
      do {
        try Disk.save(data, to: url.appendingPathComponent(item.output), image: item.image)
        saved.append(item.index)
      } catch { continue }
    }
    return saved
  }
}
