import AppKit

// A short line immediately below an existing mask is often the body of
// a quote. Show the other lines first. Keep every location reachable,
// and order against the initial plan so drawing a box cannot skip a hint.
struct SmallRowOrder {
  let rows: [Box]
  let firstCount: Int
  init(_ hints: [Box], boxes: [Box]) {
    var first = [Box](), neighbours = [Box]()
    for hint in hints {
      let h = hint.y1 - hint.y0
      if boxes.contains(where: { b in
        hint.x0 >= b.x0 && hint.x0 < b.x1 && b.y0 < hint.y0
          && hint.y0 - b.y1 <= h && hint.y0 - b.y1 >= -h / 2
      }) {
        neighbours.append(hint)
      } else {
        first.append(hint)
      }
    }
    rows = first + neighbours
    firstCount = first.count
  }
}

// A repair borrows the existing manual canvas. The task and its other drafts
// stay in memory, but the selected copy is withdrawn before showing the source.
struct RepairContext {
  let slot: Int
  let brief: Brief
  let previousRules: Policy
  let previousFinish: Finish
  var orders = [Int: SmallRowOrder]()
  var scannedPage: Int?
  var similar = [Box]()
  var hinted: (page: Int, row: Int)?
  var focus: (page: Int, index: Int?, pin: Bool, zoom: CGFloat, center: CGPoint)?
}

// Only additive masks travel between files. The new image must still go
// through original matching, rescan, preview and manual approval.
struct MaskTransfer: Equatable {
  let slot: Int
  let proposed: Plan
  let firstNew: Int
  let shifted: Bool
  let located: Bool
  var preselected: Bool { !shifted && located }

  static func additions(_ seed: EditSeed) -> [Box] {
    guard seed.singlePictureSize != nil, let initial = seed.original.first,
      let approved = seed.confirmed?.first, !initial.reveal, !approved.reveal,
      !initial.omit, !approved.omit else { return [] }
    // Don't turn a trim into a repeated mask. A broadening edit may add
    // pixels, but can never grant permission to expose pixels on another file.
    return approved.boxes.filter { box in
      !initial.boxes.contains { $0.rect.contains(box.rect) }
    }
  }

  static func propose(_ additions: [Box], original: Plan, size: CGSize, target: Plan,
                      slot: Int, sourceLayout: [LayoutMark] = [], targetLayout: [LayoutMark] = []) -> MaskTransfer? {
    guard !additions.isEmpty, additions.count <= 64, !target.omit, !target.reveal,
      !original.omit, !original.reveal, original.boxes.count == target.boxes.count,
      original.keep.count == target.keep.count else { return nil }
    func ordered(_ list: [Box]) -> [Box] {
      list.sorted { ($0.y0, $0.x0, $0.y1, $0.x1) < ($1.y0, $1.x0, $1.y1, $1.x1) }
    }
    let from = ordered(original.boxes) + ordered(original.keep)
    let to = ordered(target.boxes) + ordered(target.keep)
    guard let a = from.first, let b = to.first else { return nil }
    let dx = b.x0 - a.x0, dy = b.y0 - a.y0
    let shifted = dx != 0 || dy != 0
    func move(_ b: Box) -> Box {
      Box(x0: b.x0 + dx, y0: b.y0 + dy, x1: b.x1 + dx, y1: b.y1 + dy)
    }
    guard from.map(move) == to else { return nil }
    // A lone anchor cannot establish scroll displacement.
    if shifted && (!from.contains { !$0.rect.intersects(a.rect) }
      || abs(dx) > Int(size.width) / 10 || abs(dy) > Int(size.height) / 10) { return nil }
    // Matching headers do not prove the body stayed put. Reject partial
    // words crossing a new edge, missing rows, and local displacement.
    var located = !sourceLayout.isEmpty && sourceLayout.count == targetLayout.count
    if !sourceLayout.isEmpty && !targetLayout.isEmpty {
      for box in additions.map(move) {
        switch LayoutMark.compare(sourceLayout,targetLayout,in:box,dx:dx,dy:dy) {
        case .matching: break
        case .uncertain: located = false
        case .conflict: return nil
        }
      }
    }
    var next = target
    for box in additions.map(move) {
      guard box.x0 >= 0, box.y0 >= 0, box.x1 <= Int(size.width), box.y1 <= Int(size.height),
        box.x0 < box.x1, box.y0 < box.y1 else { return nil }
      if !next.boxes.contains(where: { $0.rect.contains(box.rect) }) { next.boxes.append(box) }
    }
    guard next.boxes.count <= 512, next != target, next.conflict(size) == nil else { return nil }
    return Self(slot:slot,proposed:next,firstNew:target.boxes.count,shifted:shifted,located:located)
  }
}

extension TaskSession {
  var canOfferTransfer: Bool {
    guard let receipt, !attempted, receipt.items.count > 1, receipt.items.indices.contains(selected),
      receipt.items[selected].manual, let seed = receipt.items[selected].edit else { return false }
    return !MaskTransfer.additions(seed).isEmpty && receipt.items.contains {
      $0.code == "review" && $0.bytes != nil && $0.edit?.singlePictureSize == seed.singlePictureSize
    }
  }

  func transfers() -> [MaskTransfer] {
    guard canOfferTransfer, canRepair, let set = receipt,
      let seed = set.items[selected].edit, let size = seed.singlePictureSize else { return [] }
    let additions = MaskTransfer.additions(seed)
    return set.items.indices.compactMap { i in
      let target = set.items[i]
      guard i != selected, target.code == "review", target.bytes != nil, let edit = target.edit,
        edit.singlePictureSize == size, edit.staged == nil, edit.confirmed == nil,
        !saved.contains(target.index) else { return nil }
      return MaskTransfer.propose(additions, original: seed.original[0], size: size,
        target:edit.original[0], slot:i, sourceLayout:seed.layoutMarks, targetLayout:edit.layoutMarks)
    }
  }

  @discardableResult
  func stageTransfers(_ list: [MaskTransfer], from slot: Int, choosing selection: Set<Int>? = nil) -> Bool {
    let chosen = list.filter { selection?.contains($0.slot) ?? true }
    guard selected == slot, let first = chosen.first, transfers() == list,
      selection == nil || selection?.count == chosen.count else { return false }
    for entry in chosen {
      let i = entry.slot
      withdraw(i)
      receipt?.items[i].edit?.staged = [entry.proposed]
      receipt?.items[i].edit?.borrowedFrom = slot + 1
      receipt?.items[i].edit?.selection = entry.firstNew
      receipt?.items[i].counts = [:]
      receipt?.items[i].masks = entry.proposed.boxes.count
      receipt?.items[i].verifiedPages = 0
      receipt?.items[i].verifiedRows = 0
      receipt?.items[i].detail = (AppLanguage.isEnglish ? "Masks from item \(slot+1) · Check alignment" : "沿用第 \(slot+1) 份补遮 · 待核对位置")
    }
    selected = first.slot
    return true
  }

  var hasCorrections: Bool {
    receipt?.items.contains { $0.paused || $0.manual } == true
  }
  var unsavedCorrections: Bool {
    groupFolder == nil && receipt?.items.contains { $0.paused || ($0.manual && !saved.contains($0.index)) } == true
  }
  var canRepair: Bool {
    guard let receipt, receipt.items.indices.contains(selected), inputs.indices.contains(selected),
      receipt.items[selected].edit != nil, receipt.brief.command == parsed?.command
    else { return false }
    return true
  }
  var nextBlocked: Int? {
    guard let rows = receipt?.items, rows.indices.contains(selected), rows.count > 1 else { return nil }
    return (1..<rows.count).map { (selected + $0) % rows.count }.first { rows[$0].bytes == nil }
  }
  func withdraw(_ slot: Int) {
    guard let item = receipt?.items[slot] else { return }
    receipt?.items[slot].bytes = nil
    receipt?.items[slot].code = "editing"
    receipt?.items[slot].detail = "已暂停这份副本 · 请继续修正"
    if saved.contains(item.index) { receipt?.items[slot].edit?.olderCopy = true }
    saved.removeAll { $0 == item.index }
  }
  func storeManual(_ data: Data, slot: Int, plans: [Plan], examples: [EditSeed.Example]) throws {
    guard let set = receipt, set.items.indices.contains(slot), set.items[slot].paused,
      let seed = set.items[slot].edit, plans.count == seed.original.count,
      !data.isEmpty, data.count <= Workset.limit - set.ready.reduce(0, { $0 + ($1.bytes?.count ?? 0) })
    else { throw Issue("本批次空间不足或任务已变化，请先暂存修正。") }
    var item = set.items[slot]
    item.edit?.staged = plans
    item.edit?.confirmed = plans
    item.edit?.borrowedFrom = nil
    item.edit?.released = examples
    item.edit?.page = 0
    item.edit?.selection = nil
    item.code = "manual_review"
    item.detail = "人工核对 · 已核验遮挡像素"
    item.counts = [:]
    item.masks = plans.reduce(0) { $0 + $1.boxes.count }
    item.verifiedPages = plans.count
    item.verifiedRows = 0
    item.bytes = data
    receipt?.items[slot] = item
    if plans != (seed.confirmed ?? seed.original) { feedback.corrected() }
    // Earlier output directories are immutable. A new save creates a complete
    // new set and never reuses last round's success indicators.
    if attempted {
      for i in set.items.indices where saved.contains(set.items[i].index) {
        receipt?.items[i].edit?.olderCopy = true
      }
      saved = []
      attempted = false
      skippedAutomatic = false
    }
  }
}

extension Desk {
  func requestTransfer(present: (NSAlert, [NSButton]) -> NSApplication.ModalResponse = { alert, _ in
    alert.runModal()
  }) {
    guard agentMode, !busy, jobs.canOfferTransfer else { return }
    let slot = jobs.selected
    let list = jobs.transfers()
    guard !list.isEmpty else {
      _ = alert(T("没有可复用的图片"), T("仅处理同批次、同尺寸、识别框和必留框能对齐的自动待复核图片。没有定位框、被拦截、与必留区冲突、已修正或暂存的文件会跳过。"))
      return
    }
    let shifted = list.filter(\.shifted).count
    let skipped = jobs.inputs.count - 1 - list.count
    let alert = NSAlert()
    alert.messageText = (AppLanguage.isEnglish ? "Apply new masks from item \(slot+1)" : "复用第 \(slot+1) 份新增的遮挡")
    alert.informativeText = (AppLanguage.isEnglish ? "\(list.count) matches, \(shifted) need shifting. \(skipped) skipped.\nOnly masks are added. Removals and reveals are not copied. Selected drafts are held until reviewed. Check other files separately." : "\(list.count) 份位置相符，其中 \(shifted) 份需要平移。另有 \(skipped) 份不适用。\n只增加遮挡，不复制删除或公开操作。选中的副本将撤下，逐份核对后才能另存。请另行检查未选中的文件。")
    alert.addButton(withTitle: T("取消"))
    alert.addButton(withTitle: T("暂存所选补遮"))
    let area = NSScrollView(frame: NSRect(x:0,y:0,width:330,height:min(list.count,7)*30))
    area.hasVerticalScroller = true
    area.drawsBackground = false
    let choices = NSView(frame:NSRect(x:0,y:0,width:300,height:list.count*30))
    var checks = [NSButton]()
    for (row, entry) in list.enumerated() {
      let count = entry.proposed.boxes.count - entry.firstNew
      let mode = entry.shifted ? T("平移，需勾选") : (entry.located ? T("同位置") : T("定位不足，需勾选"))
      let title = (AppLanguage.isEnglish ? "Item \(entry.slot+1)    ·    \(count) new masks    ·    " : "第 \(entry.slot+1) 份    ·    补遮 \(count) 处    ·    ") + mode
      let check = NSButton(checkboxWithTitle:title, target:nil, action:nil)
      check.state = entry.preselected ? .on : .off
      check.frame = NSRect(x:2,y:(list.count-row-1)*30,width:294,height:28)
      choices.addSubview(check)
      checks.append(check)
    }
    area.documentView = choices
    choices.scroll(NSPoint(x:0, y:choices.frame.height))
    alert.accessoryView = area
    guard present(alert, checks) == .alertSecondButtonReturn, agentMode, !busy else { return }
    let chosen = Set(list.indices.filter { checks[$0].state == .on }.map { list[$0].slot })
    guard jobs.stageTransfers(list, from: slot, choosing: chosen) else {
      taskStatus(chosen.isEmpty ? T("未选文件 · 未改动") : T("任务已变 · 请重选"), failure: true)
      refresh()
      return
    }
    taskStatus((AppLanguage.isEnglish ? "\(chosen.count) staged · Resume each edit to review" : "已暂存 \(chosen.count) 份 · 点「继续修正」逐份核对"))
    refresh()
  }

  func confirmTaskReplacement() -> Bool {
    !jobs.unsavedCorrections || alert(localizedPrompt("放弃未保存的修正？", "Discard unsaved corrections?"),
      localizedPrompt("继续会移除本批的暂存框和未另存的人工副本。已存文件不会更新。", "This removes temporary boxes and unsaved manual copies. Saved files stay unchanged."), localizedPrompt("放弃并继续", "Discard and Continue"))
  }
  func requestRepair() {
    guard agentMode, !busy, jobs.canRepair else { return }
    let n = jobs.selected + 1
    guard alert(localizedPrompt("修正第 \(n) 份会显示原件", "Editing copy \(n) reveals the original"),
      localizedPrompt("请先结束屏幕共享。进入后，本份旧副本会从本轮导出中撤下。已存文件和剪贴板不会撤回。可暂存返回，不影响其他项。", "Stop screen sharing. The previous draft will leave this export. Saved files and the clipboard will not be recalled. You can keep temporary edits without affecting other items."),
      localizedPrompt("显示原件并修正", "Show Original and Edit")) else { return }
    openRepair()
  }
  func openRepair() {
    guard agentMode, !busy, jobs.canRepair, let work = jobs.receipt,
      let seed = work.items[jobs.selected].edit else { return }
    let slot = jobs.selected
    let input = jobs.inputs[slot]
    let brief = work.brief
    let examples = work.items.filter {
      $0.manual && $0.index != slot + 1 && $0.edit?.singlePictureSize == seed.singlePictureSize
    }.flatMap { $0.edit?.released ?? [] }
    jobs.withdraw(slot)
    jobs.opening = true
    busy = true
    taskStatus("正在本机核对原件…")
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      let source = try? input.load()
      let matches = source.map(seed.matches) ?? false
      let similar = source.map { seed.matching($0, other:examples) } ?? []
      DispatchQueue.main.async {
        self.jobs.opening = false
        self.busy = false
        guard let source, matches, self.agentMode, self.jobs.selected == slot,
          self.jobs.canRepair, self.jobs.receipt?.items[slot].paused == true
        else {
          self.taskStatus("原件已变或不可读 · 本份已停用，请重新执行", failure: true)
          self.refresh()
          return
        }
        self.repair = RepairContext(slot: slot, brief: brief, previousRules: self.rules,
          previousFinish: self.finish)
        self.repair?.similar = similar
        for (page, hints) in seed.smallRows where seed.original.indices.contains(page) {
          self.repair?.orders[page] = SmallRowOrder(hints, boxes: seed.original[page].boxes)
        }
        self.agentMode = false
        self.rules = brief.policy
        self.finish = brief.finish
        self.install(source, (AppLanguage.isEnglish ? "Edit item \(slot + 1) · \(brief.displayRequest)" : "修正第 \(slot + 1) 份 · \(brief.request)"))
        self.plans = seed.staged ?? seed.original
        if seed.borrowedFrom != nil, self.plans != seed.original {
          self.past[0] = [seed.original[0]]
        }
        self.prior = seed.confirmed ?? seed.original
        self.index = seed.page
        self.showPage()
        self.focusConflictOrFirst(preferred: seed.selection)
      }
    }
  }
  func focusConflictOrFirst(preferred: Int? = nil) {
    guard let doc, plans.indices.contains(index) else { return }
    let p = plans[index]
    if let pin = p.conflict(doc.pages[index].raster.size) {
      board.selected = p.boxes.firstIndex { $0.rect.intersects(pin.rect) }
    } else if let preferred, p.boxes.indices.contains(preferred) {
      board.selected = preferred
    } else if !p.boxes.isEmpty { board.selected = 0 }
    if let b = board.selection {
      board.scrollToVisible(board.project(b.rect).insetBy(dx: -14, dy: -14))
    }
    needsDisplay = true
  }
  func returnToTask(stash: Bool) {
    guard let context = repair, !busy else { return }
    let slot = context.slot
    if stash {
      jobs.receipt?.items[slot].edit?.borrowedFrom = nil
      jobs.receipt?.items[slot].edit?.staged = plans
      jobs.receipt?.items[slot].edit?.page = index
      jobs.receipt?.items[slot].edit?.selection = board.marking ? nil : board.selected
      jobs.receipt?.items[slot].masks = plans.reduce(0) { $0 + $1.boxes.count }
      jobs.receipt?.items[slot].counts = [:]
    }
    repair = nil
    rules = context.previousRules
    finish = context.previousFinish
    exported = true
    agentMode = true
    clearCanvas()
    jobs.selected = slot
    let earlier = jobs.receipt?.items[slot].edit?.olderCopy == true
    taskStatus(stash ? (AppLanguage.isEnglish ? "Staged item \(slot+1) · Export on hold" : "已暂存第 \(slot+1) 份 · 此项暂不导出")
      : earlier ? T("修正版已放回 · 请另存新批次，旧文件仍在") : (AppLanguage.isEnglish ? "Returned item \(slot+1) · Not saved" : "已放回第 \(slot+1) 份 · 尚未另存"))
    if !earlier && !stash && jobs.canOfferTransfer {
      taskStatus((AppLanguage.isEnglish ? "Item \(slot+1) ready · Apply Masks checks similar images" : "第 \(slot+1) 份待另存 · 右上角「批量补遮」可查找同版图片"))
    }
    refresh()
  }

  var nextBorrowed: Int? {
    guard let context = repair, let items = jobs.receipt?.items,
      items.indices.contains(context.slot), let from = items[context.slot].edit?.borrowedFrom
    else { return nil }
    return (1..<items.count).map { (context.slot + $0) % items.count }.first {
      items[$0].paused && items[$0].edit?.borrowedFrom == from
    }
  }
  func requestManualApproval(copy: Bool) {
    guard canConfirm, let r = review, r.last, let context = repair else { return }
    let reason = T(jobs.receipt?.items[context.slot].edit?.reason ?? "")
    let previous = reason.isEmpty ? "" : T("\n原拦截原因 · ") + reason
    let panel = NSAlert()
    panel.messageText = localizedPrompt("已逐页核对第 \(context.slot + 1) 份？", "Reviewed every page of copy \(context.slot+1)?")
    panel.informativeText = context.brief.displayRequest + previous
      + T("\n请确认没有漏遮，必留内容完整可读。此项将标为人工核对，不再自动判定类别和必留文字。")
      + (copy ? T("复制会替换本机剪贴板。") : T("返回任务后可另存。"))
    panel.addButton(withTitle: T("取消"))
    if AppLanguage.isEnglish {
      panel.informativeText = context.brief.displayRequest + "\n" + reason + "\nCheck all masks and required content. Your review replaces automatic category and field checks." + (copy ? " Copying replaces the clipboard." : " Save after returning to the task.")
    }
    panel.addButton(withTitle: copy ? localizedPrompt("已核对，复制并返回", "Reviewed · Copy and Return") : localizedPrompt("已核对，放回任务", "Reviewed · Return to Task"))
    let next = copy ? nil : nextBorrowed
    if let next {
      panel.addButton(withTitle: localizedPrompt("已核对，打开第 \(next+1) 份原件", "Review original \(next+1)"))
      panel.informativeText += localizedPrompt("\n连续核对会显示下一份原件，请保持屏幕共享关闭。", "\nThe next original will be visible. Keep screen sharing off.")
    }
    switch panel.partifRunModal() {
    case .alertSecondButtonReturn: approveManual(copyTo:copy ? .general : nil)
    case .alertThirdButtonReturn:
      if let next, next == nextBorrowed { approveManual(copyTo:nil, thenOpen:next) }
    default: break
    }
  }

  func approveManual(copyTo pb: NSPasteboard?, thenOpen next: Int? = nil) {
    guard let context = repair, canConfirm, let current = review, current.last,
      pb == nil || current.image, next == nil || (pb == nil && nextBorrowed == next) else { return }
    let whole = allowWhole
    let exampleSeed = jobs.inputs.count > 1 && current.image ? jobs.receipt?.items[context.slot].edit : nil
    let approvedPlan = plans[index]
    busy = true
    message = "正在核验修正…"
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { () throws -> Data in
        var r = current
        guard let data = try r.confirm(shareWhole: whole) else { throw Issue("请核对余页。") }
        return data
      }
      let examples = exampleSeed?.examples(after:approvedPlan, preview:current.preview) ?? []
      DispatchQueue.main.async {
        self.busy = false
        self.message = ""
        do {
          let bytes = try result.get()
          try self.jobs.storeManual(bytes, slot: context.slot, plans: self.plans, examples:examples)
          self.returnToTask(stash: false)
          if let next {
            self.jobs.selected = next
            self.openRepair()
          }
          if let pb {
            do {
              try Self.writeLocalPNG(bytes, to: pb)
              self.taskStatus((AppLanguage.isEnglish ? "Copied edit \(context.slot+1) · Old file unchanged" : "已复制第 \(context.slot+1) 份修正版 · 旧文件未更新"))
            } catch { self.taskStatus("已放回，复制失败 · 请勿粘贴旧内容", failure: true) }
          }
        } catch {
          self.refresh()
          self.problem(error)
        }
      }
    }
  }

  // Red boxes belong to the rendered page and share its exact pixel grid.
  // Never add them as reveal rectangles. Keep marks continue to block overlap.
  func coverFindings(at point: CGPoint? = nil) {
    guard !busy, let review, review.page == index, !residue.isEmpty,
      !plans[index].reveal, !plans[index].omit else { return }
    var p = plans[index]
    var targets = residue
    if let point {
      guard repair != nil else { return }
      let matches = residue.filter { $0.box.rect.contains(point) }
      guard let hit = matches.min(by: {
        $0.box.rect.width * $0.box.rect.height < $1.box.rect.width * $1.box.rect.height
      }) else { return }
      targets = [hit]
    }
    for hit in targets where !p.boxes.contains(hit.box) { p.boxes.append(hit.box) }
    guard p.boxes.count <= 512, p != plans[index] else {
      _ = alert(T("无法直接补遮"), T("选区已存在或数量超限，请返回修改。"))
      return
    }
    let first = plans[index].boxes.count
    edit()
    if board.marking { togglePin() }
    modify(p)
    board.selected = first
    board.scrollToVisible(board.project(p.boxes[first].rect))
    message = "已补遮 · 请重新核对"
    refresh()
  }
}

extension Desk {
  func centerCanvas(_ point: CGPoint) {
    let p = board.project(CGRect(origin: point, size: .zero))
    let v = scroll.contentView.bounds
    scrollCanvas(x: p.minX - v.width/2, y: p.minY - v.height/2)
  }

  var longSenderRepair: Bool {
    guard let repair, longView, plans.indices.contains(index), !plans[index].reveal else { return false }
    return repair.brief.targets.contains { $0 == .name || $0 == .quote }
  }

  var canUseCloseText: Bool { review == nil && longSenderRepair }

  var smallRows: [Box] {
    guard review == nil, !board.plan.reveal else { return [] }
    return repair?.orders[index]?.rows ?? []
  }

  func nextSmallRow(back: Bool = false) {
    let rows = smallRows
    guard !rows.isEmpty, !busy, !board.marking, board.drawing == nil,
      board.trim == nil, board.redrawIndex == nil else { return }
    let last = repair?.hinted
    let i = targetIndex(previous: last?.page == index ? last?.row : nil,
      count: rows.count, back: back)
    repair?.hinted = (index, i)
    let row = rows[i]
    board.selected = nil
    board.smallHint = row
    let height = max(1, board.project(row.rect).height)
    zoomBy(min(zoomLimit / board.zoom, max(widthZoom / board.zoom, 36 / height)))
    centerCanvas(CGPoint(x: row.rect.midX, y: row.rect.midY))
    window?.makeFirstResponder(board)
    refresh()
  }

  func enlargeSelection() {
    guard let r = board.selection?.rect, !busy, board.drawing == nil else { return }
    let projected = board.project(r)
    let scale = min((scroll.contentSize.width - 100) / max(1, projected.width),
      (scroll.contentSize.height - 100) / max(1, projected.height))
    zoomBy(scale)
    centerCanvas(CGPoint(x: r.midX, y: r.midY))
    window?.makeFirstResponder(board)
  }

  func chooseBoundary(_ side: Artboard.Side) {
    guard repair != nil, !busy, review == nil, board.selection != nil, !board.plan.reveal,
      !board.marking, board.drawing == nil else { return }
    board.redrawIndex = nil
    board.trim = board.trim == side ? nil : side
    if board.trim != nil { enlargeSelection() }
    refresh()
    window?.makeFirstResponder(board)
  }

  // A cut moves just one edge. Only a single untouched automatic pin wholly
  // inside that mask and spanning the cut can be shortened with it.
  func trimMask(_ i: Int, to box: Box, leaving side: Artboard.Side) {
    guard let context = repair, let seed = jobs.receipt?.items[context.slot].edit,
      !busy, review == nil, !board.marking, !plans[index].reveal, plans[index].boxes.indices.contains(i) else { return }
    var p = plans[index]
    let old = p.boxes[i]
    guard box != old, old.rect.contains(box.rect), box.y0 == old.y0, box.y1 == old.y1,
      (side == .left ? box.x1 == old.x1 : box.x0 == old.x0) else { return }
    let cut = side == .left ? box.x0 : box.x1
    let pins = p.keep.indices.filter { old.rect.intersects(p.keep[$0].rect) }
    if pins.count == 1, let k = pins.first {
      let pin = p.keep[k]
      if seed.original[index].keep.contains(pin), old.rect.contains(pin.rect),
        pin.x0 < cut && cut < pin.x1 {
        p.keep[k] = Box(x0: side == .left ? pin.x0 : cut, y0: pin.y0,
          x1: side == .left ? cut : pin.x1, y1: pin.y1)
      }
    }
    p.boxes[i] = box
    modify(p)
    board.selected = i
    message = "请核对分界两侧"
    refresh()
  }

  func redrawSelected() {
    guard repair != nil, !busy, review == nil, board.drawing == nil,
      let i = board.selected, board.items.indices.contains(i) else { return }
    board.trim = nil
    board.redrawIndex = board.redrawIndex == nil ? i : nil
    refresh()
    window?.makeFirstResponder(board)
  }

  func toggleOutlines() {
    guard repair != nil, !busy, review == nil, board.drawing == nil else { return }
    board.outlines.toggle()
    refresh()
    window?.makeFirstResponder(board)
  }

  func toggleRepairMarks() {
    togglePin()
    if !board.items.isEmpty { board.selected = 0 }
    if board.marking, let conflict = plans[index].conflict(board.pixels) {
      board.selected = board.items.firstIndex(of: conflict)
    }
    if let box = board.selection { board.scrollToVisible(board.project(box.rect)) }
  }

  var edgeEdits: [Int: Box] {
    guard let context = repair, let seed = jobs.receipt?.items[context.slot].edit,
      plans.indices.contains(index), !plans[index].reveal, let edges = seed.edgeEdits[index] else { return [:] }
    return edges.filter { i, _ in
      plans[index].boxes.indices.contains(i) && plans[index].boxes[i] == seed.original[index].boxes[i]
    }
  }

  func adjustEdges() {
    guard !busy, review == nil, board.drawing == nil else { return }
    let edits = edgeEdits
    guard let first = edits.keys.min() else { return }
    var p = plans[index]
    for (i, box) in edits { p.boxes[i] = box }
    board.marking = false
    board.outlines = false
    modify(p)
    board.selected = first
    board.scrollToVisible(board.project(p.boxes[first].rect).insetBy(dx: -20, dy: -60))
    message = "已缩小边界 · 请核对"
    refresh()
  }

  func restorePage() {
    guard let context = repair, !busy, review == nil, board.drawing == nil,
      let seed = jobs.receipt?.items[context.slot].edit else { return }
    board.marking = false
    board.outlines = false
    modify(seed.original[index])
    focusConflictOrFirst()
    refresh()
  }

  var similarMasks: [Box] {
    guard !strictReview, let context = repair, review == nil, plans.count == 1,
      !plans[0].reveal, !plans[0].omit, board.drawing == nil else { return [] }
    let boxes = plans[0].boxes
    return Array(context.similar.lazy.filter { candidate in
      boxes.contains(candidate) && boxes.filter { $0.rect.intersects(candidate.rect) }.count == 1
    }.prefix(4))
  }

  func checkSimilar(present: (NSAlert, [NSButton]) -> NSApplication.ModalResponse = { a, _ in
    a.runModal()
  }) {
    let choices = similarMasks
    guard !busy, !choices.isEmpty, let raster = doc?.pages.first?.raster else { return }
    let slot = repair?.slot
    let original = plans
    let alert = NSAlert()
    alert.messageText = T("这些内容也可以公开吗？")
    alert.informativeText = T("本批其他图曾公开相同位置的相同像素，含义可能不同。仅在本份移除勾选的遮挡，预览时仍需核对。")
    alert.addButton(withTitle:T("取消"))
    alert.addButton(withTitle:T("移除所选遮挡"))
    let view = NSView(frame:CGRect(x:0,y:0,width:460,height:choices.count*92))
    let image = raster.cgImage
    var checks = [NSButton]()
    for (i, box) in choices.enumerated() {
      let y = CGFloat(choices.count-i-1)*92
      guard let crop = image.cropping(to:box.rect) else { return }
      let check = NSButton(checkboxWithTitle:"",target:nil,action:nil)
      check.state = .off
      check.frame = CGRect(x:0,y:y+32,width:24,height:26)
      check.setAccessibilityLabel((AppLanguage.isEnglish ? "Reveal area \(i+1) here" : "在当前图中公开第 \(i+1) 处"))
      let scale = min(1.5,430/box.rect.width,84/box.rect.height)
      let h = box.rect.height*scale
      let item = NSImageView(frame:CGRect(x:28,y:y+(92-h)/2,width:box.rect.width*scale,height:h))
      item.image = NSImage(cgImage:crop,size:item.frame.size)
      view.addSubview(item)
      view.addSubview(check)
      checks.append(check)
    }
    alert.accessoryView = view
    guard present(alert, checks) == .alertSecondButtonReturn, !busy, repair?.slot == slot,
      plans == original, choices == similarMasks else { return }
    let remove = choices.indices.filter { checks[$0].state == .on }.map { choices[$0] }
    guard !remove.isEmpty else { return }
    var plan = plans[0]
    plan.boxes.removeAll { remove.contains($0) }
    board.marking = false
    board.selected = nil
    board.trim = nil
    board.redrawIndex = nil
    board.outlines = false
    modify(plan)
    message = (AppLanguage.isEnglish ? "\(remove.count) removed · Check new disclosures" : "已移除 \(remove.count) 处 · 请核对新公开内容")
    refresh()
  }

  func repairActions(_ p: Plan) {
    let a = layout.pad, w = layout.w, y = bar + 18
    let half = (w - 8) / 2
    let has = board.selection != nil
    if !similarMasks.isEmpty && board.trim == nil && board.redrawIndex == nil && !board.outlines {
      button(CGRect(x:a+w-108,y:y,width:108,height:32), T("核对相同项"), "", .outline) {
        $0.checkSimilar()
      }.toolTip = T("仅对照同批曾经公开的相同区域。默认不移除遮挡。")
    }
    let pinned = !p.keep.isEmpty
    button(CGRect(x: a, y: y + 43, width: pinned ? half : w, height: 38),
      T("对照原图"), pinned ? "" : "eye", board.outlines ? .caution : .outline) { $0.toggleOutlines() }
      .displayTitle = board.outlines ? T("结束对照  V") : T("对照原图  V")
    if pinned {
      button(CGRect(x: a + half + 8, y: y + 43, width: half, height: 38),
        T("仅留必留区"), "", .outline, p.onlyKept(board.pixels) != nil) { $0.showOnlyKept() }
        .toolTip = T("只公开必留框内的像素，包括同框文字。请检查夹带的隐私。⌘Z 撤销。")
    }
    button(CGRect(x: a, y: y + 103, width: half, height: 36), p.reveal ? T("公开框") : T("遮挡框"), "",
      board.marking ? .outline : .active) { if $0.board.marking { $0.toggleRepairMarks() } }
    button(CGRect(x: a + half + 8, y: y + 103, width: half, height: 36), T("必留框"), "",
      board.marking ? .active : .outline) { if !$0.board.marking { $0.toggleRepairMarks() } }
    for step in [-1, 1] {
      let b = button(CGRect(x: step < 0 ? a : a + w - 40, y: y + 151, width: 40, height: 34),
        step < 0 ? T("上一框") : T("下一框"), step < 0 ? "chevron.left" : "chevron.right",
        .outline, !board.items.isEmpty) { $0.selectNext(step) }
      b.displayTitle = ""
      b.toolTip = step < 0 ? T("上一框  ⇧Tab") : T("下一框  Tab")
    }
    let redraw = button(CGRect(x: a, y: y + 197, width: half, height: 38),
      "重画此框", "", .filled, has) { $0.redrawSelected() }
    redraw.displayTitle = board.redrawIndex == nil ? T("重画此框  R") : T("取消重画")
    redraw.toolTip = T("选中后按 R，再拖动一次替换。按 Esc 取消。")
    button(CGRect(x: a + half + 8, y: y + 197, width: half, height: 38),
      "删除此框", "trash", .outline, has) { d in
        if let i = d.board.selected { d.remove(i) }
      }.toolTip = T("删除选中框  Delete")
    if p.reveal {
      button(CGRect(x: a, y: y + 245, width: w, height: 34), T("定位公开框"), "scope",
        .outline, !p.boxes.isEmpty) { desk in
          if desk.board.marking { desk.togglePin() }
          desk.selectNext(1)
          desk.enlargeSelection()
        }
    }
    for side in [Artboard.Side.left, .right] where !p.reveal {
      let left = side == .left
      button(CGRect(x: left ? a : a + half + 8, y: y + 245, width: half, height: 34),
        left ? "保留左侧" : "保留右侧", "", board.trim == side ? .caution : .outline,
        has && !board.marking) { $0.chooseBoundary(side) }
        .toolTip = T("点选框内的分界，保留这侧，遮住另一侧。将同步裁短同一行的自动必留框。")
    }
    let n = edgeEdits.count
    if n > 0 {
      button(CGRect(x: a, y: y + 285, width: half, height: 34), T("避开邻行"), "", .caution) {
        $0.adjustEdges()
      }.displayTitle = (AppLanguage.isEnglish ? "Trim · \(n)" : "避开邻行 · \(n)")
    }
    let splitRow = n > 0 || (longView && !p.reveal)
    if n == 0 && longView && !p.reveal {
      repeatButton(CGRect(x:a, y:y+285, width:half, height:34))
    }
    let restore = button(CGRect(x: splitRow ? a + half + 8 : a, y: y + 285,
      width: splitRow ? half : w, height: 34),
      T("恢复本页识别框"), "arrow.counterclockwise", .plain) { $0.restorePage() }
    if splitRow { restore.displayTitle = T("还原本页") }
    restore.toolTip = T("恢复这份任务最初的本页框，可撤销")
    button(CGRect(x: a, y: height - 63, width: w, height: 42), T("暂存并返回任务"), "arrow.left", .outline) {
      $0.returnToTask(stash: true)
    }.keyHint = "⌘W"
  }

  func drawRepair(_ p: Plan) {
    let a = layout.pad, w = layout.w, y = bar + 18
    let title = board.trim != nil ? T("点击两段之间") :
      board.redrawIndex != nil ? T("拖动重画此框") : board.outlines ? T("正在显示原件") : p.reveal ? T("只公开框内") : T("修正选区")
    text(title, CGRect(x: a, y: y, width: w, height: 30), 19, .bold, board.outlines ? C.warn : C.ink)
    let n = board.selected.map { String($0 + 1) } ?? "–"
    text("\(n)  /  \(board.items.count)", CGRect(x: a + 42, y: y + 151, width: w - 84, height: 34),
      14, .medium, C.ink, .center)
    let conflict = p.conflict(board.pixels) != nil
    let tip: String
    if let side = board.trim {
      tip = (side == .left ? T("左侧公开，右侧遮挡。") : T("右侧公开，左侧遮挡。"))
        + T("同步调整同行自动必留框。Esc 取消。")
    } else if board.redrawIndex != nil {
      tip = canUseCloseText && !board.marking
        ? T("拖动重画。按住 ⌥ 拖动仅留 4 像素，查字边。Esc 取消。")
        : T("拖出新范围替换这一框。按 Esc 取消。")
    } else if !edgeEdits.isEmpty {
      tip = T("避开邻行会缩小遮挡余量。请逐处核对字边，必要时撤销。")
    } else if conflict {
      tip = T("橙色框有冲突。同行可选保留左侧或右侧，也可分别重画。")
    } else if board.marking {
      tip = T("必留框内应完整可见。只标出需要保留的内容。")
    } else if p.reveal {
      tip = T("新增框会公开内容。预览检查每个框内的隐私。⌘Z 撤销。")
    } else if let context = repair, let from = jobs.receipt?.items[context.slot].edit?.borrowedFrom {
      tip = (AppLanguage.isEnglish ? "Masks from item \(from). Check alignment and gaps. Reset Page discards edits." : "参考第 \(from) 份补遮，请逐框检查错位和漏遮。还原本页可取消全部修改。")
    } else if !longView && !smallRows.isEmpty {
      tip = board.smallHint == nil ? T("有字段未确认。按 J / K 定位，检查标签、值和整张图。")
        : T("蓝框只定位，不代表已遮住。检查字段和相邻文字，必要时补框。")
    } else if board.smallHint != nil, let step = repair?.hinted, step.page == index,
      let order = repair?.orders[index], step.row >= order.firstCount {
      tip = T("正在补查原遮挡框下方的文字，可能是正文。蓝框只定位，未打码。")
    } else if board.smallHint != nil {
      tip = canUseCloseText
        ? T("蓝框未打码。拖框补遮，紧贴正文时按住 ⌥ 拖动，仅留 4 像素。")
        : T("蓝框只定位小字，未打码。需要遮挡请拖框。")
    } else if !smallRows.isEmpty {
      tip = T("查小字时按 J 下一处、K 上一处。蓝框未打码，仍要逐屏检查。")
    } else if canUseCloseText {
      tip = T("头像用同列补遮。昵称紧贴正文时按住 ⌥ 拖框，仅留 4 像素。")
    } else if longView {
      tip = T("漏遮可拖框。头像等重复图案可试同列补遮。Tab 切框，R 重画。")
    } else {
      tip = p.boxes.isEmpty
        ? T("本页没有遮挡。请拖出遮挡框，核对本页和后续页。")
        : T("漏遮直接拖框，重叠处按住 Shift 拖。误遮选框后按 R 重画。")
    }
    let h = min(152, height - 76 - y - 329)
    plate(CGRect(x: a, y: y + 329, width: w, height: h),
      conflict || board.redrawIndex != nil || board.trim != nil ? C.amber : C.frost, 10)
    text(tip, CGRect(x: a + 12, y: y + 335, width: w - 24, height: 56),
      13, .medium, conflict ? C.warn : C.ink, .left, true)
    if let context = repair {
      let what = context.brief.displayRequest
      var reason = T(jobs.receipt?.items[context.slot].edit?.reason ?? "")
      if !reason.isEmpty {
        reason = T("原拦截原因 · ") + reason
        if plans.count > 1 { reason += T(" · 后续页可能未扫描") }
      }
      let textHeight = max(25, h - 66)
      text(what + (reason.isEmpty ? "" : "\n" + reason),
        CGRect(x: a + 12, y: y + 390, width: w - 24, height: textHeight),
        12, .regular, C.muted, .left, true)
    }
  }
}
