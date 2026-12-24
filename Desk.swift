import AppKit
import UniformTypeIdentifiers

extension NSAlert {
  func partifRunModal() -> NSApplication.ModalResponse {
    messageText = T(messageText)
    informativeText = T(informativeText)
    for button in buttons { button.title = T(button.title) }
    return runModal()
  }
}

final class Desk: TopView {
  var openFragments: (() -> Void)?
  var agentMode = true
  var repair: RepairContext?
  let jobs = TaskSession()
  var doc: Source?
  var rules = Policy()
  var task: StopFlag?
  var prior: [Plan]?
  var accepted = false
  var label = ""
  var index = 0
  var plans = [Plan]()
  var past = [[Plan]](), future = [[Plan]]()
  var review: Review?
  var allowWhole = false, busy = false, floating = false, exported = false
  var message = ""
  let scroll = NSScrollView()
  let board = Artboard()
  var finish: Finish = .solid
  var nextArea = 0
  var inspectedArea: Int?
  var strictReview = false
  var residue = [Hit]()
  var keptWarnings = [[Hit]]()
  var recheckFailed = false
  var canConfirm: Bool {
    guard let r = review, !busy, !recheckFailed, repair == nil || repair?.scannedPage == r.page else { return false }
    return (!r.unmarked || allowWhole) && (board.extra.isEmpty || accepted) && residue.isEmpty
  }
  var focusMode = false
  var statusDetails = ""
  var inspector: Bool { !focusMode || review != nil }
  let side: CGFloat = 268
  let bar: CGFloat = 62
  var width: CGFloat { bounds.width }
  var height: CGFloat { bounds.height }
  var split: CGFloat { inspector ? width - side : width }
  var dirty: Bool {
    !exported && plans.contains(where: { $0.omit || !$0.boxes.isEmpty || !$0.keep.isEmpty })
  }
  var conflictPage: Int? {
    guard let doc else { return nil }
    return plans.indices.first(where: { plans[$0].conflict(doc.pages[$0].raster.size) != nil })
  }
  var canProceed: Bool {
    plans.contains(where: { $0.omit || !$0.boxes.isEmpty }) && !plans.allSatisfy(\.omit)
  }
  override init(frame: NSRect) {
    super.init(frame: frame)
    scroll.drawsBackground = false
    scroll.contentView.drawsBackground = false
    board.onSelect = { [weak self] in self?.selectionChanged() }
    board.onZoom = { [weak self] factor, point in self?.zoomBy(factor, anchor: point) }
    board.onCommand = { [weak self] e in self?.command(e) ?? false }
    board.setAccessibilityElement(true)
    board.setAccessibilityRole(.group)
    board.setAccessibilityLabel(T("打码画布"))
    scroll.borderType = .noBorder

    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.autohidesScrollers = true
    scroll.scrollerStyle = .overlay
    scroll.documentView = board
    scroll.contentView.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(self, selector: #selector(longPositionChanged(_:)),
      name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    addSubview(scroll)
    board.onReplace = { [weak self] i, b in self?.replaceBox(i, b) }
    board.onFinding = { [weak self] point in self?.coverFindings(at: point) }
    board.onTrim = { [weak self] i, box, side in self?.trimMask(i, to: box, leaving: side) }
    board.onAdd = { [weak self] box in self?.appendBox(box) }
    board.onRemove = { [weak self] point in self?.removeBox(point) }
    registerForDraggedTypes([.fileURL, .png, .tiff])
    refresh()
  }
  required init?(coder: NSCoder) { fatalError() }
  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    if newSize.width >= 700 && newSize.height >= 470 { refresh() }
  }
  func alert(_ msg: String, _ body: String, _ action: String? = nil, dismiss: String = "取消") -> Bool
  {
    let a = NSAlert()
    a.messageText = T(msg)
    a.informativeText = T(body)
    a.alertStyle = action == nil || dismiss != "取消" ? .informational : .warning
    a.addButton(withTitle: T(action == nil ? "知道了" : dismiss))
    if let name = action { a.addButton(withTitle: T(name)) }
    return a.partifRunModal() == .alertSecondButtonReturn
  }
  func problem(_ err: Error) { _ = alert(T("未完成操作"), T(err.localizedDescription)) }
  func help() {
    if agentMode {
      taskHelp()
      return
    }
    if AppLanguage.isEnglish {
      _ = alert("Partif · Manual editing", "Drag a box to mask a region. Hold Shift to add boxes. Tab selects the next box. Use arrow keys to adjust it and Delete to remove it. ⌘R runs detection. ⌘K marks areas that must stay visible. Reveal Inside hides everything outside the boxes. Check each page with ⌘S before saving a copy. Batch scans can miss details. Review every file.")
      return
    }
    _ = alert(
      "Partif 5.1 RC 19 · 离线打码",
      "单份文件：拖框，或点「自动识别」扫描所有普通遮挡页。设置可导入 UTF-8 词表。拖动选区可移动，拖边缘改大小。按住 Shift 叠加新框。Tab 切换选区，方向键微调，Delete 移除。必留区仅检查画面范围，不识别内容。\n\n批量：多选、拖入或选择文件夹。若要固定位置，先打开样本画框，再点「批量处理」并勾选叠加位置。批量结果必须人工复核。\n\n保存或复制后，返回修改再预览。橙色提示相对上份副本新增的公开区域。仅在同一次打开期间比较，不保存历史。\n\n导出时会反转隐藏像素重新遮挡，比较两次编码的图像数据。它不能发现漏框、压缩痕迹、倒影或上下文线索。PDF 转成图片页，批注和签名会丢失。\n\n所有材质先涂黑，再用与原件无关的纹理填充，整份文件使用同一款。预览可复扫本页，复扫仍可能漏检。仅在主动粘贴或复制时读写剪贴板，本机剪贴板管理器可能留存复制内容。"
    )
  }
  func discardOK() -> Bool {
    guard !busy else { return false }
    if repair != nil || jobs.unsavedCorrections {
      return alert(T("放弃本批未保存的修正？"), T("暂存只在这次任务中有效。请先另存需要的结果。"), T("放弃并退出"))
    }
    return !dirty || alert(T("放弃未导出的修改？"), T("本次选区只存在内存中。原始文件保持不变。"), T("放弃修改"))
  }
  func reset() {
    if agentMode {
      clearTask()
      return
    }
    if repair != nil {
      returnToTask(stash: true)
      return
    }
    guard discardOK() else { return }
    clearCanvas()
  }
  func clearCanvas() {
    board.smallHint = nil
    board.redrawIndex = nil
    board.outlines = false
    focusMode = false
    statusDetails = ""
    board.marking = false
    recheckFailed = false
    residue = []
    keptWarnings.removeAll()
    board.currentWarning = nil
    board.residual = []
    prior = nil
    board.extra = []
    review = nil
    doc = nil
    label = ""
    index = 0
    plans = []
    past = []
    future = []
    board.pic = nil
    board.plan = Plan()
    board.pixels = .zero
    board.drawing = nil
    board.tentative = nil
    message = ""
    exported = false
    refresh()
    window?.makeFirstResponder(self)
  }
  func choose() {
    guard repair == nil else { return }
    if agentMode {
      chooseInputs()
      return
    }
    guard !busy else { return }
    let p = NSOpenPanel()
    p.allowsMultipleSelection = review == nil
    p.canChooseDirectories = false
    p.canChooseFiles = true
    p.title = T("选择需要处理的文件")
    p.prompt = T("打开")
    p.allowedContentTypes = Source.suffixes.compactMap { UTType(filenameExtension: $0) }
    if p.runModal() == .OK, let u = p.url {
      if p.urls.count > 1 { startBatch(p.urls) } else { open(u) }
    }
  }
  func open(_ url: URL) {
    guard repair == nil else { return }
    guard discardOK() else { return }
    busy = true
    message = "正在本机读取文件…"
    refresh()
    let scoped = url.startAccessingSecurityScopedResource()
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try Source.load(url) }
      if scoped { url.stopAccessingSecurityScopedResource() }
      DispatchQueue.main.async {
        self.busy = false
        self.message = ""
        switch result {
        case .success(let source):
          self.install(source, url.lastPathComponent)
          if let s = source.warning { _ = self.alert(T("请检查 PDF 底图"), s) }
        case .failure(let err):
          self.refresh()
          self.problem(err)
        }
      }
    }
  }
  func install(_ d: Source, _ name: String) {
    focusMode = false
    statusDetails = ""
    board.marking = false
    recheckFailed = false
    residue = []
    keptWarnings.removeAll()
    board.currentWarning = nil
    board.residual = []
    prior = nil
    review = nil
    doc = d
    label = name
    index = 0
    exported = false
    message = ""
    allowWhole = false
    plans = d.pages.map { _ in Plan() }
    past = d.pages.map { _ in [] }
    future = past
    showPage()
  }
  func showPage() {
    guard let doc = doc else { return }
    index = review?.page ?? index
    nextArea = 0
    inspectedArea = nil
    board.smallHint = nil
    board.redrawIndex = nil
    board.outlines = false
    repair?.scannedPage = nil
    allowWhole = false
    board.marking = false
    recheckFailed = false
    residue = []
    keptWarnings.removeAll()
    board.currentWarning = nil
    board.residual = []
    board.set(review?.preview ?? doc.pages[index].raster)
    accepted = false
    board.extra = review == nil ? [] : reviewLimits.flatMap {
      Coverage.changes(from:$0, to:plans[index], size:board.pixels)
    }
    board.zoom = 1
    refresh()
    scroll.contentView.scroll(to: .zero)
    if longView { fitLong(top: true) }
    window?.makeFirstResponder(board)
    if repair != nil && review != nil { recheck() }
  }
  func move(_ n: Int) {
    guard !busy, review == nil, plans.indices.contains(n) else { return }
    index = n
    showPage()
  }
  func modify(_ newValue: Plan) {
    guard review == nil, !busy, plans.indices.contains(index), newValue != plans[index] else {
      return
    }
    board.smallHint = nil
    past[index].append(plans[index])
    if past[index].count > 80 { past[index].removeFirst() }
    future[index] = []
    plans[index] = newValue
    exported = false
    message = ""
    refresh()
  }
  func mode(_ reveal: Bool) {
    guard !busy, review == nil, plans.indices.contains(index), !plans[index].omit else { return }
    if board.marking { togglePin() }
    guard plans[index].reveal != reveal else { return }
    if plans[index].boxes.isEmpty || alert(localizedPrompt("切换本页的打码方式？", "Switch this page’s mode?"), localizedPrompt("两种模式公开的范围相反。切换会清空本页已有选区，可以撤销。", "The modes reveal opposite areas. Switching clears selections on this page. You can undo this."), localizedPrompt("切换方式", "Switch Mode")) {
      modify(Plan(reveal: reveal, keep: plans[index].keep,
        initialDisclosure:plans[index].initialDisclosure))
    }
  }
  var canSuggestFields: Bool {
    !agentMode && doc?.image == true && repair == nil && review == nil && !board.marking
      && plans == [Plan(reveal:true)] && board.drawing == nil
  }
  func suggestFields(_ fields: Scanner.Disclosure) {
    guard !busy, canSuggestFields, let raster = doc?.pages.first?.raster else { return }
    let style = finish
    busy = true
    message = "正在本机查找并复读…"
    refresh()
    DispatchQueue.global(qos:.userInitiated).async {
      let next = try? Scanner.suggest(fields, on:raster, finish:style)
      DispatchQueue.main.async {
        self.busy = false
        self.message = ""
        if self.canSuggestFields, self.finish == style {
          if let next {
            self.modify(next)
            self.message = "已初选 · 请核对"
          } else {
            self.message = fields == .invoice ? "账单未初选" : "错误码未初选"
          }
        }
        self.refresh()
      }
    }
  }
  func showOnlyKept() {
    guard !busy, review == nil, board.drawing == nil, plans.indices.contains(index),
      let next = plans[index].onlyKept(board.pixels) else { return }
    board.marking = false
    board.outlines = false
    board.trim = nil
    board.redrawIndex = nil
    board.selected = nil
    modify(next)
    message = "仅公开必留区 · ⌘Z 撤销"
    refresh()
  }
  // Navigation on the flattened preview is not approval.
  var deliveryAreas: [Box] {
    guard review != nil, plans.indices.contains(index) else { return [] }
    let page = plans[index]
    return page.reveal ? page.boxes : page.keep
  }
  func inspectNextArea() {
    let areas = deliveryAreas
    guard !busy, !areas.isEmpty, residue.isEmpty, board.extra.isEmpty,
      review?.unmarked == false else { return }
    let i = ((inspectedArea ?? -1) + 1) % areas.count
    let box = areas[i].rect
    inspectedArea = i
    let r = board.project(box)
    zoomBy(min((scroll.contentSize.width - 88) / max(r.width, 1),
               (scroll.contentSize.height - 88) / max(r.height, 1)))
    centerCanvas(CGPoint(x: box.midX, y: box.midY))
    refresh()
  }
  func undo(_ redo: Bool = false) {
    if !busy, !redo, let review, review.page == index, let restored = keptWarnings.popLast() {
      message = "已撤销保留"
      installWarnings(residue + restored)
      return
    }
    guard !busy, review == nil, plans.indices.contains(index) else { return }
    if redo {
      guard let v = future[index].popLast() else { return }
      past[index].append(plans[index])
      plans[index] = v
    } else {
      guard let v = past[index].popLast() else { return }
      future[index].append(plans[index])
      plans[index] = v
    }
    exported = false
    message = ""
    refresh()
  }
  func begin() {
    guard let doc = doc, !busy, review == nil, board.drawing == nil,
      canProceed || conflictPage != nil else { return }
    if let blocked = conflictPage {
      focusMode = false
      move(blocked)
      if let b = plans[blocked].conflict(board.pixels), !plans[blocked].omit {
        board.marking = true
        board.selected = plans[blocked].keep.firstIndex(of: b)
      }
      refresh()
      return
    }
    do {
      let visible = scroll.contentView.bounds
      repair?.focus = (index, board.selected, board.marking, board.zoom,
        board.point(CGPoint(x: visible.midX, y: visible.midY)))
      review = try Review(doc, plans, finish: finish)
      message = ""
      showPage()
    } catch { problem(error) }
  }
  func edit() {
    guard !busy else { return }
    let reviewingZoom = board.zoom
    let v = scroll.contentView.bounds
    let center = board.point(CGPoint(x: v.midX, y: v.midY))
    review = nil
    message = ""
    showPage()
    if let context = repair {
      let focus = context.focus
      if focus?.page == index, let f = focus {
        if f.pin { togglePin() }
        if let i = f.index, board.items.indices.contains(i) { board.selected = i }
        if reviewingZoom == 1 {
          zoomBy(f.zoom)
          centerCanvas(f.center)
        }
      }
      if reviewingZoom > 1 {
        zoomBy(reviewingZoom)
        centerCanvas(center)
      }
    }
  }
  var reviewLimits: [Plan] {
    guard plans.indices.contains(index) else { return [] }
    var limits = [Plan]()
    if let old = prior?[index] { limits.append(old) }
    let perimeter = plans[index].initialDisclosure
    if !perimeter.isEmpty { limits.append(Plan(reveal:true,boxes:perimeter)) }
    return limits
  }
  func restoreProtection() {
    guard !reviewLimits.isEmpty, review != nil, !busy else { return }
    do {
      let plan = try reviewLimits.reduce(plans[index]) {
        try Coverage.restrict($0, to:$1, size:board.pixels)
      }
      if plan.omit && !plan.keep.isEmpty {
        throw Issue("上次未公开本页。请先返回修改并移除本页的必留标记，再决定是否跳过。")
      }
      edit()
      modify(plan)
      message = "已补回 · 请重验"
      refresh()
    } catch { problem(error) }
  }
  // Show the actual exposed pixels together, never an OCR transcription.
  // Expansions have their own orange overlay and separate permission gate.
  func confirmLimitedCopy(copy: Bool,
    present: (NSAlert) -> NSApplication.ModalResponse = { $0.partifRunModal() }) -> Bool {
    guard canConfirm, let current = review, plans.indices.contains(index) else { return false }
    let page = plans[index]
    // Hand-drawn fallback after a declined suggestion needs the same review.
    guard repair == nil, current.image, page.reveal,
      (1...3).contains(page.boxes.count), board.extra.isEmpty, !current.unmarked else { return true }
    let alert = NSAlert()
    alert.messageText = (AppLanguage.isEnglish ? "Reveal only these \(page.boxes.count) areas?" : "只公开这 \(page.boxes.count) 处？")
    alert.informativeText = T("下方是成品中的实际画面。请检查是否夹带其他数字、姓名或账号，文字是否完整。")
      + (page.boxes.count > 1 ? T("如是账单，请确认发票号、金额和日期属于同一笔。") : "")
    alert.addButton(withTitle:T("返回检查"))
    alert.addButton(withTitle:copy ? T("已核对，复制") : T("已核对，继续另存"))
    let strip = NSView(frame:CGRect(x:0,y:0,width:420,height:page.boxes.count*88))
    let preview = current.preview.cgImage
    for (i, box) in page.boxes.enumerated() {
      guard let part = preview.cropping(to:box.rect) else { return false }
      let scale = min(2, 416/box.rect.width, 78/box.rect.height)
      let w = box.rect.width*scale, h = box.rect.height*scale
      let y = CGFloat(page.boxes.count-i-1)*88+(88-h)/2
      let view = NSImageView(frame:CGRect(x:2,y:y,width:w,height:h))
      view.image = NSImage(cgImage:part,size:view.frame.size)
      view.setAccessibilityLabel((AppLanguage.isEnglish ? "Visible area \(i+1)" : "实际公开区 \(i+1)"))
      strip.addSubview(view)
    }
    alert.accessoryView = strip
    return present(alert) == .alertSecondButtonReturn && canConfirm
      && plans.indices.contains(index) && page == plans[index] && review?.preview.rgb == current.preview.rgb
  }
  func saveOrNext() {
    guard canConfirm, let current = review else { return }

    if repair != nil && current.last {
      requestManualApproval(copy: false)
      return
    }
    var dest: URL?
    if current.last {
      guard confirmLimitedCopy(copy:false) else { return }
      let p = NSSavePanel()
      p.title = T("保存已打码副本")
      p.prompt = T("保存新文件")
      p.nameFieldStringValue =
        T("已处理-") + String(UUID().uuidString.prefix(6)) + (current.image ? ".png" : ".pdf")
      p.allowedContentTypes = current.image ? [.png] : [.pdf]
      p.message = localizedPrompt("请使用新文件名，不要覆盖已有文件。敏感资料请保存到未同步的本机文件夹。", "Use a new file name. Save sensitive data to an unsynced local folder.")
      guard p.runModal() == .OK, let u = p.url else { return }
      dest = u
    }
    let target = dest
    let access = target?.startAccessingSecurityScopedResource() ?? false
    let allow = allowWhole
    busy = true
    message = target == nil ? "正在校验页面…" : "正在生成并回读文件…"
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { () throws -> Review in
        var r = current
        if let bytes = try r.confirm(shareWhole: allow), let u = target {
          try Disk.save(bytes, to: u, image: r.image)
        }
        return r
      }
      if access { target?.stopAccessingSecurityScopedResource() }
      DispatchQueue.main.async {
        self.busy = false
        self.message = ""
        switch result {
        case .success(let r):
          if let u = target {
            self.rememberExport()
            if self.alert(
              T("已保存并通过回读校验"),
              (AppLanguage.isEnglish ? "\(u.lastPathComponent)\n\(u.deletingLastPathComponent().path)\n\nSelections verified. Check for missed areas and identifying clues. Share only this new file." : "\(u.lastPathComponent)\n\(u.deletingLastPathComponent().path)\n\n已核验选区。仍请检查漏框和身份线索，只分享这份新文件。"),
              T("在访达中查看"), dismiss: T("完成")
            ) {
              NSWorkspace.shared.activateFileViewerSelecting([u])
            }
          } else {
            self.review = r
            self.showPage()
          }
        case .failure(let e):
          self.refresh()
          self.problem(e)
        }
      }
    }
  }
  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    if busy || review != nil || repair != nil { return [] }
    floating = true
    needsDisplay = true
    return .copy
  }
  override func draggingExited(_ sender: NSDraggingInfo?) {
    floating = false
    needsDisplay = true
  }
  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    floating = false
    needsDisplay = true
    guard review == nil, !busy, repair == nil else { return false }
    guard
      let files = sender.draggingPasteboard.readObjects(
        forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
      !files.isEmpty
    else {
      pastePicture(from: sender.draggingPasteboard)
      return true
    }
    if agentMode {
      stage(files)
      return true
    }
    if files.count > 1 || files[0].hasDirectoryPath { startBatch(files) } else { open(files[0]) }
    return true
  }
  override var acceptsFirstResponder: Bool { true }
  @objc func paste(_ sender: Any?) { pastePicture() }
  @objc func copy(_ sender: Any?) { copyPreview() }
  override func keyDown(with event: NSEvent) {
    if !command(event) { super.keyDown(with: event) }
  }
  func example() {
    if agentMode {
      taskExample()
      return
    }
    guard !busy, doc == nil else { return }
    do { install(try Art.ticket(), T("山湖旅舍 · 练习.png")) } catch { problem(error) }
  }
  override func draw(_ dirtyRect: NSRect) { renderDesk() }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
    refresh()
  }
}
