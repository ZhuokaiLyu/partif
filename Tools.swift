import AppKit
import UniformTypeIdentifiers

final class RuleOptions: TopView {
  var toggles = [(Kind, NSButton)]()
  let words = NSTextView()
  let style = NSPopUpButton()
  let color = NSPopUpButton()
  let template = NSButton(checkboxWithTitle: localizedPrompt("叠加当前页的遮挡位置（仅同尺寸）", "Also mask these positions on same-size pages"), target: nil, action: nil)
  init(policy: Policy, canUseTemplate: Bool, batch: Bool, finish: Finish) {
    super.init(frame: NSRect(x: 0, y: 0, width: 398, height: batch ? 340 : 300))
    for (n, k) in Kind.allCases.prefix(8).enumerated() {
      let box = NSButton(checkboxWithTitle: T(k.rawValue), target: nil, action: nil)
      box.frame = NSRect(x: n % 2 * 195, y: n / 2 * 28, width: 190, height: 25)
      box.state = policy.kinds.contains(k) ? .on : .off
      addSubview(box)
      toggles.append((k, box))
    }
    template.isHidden = !canUseTemplate
    template.frame = NSRect(x: 0, y: 115, width: 395, height: 26)
    template.isEnabled = canUseTemplate
    addSubview(template)
    let note = NSTextField(labelWithString: T("自定义词 · 每行一个或用逗号分隔"))
    note.frame = NSRect(x: 0, y: 155, width: 267, height: 24)
    addSubview(note)
    let load = NSButton(title: localizedPrompt("从 TXT 导入", "Import TXT"), target: self, action: #selector(importList))
    load.frame = NSRect(x: 270, y: 148, width: 128, height: 32)
    addSubview(load)
    let sc = NSScrollView(frame: NSRect(x: 0, y: 185, width: 397, height: 83))
    sc.hasVerticalScroller = true
    sc.borderType = .bezelBorder
    words.frame = NSRect(x: 0, y: 0, width: 370, height: 80)
    words.isRichText = false
    words.isAutomaticSpellingCorrectionEnabled = false
    words.isAutomaticTextReplacementEnabled = false
    words.isAutomaticQuoteSubstitutionEnabled = false
    words.isAutomaticDashSubstitutionEnabled = false
    words.isContinuousSpellCheckingEnabled = false
    words.isVerticallyResizable = true
    words.autoresizingMask = [.width]
    words.textContainer?.widthTracksTextView = true
    words.textContainerInset = NSSize(width: 4, height: 4)
    words.font = .systemFont(ofSize: 13)
    words.string = policy.words.joined(separator: "\n")
    sc.documentView = words
    addSubview(sc)
    let hint = NSTextField(labelWithString: T("本次使用，退出后不保留。命中敏感词将遮住整行。"))
    hint.frame = NSRect(x: 0, y: 271, width: 396, height: 24)
    hint.textColor = .secondaryLabelColor
    hint.font = .systemFont(ofSize: 12)
    addSubview(hint)
    if batch {
      let title = NSTextField(labelWithString: T("批次遮挡样式"))
      title.frame = CGRect(x: 0, y: 304, width: 125, height: 23)
      addSubview(title)
      style.frame = CGRect(x: 126, y: 300, width: 168, height: 30)
      style.addItems(
        withTitles: Finish.allCases.map { AppLanguage.isEnglish ? T($0.rawValue) : $0.scene + " · " + ($0 == .solid ? "纯色" : $0.rawValue) })
      style.selectItem(at: Texture.allCases.firstIndex(of: finish.texture) ?? 0)
      color.frame = CGRect(x: 298, y: 300, width: 98, height: 30)
      color.addItems(withTitles: Ink.palette.map { T($0.name) })
      color.selectItem(withTitle: T(finish.ink.name))
      color.setAccessibilityLabel(T("批量颜色"))
      addSubview(color)
      addSubview(style)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  @objc func importList() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.plainText]
    guard panel.runModal() == .OK, let u = panel.url else { return }
    let access = u.startAccessingSecurityScopedResource()
    defer { if access { u.stopAccessingSecurityScopedResource() } }
    do {
      let f = try FileHandle(forReadingFrom: u)
      defer { try? f.close() }
      guard let data = try f.read(upToCount: 400001), data.count <= 400000,
        let str = String(data: data, encoding: .utf8)
      else { throw Issue("请选择 400 KB 以内的 UTF-8 词表。") }
      _ = try Policy.parse(str)
      words.string = str
    } catch { NSAlert(error: error).runModal() }
  }
}

extension Desk {
  func configure(batch: Bool) -> Policy? {
    let canTemplate =
      batch && plans.indices.contains(index) && !plans[index].reveal && !plans[index].omit
      && !plans[index].boxes.isEmpty && plans[index].keep.isEmpty
    let options = RuleOptions(
      policy: rules, canUseTemplate: canTemplate, batch: batch, finish: finish)
    let panel = NSAlert()
    panel.messageText = batch ? localizedPrompt("批量生成待复核副本", "Create Batch Drafts") : localizedPrompt("离线识别设置", "Local Detection")
    panel.informativeText =
      batch
      ? localizedPrompt("批处理不使用必留区。尺寸不符、整行定位冲突、空选区、PDF 批注或复扫仍有匹配时会跳过。固定位置不会跟随内容，局部框和图形可能错位，请逐份核对。", "Batch ignores required areas. Size mismatch, row conflicts, missing masks, PDF annotations or residual matches can block copies. Fixed boxes do not follow content. Check each file.")
      : localizedPrompt("应用到本文件的所有保留页。跳过「只公开框内」页。建议补画未识别的区域，右键可以移除误选框。", "Applies to all included pages except Reveal Inside pages. Add missed areas manually. Right-click to remove a mask.")
    panel.addButton(withTitle: batch ? T("选择输出文件夹…") : T("保存设置"))
    panel.addButton(withTitle: T("取消"))
    panel.accessoryView = options
    while panel.partifRunModal() == .alertFirstButtonReturn {
      do {
        var next = Policy()
        next.kinds = Set(options.toggles.compactMap { $0.1.state == .on ? $0.0 : nil })
        next.words = try Policy.parse(options.words.string)
        if canTemplate && options.template.state == .on {
          next.layout = LayoutMask(size: board.pixels, boxes: plans[index].boxes)
        }
        guard !next.empty else { throw Issue("至少勾选一项，或填写关键词。") }
        if !batch {
          rules = next
        } else {
          next.batchFinish = Finish.allCases[options.style.indexOfSelectedItem].tinted(
            Ink.palette[options.color.indexOfSelectedItem])
        }
        return next
      } catch { problem(error) }
    }
    return nil
  }
  func addToPlans(_ updates: [Int: [Box]]) throws {
    var changes = [Int: Plan]()
    for (i, boxes) in updates {
      guard plans.indices.contains(i), !plans[i].omit, !plans[i].reveal else { continue }
      var p = plans[i]
      for b in boxes where !p.boxes.contains(b) { p.boxes.append(b) }
      guard p.boxes.count <= 512 else { throw Issue((AppLanguage.isEnglish ? "Page \(i+1) exceeds 512 boxes. None added." : "第 \(i+1) 页选区超过 512 个，本次未添加。")) }
      if p != plans[i] { changes[i] = p }
    }
    for (i, plan) in changes {
      past[i].append(plans[i])
      if past[i].count > 80 { past[i].removeFirst() }
      future[i] = []
      plans[i] = plan
    }
    if !changes.isEmpty { exported = false }
    refresh()
  }
  func applyEverywhere() {
    guard !busy, review == nil, let d = doc, !plans[index].boxes.isEmpty, !plans[index].reveal,
      !plans[index].omit
    else { return }
    let others = plans.indices.filter {
      $0 != index && !plans[$0].omit && !plans[$0].reveal
        && d.pages[$0].raster.size == board.pixels
    }
    guard !others.isEmpty else {
      _ = alert(T("没有适用页"), T("仅适用于同尺寸、保留且采用「遮住框内」的其他页面。"))
      return
    }
    guard alert((AppLanguage.isEnglish ? "Apply to \(others.count) other pages?" : "添加到另外 \(others.count) 页？"), T("会复制当前页全部黑框，保留各页原有遮挡。请检查各页内容是否对齐。"), T("应用")) else {
      return
    }
    do {
      try addToPlans(Dictionary(uniqueKeysWithValues: others.map { ($0, plans[index].boxes) }))
    } catch { problem(error) }
  }
  func scan() {
    guard repair == nil else { return }
    guard !busy, review == nil, let d = doc else { return }
    let selected = plans.indices.filter { !plans[$0].reveal && !plans[$0].omit }
    guard !selected.isEmpty else {
      _ = alert(T("没有可识别的页面"), T("自动识别只为「遮住框内」的保留页增加黑框。"))
      return
    }
    if board.marking { togglePin() }
    let active = rules
    let flag = StopFlag()
    task = flag
    busy = true
    message = "本机识别中…"
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      var findings = [Int: [Hit]]()
      do {
        for i in selected {
          try flag.check()
          DispatchQueue.main.async {
            self.message = (AppLanguage.isEnglish ? "Scanning page \(i+1)…" : "识别第 \(i+1) 页…")
            self.needsDisplay = true
          }
          findings[i] = try autoreleasepool {
            try Scanner.find(d.pages[i].raster, policy: active, stop: flag)
          }
        }
        let hits = findings
        DispatchQueue.main.async {
          self.task = nil
          self.busy = false
          self.message = ""
          self.refresh()
          guard !flag.cancelled else { return }
          do {
            let before = self.plans.reduce(0) { $0 + $1.boxes.count }
            try self.addToPlans(hits.mapValues { $0.map(\.box) })
            let delta = self.plans.reduce(0) { $0 + $1.boxes.count } - before
            let stats = Dictionary(grouping: hits.values.flatMap { $0 }, by: \.kind)
            let desc = Kind.allCases.compactMap { k in
              stats[k].map { "\(T(k.rawValue)) \($0.count)" }
            }.joined(separator: "  ·  ")
            let skipped = d.pages.count - selected.count
            self.statusDetails =
              desc.isEmpty
              ? T("未找到匹配，请手动核对。")
              : T("可能漏检，请手动复核。") + (skipped > 0 ? (AppLanguage.isEnglish ? "Skipped \(skipped) pages." : "跳过 \(skipped) 页。") : "") + " " + desc
            self.message = (AppLanguage.isEnglish ? "\(delta) boxes added" : "新增 \(delta) 个框")
            self.refresh()
          } catch { self.problem(error) }
        }
      } catch {
        DispatchQueue.main.async {
          self.task = nil
          self.busy = false
          self.message = ""
          self.refresh()
          if !flag.cancelled {
            _ = self.alert(
              T("识别未完成，本次未添加选区"), (AppLanguage.isEnglish ? "\(T(error.localizedDescription))\nCheck system recognition or draw masks manually." : "\(error.localizedDescription)\n请检查系统识别能力，或改用手动画框。"))
          }
        }
      }
    }
  }

  func pastePicture(from pb: NSPasteboard = .general) {
    guard repair == nil else { return }
    if agentMode {
      taskPaste(pb)
      return
    }
    guard !busy, board.drawing == nil else { return }
    guard let bytes = pb.data(forType: .png) ?? pb.data(forType: .tiff),
      bytes.count <= Source.maxBytes
    else {
      _ = alert(T("没有可用的截图"), T("请先复制一张 PNG 或 TIFF 图片。"))
      return
    }
    guard discardOK() else { return }
    do { install(try Source.picture(bytes), T("粘贴的图片")) } catch { problem(error) }
  }
  func rememberExport() {
    prior = plans
    board.extra = []
    accepted = true
    exported = true
    message = "副本已保存"
    refresh()
  }
  func copyPreview(to pb: NSPasteboard = .general,
    present: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) {
    guard canConfirm, let current = review, current.image else { return }
    if repair != nil { requestManualApproval(copy: true); return }
    guard confirmLimitedCopy(copy:true,present:present) else { return }
    busy = true
    let whole = allowWhole
    message = "正在核验图片…"
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { () throws -> Data in
        var r = current
        guard let data = try r.confirm(shareWhole: whole) else { throw Issue("未完成核对。") }
        return data
      }
      DispatchQueue.main.async {
        self.busy = false
        self.message = ""
        self.completeCopy(result, to: pb)
      }
    }
  }
  static func writeLocalPNG(_ data: Data, to pb: NSPasteboard) throws {
    let item = NSPasteboardItem()
    guard item.setData(data, forType: .png),
      item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
    else { throw Issue("无法准备剪贴板。") }
    pb.prepareForNewContents(with: [.currentHostOnly])
    guard pb.writeObjects([item]) else { throw Issue("复制失败。") }
  }
  private func completeCopy(_ result: Result<Data, Error>, to pb: NSPasteboard) {
    do {
      let data = try result.get()
      try Self.writeLocalPNG(data, to: pb)
      rememberExport()
      message = "已复制处理图"
      refresh()
    } catch {
      refresh()
      problem(error)
    }
  }
  func pickBatch() {
    guard repair == nil else { return }
    if agentMode {
      chooseInputs()
      return
    }
    guard !busy, review == nil else { return }
    let p = NSOpenPanel()
    p.allowsMultipleSelection = true
    p.canChooseDirectories = true
    p.canChooseFiles = true
    p.title = T("选择多份文件或文件夹")
    p.prompt = T("添加到批次")
    p.message = T("文件夹只处理第一层支持的文件，不扫描隐藏文件、子目录或符号链接。")
    if p.runModal() == .OK { startBatch(p.urls) }
  }
  func startBatch(_ selected: [URL]) {
    guard repair == nil else { return }
    guard !busy, review == nil, !selected.isEmpty else { return }
    var access = selected.filter { $0.startAccessingSecurityScopedResource() }
    var started = false
    defer { if !started { for u in access { u.stopAccessingSecurityScopedResource() } } }
    do {
      var files = [URL]()
      var seen = Set<URL>()
      for u in selected where u.isFileURL {
        let attr = try u.resourceValues(forKeys: [
          .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
        ])
        guard attr.isSymbolicLink != true && attr.isPackage != true else { continue }
        let list =
          attr.isDirectory == true
          ? try FileManager.default.contentsOfDirectory(
            at: u, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: .skipsHiddenFiles
          ).sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
              == .orderedAscending
          } : [u]
        for f in list where Source.suffixes.contains(f.pathExtension.lowercased()) {
          let props = try f.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
          if props.isRegularFile == true && props.isSymbolicLink != true
            && seen.insert(f.standardizedFileURL).inserted
          {
            files.append(f)
          }
        }
      }
      guard !files.isEmpty else { throw Issue("没有找到支持的文件。") }
      guard let policy = configure(batch: true) else { return }
      let panel = NSOpenPanel()
      panel.canChooseFiles = false
      panel.canChooseDirectories = true
      panel.canCreateDirectories = true
      panel.message = localizedPrompt("为 \(files.count) 份文件建立新的「待复核」子文件夹，请选择未同步的本地位置。", "Choose an unsynced local folder for \(files.count) drafts in a new subfolder.")
      panel.prompt = T("开始处理")
      guard panel.runModal() == .OK, let dir = panel.url else { return }
      if dir.startAccessingSecurityScopedResource() { access.append(dir) }
      let dest = dir.appendingPathComponent(
        T("partif-待复核-") + String(UUID().uuidString.prefix(8)), isDirectory: true)
      try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: false)
      let scoped = access
      let inputs = files
      let reference = policy.layout == nil ? nil : doc?.pages[index].raster
      let flag = StopFlag()
      started = true
      busy = true
      task = flag
      message = "准备批处理…"
      refresh()
      DispatchQueue.global(qos: .userInitiated).async {
        let result = Batch.run(
          files: inputs, directory: dest, policy: policy, flag: flag, finish: policy.batchFinish,
          reference:reference
        ) {
          n, p in
          DispatchQueue.main.async {
            self.message = (AppLanguage.isEnglish ? "Item \(n)/\(inputs.count)" : "第 \(n)/\(inputs.count) 份") + (p > 0 ? (AppLanguage.isEnglish ? " · Page \(p)" : " · \(p) 页") : "")
            self.needsDisplay = true
          }
        }
        scoped.forEach { $0.stopAccessingSecurityScopedResource() }
        DispatchQueue.main.async {
          self.busy = false
          self.task = nil
          self.message = ""
          self.refresh()
          self.report(result, inputs, dest)
        }
      }
    } catch { problem(error) }
  }
  func report(_ result: BatchResult, _ inputs: [URL], _ dest: URL) {
    let note = NSAlert()
    note.messageText = result.summary
    note.informativeText = (AppLanguage.isEnglish ? "Output\n\(dest.path)\n\nThese drafts have not been reviewed. Check each one. Source names below are omitted from the report." : "输出位置\n\(dest.path)\n\n待复核副本未经过人工确认。请逐份打开检查。以下原文件名仅供本次对照，不写入报告。")
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 465, height: 190))
    let log = NSTextView(frame: NSRect(x: 0, y: 0, width: 450, height: 180))
    log.isEditable = false
    log.isVerticallyResizable = true
    log.textContainer?.widthTracksTextView = true
    log.string = inputs.enumerated().map { n, url in
      let status = n < result.entries.count ? result.entries[n] : T("未处理")
      return status + "    " + url.lastPathComponent
    }.joined(separator: "\n\n")
    scroll.documentView = log
    scroll.hasVerticalScroller = true
    note.accessoryView = scroll
    note.addButton(withTitle: T("完成"))
    note.addButton(withTitle: T("在访达中查看"))
    if note.runModal() == .alertSecondButtonReturn {
      NSWorkspace.shared.activateFileViewerSelecting([dest])
    }
  }
}

extension Desk {
  func setFinish(_ kind: Finish) {
    guard repair == nil else { return }
    guard !busy, review == nil, board.drawing == nil, finish != kind else { return }
    finish = kind
    exported = false
    message = ""
    refresh()
    window?.makeFirstResponder(board)
  }
  // Only repeated UI captions with supporting layout evidence can be
  // grouped. Never include an identity, a custom rule or an exposed area.
  var groupedWarnings: [Int] {
    guard !strictReview, let review, review.page == index,
      !plans[index].reveal, !review.unmarked, board.extra.isEmpty, !recheckFailed else { return [] }
    let ids = residue.indices.filter { n in
      let hit = residue[n]
      let r = hit.box.rect
      guard r.width + 84 <= 382 / 0.65, r.height + 32 <= 76 / 0.65 else { return false }
      return hit.noticeGroup && hit.kind == .quote && hit.also.isEmpty &&
        !hit.smallSenderRisk && !hit.touchesRow &&
        !plans[index].keep.contains { $0.rect.intersects(hit.box.rect) }
    }
    // Finish individual decisions before offering a group. Show all crops
    // at once in the confirmation sheet; never truncate a larger group.
    return ids.count == residue.count && (2...5).contains(ids.count) ? ids : []
  }
  func installWarnings(_ hits: [Hit]) {
    residue = hits.sorted { lhs,rhs in
      if lhs.noticeGroup != rhs.noticeGroup { return !lhs.noticeGroup }
      let a = lhs.box, b = rhs.box
      return a.y0 == b.y0 ? a.x0 < b.x0 : a.y0 < b.y0
    }
    board.residual = residue.map(\.box)
    nextArea = 0
    board.currentWarning = residue.count == 1 ? residue[0].box : nil
    refresh()
    if residue.count == 1 && longView { nextReviewTarget() }
  }
  func keepWarning() {
    guard !busy, let review, review.page == index, !recheckFailed, !residue.isEmpty else { return }
    let n = max(0, nextArea - 1)
    guard residue.indices.contains(n) else { return }
    let box = residue[n].box
    if board.currentWarning != box || !board.visibleRect.contains(board.project(box.rect)) {
      if longView {
        nextArea = n
        nextReviewTarget()
      } else {
        zoomBy(0)
        board.currentWarning = box
      }
      message = "已定位 · 再点保留此处"
      refresh()
      return
    }
    var left = residue
    keptWarnings.append([left.remove(at:n)])
    message = left.isEmpty ? "已保留 · 请核对全图" : "已保留一处"
    installWarnings(left)
    if left.count > 1 && longView { nextReviewTarget() }
  }
  func reviewNoticeGroup(present: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) {
    let ids = groupedWarnings
    guard !busy, let review, !ids.isEmpty else { return }
    let preview = review.preview.cgImage
    let alert = NSAlert()
    alert.messageText = (AppLanguage.isEnglish ? "Check \(ids.count) notifications" : "核对这 \(ids.count) 处通知提示")
    alert.informativeText = T("请逐行查看红框。若有昵称或看不清，请返回逐处处理。")
    alert.addButton(withTitle:T("返回"))
    alert.addButton(withTitle:T("保留图中各处"))
    let view = NSView(frame:CGRect(x:0,y:0,width:390,height:ids.count*82))
    for (row,i) in ids.enumerated() {
      let box = residue[i].box.rect
      let region = box.insetBy(dx:-42,dy:-16).intersection(CGRect(origin:.zero,size:review.preview.size))
      let scale = min(1.5, 382/region.width, 76/region.height)
      guard scale >= 0.65, let image = preview.cropping(to:region) else {
        message = "无法并排显示 · 请逐处核对"
        strictReview = true
        refresh()
        return
      }
      let frame = CGRect(x:4,y:CGFloat(ids.count-row-1)*82+3,width:region.width*scale,height:region.height*scale)
      let item = NSImageView(frame:frame)
      item.image = NSImage(cgImage:image,size:frame.size)
      let outline = NSView(frame:CGRect(x:(box.minX-region.minX)*scale, y:(region.maxY-box.maxY)*scale,
        width:box.width*scale,height:box.height*scale))
      outline.wantsLayer = true
      outline.layer?.borderColor = NSColor.systemRed.cgColor
      outline.layer?.borderWidth = 1.5
      item.addSubview(outline)
      view.addSubview(item)
    }
    alert.accessoryView = view
    let shown = residue.map(\.box)
    guard present(alert) == .alertSecondButtonReturn, groupedWarnings == ids,
      residue.map(\.box) == shown, self.review?.page == review.page else { return }
    keptWarnings.append(residue)
    message = "已核对通知 · 请再看全图"
    installWarnings([])
  }
  func recheck() {
    guard !busy, let review, residue.isEmpty else { return }
    busy = true
    keptWarnings.removeAll()
    message = "正在复扫本页…"
    refresh()
    let policy = rules
    DispatchQueue.global(qos: .userInitiated).async {
      let outcome = Result { try Scanner.residual(review.preview, policy: policy, masks:review.reviewMasks) }
      DispatchQueue.main.async {
        self.busy = false
        self.message = ""
        switch outcome {
        case .success(let hits):
          self.recheckFailed = false
          self.repair?.scannedPage = review.page
          self.message = hits.isEmpty ? "本页未再匹配 · 请核对" : (AppLanguage.isEnglish ? "\(hits.count) flags after rescan" : "复扫发现 \(hits.count) 处疑点")
          self.installWarnings(hits)
        case .failure(let err):
          self.recheckFailed = true
          self.message = "复扫失败 · 请重试"
          self.refresh()
          self.problem(err)
        }
      }
    }
  }
}
