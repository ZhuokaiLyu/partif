import AppKit
import CryptoKit
import ImageIO

// A separate, opt-in read of the final PNGs. No OCR text survives this check.
// Do not infer consent, customer identity or semantic completeness from labels.
struct Handoff {
  enum Mode { case visual, common, support }
  static let fields = ["版本", "时间", "错误码"]
  static let prompts = ["操作前 · 版本与设置", "操作中 · 时间与步骤", "报错后 · 错误码与完整提示"]
  struct Problem: Error {
    let slot: Int
    let note: String
    private var other = [Int: String]()
    init(slot: Int, note: String) {
      self.slot = slot
      self.note = note
    }
    var notes: [Int: String] {
      var result = other
      result[slot] = note
      return result
    }
    mutating func include(_ problem: Problem) {
      other[problem.slot] = problem.note
    }
  }
  let mode: Mode
  let images: [Data]
  let slots: [Int]
  var reordered: Bool { slots != Array(slots.indices) }
  let strip: Data?
  private(set) var cursor = 0
  var finished: Bool { cursor == images.count }
  var prompt: String {
    mode == .support ? T(Self.prompts[cursor]) : T("核对隐私、顺序与所需信息")
  }

  init(
    _ work: Workset, mode: Mode, stop: StopFlag, excluded: String = "",
    order: [Int]? = nil
  ) throws {
    let count = work.items.count
    guard (2...100).contains(count), mode != .support || count == 3 else {
      throw Problem(slot: 0, note: T("三图报障需要依次提供版本、时间和错误码三张图"))
    }
    let positions = order ?? Array(work.items.indices)
    guard order == nil || (count <= 6 && positions.sorted() == Array(work.items.indices)) else {
      throw Problem(slot: 0, note: T("顺序无效，请重新核对"))
    }
    slots = positions
    var copies = [Data]()
    var seen = [SHA256.Digest: Int]()
    for i in positions {
      let item = work.items[i]
      try stop.check()
      guard item.index == i + 1, item.image, item.pages == 1, item.verifiedPages == 1,
        item.manual || item.code == "review", let bytes = item.bytes, !bytes.isEmpty
      else {
        throw Problem(slot: i, note: (AppLanguage.isEnglish ? "Item \(i+1) needs a single processed image first." : "第 \(i+1) 份没有可核对的单张图片，请先处理"))
      }
      let key = SHA256.hash(data: bytes)
      if let other = seen[key] {
        throw Problem(slot: i, note: (AppLanguage.isEnglish ? "Images \(other+1) and \(i+1) are identical. Check for duplicates." : "第 \(other+1)、\(i+1) 张副本相同，请检查是否选重"))
      }
      seen[key] = i
      copies.append(bytes)
    }
    if mode != .visual || !excluded.isEmpty {
      var issueReference: String?
      var findings: Problem?
      for (position, bytes) in copies.enumerated() {
        let i = positions[position]
        try stop.check()
        do {
          let match = try autoreleasepool { () throws -> Bool in
            let src = try Source.picture(bytes)
            var rows = 0
            var valid = false
            var context = false
            var restricted = false
            var links = LinkCheck()
            var references = Set<String>()
            var hasText = false
            var foundExcluded = false
            let residual = try Scanner.find(
              src.pages[0].raster,
              policy: Policy(kinds: [.mail, .phone, .credential, .path]),
              reviewing: true, stop: stop,
              inspectRow: { line, region in
                hasText = hasText || !line.isEmpty
                if !excluded.isEmpty && line.contains(excluded) { foundExcluded = true }
                if ["内部代号", "内部编号", "仅供内部", "禁止外传", "internalid", "internalonly", "confidential"].contains(
                  where: line.contains)
                {
                  restricted = true
                }
                if mode != .visual { links.observe(line, region) }
                if let id = Self.reference(line) {
                  references.insert(id)
                } else if mode == .support && Self.hasField(line, at: position) {
                  rows += 1
                  valid = Self.recognized(line, at: position)
                } else if line.filter({ $0.isLetter }).count >= 2 {
                  context = true
                }
              })
            if foundExcluded {
              throw Problem(slot: i, note: (AppLanguage.isEnglish ? "Image \(i+1) still contains an excluded term. Edit and recheck." : "第 \(i+1) 张仍读到指定排除词，请修正后复查"))
            }
            if !hasText {
              throw Problem(slot: i, note: (AppLanguage.isEnglish ? "No readable text in image \(i+1). Inspect manually." : "第 \(i+1) 张未能读到文字，无法检查，请逐张目检"))
            }
            if mode == .visual { return true }
            if let id = references.first {
              guard references.count == 1, issueReference == nil || issueReference == id else {
                throw Problem(slot: i, note: (AppLanguage.isEnglish ? "Different ticket ID in image \(i+1). Check the file set." : "第 \(i+1) 张有不同的工单编号，请核对是否混入其他资料"))
              }
              issueReference = id
            }
            if links.flagged {
              throw Problem(slot: i, note: (AppLanguage.isEnglish ? "URL in image \(i+1) may contain credentials. Check parameters." : "第 \(i+1) 张网址可能含访问凭据，请核对参数值"))
            }
            if restricted {
              throw Problem(slot: i, note: (AppLanguage.isEnglish ? "Internal label in image \(i+1). Check what you can share." : "第 \(i+1) 张有内部标记，请核对可公开范围"))
            }
            if rows == 1 && valid && !context {
              throw Problem(slot: i, note: (AppLanguage.isEnglish ? "Image \(i+1) lacks readable context. Check its description." : "第 \(i+1) 张缺少可识别的说明文字，请检查上下文"))
            }
            if !residual.isEmpty {
              throw Problem(slot: i, note: (AppLanguage.isEnglish ? "Check image \(i+1) for email, phone, keys or paths." : "第 \(i+1) 张还有疑似隐私，请核对邮箱、电话、密钥或路径"))
            }
            return mode == .common || (rows == 1 && valid)
          }
          guard match else {
            throw Problem(
              slot: i, note: (AppLanguage.isEnglish ? "Image \(i+1) at position \(position+1) needs one distinct \(T(Self.fields[position])) row." : "原第 \(i+1) 张在第 \(position+1) 位，未读到唯一的\(Self.fields[position])行"))
          }
        } catch let issue as Problem {
          if findings == nil { findings = issue } else { findings?.include(issue) }
        }
      }
      try stop.check()
      if let findings { throw findings }
    }
    try stop.check()
    self.mode = mode
    images = copies
    strip = try Self.stack(copies, stop: stop)
  }

  // Repack the RGB of verified, app-generated copies. No reading the input
  // files, compositing transparent layers, rescaling or inferring page order.
  static func stack(_ copies: [Data], stop: StopFlag) throws -> Data? {
    guard (2...6).contains(copies.count) else { return nil }
    let gap = 16
    var width = 0
    var height = gap * (copies.count - 1)
    for data in copies {
      guard let source = CGImageSourceCreateWithData(data as CFData, nil),
        let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
        let w = p[kCGImagePropertyPixelWidth] as? Int,
        let h = p[kCGImagePropertyPixelHeight] as? Int,
        (1...12000).contains(w), (1...12000).contains(h)
      else { return nil }
      width = max(width, w)
      height += h
    }
    guard height <= 12000, width * height <= 12_000_000 else { return nil }
    var rgb = Data(repeating: 226, count: width * height * 3)
    var y = 0
    for data in copies {
      try stop.check()
      let src = try Source.picture(data).pages[0].raster
      guard src.width <= width, y + src.height <= height else { throw Issue("图片尺寸变化") }
      let x = (width - src.width) / 2
      rgb.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
        src.rgb.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
          for j in 0..<src.height {
            memcpy(
              out.baseAddress! + ((y + j) * width + x) * 3, input.baseAddress! + j * src.width * 3,
              src.width * 3)
          }
        }
      }
      y += src.height + gap
    }
    try stop.check()
    let sheet = Raster(width: width, height: height, rgb: rgb)
    let png = try PackedPage(sheet, paper: sheet.size, image: true).png()
    guard try Source.picture(png).pages[0].raster.rgb == rgb else { throw Issue("合图回读有差异") }
    return png
  }

  // Only explicit standalone identifiers are comparable. Never infer a
  // customer from a shared timestamp, an unlabeled code or a filename.
  static func reference(_ line: String) -> String? {
    guard line.count <= 55,
      let prefix = line.range(
        of: #"^(?:工单编号|工单号|ticketid|ticket#|caseid|case#)[:=#]?"#,
        options: .regularExpression)
    else { return nil }
    let id = String(line[prefix.upperBound...])
    guard id.range(of: #"^[a-z0-9][a-z0-9_-]{1,31}$"#, options: .regularExpression) != nil,
      id.contains(where: { $0.isNumber })
    else { return nil }
    return id
  }

  // A hint on the normalized OCR row, not a URL parser or an instruction to
  // follow a link. Ordinary links, query pagination and labels alone stay quiet.
  struct LinkCheck {
    private var address: Box?
    private(set) var flagged = false

    mutating func observe(_ line: String, _ box: Box) {
      guard !flagged else { return }
      // Keep only the previous row's geometry, never its text or values.
      defer { address = line.contains("https://") || line.contains("http://") ? box : nil }
      if let prior = address, let first = line.first, "?&#".contains(first) {
        let h = max(1, prior.y1 - prior.y0, box.y1 - box.y0)
        if box.y0 > prior.y0, box.y0 - prior.y1 <= h * 4, abs(prior.x0 - box.x0) <= h * 2 {
          flagged = Self.hasParameter(line[...])
          if flagged { return }
        }
      }
      if let scheme = line.range(of: #"https?://"#, options: .regularExpression) {
        flagged = Self.hasParameter(line[scheme.upperBound...])
      }
    }

    private static func hasParameter(_ tail: Substring) -> Bool {
      return tail.range(
        of:
          #"[?&#](?:access_token|auth|authorization|token|session(?:id|_id)?|sid|invite(?:_code)?|sig(?:nature)?|x-amz-signature|api[_-]?key|password)=[^&#?]+"#,
        options: .regularExpression) != nil
    }
  }

  static func hasField(_ line: String, at slot: Int) -> Bool {
    let names = [["版本", "version"], ["时间", "time"], ["错误码", "错误代码", "errorcode"]]
    return names.indices.contains(slot) && names[slot].contains(where: line.hasPrefix)
  }

  static func recognized(_ line: String, at slot: Int) -> Bool {
    let pattern: String
    switch slot {
    case 0: pattern = #"^(?:版本号?|version)[:=]?v?[0-9]{1,4}(?:\.[0-9]{1,5}){1,3}$"#
    case 1: pattern = #"^(?:时间|time)[:=]?(?:[01]?[0-9]|2[0-3]):[0-5][0-9](?::[0-5][0-9])?$"#
    case 2: pattern = #"^(?:错误码|错误代码|errorcode)[:=#]?[a-z]{0,8}[-_]?[0-9]{2,6}$"#
    default: return false
    }
    return line.range(of: pattern, options: .regularExpression) != nil
  }

  mutating func checked() { if !finished { cursor += 1 } }
  mutating func back() { cursor = max(0, cursor - 1) }

  static func name(_ index: Int) -> String { String(format: "partif-%04d.png", index + 1) }

  // Stage beside the target. Never publish a partial set, merge an existing
  // folder or include source filenames, a manifest, or the job description.
  func save(
    in parent: URL, folder: String, joined: Bool = false,
    write: (Data, URL) throws -> Void = {
      try Disk.save($0, to: $1, image: true)
    }
  ) throws {
    guard finished, parent.isFileURL, !folder.isEmpty, folder != ".", folder != "..",
      !folder.contains("/"), !folder.contains("\0")
    else { throw Issue("请先核对每一张副本。") }
    if joined && strip == nil { throw Issue("当前不能合为长图") }
    let output = joined ? [strip].compactMap { $0 } : images
    let manager = FileManager.default
    let stage = parent.appendingPathComponent(".partif-" + UUID().uuidString, isDirectory: true)
    let dest = parent.appendingPathComponent(folder, isDirectory: true)
    try manager.createDirectory(
      at: stage, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    do {
      for (i, data) in output.enumerated() {
        try autoreleasepool { try write(data, stage.appendingPathComponent(Self.name(i))) }
      }
      let files = try manager.contentsOfDirectory(atPath: stage.path)
      guard Set(files) == Set(output.indices.map(Self.name)) else { throw Issue("文件清单异常") }
      for (i, data) in output.enumerated() {
        let url = stage.appendingPathComponent(Self.name(i))
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
          try Data(contentsOf: url) == data
        else { throw Issue("回读不一致") }
      }
      guard renamex_np(stage.path, dest.path, UInt32(RENAME_EXCL)) == 0 else {
        throw Issue("无法新建整组目录")
      }
    } catch {
      do { try manager.removeItem(at: stage) } catch { throw Issue("整组另存失败，可能留有临时副本，请检查目标位置。") }
      throw Issue("整组未另存，请检查可用空间或更换本机位置。")
    }
  }
}

/// Small sets only. All positions refer to the current delivery, never to
/// the underlying list of original files or a previous export.
final class HandoffOrder: NSView {
  private(set) var slots: [Int]
  private let thumbnails: [NSImage]
  private var views = [NSImageView]()
  private var labels = [NSTextField]()
  private var menus = [NSPopUpButton]()

  init?(_ work: Workset) {
    let n = work.items.count
    guard (2...6).contains(n) else { return nil }
    slots = Array(work.items.indices)
    var images = [NSImage]()
    for item in work.items {
      let options =
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceThumbnailMaxPixelSize: 420,
        ] as CFDictionary
      guard let data = item.bytes,
        let src = CGImageSourceCreateWithData(data as CFData, nil),
        let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, options)
      else { return nil }
      images.append(NSImage(cgImage: thumb, size: NSSize(width: thumb.width, height: thumb.height)))
    }
    thumbnails = images
    let columns = n == 4 ? 2 : min(n, 3)
    let rows = (n + columns - 1) / columns
    let w: CGFloat = columns == 2 ? 220 : 180
    let h: CGFloat = rows > 1 ? 165 : 196
    super.init(frame: CGRect(x: 0, y: 0, width: w * CGFloat(columns), height: h * CGFloat(rows)))
    for i in slots {
      let x = CGFloat(i % columns) * w
      let y = CGFloat(rows - i / columns - 1) * h
      let image = NSImageView(frame: CGRect(x: x + 5, y: y + 57, width: w - 10, height: h - 66))
      image.imageScaling = .scaleProportionallyUpOrDown
      image.imageFrameStyle = .grayBezel
      views.append(image)
      addSubview(image)
      let label = NSTextField(labelWithString: "")
      label.alignment = .center
      label.frame = CGRect(x: x, y: y + 32, width: w, height: 21)
      labels.append(label)
      addSubview(label)
      let menu = NSPopUpButton(
        frame: CGRect(x: x + 13, y: y + 3, width: w - 26, height: 27), pullsDown: false)
      menu.addItems(withTitles: slots.map { (AppLanguage.isEnglish ? "Move to \($0+1)" : "移至第 \($0+1) 位") })
      menu.target = self
      menu.tag = i
      menu.action = #selector(moveImage(_:))
      menus.append(menu)
      addSubview(menu)
    }
    render()
  }

  required init?(coder: NSCoder) { return nil }

  @objc private func moveImage(_ menu: NSPopUpButton) {
    let dest = menu.indexOfSelectedItem
    guard slots.indices.contains(dest), slots.indices.contains(menu.tag) else { return }
    let source = slots.remove(at: menu.tag)
    slots.insert(source, at: dest)
    render()
  }

  private func render() {
    for (i, slot) in slots.enumerated() {
      views[i].image = thumbnails[slot]
      let label = (AppLanguage.isEnglish ? "Position \(i+1)   ·   Original \(slot+1)" : "第 \(i+1) 位   ·   原图序号 \(slot+1)")
      labels[i].stringValue = label
      menus[i].setAccessibilityLabel(label + T("，选择新位置"))
      menus[i].selectItem(at: i)
      menus[i].item(at: i)?.title = (AppLanguage.isEnglish ? "Position \(i+1)" : "当前位置 \(i+1)")
    }
  }
}

extension Desk {
  func supportSetDemo() {
    guard !busy, agentMode, confirmTaskReplacement() else { return }
    do {
      let inputs = try (0..<3).map { LocalInput.memory(try Art.supportTicket(step: $0)) }
      jobs.release()
      jobs.demo = true
      jobs.inputs = inputs
      jobs.field.stringValue = T("遮住邮箱和路径")
      taskStatus("虚构报障三图 · 按回车处理，再点「整组核对」")
      refresh()
      focusTask()
    } catch { taskStatus("无法载入示例", failure: true) }
  }

  func matchesHandoff(_ revision: UUID) -> Bool {
    guard agentMode, !busy, jobs.revision == revision, let work = jobs.receipt,
      work.items.count == jobs.inputs.count, jobs.parsed?.command == work.brief.command
    else { return false }
    return !jobs.attempted || work.items.allSatisfy { jobs.saved.contains($0.index) }
  }

  func beginHandoff(present: @escaping (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() })
  {
    let revision = jobs.revision
    if jobs.attempted, let work = jobs.receipt,
      work.items.contains(where: { !jobs.saved.contains($0.index) })
    {
      taskStatus("有跳过或未核验的副本，不能整组另存。请先修正。", failure: true)
      return
    }
    guard matchesHandoff(revision), let work = jobs.receipt else { return }
    if let i = work.items.firstIndex(where: { $0.bytes == nil || !$0.image }) {
      jobs.selected = i
      taskStatus((AppLanguage.isEnglish ? "Missing image for item \(i+1). Set not saved." : "第 \(i+1) 份缺少图片副本，整组未另存"), failure: true)
      refresh()
      return
    }
    let choice = NSAlert()
    choice.messageText = (AppLanguage.isEnglish ? "Screen sharing off? Review \(work.items.count) copies" : "已停止共享屏幕？核对本轮 \(work.items.count) 张副本")
    choice.informativeText = """
      将显示本轮全部处理图。请确认属于同一件事，检查有无漏图、漏遮和误遮。原目录不变。

      通用检查会提示部分隐私及工单号冲突。三图报障还要求依次读到版本、时间、错误码。逐张目检仅查完全重复的副本和选填的排除词。
      排除词限一项，按识别出的单行文字查找，可能漏查。不要输入密码。
      """
    let excluded = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 28))
    excluded.placeholderString = T("选填 · 不应出现在任何图中的词")
    excluded.setAccessibilityLabel(T("本次排除词，选填"))
    let arrange = NSButton(checkboxWithTitle: T("先调整本次顺序"), target: nil, action: nil)
    if work.items.count <= 6 {
      let options = NSView(frame: NSRect(x: 0, y: 0, width: 430, height: 30))
      excluded.frame.size.width = 268
      arrange.frame = NSRect(x: 276, y: 1, width: 154, height: 28)
      options.addSubview(excluded)
      options.addSubview(arrange)
      choice.accessoryView = options
    } else {
      choice.accessoryView = excluded
    }
    choice.addButton(withTitle: T("取消"))
    choice.addButton(withTitle: T("通用检查"))
    let guided = choice.addButton(withTitle: T("三图报障"))
    guided.isEnabled = work.items.count == 3
    choice.addButton(withTitle: T("逐张目检"))
    if AppLanguage.isEnglish {
      choice.messageText = "Screen sharing off? Review \(work.items.count) images"
      choice.informativeText = "All copies will be visible. Check context, order and masks. General checks flag some private data and ticket conflicts. Support Trio requires version, time and error code in order. Visual review checks only duplicates and one optional excluded term. OCR may miss matches. Do not enter passwords."
      excluded.placeholderString = "Optional term to exclude"
      arrange.title = "Reorder first"
      for (button, title) in zip(choice.buttons, ["Cancel","General","Support Trio","Visual Review"]) { button.title = title }
    }
    let action = present(choice)
    let term = Policy.normalized(excluded.stringValue)
    let invalid = term.count > 80 || (!excluded.stringValue.isEmpty && term.isEmpty)
    excluded.stringValue = ""
    guard matchesHandoff(revision) else { return }
    let mode: Handoff.Mode
    switch action {
    case .alertSecondButtonReturn: mode = .common
    case .alertThirdButtonReturn where work.items.count == 3: mode = .support
    case _ where action.rawValue == NSApplication.ModalResponse.alertThirdButtonReturn.rawValue + 1:
      mode = .visual
    default: return
    }
    guard !invalid else {
      taskStatus("排除词须为 1 到 80 个有效字符，或留空", failure: true)
      return
    }
    let order: [Int]?
    if arrange.state == .on {
      guard let grid = HandoffOrder(work) else {
        taskStatus("无法显示处理图，未另存", failure: true)
        return
      }
      let panel = NSAlert()
      panel.messageText = T("调整这次交付的顺序")
      panel.informativeText = AppLanguage.isEnglish ? "Choose a position below each preview. Read left to right, then top to bottom. These processed thumbnails can still reveal private data. Changes apply to this review and export only, not the task or draft order." : """
        选择图片下方的位置来移动，其他图随之顺移。请按从左到右、从上到下的顺序查看。只显示处理后的缩略图，仍可能漏遮。
        只影响这次核对及另存。任务清单和普通草稿的顺序不变。
        """
      panel.accessoryView = grid
      panel.addButton(withTitle: T("取消"))
      panel.addButton(withTitle: T("按此顺序核对"))
      guard present(panel) == .alertSecondButtonReturn && matchesHandoff(revision) else { return }
      order = grid.slots
    } else {
      order = nil
    }
    let flag = StopFlag()
    busy = true
    task = flag
    taskStatus("核对本轮图片副本…")
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result {
        try Handoff(work, mode: mode, stop: flag, excluded: term, order: order)
      }
      DispatchQueue.main.async {
        guard self.task === flag else { return }
        self.busy = false
        self.task = nil
        defer { self.refresh() }
        guard !flag.cancelled, self.matchesHandoff(revision) else {
          self.taskStatus("整组核对已停止，未另存")
          return
        }
        switch result {
        case .failure(let error):
          if let problem = error as? Handoff.Problem {
            self.jobs.groupIssues.merge(problem.notes) { _, latest in latest }
            self.jobs.selected = problem.slot
            self.taskStatus(self.jobs.groupWarning ?? problem.note, failure: true)
          } else {
            self.taskStatus("副本读取未完成，整组未另存", failure: true)
          }
        case .success(let handoff):
          if let prior = self.jobs.groupWarning {
            let caution = NSAlert()
            caution.messageText = T("本轮之前有疑点，请特别核对")
            caution.informativeText = prior + T("。检查范围可能已改变，先前的排除词不会保留。请自行确认疑点已解决。")
            caution.addButton(withTitle: T("返回"))
            caution.addButton(withTitle: T("继续逐张核对"))
            guard present(caution) == .alertSecondButtonReturn, self.matchesHandoff(revision)
            else {
              self.taskStatus("整组未另存")
              return
            }
          }
          self.taskStatus("整组核对中 · 未另存")
          self.refresh()
          self.reviewHandoff(handoff, revision: revision, present: present)
        }
      }
    }
  }

  func reviewHandoff(
    _ initial: Handoff, revision: UUID,
    present: (NSAlert) -> NSApplication.ModalResponse
  ) {
    var group = initial
    let n = group.images.count
    while matchesHandoff(revision) {
      let panel = NSAlert()
      panel.addButton(withTitle: T("退出"))
      if group.finished {
        panel.messageText = (AppLanguage.isEnglish ? "All viewed. Deliver these \(n) images together?" : "已逐张查看 · 确认这 \(n) 张要一起交付？")
        let detail =
          group.mode == .support
          ? T("依次为版本、时间、错误码。程序只检查了格式与部分隐私线索。")
          : (group.mode == .common ? T("检查了部分隐私和工单号冲突，未核对必留字段。") : T("本次为目检，没有自动核对必留字段。"))
        panel.informativeText = """
          \(detail)
          请确认同一客户、同一件事、顺序和数量正确，所需上下文齐全，隐私已处理。另存为按顺序编号的 PNG，不含原件和原文件名。不会自动发送。
          """
        if group.reordered {
          panel.informativeText +=
            T("\n本次图序（原编号）  ") + group.slots.map { String($0 + 1) }.joined(separator: " → ")
        }
        panel.addButton(withTitle: T("确认并分图另存…"))
        panel.addButton(withTitle: T("返回检查"))
        if let bytes = group.strip, let image = NSImage(data: bytes) {
          panel.accessoryView = Self.previewPane(image)
          panel.informativeText += T("\n可改存为下方一张长图。请滚动确认整幅，接收平台可能缩小图片。")
          panel.addButton(withTitle: T("只存长图…"))
        }
      } else {
        let i = group.cursor
        jobs.selected = group.slots[i]
        guard let image = NSImage(data: group.images[i]) else {
          taskStatus((AppLanguage.isEnglish ? "Cannot preview image \(i+1). Set not saved." : "第 \(i+1) 张无法预览，整组未另存"), failure: true)
          return
        }
        panel.messageText = (AppLanguage.isEnglish ? "Image \(i+1) / \(n)   ·   " : "第 \(i+1) / \(n) 张   ·   ") + group.prompt
        if group.reordered { panel.messageText += (AppLanguage.isEnglish ? "(original \(group.slots[i]+1))" : "（原第 \(group.slots[i]+1) 张）") }
        panel.informativeText = T("请放大并滚动检查客户、上下文和隐私。网址可能含凭据，也可能被整行遮住。退出或修正后需重新核对。")
        panel.accessoryView = Self.previewPane(image)
        panel.addButton(withTitle: i + 1 == n ? T("已核对，汇总") : T("已核对，下一张"))
        panel.addButton(withTitle: T("去修正")).isEnabled = jobs.canRepair
        if i > 0 { panel.addButton(withTitle: T("上一张")) }
      }
      if AppLanguage.isEnglish {
        if group.finished {
          panel.messageText = "Save these \(n) images together?"
          panel.informativeText = "Verify the client, context, order, count, private data and required fields. Only the reviewed PNG copies will be saved. Nothing is sent automatically. If saving one long image, scroll through the entire preview first."
          for (button,title) in zip(panel.buttons,["Exit","Save Separate Copies…","Back to Review","Save Long Image…"]) { button.title = title }
        } else {
          let i = group.cursor
          let prompt = group.mode == .support ? ["Version","Time","Error code"][i] : "Check context and masks"
          panel.messageText = "\(i+1) / \(n) · " + prompt
          panel.informativeText = "Zoom and scroll through the whole copy. Links can expose credentials or be masked entirely. Editing or exiting requires a fresh review."
          for (button,title) in zip(panel.buttons,["Exit",i+1 == n ? "Reviewed · Summary" : "Reviewed · Next","Edit","Previous"]) { button.title = title }
        }
      }
      let answer = present(panel)
      guard matchesHandoff(revision) else { return }
      if answer == .alertSecondButtonReturn {
        if group.finished {
          chooseHandoffLocation(group, revision: revision, joined: false)
          return
        }
        group.checked()
      } else if answer == .alertThirdButtonReturn && group.finished {
        group.back()
      } else if answer == .alertThirdButtonReturn && jobs.canRepair {
        taskStatus("整组核对已退出，修正后请重新检查")
        refresh()
        requestRepair()
        return
      } else if answer.rawValue == NSApplication.ModalResponse.alertThirdButtonReturn.rawValue + 1,
        group.finished && group.strip != nil || !group.finished && group.cursor > 0
      {
        if group.finished {
          chooseHandoffLocation(group, revision: revision, joined: true)
          return
        }
        group.back()
      } else {
        taskStatus("已退出整组核对，未另存")
        return
      }
    }
  }

  private func chooseHandoffLocation(_ group: Handoff, revision: UUID, joined: Bool) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.prompt = localizedPrompt("另存整组","Save Set")
    panel.message =
      joined ? T("只保存预览中的一张长图。请选择未同步的本机位置。") : (AppLanguage.isEnglish ? "Choose an unsynced local folder. A new subfolder will contain \(group.images.count) reviewed copies." : "请选择未同步的本机位置。新建独立文件夹，另存 \(group.images.count) 张人工核对的副本。")
    if AppLanguage.isEnglish { panel.message = joined ? "Choose an unsynced local folder for one long image." : "Choose an unsynced local folder for the reviewed copies." }
    guard panel.runModal() == .OK, let parent = panel.url else {
      taskStatus("已取消整组另存")
      return
    }
    saveHandoff(group, in: parent, revision: revision, joined: joined)
  }

  func saveHandoff(_ group: Handoff, in parent: URL, revision: UUID, joined: Bool = false) {
    guard group.finished, matchesHandoff(revision),
      let items = jobs.receipt?.items, group.slots.sorted() == Array(items.indices),
      group.slots.map({ items[$0].bytes }) == group.images.map(Optional.some)
    else { return }
    let folder = (joined ? T("partif-长图-") : T("partif-整组-")) + UUID().uuidString.prefix(8)
    let scoped = parent.startAccessingSecurityScopedResource()
    busy = true
    taskStatus("整组另存并回读…")
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      defer { if scoped { parent.stopAccessingSecurityScopedResource() } }
      let result = Result { try group.save(in: parent, folder: String(folder), joined: joined) }
      DispatchQueue.main.async {
        self.busy = false
        switch result {
        case .success:
          if self.jobs.revision == revision {
            self.jobs.groupFolder = String(folder)
            self.jobs.groupOrder = group.slots
            self.jobs.groupIssues.removeAll()
          }
          self.taskStatus(
            joined ? T("长图回读一致 · ") + folder : (AppLanguage.isEnglish ? "\(group.images.count) images verified · " : "整组 \(group.images.count) 张回读一致 · ") + folder)
        case .failure(let error):
          self.taskStatus((error as? Issue)?.errorDescription ?? T("整组另存失败"), failure: true)
        }
        self.refresh()
      }
    }
  }
}
