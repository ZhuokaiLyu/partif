import AppKit

// NSTextField normally returns only its displayed string for AXValue. The
// adjacent, custom-drawn ticket needs to be read along with the batch status.
private final class TaskStatusLabel: NSTextField {
  var receipt = ""
  override func accessibilityValue() -> String? {
    receipt.isEmpty ? stringValue : stringValue + "。" + receipt
  }
}

extension Desk {
  struct TaskLayout {
    let x, y, w, right, scale, photo, card, command: CGFloat
    init(_ r: CGRect) {
      scale = min(1.25, r.width / 1120, r.height / 730)
      let spread = min(1420, r.width)
      x = floor(r.midX - spread * 0.425)
      w = floor(spread * 0.393)
      right = floor(r.midX + spread * 0.227)
      y = floor(r.midY - 211)
      photo = floor(r.midY - 8)
      card = min(414, floor(spread * 0.363))
      command = y + 238
    }
    var ticket: CGRect {
      CGRect(x: right - floor(card / 2), y: photo - 219, width: card, height: 438)
    }
    var field: CGRect { CGRect(x: x, y: command, width: w, height: 56) }
  }
  var tl: TaskLayout { TaskLayout(bounds) }

  // Navigate by outcome without placing filenames, OCR text or original
  // thumbnails on the task surface. The number always refers to input order.
  func batchIndex(_ receipt: Workset, in t: CGRect) {
    let popup = NSPopUpButton(frame:CGRect(x:t.minX+23, y:t.minY+23,
      width:min(188,t.width-138), height:32),pullsDown:true)
    popup.identifier = NSUserInterfaceItemIdentifier("partif.batchIndex")
    popup.setAccessibilityIdentifier("partif.batchIndex")
    popup.setAccessibilityLabel(T("按处理状态跳转"))
    popup.font = .systemFont(ofSize:13,weight:.medium)
    popup.isEnabled = !busy
    popup.toolTip = T("按状态核对整批，选择编号跳转。清单不显示文件名和原件。")
    let count = receipt.items.count
    let name = jobs.demo ? T("示例清单") : T("批次清单")
    popup.addItem(withTitle:"\(name)   \(jobs.selected+1) / \(count)")
    addSubview(popup)
    guard !busy, let menu = popup.menu else { return }
    menu.autoenablesItems = false
    var groups = [String:[Int]]()
    var order = [String]()
    for (slot,item) in receipt.items.enumerated() {
      let title = ticketCopy(item).title
      if groups[title] == nil { order.append(title) }
      groups[title,default:[]].append(slot)
    }
    func priority(_ title: String) -> Int {
      guard let slot = groups[title]?.first else { return 3 }
      let item = receipt.items[slot]
      if item.bytes == nil || ticketCopy(item).warning { return 0 }
      if jobs.saved.contains(item.index) { return 3 }
      return item.manual ? 2 : 1
    }
    for title in order.sorted(by:{ priority($0) < priority($1) }) {
      guard let slots = groups[title] else { continue }
      if menu.items.count > 1 { menu.addItem(.separator()) }
      let header = menu.addItem(withTitle:(AppLanguage.isEnglish ? "\(title)   ·   \(slots.count) items" : "\(title)   ·   \(slots.count) 份"), action:nil, keyEquivalent:"")
      header.isEnabled = false
      for slot in slots {
        let item = receipt.items[slot]
        let pages = item.pages > 0 ? (AppLanguage.isEnglish ? "   ·   \(item.pages) pages" : "   ·   \(item.pages) 页") : ""
        let row = menu.addItem(withTitle:(AppLanguage.isEnglish ? "Item \(item.index)" : "第 \(item.index) 份") + pages,
          action:#selector(jumpDraft(_:)),keyEquivalent:"")
        row.target = self
        row.tag = slot
        row.state = slot == jobs.selected ? .on : .off
        row.setAccessibilityLabel((AppLanguage.isEnglish ? "Item \(item.index), " : "第 \(item.index) 份，") + title)
      }
    }
  }

  @objc func jumpDraft(_ item:NSMenuItem) {
    guard !busy, agentMode, let receipt = jobs.receipt, receipt.items.indices.contains(item.tag),
      let menu = item.menu, item.action == #selector(jumpDraft(_:)),
      subviews.contains(where: { $0.identifier?.rawValue == "partif.batchIndex"
        && ($0 as? NSPopUpButton)?.menu === menu })
    else { return }
    jobs.selected = item.tag
    refresh()
  }

  @discardableResult func taskButton(
    _ frame: CGRect, _ name: String, _ id: String, _ icon: String = "", _ style: Look = .plain,
    _ enabled: Bool = true, _ click: @escaping (Desk) -> Void
  ) -> Action {
    let b = button(frame, name, icon, style, enabled, click)
    b.identifier = NSUserInterfaceItemIdentifier("partif." + id)
    b.setAccessibilityIdentifier("partif." + id)
    return b
  }
  func taskActions() {
    let l = tl
    let x = l.x
    let y = l.y
    let empty = jobs.inputs.isEmpty
    let detected = jobs.parsed
    let sample = detected?.finish ?? .solid
    if empty {
      taskButton(CGRect(x:width-631,y:14,width:132,height:36), T("三图报障示例"),
        "caseDemo","rectangle.stack",.plain,!busy) { $0.supportSetDemo() }
    } else if let work = jobs.receipt, work.items.count > 1,
      work.items.allSatisfy({ $0.image || $0.bytes == nil }) {
      let ticket = l.ticket
      let region = CGRect(x:ticket.minX+29,y:ticket.minY+196,width:ticket.width-58,height:43)
      if jobs.mixedAlternative != nil {
        taskButton(region, T("不同图有不同隐私？"), "mixed", "questionmark.circle", .outline, !busy) {
          $0.retryMixed()
        }.toolTip = T("了解为什么未通过，以及是否适合改用常规隐私。")
      } else {
        taskButton(region, work.blocks > 0 ? T("定位缺少的副本") : T("整组核对"),
          "handoff","checklist",.filled,!busy) { $0.beginHandoff() }
          .toolTip = T("逐张检查最终图片，再另存到新的独立文件夹。三图报障可检查版本、时间、错误码。")
      }
    }
    taskButton(CGRect(x:width-770, y:14, width:133, height:36),
      T("仅公开所选"), "fragments", "rectangle.dashed", .outline, !busy) {
      $0.openFragments?()
    }.toolTip = T("单独打开一张 PNG，选择最多四个片段。原任务保留。  ⇧⌘E")
    let settingsFrame = CGRect(x: width - 319, y: 14, width: 127, height: 36)
    if jobs.canOfferTransfer {
      taskButton(settingsFrame, T("批量补遮"), "transfer", "square.stack", .outline) {
        $0.requestTransfer()
      }.toolTip = T("把这份新增的遮挡暂存到同版式图片，逐份核对后放回")
    } else {
      taskButton(settingsFrame, T("样式偏好"), "policy", "slider.horizontal.3", .plain,
        !busy && !jobs.hasCorrections) { $0.editPolicy() }
        .toolTip = T("设置常用款和选款权限，或导出助手配置")
    }
    let manual = taskButton(CGRect(x: width - 184, y: 14, width: 104, height: 36),
      T("手动编辑"), "manual", "pencil", .plain, jobs.receipt == nil || jobs.canRepair) {
      if $0.jobs.canRepair { $0.requestRepair() } else { $0.manualMode() }
    }
    manual.toolTip = jobs.receipt == nil ? T("打开独立编辑器") : jobs.canRepair
      ? T("显示原件，修正当前这一份") : T("此项无法套用选区。请先另存其他副本并清空任务。")
    taskButton(
      CGRect(x: width - 67, y: 14, width: 38, height: 36), T("指令帮助"), "help", "questionmark.circle"
    ) { $0.taskHelp() }.displayTitle = ""
    let btn = taskButton(
      CGRect(x: x - 1, y: y + 146, width: 114, height: 40), empty ? T("选择文件") : T("更换文件"), "choose",
      "folder", .outline
    ) { $0.chooseInputs() }
    btn.toolTip = T("选择文件或文件夹  ⌘O")
    taskButton(
      CGRect(x: x + 120, y: y + 146, width: 108, height: 40), T("粘贴截图"), "paste", "doc.on.clipboard"
    ) { $0.taskPaste(.general) }.toolTip = T("粘贴截图  ⇧⌘V")
    if empty {
      taskButton(
        CGRect(x: x + 231, y: y + 146, width: 108, height: 40), T("试用示例"), "demo", "arrow.up.right"
      ) { $0.taskExample(support: true) }
      taskButton(CGRect(x:x,y:l.command+141,width:108,height:36),
        T("账单示例"), "billDemo","doc.text") { $0.billExample(batch:false) }
        .toolTip = T("用虚构账单练习只公开发票号、金额和日期")
      taskButton(CGRect(x:l.field.midX-54,y:l.command+141,width:108,height:36),
        T("批量示例"), "batchDemo","square.stack") { $0.billExample(batch:true) }
        .toolTip = T("给三份虚构账单补遮内部代号")
      taskButton(CGRect(x: l.field.maxX - 108, y: l.command + 141, width: 108, height: 36),
        T("预订示例"), "booking", "photo") { $0.taskExample() }
      let a = CGRect(
        x: l.right - 282 * l.scale, y: l.photo - 264 * l.scale, width: 564 * l.scale,
        height: 528 * l.scale)
      let example = taskButton(a, T("试用报错截图，遮住邮箱和路径，保留错误码"), "photo") { $0.taskExample(support: true) }
      example.artwork = { r, hi in
        Art.supportCard(r, scale: l.scale, hover: hi)
      }
    } else {
      taskButton(CGRect(x: x + 234, y: y + 146, width: 96, height: 40), T("清空任务"), "reset", "xmark") {
        $0.clearTask()
      }
    }
    let input = jobs.field
    if input.superview == nil {
      input.isBordered = false
      input.drawsBackground = false
      input.focusRingType = .none
      input.usesSingleLineMode = true
      input.cell?.isScrollable = true
      input.font = .systemFont(ofSize: 15, weight: .medium)
      input.delegate = self
      input.target = self
      input.action = #selector(executeTask)
      input.cell?.sendsActionOnEndEditing = false
      input.identifier = NSUserInterfaceItemIdentifier("partif.instruction")
      input.setAccessibilityLabel(T("处理指令"))
      input.setAccessibilityIdentifier("partif.instruction")
      input.placeholderString = jobs.defaultCommand
      addSubview(input)
    }
    input.font = .systemFont(ofSize: AppLanguage.isEnglish ? 13 : 15, weight:.medium)
    input.isEnabled = !busy && !jobs.hasCorrections
    input.setAccessibilityHelp(T(jobs.hint))
    input.frame = CGRect(x: x + 15, y: l.command + 17, width: l.w - 110, height: 24)
    input.textColor = .labelColor
    if task != nil {
      taskButton(
        CGRect(x: l.field.maxX - 84, y: l.command + 7, width: 77, height: 42), T("停止"), "stop", "",
        .caution
      ) {
        $0.task?.cancel()
        $0.taskStatus("停止中…")
      }
    } else {
      taskButton(
        CGRect(x: l.field.maxX - 84, y: l.command + 7, width: 77, height: 42), T("执行"), "run",
        "return", .filled
      ) { $0.executeTask() }.toolTip = T("执行处理指令  ⌘↩")
    }
    let row = l.command + 70
    let step: CGFloat = l.w < 380 ? 24 : 27
    if jobs.profile == nil {
      for (i, ink) in Ink.palette.enumerated() {
        let selected = detected?.finish.ink == ink
        let b = taskButton(
          CGRect(x: x - 3 + step * CGFloat(i), y: row, width: step, height: 30), ink.name,
          "ink.\(i)",
          "", .plain, detected != nil && !jobs.hasCorrections
        ) {
          guard var next = $0.jobs.parsed else { return }
          next.finish = next.finish.tinted(ink)
          $0.setTaskBrief(next)
        }
        b.setAccessibilityValue(selected ? T("已选") : T("未选"))
        b.artwork = { r, hi in
          let d: CGFloat = hi ? 20 : 17
          let circle = CGRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d)
          plate(circle, NSColor(ink.value), d / 2, C.line, 0.75)
          if selected { plate(circle.insetBy(dx: -3, dy: -3), .clear, d / 2 + 3, C.ink, 1.3) }
        }
      }
    }
    func choice(
      _ frame: CGRect, _ label: String, _ list: [String], _ current: String, _ action: Selector
    ) -> NSPopUpButton {
      let menu = NSPopUpButton(frame: frame)
      menu.font = .systemFont(ofSize: 12, weight: .medium)
      menu.addItems(withTitles: list.map(T))
      if !list.contains(current) { menu.addItem(withTitle: T(current)) }
      menu.selectItem(withTitle: T(current))
      menu.setAccessibilityLabel(T(label))
      menu.isEnabled = !busy && !jobs.hasCorrections
      menu.target = self
      menu.action = action
      addSubview(menu)
      return menu
    }
    let sx = x + step * 7 + 9
    let styleW: CGFloat = l.w < 380 ? 67 : 79
    let styles = Texture.allCases.map { $0 == .solid ? T("纯色") : $0.rawValue }
    let m = choice(
      CGRect(x: sx, y: row, width: styleW, height: 29), T("遮挡材质"), styles,
      sample.texture == .solid ? T("纯色") : sample.rawValue, #selector(changeTexture(_:)))
    m.isEnabled = !busy && !jobs.hasCorrections && detected != nil
    var start = sx + styleW + 4
    if let profile = jobs.profile {
      m.removeFromSuperview()
      start = x + min(l.w * 0.54, 234)
      let a = taskButton(
        CGRect(x: x, y: row, width: start - x - 6, height: 30), sample.caption, "currentStyle", "",
        .outline, !busy
      ) { $0.editPolicy() }
      a.artwork = { r, _ in
        sample.drawSample(CGRect(x: r.minX + 4, y: r.minY + 4, width: 70, height: 22))
        text(
          detected == nil ? profile.favorite : sample.caption,
          CGRect(x: r.minX + 82, y: r.minY, width: r.width - 84, height: 30), 12, .medium)
      }
    }
    let choices = Self.commonScopes.map { Brief(targets: $0, finish: sample).scope }
    _ = choice(
      CGRect(x: start, y: row, width: l.field.maxX - start, height: 29), T("识别范围"), choices,
      detected?.scope ?? T("选择范围"), #selector(changeScope(_:)))
    func keepTitle(_ fields: [String]) -> String {
      fields.isEmpty ? T("指定必留字段") : "保留 " + fields.joined(separator: "、")
    }
    let keepMenu = choice(
      CGRect(x: width - 490, y: 18, width: 163, height: 29), T("必留字段"),
      Self.keepOptions.map(keepTitle), keepTitle(detected?.keep ?? []), #selector(changeKeep(_:)))
    keepMenu.isEnabled = !busy && !jobs.hasCorrections && detected != nil
    keepMenu.toolTip = T("选必留标签，或在指令末尾加「，保留日期和金额」。缺少标签时拦截。")
    keepMenu.setAccessibilityIdentifier("partif.keep")
    let status = TaskStatusLabel(labelWithString: T(jobs.status))
    status.frame = CGRect(x: x, y: l.command + 117, width: l.w, height: 24)
    status.textColor = jobs.failed ? .systemRed : .labelColor
    status.font = .systemFont(ofSize: 13, weight: .medium)
    status.identifier = NSUserInterfaceItemIdentifier("partif.status")
    status.setAccessibilityIdentifier("partif.status")
    status.setAccessibilityLabel(T("任务状态"))
    if let item = jobs.receipt?.items[jobs.selected] {
      let counts = item.counts.sorted { $0.key < $1.key }.map { "\(T($0.key)) \($0.value)" }.joined(
        separator: "，")
      let copy = ticketCopy(item)
      let info = [
        (AppLanguage.isEnglish ? "File \(item.index) / \(jobs.inputs.count)" : "文件 \(item.index) / \(jobs.inputs.count)"), copy.title, copy.detail, counts, detected.map { AppLanguage.isEnglish ? $0.keepEnglish.joined(separator: ", ") : $0.keepSuffix } ?? "", copy.next,
      ].filter { !$0.isEmpty }.joined(separator: "。")
      status.receipt = info.replacingOccurrences(of: "。", with: AppLanguage.isEnglish ? ". " : "。")
    }
    status.lineBreakMode = .byTruncatingTail
    addSubview(status)
    if !empty && !jobs.attempted {
      let ready = jobs.receipt?.ready.isEmpty == false
      let dx: CGFloat = ready ? 227 : 0
      let dest = taskButton(
        CGRect(x: x + dx, y: l.command + 150, width: min(152, l.w - dx), height: 44),
        jobs.destination == nil ? T("预选位置") : T("位置已选"), "destination",
        jobs.destination == nil ? "folder" : "checkmark.circle", .plain
      ) { $0.chooseDestination() }
      dest.toolTip = T("预选本机保存位置，不写入文件。更换输入时清除。")
    }
    if let receipt = jobs.receipt {
      let t = l.ticket
      if jobs.canRepair {
        let name = receipt.items[jobs.selected].paused ? T("继续修正") : T("修正本份")
        taskButton(CGRect(x: t.minX, y: t.maxY + 8, width: 130, height: 36),
          name, "repair", "pencil", .outline) { $0.requestRepair() }
          .toolTip = T("显示原件，带着已有选区继续修改。请先停止共享屏幕。")
      }
      if let next = jobs.nextBlocked ?? jobs.nextGroupIssue {
        let blocked = jobs.nextBlocked != nil
        taskButton(CGRect(x: t.maxX - 148, y: t.maxY + 8, width: 148, height: 36),
          blocked ? T("下一份待处理") : T("下一张疑点"), blocked ? "nextBlocked" : "nextIssue",
          "arrow.right", .plain, !busy) {
            $0.jobs.selected = next
            $0.refresh()
          }
      }
      if !receipt.ready.isEmpty {
        let expected = jobs.skippedAutomatic ? receipt.ready.filter(\.manual).count : receipt.ready.count
        let done = jobs.skippedAutomatic ? T("仅人工核对项已另存") :
          (receipt.blocks > 0 ? T("可用项已另存") : T("已保存待复核副本"))
        let b = taskButton(
          CGRect(x: x - 1, y: l.command + 150, width: 220, height: 44),
          jobs.attempted
            ? (jobs.saved.count == expected ? done : T("有副本未核验")) : T("另存待复核副本"), "save",
          "square.and.arrow.down", .filled,
          !jobs.attempted
        ) { $0.chooseTaskOutput() }
        b.keyHint = jobs.attempted ? "" : "⌘S"
      }
      if currentCopy != nil {
        let t = l.ticket
        taskButton(
          CGRect(x: t.maxX - 151, y: t.minY + 102, width: 125, height: 36),
          T("预览与复制"), "previewCopy", "eye", .outline
        ) { $0.previewCopy() }
      }
      if receipt.items.count > 1 {
        let t = l.ticket
        batchIndex(receipt,in:t)
        for dir in [-1, 1] {
          let next = jobs.selected + dir
          taskButton(
            CGRect(x: t.maxX + (dir < 0 ? -103 : -63), y: t.minY + 21, width: 36, height: 34),
            dir < 0 ? T("上一份") : T("下一份"), dir < 0 ? "prev" : "next",
            dir < 0 ? "chevron.left" : "chevron.right", .plain, receipt.items.indices.contains(next)
          ) {
            $0.jobs.selected = next
            $0.refresh()
          }.displayTitle = ""
        }
      }
    }
  }
  func renderTasks() {
    let l = tl
    let x = l.x
    let y = l.y
    let brief = jobs.parsed
    plate(bounds, C.home)
    wordmark(x, y, size: 74)
    text("遮住隐私，留下有用的信息。", CGRect(x: x, y: y + 78, width: l.w, height: 34), 22, .semibold)
    text(
      T("拖入截图、PDF 或文本，核对后再分享。"), CGRect(x: x, y: y + 111, width: l.w, height: 24), 14, .regular,
      C.muted)
    text("处理指令", CGRect(x: x, y: l.command - 34, width: 104, height: 28), 14, .semibold)
    text(
      jobs.hint,
      CGRect(x: l.field.maxX - 232, y: l.command - 34, width: 232, height: 28), 12,
      .medium, C.muted, .right)
    lifted(8, 3, 0.045) { plate(l.field, C.tone(0xffffff, 0x292a29), 13) }
    plate(
      l.field, .clear, 13,
      brief == nil ? C.warn : jobs.field.currentEditor() != nil ? C.ink : C.line, 1)
    let footer = height - 44
    symbol("lock", CGRect(x: x - 2, y: footer - 11, width: 18, height: 20), C.muted, 13)
    text(
      T("本机处理 · 任务页隐藏原图和文件名"), CGRect(x: x + 22, y: footer - 14, width: l.w - 20, height: 26), 12,
      .medium, C.muted)
    if jobs.inputs.isEmpty {
      text(
        T("点击试用报错截图 · 全部内容均为虚构"), CGRect(x: l.right - 180, y: l.photo + 266 * l.scale, width: 360, height: 28),
        13, .medium, C.muted, .center)
    } else {
      renderTicket(l)
    }
    if floating {
      plate(bounds.insetBy(dx: 7, dy: 7), .clear, 15, C.orange, 2.5)
      plate(CGRect(x: bounds.midX - 98, y: 16, width: 196, height: 40), C.ink, 12)
      text(
        T("松开以替换任务文件"), CGRect(x: bounds.midX - 98, y: 16, width: 196, height: 40), 14, .semibold,
        C.home, .center)
    }
  }
  // Share the same outcome and next step with the visual and accessible receipts.
  struct TicketCopy {
    let title, detail, next: String
    var warning = false
  }
  func ticketCopy(_ item: Draft?) -> TicketCopy {
    if busy {
      if jobs.opening {
        return TicketCopy(title: T("核对原件"), detail: T("比对各页内容和尺寸"), next: T("确认原件与执行时一致后才会载入选区。"))
      }
      return task == nil
        ? TicketCopy(title: T("正在保存"), detail: T("写入后将回读副本"), next: T("请等回读结束，再核对保存结果。"))
        : TicketCopy(title: T("正在自动检查"), detail: T("识别、遮挡、复扫与像素核验"), next: T("原图保持隐藏，你可以继续手头的事。"))
    }
    guard let item else {
      return TicketCopy(
        title: jobs.parsed == nil ? T("等待有效指令") : T("等待执行"), detail: T("默认整行遮挡，部分图片可分栏"),
        next: T("改写指令或选择色样。真实文件内容不会在这里展开。"))
    }
    if item.paused {
      return TicketCopy(title: T("待继续修正"), detail: T(item.detail),
        next: T("已从本轮另存中排除。暂存只在本次任务有效。旧文件和剪贴板不会撤回。"), warning: true)
    }
    if item.bytes == nil {
      if item.code == "missing_target", jobs.inputs.count > 1 {
        return TicketCopy(title:T("未通过检查"), detail:T(item.detail),
          next:T("指令逐份生效。若本份也该有，请停止共享后点「修正本份」。"), warning:true)
      }
      return TicketCopy(
        title: T("未通过检查"), detail: T(item.detail),
        next: item.edit == nil ? T("无法载入修正。请先另存其他项，再单独核查原件。")
          : T("本份未生成副本。请结束共享后点「修正本份」。"), warning: true)
    }
    if jobs.skippedAutomatic && !item.manual {
      return TicketCopy(title: T("按选择未另存"), detail:T("这份自动副本仍需人工核对"),
        next: T("本轮只保存了人工核对项。请修正本份后再另存。"))
    }
    if jobs.attempted && !jobs.saved.contains(item.index) {
      return TicketCopy(
        title: T("保存未核验"), detail: T("写入或回读未完成，请勿分享"),
        next: T("目录中可能已有文件。请结束屏幕协作，检查保存位置后重新执行。"), warning: true)
    }
    if let note = jobs.groupIssues[item.index - 1] {
      return TicketCopy(title:T("整组有疑点"),detail:note,
        next:T("请核对本份或更换材料。普通另存仅供复核，已存文件不会撤回。"),warning:true)
    }
    if let folder = jobs.groupFolder {
      let position = jobs.groupOrder.firstIndex(of: item.index-1) ?? item.index-1
      return TicketCopy(title:T("已另存整组"),detail:folder + " · " + Handoff.name((folder.hasPrefix("partif-长图-") || folder.hasPrefix("partif-tall-")) ? 0 : position),
        next:T("已逐张查看并回读。重新修正不会更改旧目录，普通另存仍是独立的草稿。"))
    }
    if item.manual {
      let saved = jobs.saved.contains(item.index)
      return TicketCopy(title: saved ? T("人工修正 · 已另存") : T("人工修正 · 待另存"),
        detail: saved ? T("回读一致 · ") + item.output : T(item.detail),
        next: T("类别与必留内容由你核对。另存新批次不会更新旧文件或剪贴板。"))
    }
    if jobs.saved.contains(item.index) {
      return TicketCopy(
        title: T("已保存，待复核"), detail: T("回读一致 · ") + item.output,
        next: T("保存内容与副本一致，仍可能漏遮。请结束屏幕协作，在本机逐页人工核对。"))
    }
    return TicketCopy(
      title: T("待复核 · 尚未保存"), detail: T("自动检查完成 · 已复扫并核验遮挡像素"),
      next: T("仍可能漏遮。请结束屏幕协作，预览或另存后人工核对。"))
  }
  func renderTicket(_ l: TaskLayout) {
    let t = l.ticket
    let bg = C.tone(0xffffff, 0x262725)
    lifted(18, 7, 0.10) { plate(t, bg, 5) }
    plate(t, .clear, 5, C.line, 0.6)
    let x = t.minX + 29
    let y = t.minY + 26
    let w = t.width - 58
    let brief = jobs.receipt?.brief ?? jobs.parsed
    let item = jobs.receipt?.items[jobs.selected]
    let n = item?.index ?? 1
    func line(
      _ offset: CGFloat, _ str: String, _ size: CGFloat = 14, _ color: NSColor = C.ink,
      _ weight: NSFont.Weight = .medium
    ) {
      text(str, CGRect(x: x, y: y + offset, width: w, height: 27), size, weight, color)
    }
    let copy = ticketCopy(item)
    let label =
      jobs.demo
      ? (jobs.inputs.count > 1 ? (AppLanguage.isEnglish ? "Sample \(n) / \(jobs.inputs.count)" : "示例 \(n) / \(jobs.inputs.count)") : T("内置示例"))
      : item != nil ? (AppLanguage.isEnglish ? "File \(n) / \(jobs.inputs.count)" : "文件 \(n) / \(jobs.inputs.count)") : (AppLanguage.isEnglish ? "\(jobs.inputs.count) files selected" : "已选 \(jobs.inputs.count) 份文件")
    if (jobs.receipt?.items.count ?? 0) < 2 { line(0, AppLanguage.isEnglish ? (jobs.demo ? "Sample" : "File") + " \(n) / \(jobs.inputs.count)" : label, 13, C.muted) }
    line(45, copy.title, 24, copy.warning ? C.warn : C.ink, .semibold)
    line(81, item.map { AppLanguage.isEnglish ? "\($0.pages) \($0.pages == 1 ? "page" : "pages")  ·  \($0.masks) \($0.masks == 1 ? "region" : "regions")" : "\($0.pages) 页  ·  \($0.masks) 处\($0.manual || $0.paused ? "选区" : "匹配")" } ?? "隐藏原图，仅显示任务信息", 13, C.muted)
    plate(CGRect(x: x, y: y + 123, width: w, height: 1), C.line)
    if let work = jobs.receipt, work.items.count > 1,
       work.items.allSatisfy({ $0.image || $0.bytes == nil }) {
      let counts = jobs.groupFolder == nil
        ? (AppLanguage.isEnglish ? "\(work.ready.count) / \(work.items.count) copies ready" : "\(work.ready.count) / \(work.items.count) 张有副本") : (AppLanguage.isEnglish ? "Set saved · \(work.items.count)" : "已另存整组 · \(work.items.count) 张")
      line(134,counts,14,C.ink,.semibold)
      let order = jobs.groupOrder == jobs.groupOrder.sorted() ? T("按原顺序") : T("已调整图序")
      text(work.blocks > 0 ? (AppLanguage.isEnglish ? "\(work.blocks) missing" : "缺 \(work.blocks) 份") : order,
        CGRect(x:x+w-92,y:y+134,width:92,height:27),12,.medium,
        work.blocks > 0 ? C.warn : C.muted,.right)
    } else if let f = brief?.finish {
      text(f.rawValue, CGRect(x: x, y: y + 134, width: 100, height: 25), 14, .semibold)
      text(
        T(f.ink.name) + "   " + f.ink.hex, CGRect(x: x + 74, y: y + 134, width: w - 74, height: 25),
        12, .medium, C.muted, .right)
      let swatch = CGRect(x: x, y: y + 166, width: w, height: 50)
      f.drawSample(swatch)
      plate(swatch, .clear, 0, C.line, 0.7)
    }
    let matches = item?.counts.sorted { $0.key < $1.key }.map { "\(T($0.key)) \($0.value)" }.joined(
      separator: "   ")
    let scope = brief.map { (item == nil ? "" : T("识别范围 · ")) + T($0.scope) }
    let content = (matches?.isEmpty == false ? matches : nil) ?? scope ?? T("等待输入")
    let keep = brief?.keep ?? []
    let info = T(content) + (keep.isEmpty ? "" : (AppLanguage.isEnglish ? "\nKeep · " : "\n必留 · ") + T(keep.joined(separator: "、")))
    text(info, CGRect(x: x, y: y + 225, width: w, height: 70), 13, .medium, C.ink, .left, true)
    plate(CGRect(x: x, y: y + 298, width: w, height: 1), C.line)
    text(
      copy.detail, CGRect(x: x, y: y + 310, width: w, height: 57), 13, .semibold,
      copy.warning ? C.warn : C.ink, .left, true)
    text(
      copy.next, CGRect(x: x, y: y + (copy.warning ? 369 : 342), width: w, height: 42),
      12, .regular, C.muted, .left, true)
  }
}
