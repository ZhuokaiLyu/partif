import AppKit

extension Desk {
  @discardableResult func button(
    _ frame: CGRect, _ title: String, _ sf: String = "", _ look: Look = .outline,
    _ enabled: Bool = true, _ click: @escaping (Desk) -> Void
  ) -> Action {
    let b = Action(title, sf, look) { [weak self] in if let me = self { click(me) } }
    b.frame = frame
    b.isEnabled = enabled && (!busy || title == "停止" || title == T("停止"))
    let tip = [
      "minus": "缩小  ⌘−", "plus": "放大  ⌘+", "chevron.left": "上一页", "chevron.right": "下一页",
      "xmark": "关闭文件  ⌘W", "questionmark.circle": "使用说明", "slider.horizontal.3": "识别类别和自定义词表",
      "sidebar.right": "显示或收起工具栏  ⌘\\", "arrow.uturn.backward": "撤销  ⌘Z",
      "arrow.uturn.forward": "重做  ⇧⌘Z", "trash": "删除选中的区域  ⌫",
      "arrow.down.right.and.arrow.up.left": "适应窗口  ⌘0",
      "arrow.up.left.and.arrow.down.right": "适应窗口  ⌘0",
    ]
    b.toolTip = T(tip[sf] ?? title)
    if title.isEmpty { b.setAccessibilityLabel(b.toolTip) }
    addSubview(b)
    return b
  }
  // System glass is limited to the floating control group. Never composite
  // effects over the document or underneath the output preview.
  func controlGlass(_ frame: CGRect) {
    if #available(macOS 26.0, *), !C.solid,
      effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua
    {
      let g = NSGlassEffectView(frame: frame)
      g.cornerRadius = frame.height / 2
      addSubview(g)
    }
  }
  struct Cover {
    let scale, x, mid, printX: CGFloat
    init(_ size: CGSize) {
      scale = min(1.38, min(size.width / 1120, size.height / 730))
      x = round(size.width / 2 - 464 * scale)
      mid = round(size.height / 2 - 12 * scale)
      printX = round(size.width / 2 + 233 * scale)
    }
    var artwork: CGRect {
      CGRect(x: printX - 282 * scale, y: mid - 269 * scale, width: 564 * scale, height: 528 * scale)
    }
    var row: CGFloat { mid + 93 * scale }
  }
  var cover: Cover { Cover(bounds.size) }
  func homeActions() {
    button(CGRect(x: 24, y: 12, width: 126, height: 36), T("AI 任务"), "chevron.left", .plain) {
      $0.taskMode()
    }.toolTip = T("返回 AI 任务")
    let layout = cover
    let factor = layout.scale
    let h = max(44, 48 * factor)
    let w = max(140, 160 * factor)
    if !busy {
      button(CGRect(x: width - 181, y: 12, width: 104, height: 36), T("批量处理"), "square.stack", .plain)
      { $0.pickBatch() }.toolTip = T("文件或文件夹  ⌘B")
      button(CGRect(x: width - 68, y: 12, width: 36, height: 36), "", "questionmark.circle", .plain)
      { $0.help() }
    }
    button(
      CGRect(x: layout.x - 1, y: layout.row, width: w, height: h), busy ? T("处理中…") : T("打开文件"),
      busy ? "" : "arrow.up.right", .filled
    ) { $0.choose() }.toolTip = T("打开文件  ⌘O")
    let paste = button(
      CGRect(x: layout.x + w + 10, y: layout.row, width: 96, height: h), T("粘贴截图"), "", .plain
    ) { $0.pastePicture() }
    paste.displayTitle = T("粘贴")
    paste.keyHint = "⌘V"
    paste.toolTip = T("粘贴截图  ⌘V")
    let preview = button(layout.artwork, T("打开示例照片"), "", .plain) { $0.example() }
    preview.artwork = { r, hi in Art.printSample(r, scale: factor, hover: hi) }
    preview.toolTip = T("用内置的虚构预订单练习")
    button(
      CGRect(x: layout.printX - 63, y: layout.artwork.maxY + 1, width: 126, height: 34), T("试用示例"),
      "arrow.up.right", .plain
    ) { $0.example() }
  }
  func drawHome() {
    let l = cover
    plate(bounds, C.home)
    wordmark(l.x - 1, l.mid - 143 * l.scale, size: 105 * l.scale)
    text(
      T("遮得干净，留得漂亮。"),
      CGRect(x: l.x, y: l.mid - 17 * l.scale, width: 320 * l.scale, height: 38 * l.scale),
      max(17, 21 * l.scale), .medium)
    let label = floating ? T("松开以打开文件") : T("拖入图片、PDF 或文本")
    text(
      label, CGRect(x: l.x, y: l.row - 40, width: 300 * l.scale, height: 33), max(14, 15 * l.scale),
      .regular, floating ? C.accent : C.muted)
    let footer = height - max(39, 53 * l.scale)
    symbol("lock", CGRect(x: l.x - 2, y: footer - 10, width: 18, height: 20), C.muted, 13)
    text(
      T("仅在本机处理"), CGRect(x: l.x + 22, y: footer - 13, width: 195, height: 26), 13, .medium, C.muted)
    if busy {
      text(
        message, CGRect(x: width - 404, y: 15, width: 275, height: 35), 14, .medium, C.ink, .right)
    }
    if floating { plate(bounds.insetBy(dx: 7, dy: 7), .clear, 16, C.orange, 2) }
  }
  var panel: CGRect { CGRect(x: split, y: bar, width: side, height: height - bar) }
  var bench: CGRect { CGRect(x: 0, y: bar, width: split, height: height - bar) }
  var tray: CGRect {
    let w: CGFloat = (review == nil ? 228 : 180) + (longView ? 142 : 0)
    return CGRect(x: floor(bench.midX - w / 2), y: height - 60, width: w, height: 42)
  }
  // Shorten the gaps between sections on a compact laptop screen. All six
  // finishes remain in the same order; no tools are discarded.
  struct Sections {
    let top, pad, right, bottom, row, material, samples, swatchH, scan, manage: CGFloat
    let w: CGFloat
    init(_ rect: CGRect, pages: Bool) {
      let air = min(1, max(0, (rect.height - 546) / 100))
      pad = rect.minX + 20
      right = rect.maxX - 20
      w = rect.width - 40
      top = rect.minY + 12 + floor(air * 6)
      bottom = rect.maxY - 16
      row = top + 36 + floor(air * 5)
      material = row + 87 + floor(air * 11)
      samples = material + 34 + floor(air * 4)
      swatchH = 61 + floor(air * 10)
      scan = samples + 2 * swatchH + 33 + floor(air * 12)
      manage = bottom - 34 - (pages ? 48 : 0)
    }
  }
  var layout: Sections { Sections(panel, pages: plans.count > 1) }
  var navigationX: CGFloat { floor((width - 356 + 68) / 2) }

  func refresh() {
    for v in subviews where v !== scroll && (!agentMode || v !== jobs.field) {
      v.removeFromSuperview()
    }
    needsDisplay = true
    effectiveAppearance.performAsCurrentDrawingAppearance {
      let background = doc == nil ? C.home : C.chrome
      if let window, window.backgroundColor != background { window.backgroundColor = background }
    }
    scroll.isHidden = doc == nil
    if agentMode {
      taskActions()
      return
    }
    if busy { board.cancelDrag() }
    if task != nil {
      button(CGRect(x: width - 108, y: 13, width: 85, height: 36), "停止", "stop.circle", .caution) {
        $0.task?.cancel()
      }
    }
    guard doc != nil else {
      homeActions()
      return
    }
    let p = plans[index]
    scroll.frame = CGRect(x: 0, y: bar, width: bench.width, height: bench.height - 65)
    board.previewing = review != nil
    board.locked = board.previewing || busy
    board.allowsCloseText = canUseCloseText
    board.finish = finish
    board.plan = p
    board.markChanges = !accepted
    board.fit(scroll.contentSize)
    board.setAccessibilityValue((AppLanguage.isEnglish ? "Page \(index+1), \(p.boxes.count) selections, \(p.keep.count) keep areas" : "第 \(index+1) 页，\(p.boxes.count) 个选区，\(p.keep.count) 个必留区"))
    zoomActions()
    if !busy {
      let checking = review != nil
      let back = button(
        CGRect(x: 14, y: 12, width: 38, height: 38), checking ? T("返回编辑") : repair != nil ? T("暂存返回") : T("关闭文件"), "chevron.left",
        .plain
      ) {
        if checking { $0.edit() } else { $0.reset() }
      }
      back.displayTitle = ""
      back.toolTip = checking ? T("返回修改  Esc") : repair != nil ? T("暂存并返回任务  ⌘W") : T("关闭文件  ⌘W")
    }
    if let r = review {
      reviewActions(r)
      return
    }
    if !busy {
      editingBar()
      if plans.count > 1 { pageChooser() }
    }
    if inspector {
      if repair != nil { repairActions(p) } else { inspectorActions(p) }
    }
  }

  func zoomActions() {
    controlGlass(tray)
    let y = tray.minY + 3
    func slot(_ x: CGFloat, _ w: CGFloat = 36) -> CGRect {
      CGRect(x: tray.minX + x, y: y, width: w, height: 36)
    }
    button(slot(4), "", "minus", .plain, board.zoom > 1) { $0.zoomBy(1 / 1.4) }
    let scale = button(slot(41, 54), T("缩放比例"), "", .plain) { $0.zoomBy(0) }
    scale.displayTitle = "\(board.percentage)%"
    scale.toolTip = T("适应窗口  ⌘0")
    button(slot(96), "", "plus", .plain, board.zoom < zoomLimit) { $0.zoomBy(1.4) }
    let fit = button(slot(139), T("适应窗口"), "arrow.down.right.and.arrow.up.left", .plain) {
      $0.zoomBy(0)
    }
    fit.displayTitle = ""
    if longView {
      let dx: CGFloat = review == nil ? 229 : 181
      button(slot(dx, 53), T("适宽"), "", .plain) { $0.fitLong() }
        .toolTip = T("按宽度查看长图")
      for direction in [-1, 1] {
        let back = direction < 0
        let b = button(slot(dx + (back ? 56 : 96)), back ? T("上一屏") : T("下一屏"),
          back ? "chevron.up" : "chevron.down", .plain) { $0.stepLong(direction) }
        b.displayTitle = ""
        b.toolTip = back ? T("上一屏  Page Up") : T("下一屏  Page Down")
      }
      if review == nil && repair == nil && !board.plan.reveal {
        repeatButton(CGRect(x:tray.maxX + 7, y:y, width:102, height:36))
      }
      if !smallRows.isEmpty {
        let b = button(CGRect(x: tray.maxX + 7, y: y, width: 102, height: 36),
          T("查小字"), "", .outline, !board.marking && board.trim == nil && board.redrawIndex == nil
        ) { $0.nextSmallRow() }
        if let last = repair?.hinted, last.page == index {
          b.displayTitle = (AppLanguage.isEnglish ? "Text \(last.row + 1)/\(smallRows.count)" : "小字 \(last.row + 1)/\(smallRows.count)")
        }
        b.toolTip = T("J 下一处，K 上一处。首尾循环。蓝框不会打码。")
      }
      if !reviewTargets.isEmpty {
        let red = !residue.isEmpty
        let locate = button(CGRect(x: tray.maxX + 9, y: y, width: 116, height: 36),
          red ? T("定位红框") : T("定位橙框"), "scope", .caution) { $0.nextReviewTarget() }
        locate.toolTip = red ? T("依次查看本页复扫疑点") : T("依次查看新露出的范围")
        if red && longSenderRepair && nextArea > 0 {
          locate.displayTitle = (AppLanguage.isEnglish ? "Red \(nextArea)/\(residue.count)" : "红框 \(nextArea)/\(residue.count)")
          locate.toolTip = T("J 下一处，K 上一处。首尾循环，不改变遮挡。")
        }
      }
    } else if !smallRows.isEmpty {
      let b = button(CGRect(x: tray.maxX + 7, y: y, width: 114, height: 36),
        T("查疑点"), "scope", .outline, !board.marking && board.trim == nil && board.redrawIndex == nil
      ) { $0.nextSmallRow() }
      if let last = repair?.hinted, last.page == index {
        b.displayTitle = (AppLanguage.isEnglish ? "Flag \(last.row + 1)/\(smallRows.count)" : "疑点 \(last.row + 1)/\(smallRows.count)")
      }
      b.toolTip = T("按 J 下一处、K 上一处。检查附近内容，蓝框不会添加遮挡。")
    }
    if review == nil {
      let erase = button(
        slot(187), "删除", "trash", .plain, board.selection != nil && !board.plan.omit
      ) {
        if let i = $0.board.selected { $0.remove(i) }
      }
      erase.displayTitle = ""
    }
  }
  func editingBar() {
    let x = width - 356
    for n in 0...1 {
      let undo = n == 0
      let b = button(
        CGRect(x: x + CGFloat(n * 36), y: 13, width: 34, height: 36), undo ? T("撤销") : T("重做"),
        undo ? "arrow.uturn.backward" : "arrow.uturn.forward", .plain,
        undo ? !past[index].isEmpty : !future[index].isEmpty
      ) { $0.undo(!undo) }
      b.displayTitle = ""
    }
    button(CGRect(x: x + 80, y: 13, width: 36, height: 36), "", "sidebar.right", .plain) {
      $0.toggleFocus()
    }
    if repair != nil {
      button(CGRect(x: x + 122, y: 13, width: 95, height: 36), "放大选框", "scope", .plain, board.selection != nil) {
        $0.enlargeSelection()
      }.toolTip = T("将所选区域放大并居中")
    } else {
      button(CGRect(x: x + 122, y: 13, width: 95, height: 36), T("批量处理"), "square.stack", .plain) {
        $0.pickBatch()
      }
    }
    let blocked = conflictPage != nil
    let preview = button(
      CGRect(x: width - 132, y: 12, width: 114, height: 38), T("预览并逐页核对"),
      blocked ? "exclamationmark.triangle" : "", blocked ? .caution : .filled, canProceed || blocked
    ) { $0.begin() }
    preview.displayTitle = blocked ? T("定位冲突") : repair != nil ? T("核对修正") : plans.count > 1 ? T("逐页预览") : T("预览导出")
    preview.toolTip = blocked ? T("定位必留区冲突") : T("先检查成品，再保存副本  ⌘S")
  }
  func pageChooser() {
    let mx = navigationX
    button(CGRect(x: mx - 102, y: 13, width: 32, height: 36), "", "chevron.left", .plain, index > 0)
    { $0.move($0.index - 1) }
    button(
      CGRect(x: mx + 70, y: 13, width: 32, height: 36), "", "chevron.right", .plain,
      index + 1 < plans.count
    ) { $0.move($0.index + 1) }
    let menu = NSPopUpButton(frame: CGRect(x: mx - 68, y: 17, width: 136, height: 29))
    menu.font = .systemFont(ofSize: 12)
    menu.setAccessibilityLabel(T("选择页码"))
    for (i, plan) in plans.enumerated() {
      let s = plan.omit ? T("跳过") : plan.boxes.isEmpty ? T("未框选") : (AppLanguage.isEnglish ? "\(plan.boxes.count) areas" : "\(plan.boxes.count) 处")
      menu.addItem(withTitle: "\(i+1) / \(plans.count)    ·    \(s)")
    }
    menu.selectItem(at: index)
    menu.target = self
    menu.action = #selector(jump(_:))
    addSubview(menu)
  }
  @objc func jump(_ sender: NSPopUpButton) { move(sender.indexOfSelectedItem) }

  func inspectorActions(_ p: Plan) {
    let l = layout
    let pin = button(
      CGRect(x: l.right - 106, y: l.top, width: 110, height: 32), T("标记必留区"),
      board.marking ? "pin.fill" : "pin", board.marking ? .active : .plain, !p.omit
    ) { $0.togglePin() }
    pin.toolTip = T("核对哪些地方必须保持可见  ⌘K")
    for reveal in [false, true] {
      let mode = button(
        CGRect(x: l.pad + 2 + (reveal ? l.w / 2 : 0), y: l.row + 2, width: l.w / 2 - 4, height: 36),
        reveal ? T("只公开框内") : T("遮住框内"), "", p.reveal == reveal && !board.marking ? .chosen : .segment,
        !p.omit
      ) { $0.mode(reveal) }
      mode.toolTip = reveal ? T("只公开你框选的部分，遮住其余内容") : T("拖动框选要遮挡的内容")
      mode.setAccessibilityValue(mode.look == .chosen ? T("已选") : T("未选"))
    }
    let color = NSPopUpButton(frame: CGRect(x: l.right - 99, y: l.material, width: 99, height: 30))
    color.font = .systemFont(ofSize: 12)
    color.addItems(withTitles: Ink.palette.map { T($0.name) })
    color.selectItem(withTitle: T(finish.ink.name))
    color.setAccessibilityLabel(T("遮挡颜色"))
    color.toolTip = T("遮挡颜色 · 不透明")
    color.isEnabled = !busy
    color.target = self
    color.action = #selector(changeInk(_:))
    addSubview(color)
    for (i, base) in Finish.allCases.enumerated() {
      let kind = base.tinted(finish.ink)
      let step = (l.w + 6) / 3
      let x = l.pad - 3 + floor(CGFloat(i % 3) * step)
      let y = l.samples + CGFloat(i / 3) * (l.swatchH + 6)
      let sw = button(
        CGRect(x: x, y: y, width: floor(step), height: l.swatchH), kind.rawValue, "",
        finish == kind ? .active : .plain
      ) { $0.setFinish(kind) }
      sw.swatch = kind
      sw.toolTip = T(kind.scene) + " · " + T(kind.caption) + T("（整份文件）\n") + T(kind.guidance)
      sw.setAccessibilityHelp(kind.guidance)
      sw.setAccessibilityLabel((finish == kind ? T("已选，") : "") + T(kind.rawValue) + " · " + T(kind.scene))
    }
    if canSuggestFields {
      let half = (l.w - 8) / 2
      button(CGRect(x:l.pad,y:l.scan,width:half,height:42), T("找错误码"), "", .outline) {
        $0.suggestFields(.errorCode)
      }.toolTip = T("查找一处带有错误码或错误代码标签的内容。请在预览中检查。")
      button(CGRect(x:l.pad+half+8,y:l.scan,width:half,height:42), T("找账单三项"), "", .outline) {
        $0.suggestFields(.invoice)
      }.toolTip = T("查找发票号、金额和日期。请自行确认属于同一笔账单。")
    } else {
      let pinned = !p.omit && !p.keep.isEmpty && (!p.reveal || p.keep != p.boxes)
      let action = CGRect(x:l.pad, y:l.scan, width:pinned ? 78 : l.w-48, height:42)
      if p.reveal && plans.count == 1 {
        button(action, T("逐框检查"), pinned ? "" : "scope", .outline, !p.boxes.isEmpty && conflictPage == nil) {
          $0.begin()
          $0.inspectNextArea()
        }.toolTip = T("在成品预览中放大第一处公开内容，不会导出")
      } else {
        let scan = button(action, T("自动识别"), pinned ? "" : "viewfinder", .outline,
          plans.contains { !$0.omit && !$0.reveal }) { $0.scan() }
        scan.keyHint = pinned ? "" : "⌘R"
      }
      if pinned {
        button(CGRect(x: l.pad + 83, y: l.scan, width: l.w - 131, height: 42),
          T("仅留必留区"), "", .outline, p.onlyKept(board.pixels) != nil) { $0.showOnlyKept() }
          .toolTip = T("本页只公开必留框里的像素。与遮挡冲突时不可用，⌘Z 撤销。")
      }
      button(
        CGRect(x: l.right - 41, y: l.scan, width: 41, height: 42), "", "slider.horizontal.3", .outline
      ) { _ = $0.configure(batch: false) }
    }
    let has = !board.items.isEmpty && !p.omit
    button(
      CGRect(x: l.right - 132, y: l.manage, width: 54, height: 34), T("下一个"), "", .plain,
      has && board.items.count > 1
    ) { $0.selectNext(1) }.toolTip = T("切换选区  Tab")
    let clear = button(
      CGRect(x: l.right - 70, y: l.manage, width: 75, height: 34), T("清空"), "", .plain, has
    ) { d in
      var next = d.plans[d.index]
      if d.board.marking { next.keep = [] } else { next.boxes = [] }
      d.modify(next)
    }
    clear.toolTip = board.marking ? T("清空本页必留标记") : T("清空本页选区")
    clear.displayTitle = board.marking ? T("清空标记") : T("清空选区")
    clear.setAccessibilityLabel(clear.toolTip)
    if plans.count > 1 {
      let width = (l.w - 8) / 2
      button(
        CGRect(x: l.pad, y: l.bottom - 38, width: width, height: 38),
        p.omit ? T("恢复此页") : T("不导出此页"), "", p.omit ? .caution : .outline,
        p.omit || plans.filter { !$0.omit }.count > 1 && p.keep.isEmpty
      ) { d in
        var page = d.plans[d.index]
        page.omit.toggle()
        d.modify(page)
      }.toolTip = T("有必留区的页面不能跳过")
      button(
        CGRect(x: l.right - width, y: l.bottom - 38, width: width, height: 38), T("同位置复用"), "",
        .outline,
        !p.omit && !p.reveal && !p.boxes.isEmpty
      ) { $0.applyEverywhere() }
    }
  }
  func reviewActions(_ r: Review) {
    let a = layout.pad
    let w = layout.w
    if !busy {
      button(CGRect(x: width - 61, y: 13, width: 38, height: 36), "", "questionmark.circle", .plain)
      { $0.help() }
    }
    if !busy && !keptWarnings.isEmpty {
      button(CGRect(x:width-476,y:13,width:110,height:36), T("撤销保留"), "arrow.uturn.backward", .plain) {
        $0.undo()
      }.toolTip = T("恢复上一次保留的疑点  ⌘Z")
    }
    if residue.isEmpty {
      button(CGRect(x:a+w-110,y:bar+17,width:110,height:36), T("复扫本页"),
        "viewfinder", .outline) { $0.recheck() }
    } else {
      let active = board.currentWarning != nil
      let keep = button(CGRect(x:a+w-110,y:bar+17,width:110,height:36),
        T("保留此处"), active ? "eye" : "scope", .caution) { $0.keepWarning() }
      keep.toolTip = T("只保留当前实线框内的内容，不会批准其余疑点")
      if !active {
        keep.displayTitle = T("定位疑点")
        keep.setAccessibilityLabel(T("定位疑点"))
      }
      button(CGRect(x:width-358,y:13,width:125,height:36),
        T("严格复核"),strictReview ? "checkmark.square.fill" : "square",.outline) {
          $0.strictReview.toggle()
          $0.message = $0.strictReview ? "逐处确认" : "智能分级"
          $0.refresh()
        }.toolTip = T("严格复核会关闭同类通知的成组确认和相同项提示")
      if !plans[index].reveal {
        let cover = button(CGRect(x:a,y:bar+17,width:110,height:36),
          T("补遮红框"),"plus",.outline) { $0.coverFindings() }
        cover.displayTitle = residue.count == 1 ? T("补遮此处") : T("补遮全部")
        cover.setAccessibilityLabel(cover.displayTitle)
        cover.toolTip = T("遮住本页全部红框，撤销一次可恢复")
      }
      if !groupedWarnings.isEmpty {
        button(CGRect(x:a,y:bar+228,width:w,height:36),T("一起核对通知"), "square.stack",.outline) {
          $0.reviewNoticeGroup()
        }
      }
    }
    if !deliveryAreas.isEmpty && residue.isEmpty && board.extra.isEmpty && !r.unmarked {
      let name = plans[index].reveal ? T("逐框查看公开内容") : T("逐框查看必留内容")
      let b = button(CGRect(x: a, y: bar + 287, width: w, height: 38), name, "scope", .outline) {
        $0.inspectNextArea()
      }
      b.displayTitle = name + "  \((inspectedArea ?? -1) + 1)/\(deliveryAreas.count)"
      b.setAccessibilityLabel(b.displayTitle)
      b.toolTip = T("循环放大成品中的目标区域。只定位，不代替人工核对。")
    }
    var y = bar + 226
    func nextRow() -> CGRect {
      defer { y += 43 }
      return CGRect(x: a, y: y, width: w, height: 38)
    }
    if !board.extra.isEmpty {
      button(nextRow(), T("补回上次遮挡"), "shield.lefthalf.filled", .outline) { $0.restoreProtection() }
      button(nextRow(), T("允许新增公开区域"), accepted ? "checkmark.square" : "square", .caution) { d in
        d.accepted.toggle()
        d.refresh()
      }
    }
    if r.unmarked {
      button(nextRow(), T("确认公开本页全部内容"), allowWhole ? "checkmark.square.fill" : "square", .caution) {
        d in
        d.allowWhole.toggle()
        d.refresh()
      }
    }
    if r.image {
      button(
        CGRect(x: a, y: height - 165, width: w, height: 42), repair == nil ? T("复制处理图") : T("复制并返回"), "doc.on.doc", .outline,
        canConfirm
      ) { $0.copyPreview() }.keyHint = "⌘C"
    }
    button(CGRect(x: a, y: height - 117, width: w, height: 42), T("返回修改"), "pencil", .outline) {
      $0.edit()
    }.keyHint = "esc"
    button(
      CGRect(x: a, y: height - 69, width: w, height: 49), r.last ? (repair != nil ? T("核对并放回任务") : T("确认并导出副本")) : T("确认并查看下一页"),
      r.last ? "square.and.arrow.up" : "arrow.right", .filled, canConfirm
    ) { $0.saveOrNext() }.keyHint = "⌘S"
  }
}
extension Desk {
  func selectionChanged() {
    subviews.compactMap { $0 as? Action }.first { $0.title == "删除" }?.isEnabled =
      board.selection != nil && !busy && !board.locked && !board.plan.omit
    if repair != nil || longView {
      for action in subviews.compactMap({ $0 as? Action })
        where ["重画此框", "删除此框", "放大选框", "保留左侧", "保留右侧", "同列补遮"].contains(action.title)
      {
        action.isEnabled = board.selection != nil && !busy && !board.locked
          && (!(action.title.hasPrefix("保留") || action.title == "同列补遮") || !board.marking)
      }
    }
    needsDisplay = true
  }
  func renderDesk() {
    if agentMode {
      renderTasks()
      return
    }
    guard doc != nil else {
      drawHome()
      return
    }
    plate(bounds, C.desk)
    plate(CGRect(x: 0, y: 0, width: width, height: bar), C.chrome)
    plate(CGRect(x: 0, y: bar - 0.5, width: width, height: 0.5), C.line)
    let editing = !busy && review == nil
    let hasStatus = !message.isEmpty && plans.count == 1 && width > 940
    let end =
      editing
      ? (plans.count > 1 ? navigationX - 110 : width - (hasStatus ? 542 : 370)) : width - (review != nil && !keptWarnings.isEmpty ? 486 : 374)
    text(label, CGRect(x: busy ? 26 : 57, y: 13, width: end - 60, height: 36), 14, .semibold)
    if !editing || hasStatus {
      let x = busy ? width - 119 : review != nil ? width - 79 : width - 372
      let available: CGFloat = editing ? 160 : (review != nil && !residue.isEmpty && !busy ? 140 : 240)
      text(
        message, CGRect(x: x - available, y: 13, width: available, height: 36), 13, .medium,
        C.accent, .right)
    }
    if editing { plate(CGRect(x: width - 281, y: 22, width: 1, height: 18), C.line) }
    drawTray()
    if floating { plate(bench.insetBy(dx: 5, dy: 5), .clear, 14, C.orange, 2) }
    guard inspector else { return }
    plate(panel, C.chrome)
    plate(CGRect(x: split, y: bar, width: 0.7, height: panel.height), C.line)
    if let r = review { drawReview(r) }
    else if repair != nil { drawRepair(plans[index]) }
    else { drawInspector(plans[index]) }
  }
  func drawTray() {
    lifted(9, 3, 0.095) { plate(tray, C.tone(0xffffff, 0x353635, C.solid ? 1 : 0.82), 21) }
    plate(tray, .clear, 21, NSColor(0xffffff, C.dark ? 0.17 : 0.95), 1)
    let left = CGRect(x: 24, y: tray.minY, width: tray.minX - 34, height: tray.height)
    let right = CGRect(x: tray.maxX + 10, y: tray.minY, width: left.width, height: tray.height)
    let dimensions = "\(Int(board.pixels.width)) × \(Int(board.pixels.height))"
    if longView {
      let range = max(0, board.bounds.height - scroll.contentView.bounds.height)
      let y = min(range, max(0, scroll.contentView.bounds.minY))
      let whereAmI = range < 1 ? T("全图") : y < 1 ? T("图首") : y >= range - 1 ? T("图尾") :
        (AppLanguage.isEnglish ? "\(min(99, max(1, Int(100 * y / range))))%" : "位置 \(min(99, max(1, Int(100 * y / range))))%")
      text(whereAmI, CGRect(x: left.minX, y: left.minY, width: left.width, height: 20), 12, .semibold, C.ink)
      text(dimensions, CGRect(x: left.minX, y: left.minY + 19, width: left.width, height: 20), 11, .medium, C.muted)
      if review == nil && repair == nil && !board.plan.reveal || !smallRows.isEmpty { return }
      if review != nil && (!residue.isEmpty || (!accepted && !board.extra.isEmpty)) { return }
    } else {
      text(dimensions, left, 12, .medium, C.muted)
      if !smallRows.isEmpty { return }
    }
    let info: String
    if !residue.isEmpty {
      info = T("红框为复扫疑点")
    } else if review != nil {
      info = board.extra.isEmpty || accepted ? T("成品预览") : T("橙色为新增公开范围")
    } else if let box = board.selection {
      info = (AppLanguage.isEnglish ? "Box  \(box.x1-box.x0) × \(box.y1-box.y0)" : "选区  \(box.x1-box.x0) × \(box.y1-box.y0)")
    } else if board.marking {
      info = T("标记必留区")
    } else if board.plan.omit {
      info = T("本页已跳过")
    } else if board.plan.reveal {
      info = T("仅公开选区")
    } else {
      info = bench.width > 680 ? T("按住 ⇧ 拖动可叠加选区") : T("⇧ 拖动叠加选区")
    }
    text(info, right, 12, .medium, C.muted, .right)
  }
  func drawInspector(_ page: Plan) {
    let l = layout
    func rule(_ y: CGFloat) { plate(CGRect(x: l.pad, y: y, width: l.w, height: 1), C.line) }
    text("遮挡方式", CGRect(x: l.pad, y: l.top, width: 116, height: 32), 15, .semibold)
    plate(CGRect(x: l.pad, y: l.row, width: l.w, height: 40), C.frost, 10, C.solid ? C.line : nil)
    let instruction: String
    if page.omit {
      instruction = T("已跳过此页，恢复后可继续编辑。")
    } else if board.marking {
      instruction = T("框出必须保留的内容，按 ⌘K 退出。")
    } else if page.reveal {
      instruction = T("编辑时仍可见原图，预览核对公开范围。")
    } else if board.selection != nil {
      instruction = T("拖动可移动选区，拖边缘调整大小。")
    } else {
      instruction = T("拖动框选。整个矩形都会被替换。")
    }
    text(
      instruction, CGRect(x: l.pad, y: l.row + 47, width: l.w, height: 24), 12, .regular, C.muted)
    rule(l.material - 10)
    text("全篇样式", CGRect(x: l.pad, y: l.material, width: 115, height: 30), 15, .semibold)
    plate(
      CGRect(x: l.right - 117, y: l.material + 9, width: 12, height: 12), NSColor(finish.ink.value),
      6, C.line)
    rule(l.scan - 16)
    let info: String
    if let n = conflictPage {
      info = (AppLanguage.isEnglish ? "Keep area covered on page \(n+1). Adjust masks or remove the marker." : "第 \(n+1) 页的必留区被遮住了。请调整遮挡或移除标记。")
    } else if canSuggestFields {
      switch message {
      case "账单未初选": info = T("未公开。分三次框出同笔发票号、金额和日期，再点「逐框检查」。")
      case "错误码未初选": info = T("未公开。只框出需要的错误码，再点「逐框检查」。")
      default: info = T("可手动框选，或找错误码、账单三项（发票号、金额、日期）。")
      }
    } else if !page.initialDisclosure.isEmpty && !page.keep.isEmpty {
      info = T("已标为必留。扩大范围会提示。请逐框核对，按 ⌘K 调整必留标记。")
    } else if page.reveal {
      info = page.boxes.isEmpty ? T("尚无公开区。请框出要给对方看的部分。") : T("框外全部遮挡。请在预览中逐框检查。")
    } else if !page.keep.isEmpty {
      info = T("点「仅留必留区」可一次遮住框外全部内容。")
    } else if message.hasPrefix("新增") || message.hasSuffix(" boxes added") {
      info = (plans.count > 1 || width <= 940 ? message + "。" : "") + statusDetails
    } else {
      info = T("自动识别可能遗漏，请在导出前核对。")
    }
    let span = l.manage - l.scan - 60
    text(
      info, CGRect(x: l.pad + 1, y: l.scan + 52, width: l.w - 2, height: span), 12, .regular,
      conflictPage == nil ? C.muted : C.warn, .left, true)
    rule(l.manage - 7)
    let count =
      page.omit ? T("本页已跳过") : board.marking ? (AppLanguage.isEnglish ? "Keep  \(page.keep.count)" : "必留标记  \(page.keep.count)") : page.reveal ? (AppLanguage.isEnglish ? "Reveal  \(page.boxes.count)" : "公开框  \(page.boxes.count)") : (AppLanguage.isEnglish ? "Areas  \(page.boxes.count)" : "本页选区  \(page.boxes.count)")
    text(count, CGRect(x: l.pad, y: l.manage, width: 99, height: 34), 12, .medium, C.muted)
  }
  func drawReview(_ r: Review) {
    let a = layout.pad
    let w = layout.w
    let t = bar
    let p = plans[index]
    if residue.isEmpty || p.reveal {
      text("交付检查", CGRect(x: a, y: t + 19, width: 106, height: 32), 19, .bold)
    }
    let n = r.packed.count + 1
    let progress =
      r.queue.count > 1
      ? (AppLanguage.isEnglish ? "Page \(n) / \(r.queue.count)   ·   Source \(index+1)" : "第 \(n) / \(r.queue.count) 页   ·   原文第 \(index+1) 页")
      : r.image ? T("单张图片") : plans.count > 1 ? (AppLanguage.isEnglish ? "Export source page \(index+1) only" : "仅导出原文第 \(index+1) 页") : T("单页文件")
    text(progress, CGRect(x: a, y: t + 53, width: w, height: 28), 13, .medium, C.muted)
    plate(CGRect(x: a, y: t + 91, width: w, height: 1), C.line)
    if r.queue.count > 1 {
      let ratio = CGFloat(r.packed.count) / CGFloat(r.queue.count)
      plate(CGRect(x: a, y: t + 90, width: w * ratio, height: 3), C.ink, 1)
    }
    let more = !board.extra.isEmpty
    let title =
      !residue.isEmpty
      ? (groupedWarnings.isEmpty ? (AppLanguage.isEnglish ? "Review · \(residue.count) flags" : "待逐处核对 · \(residue.count) 处") : (AppLanguage.isEnglish ? "Similar notices · \(residue.count)" : "同类通知 · \(residue.count) 处"))
      : more ? (accepted ? T("已允许新增公开内容") : T("有内容超出原公开范围")) : r.unmarked ? T("本页没有遮挡")
      : p.reveal ? (AppLanguage.isEnglish ? "Reveal \(p.boxes.count) areas only" : "仅公开 \(p.boxes.count) 个选区") : T("请检查漏选和边缘")
    let advice = residue.count == 1
      ? T("实线框尚未遮挡。补遮、保留，或返回修改范围。还要检查无框处。")
      : T("实线框为当前项。逐处核对后才可继续。虚线框仍待处理。")
    let detail =
      !residue.isEmpty
      ? (repair == nil ? T("红框尚未遮挡。逐处核对，或返回修改范围。") : advice)
      : more
        ? (accepted ? T("画面为新副本的实际内容，请重新确认。") : T("橙色处超出了初选或上次公开范围。可补回遮挡，或确认本次要公开这些内容。"))
        : r.unmarked ? T("导出会保留整页画面。若不想公开，请返回修改或跳过本页。")
        : p.reveal ? T("框外已遮挡。检查框内是否夹带隐私，文字是否完整且属于同一笔记录。")
        : T("检查相邻文字、背景和倒影。像素核验无法发现忘记遮住的信息。")
    let color = more || r.unmarked || !residue.isEmpty ? C.warn : C.ink
    plate(
      CGRect(x: a, y: t + 114, width: w, height: 96),
      more || r.unmarked || !residue.isEmpty ? C.amber : C.frost, 11)
    text(title, CGRect(x: a + 12, y: t + 123, width: w - 24, height: 25), 13, .semibold, color)
    text(
      detail, CGRect(x: a + 12, y: t + 150, width: w - 24, height: 56), 12, .regular, color, .left,
      true)
    if residue.isEmpty && !more && !r.unmarked {
      let lines = [
        (
          r.image ? "photo" : "doc",
          AppLanguage.isEnglish ? (r.image ? "PNG" : "Raster PDF") + " · " + T(r.finish.rawValue) + " · Opaque" : (r.image ? "PNG" : "图片型 PDF") + "  ·  " + r.finish.caption + "  ·  不透明"
        ), ("rectangle.fill", AppLanguage.isEnglish ? "\(p.boxes.count) regions · \(p.keep.count) required" : "\(p.boxes.count) 处\(p.reveal ? "公开" : "遮挡")   ·   \(p.keep.count) 处必留区"),
        ("checkmark.shield", repair == nil ? T("保存时核验遮挡并回读文件") : T("人工核对类别与必留内容")),
      ]
      for (j, row) in lines.enumerated() where j != 2 || deliveryAreas.isEmpty {
        let y = t + 229 + CGFloat(j * 32)
        symbol(row.0, CGRect(x: a + 1, y: y, width: 18, height: 24), C.muted, 13)
        text(row.1, CGRect(x: a + 27, y: y, width: w - 27, height: 24), 13, .medium, C.muted)
      }
    }
  }
}
