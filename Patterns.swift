import AppKit

// A local, user-initiated exact pattern search. Compare just the interior
// of a small padded mask, then copy its original margins at each match.
extension Raster {
  func repetitions(of box: Box, plan: Plan) throws -> [Box] {
    let pad = Box.padding
    let x = box.x0 + pad
    let y = box.y0 + pad
    let w = box.x1 - box.x0 - 2 * pad
    let h = box.y1 - box.y0 - 2 * pad
    guard isLong, !plan.reveal, !plan.omit, box.x0 >= 0, box.y0 >= 0,
      box.x1 <= width, box.y1 <= height, (24...256).contains(w), (24...256).contains(h),
      rgb.count == width * height * 3
    else {
      throw Issue("请贴着一个小图案拖框。去掉四周余量后，宽高各需 24 到 256 像素。")
    }
    return try rgb.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> [Box] in
      let data = bytes.baseAddress!
      func row(_ n: Int) -> UnsafeRawPointer { data + (n * width + x) * 3 }
      // Pick a textured line to reject plain backgrounds and bound the work.
      var anchor = 0
      var best = 0
      for j in 0..<h {
        let start = (width * (y + j) + x) * 3
        var edges = 0
        for i in stride(from: start + 3, to: start + w * 3, by: 3) {
          if (0..<3).contains(where: { abs(Int(bytes[i + $0]) - Int(bytes[i + $0 - 3])) > 12 }) {
            edges += 1
          }
        }
        if edges > best {
          best = edges
          anchor = j
        }
      }
      guard best >= 4 else { throw Issue("图案细节不足。请框住完整图案，或逐处手动补遮。") }
      var found = [Box]()
      var checks = 0
      for top in 0...(height - (box.y1 - box.y0)) {
        let dy = top - box.y0
        if abs(dy) < h || memcmp(row(y + anchor), row(y + dy + anchor), 3 * w) != 0 { continue }
        checks += 1
        guard checks <= 512 else { throw Issue("相似行过多，请缩小到更有辨识度的图案。") }
        guard (0..<h).allSatisfy({ memcmp(row(y + $0), row(y + dy + $0), 3 * w) == 0 }) else {
          continue
        }
        let b = Box(x0: box.x0, y0: top, x1: box.x1, y1: box.y1 + dy)
        if plan.boxes.contains(where: { $0.rect.contains(b.rect) }) { continue }
        guard !plan.keep.contains(where: { $0.rect.intersects(b.rect) }) else {
          throw Issue("发现与必留框相交的重复图案。本次未添加，请逐处核对。")
        }
        guard found.count < 512,
          found.last.map({ top - $0.y0 >= h }) ?? true
        else {
          throw Issue("匹配过多或位置重叠。本次未添加，请逐处核对。")
        }
        found.append(b)
      }
      return found
    }
  }
}

/// Original pixels are shown only in the local editor. Approximate hits
/// require a positive choice, independently from exact same-column hits.
final class RepeatPicker: NSView {
  private let candidates: [Box]
  private let narrowCandidates: [Box]
  private let referenceBox: Box
  private let narrowReference: Box
  private var inspectingReference = false
  let inspect = NSButton(title: T("看原框"), target: nil, action: nil)
  private(set) var contextBox: Box?
  private let source: CGImage
  private let limit: Int
  private let reference = NSImageView()
  private let comparison = NSImageView()
  private let hint = NSTextField(labelWithString: T("左为原选区，右为候选"))
  private let nearby = NSImageView()
  let showNearby = NSButton(checkboxWithTitle: T("查看候选周边原文"), target: nil, action: nil)
  var showsContext: Bool { !nearby.isHidden && nearby.image != nil }
  private let position = NSTextField(labelWithString: "")
  private(set) var comparing = 0

  final class Thumb: NSButton {
    weak var picker: RepeatPicker?
    private var tracking: NSTrackingArea?
    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      if let tracking { removeTrackingArea(tracking) }
      let next = NSTrackingArea(
        rect: .zero,
        options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect], owner: self,
        userInfo: nil)
      addTrackingArea(next)
      tracking = next
    }
    override func mouseEntered(with event: NSEvent) {
      picker?.compare(tag)
      super.mouseEntered(with: event)
    }
  }
  private func detail(_ b: Box) -> NSImage? {
    // At an image edge the padding can be clipped. Keep that edge visible.
    let margin = CGFloat(Box.padding - 3)
    var r = b.rect
    if b.x0 > 0 && b.x1 < source.width { r = r.insetBy(dx: margin, dy: 0) }
    if b.y0 > 0 && b.y1 < source.height { r = r.insetBy(dx: 0, dy: margin) }
    guard r.width > 0, r.height > 0, let image = source.cropping(to: r) else { return nil }
    return NSImage(cgImage: image, size: r.size)
  }
  // A status icon can use the same pixels as an avatar. Only show
  // surrounding text after explicit local opt-in, for this sheet alone.
  private func contextImage(_ b: Box, outline: Box) -> NSImage? {
    // Keep the same crop while switching margins so the boundary moves
    // against stationary text. Use the exact coordinates applied on confirm.
    let centre = b.rect
    let h = min(CGFloat(source.height), max(96, centre.height * 1.45))
    let w = min(CGFloat(source.width), h * 2.1)
    let left = centre.midX < CGFloat(source.width)/2
    let x = min(CGFloat(source.width) - w, max(0, centre.midX - w * (left ? 0.24 : 0.76)))
    let y = min(CGFloat(source.height) - h, max(0, centre.midY - h/2))
    let crop = CGRect(x:x,y:y,width:w,height:h).integral
    guard let part = source.cropping(to:crop) else { return nil }
    let img = NSImage(cgImage:part, size:crop.size)
    let target = outline.rect.offsetBy(dx:-crop.minX,dy:-crop.minY)
    return NSImage(size:crop.size,flipped:true) { rect in
      img.draw(in:rect,from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:nil)
      plate(target,.clear,3,.white,5)
      plate(target,.clear,3,NSColor(0x195dbf),2.5)
      return true
    }
  }
  @objc private func toggleContext() {
    if showNearby.state != .on { inspectingReference = false }
    refreshPreview()
  }

  @objc private func toggleReference() {
    guard showNearby.state == .on else { return }
    inspectingReference.toggle()
    refreshPreview()
  }

  func compare(_ i: Int) {
    guard candidates.indices.contains(i) else { return }
    comparing = i
    inspectingReference = false
    refreshPreview()
  }

  private func refreshPreview() {
    let i = comparing
    guard candidates.indices.contains(i) else { return }
    let nearbyOn = showNearby.state == .on
    inspect.isHidden = !nearbyOn
    inspect.title = inspectingReference ? T("看候选") : T("看原框")
    let b = inspectingReference ? referenceBox : candidates[i]
    let reduced = inspectingReference ? narrowReference : narrowCandidates[i]
    let outline = narrowMargin ? reduced : b
    nearby.image = nearbyOn ? contextImage(b, outline: outline) : nil
    contextBox = nearby.image == nil ? nil : outline
    nearby.isHidden = !nearbyOn
    reference.isHidden = nearbyOn
    comparison.isHidden = nearbyOn
    if !nearbyOn {
      hint.stringValue = T("左为原选区，右为候选")
    } else if contextBox == nil {
      hint.stringValue = T("暂时无法显示周边原文")
    } else if inspectingReference {
      hint.stringValue = T("检查原头像是否在蓝框内")
    } else {
      hint.stringValue = choices[i].isEnabled ? T("蓝框为勾选后的遮挡范围") : T("与必留区冲突，不能勾选")
    }
    comparison.image = nearbyOn ? nil : detail(b)
    let label = inspectingReference ? T("原框") : (AppLanguage.isEnglish ? "Item \(i+1)" : "第 \(i+1) 处")
    position.stringValue = (AppLanguage.isEnglish ? "\(label) · \(Int(b.rect.midY*100/CGFloat(source.height)))% down" : "\(label) · 图长 \(Int(b.rect.midY*100/CGFloat(source.height)))%")
  }
  override func draw(_ rect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    rect.fill()
    super.draw(rect)
  }
  private var choices = [NSButton]()
  private let countLabel = NSTextField(labelWithString: "")
  let narrow = NSButton(checkboxWithTitle: T("原框和新框仅留 8 像素，框小会露边"), target: nil, action: nil)
  var narrowMargin: Bool { narrow.isEnabled && narrow.state == .on }
  var selected: [Box] {
    zip(candidates, choices).compactMap { b, c in c.isEnabled && c.state == .on ? b : nil }
  }
  override var isFlipped: Bool { true }
  required init?(coder: NSCoder) { fatalError("Programmatic view") }
  init(
    raster: Raster, anchor: Box, candidates: [Box], exact: [Box], keep: [Box],
    canNarrow: Bool = true, remaining: Int = 64
  ) {
    limit = max(0, min(remaining, 64))
    source = raster.cgImage
    self.candidates = candidates
    referenceBox = anchor
    narrowReference = raster.reducedPatternMargin(anchor)
    narrowCandidates = candidates.map(raster.reducedPatternMargin)
    let rowLimit = (NSScreen.main?.visibleFrame.height ?? 720) < 740 ? 2 : 3
    let height = CGFloat(min(rowLimit, (candidates.count + 3) / 4) * 100 + 171)
    super.init(frame: NSRect(x: 0, y: 0, width: 416, height: height))
    reference.image = detail(anchor)
    for (i, v) in [reference, comparison].enumerated() {
      v.imageScaling = .scaleProportionallyUpOrDown
      v.frame = NSRect(x: i * 102 + 4, y: 0, width: 93, height: 93)
      v.setAccessibilityLabel(i == 0 ? T("参考图案") : T("当前候选"))
      addSubview(v)
    }
    nearby.frame = NSRect(x:4,y:0,width:195,height:93)
    nearby.imageScaling = .scaleProportionallyUpOrDown
    nearby.setAccessibilityLabel(T("候选周围的原图"))
    addSubview(nearby)
    hint.frame = NSRect(x: 218, y: 9, width: 196, height: 21)
    addSubview(hint)
    position.font = .boldSystemFont(ofSize: 13)
    position.frame = NSRect(x: 218, y: 35, width: 196, height: 21)
    addSubview(position)
    showNearby.frame = NSRect(x:218,y:61,width:196,height:24)
    showNearby.state = .off
    showNearby.target = self
    showNearby.action = #selector(toggleContext)
    showNearby.toolTip = T("先停止共享屏幕。移到缩略图可查看对应的原图与周边文字，不影响勾选。")
    addSubview(showNearby)
    let all = NSButton(
      title: candidates.count > limit ? (AppLanguage.isEnglish ? "First \(limit)" : "选前 \(limit) 处") : T("全选可用项"), target: self,
      action: #selector(toggleAll(_:)))
    all.tag = 0
    all.frame = NSRect(x: 0, y: 100, width: 110, height: 31)
    addSubview(all)
    let none = NSButton(title: T("取消勾选"), target: self, action: #selector(toggleAll(_:)))
    none.tag = 1
    none.frame = NSRect(x: 110, y: 100, width: 95, height: 31)
    addSubview(none)
    countLabel.alignment = .right
    countLabel.frame = NSRect(x: 208, y: 106, width: 196, height: 22)
    addSubview(countLabel)
    narrow.frame = NSRect(x: 6, y: 133, width: 308, height: 24)
    narrow.state = .off
    narrow.isEnabled = canNarrow
    narrow.target = self
    narrow.action = #selector(toggleContext)
    narrow.toolTip =
      canNarrow
      ? T("仅当原框紧贴完整图案时使用。原图边缘不再收窄。")
      : T("自动原框或超过 64 处的候选不能整组收窄。")
    addSubview(narrow)
    inspect.frame = NSRect(x: 318, y: 130, width: 86, height: 30)
    inspect.target = self
    inspect.action = #selector(toggleReference)
    inspect.isHidden = true
    inspect.toolTip = T("切换原框与当前候选。若有露边，取消收窄或重新拖框。")
    addSubview(inspect)
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 164, width: 416, height: height - 164))
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    let grid = FlippedList(
      frame: NSRect(x: 0, y: 0, width: 396, height: ((candidates.count + 3) / 4) * 100))
    let image = source
    for (index, b) in candidates.enumerated() {
      let isExact = exact.contains(b)
      let conflict = keep.contains { $0.rect.intersects(b.rect) }
      let edge = b.y0 == 0 || b.y1 == raster.height
      let kind = conflict ? T("必留") : isExact ? T("相同") : edge ? T("边缘") : T("相似")
      let button = NSButton(
        checkboxWithTitle: "\(index+1) · \(kind)", target: self, action: #selector(checked(_:)))
      button.tag = index
      button.font = .systemFont(ofSize: 12)
      let x = (index % 4) * 99
      let y = (index / 4) * 100
      button.frame = NSRect(x: x + 3, y: y + 70, width: 94, height: 23)
      button.state = isExact && !conflict && candidates.count <= limit ? .on : .off
      button.isEnabled = !conflict
      button.setAccessibilityLabel((AppLanguage.isEnglish ? "Item \(index+1), \(kind), \(b.y0) px from top" : "第 \(index+1) 处，\(kind)，距图首 \(b.y0) 像素"))
      let thumb = Thumb(frame: NSRect(x: x + 7, y: y, width: 84, height: 68))
      thumb.isBordered = false
      thumb.imagePosition = .imageOnly
      thumb.imageScaling = .scaleProportionallyUpOrDown
      thumb.target = self
      thumb.action = #selector(toggleImage(_:))
      thumb.picker = self
      thumb.tag = index
      thumb.isEnabled = !conflict
      thumb.toolTip = conflict ? T("与必留区相交，请单独检查") : (AppLanguage.isEnglish ? "Item \(index+1) · Click to toggle" : "第 \(index+1) 处 · 点击切换")
      thumb.setAccessibilityLabel(thumb.toolTip)
      if let crop = image.cropping(to: b.rect) {
        thumb.image = NSImage(cgImage: crop, size: b.rect.size)
      } else {
        thumb.isEnabled = false
        button.state = .off
        button.isEnabled = false
      }
      grid.addSubview(thumb)
      grid.addSubview(button)
      choices.append(button)
    }
    scroll.documentView = grid
    addSubview(scroll)
    compare(0)
    changed()
  }
  final class FlippedList: NSView { override var isFlipped: Bool { true } }
  @objc func checked(_ sender: NSButton) {
    compare(sender.tag)
    if selected.count > limit {
      sender.state = .off
      NSSound.beep()
    }
    changed()
  }
  @objc func toggleImage(_ sender: NSButton) {
    compare(sender.tag)
    let c = choices[sender.tag]
    guard c.isEnabled else { return }
    guard c.state == .on || selected.count < limit else {
      NSSound.beep()
      return
    }
    c.state = c.state == .on ? .off : .on
    changed()
  }
  @objc func toggleAll(_ sender: NSButton) {
    var remaining = sender.tag == 0 ? limit : 0
    for c in choices where c.isEnabled {
      c.state = remaining > 0 ? .on : .off
      if remaining > 0 { remaining -= 1 }
    }
    changed()
  }
  @objc func changed() {
    countLabel.stringValue = (AppLanguage.isEnglish ? "\(selected.count) / \(choices.count) selected" : "选中 \(selected.count) / \(choices.count) 处")
  }
  func choose() -> [Box] {
    let prompt = NSAlert()
    prompt.messageText = T("核对同列图案")
    let initial = choices.count > limit ? (AppLanguage.isEnglish ? "Select up to \(limit) at a time. Search again for more." : "候选较多，本次最多选 \(limit) 处。可再次查找。") : T("只预选像素相同的图案。")
    prompt.informativeText = initial + T("移到缩略图比对，点击勾选。同色图标也可能是按钮。先停止共享再看周边原文。收窄前请点「看原框」。必留项不能勾选。仍须逐屏查漏。")
    prompt.accessoryView = self
    prompt.addButton(withTitle: T("取消"))
    prompt.addButton(withTitle: T("补遮选中项"))
    return prompt.runModal() == .alertSecondButtonReturn ? selected : []
  }
}

extension Desk {
  func repeatButton(_ frame: CGRect) {
    button(
      frame, "同列补遮", "", .outline,
      board.selection != nil && !board.marking && !board.locked && !board.plan.reveal
    ) { d in
      d.pickRepeats { $0.choose() }
    }.toolTip = T("贴着头像拖框，核对同列相同和相似图案。仅限结束共享后使用。")
  }

  func pickRepeats(_ choose: (RepeatPicker) -> [Box]) {
    guard longView, let doc, review == nil, !busy, !board.plan.reveal,
      board.drawing == nil, !board.marking, let selected = board.selection
    else { return }
    let page = index
    var p = plans[page]
    do {
      let raster = doc.pages[page].raster
      var search = p
      search.keep = []
      let exact = (try? raster.repetitions(of: selected, plan: search)) ?? []
      let similar: [Box]
      do { similar = try raster.similarPatterns(to: selected, plan: p) } catch {
        if exact.isEmpty { throw error }
        // A low-detail exact match is still useful. Other failures (budget,
        // candidate limit) must be visible instead of silently truncating.
        guard case PatternSearch.lowDetail = error else { throw error }
        similar = []
      }
      let additional = similar.filter { b in
        !exact.contains { abs($0.y0 - b.y0) <= 4 && abs($0.x0 - b.x0) <= 4 }
      }
      let candidates = (exact + additional).sorted { $0.y0 < $1.y0 }
      guard !candidates.isEmpty else {
        throw Issue("没有找到更多相同或相似的图案。请逐屏检查，大小变化、错列或严重压缩可能漏掉。")
      }
      guard candidates.count <= 512 else { throw Issue("超过 512 处候选，请分段处理。") }
      let original =
        repair.flatMap { jobs.receipt?.items[$0.slot].edit?.original[page].boxes } ?? []
      guard p.boxes.count < 512 else { throw Issue("本页已有 512 个框，无法再添加。") }
      let canNarrow = !original.contains(selected) && candidates.count <= 64
      let picker = RepeatPicker(
        raster: raster, anchor: selected, candidates: candidates,
        exact: exact, keep: p.keep, canNarrow: canNarrow, remaining: 512 - p.boxes.count)
      let matches = choose(picker)
      guard !matches.isEmpty, self.doc != nil, index == page, plans.indices.contains(page),
        plans[page] == p, !busy, review == nil, board.selection == selected,
        matches == picker.selected
      else { return }
      guard matches.count <= 64, p.boxes.count + matches.count <= 512 else {
        throw Issue("本页最多 512 个框，请少选一些。")
      }
      let first = p.boxes.count
      if picker.narrowMargin && canNarrow {
        guard let i = board.selected, p.boxes.indices.contains(i), p.boxes[i] == selected else {
          return
        }
        p.boxes[i] = raster.reducedPatternMargin(selected)
        p.boxes += matches.map(raster.reducedPatternMargin)
      } else {
        p.boxes += matches
      }
      guard p.conflict(raster.size) == nil else { throw Issue("请先处理必留区冲突。") }
      board.outlines = false
      board.redrawIndex = nil
      board.trim = nil
      modify(p)
      board.selected = first
      fitLong()
      let r = matches[0].rect
      centerCanvas(CGPoint(x: r.midX, y: r.midY))
      message =
        candidates.count > 64
        ? (AppLanguage.isEnglish ? "\(matches.count) masked · More matches" : "已补遮 \(matches.count) 处 · 还有候选")
        : picker.narrowMargin ? T("已收窄留边 · Tab 逐框检查") : (AppLanguage.isEnglish ? "\(matches.count) masked · Tab to inspect" : "补遮 \(matches.count) 处 · Tab 逐框检查")
      refresh()
    } catch { problem(error) }
  }
}

enum PatternSearch: LocalizedError {
  case lowDetail
  var errorDescription: String? { T("图案细节不足。请框住完整头像，或逐处手动补遮。") }
}
// Suggestions only. A compressed duplicate is not identity evidence.
// Search the selected column with 3 px horizontal tolerance, then compare
// all pixels of the interior. Do not compare neighbouring chat text.
extension Raster {
  // Explicit opt-in for tightly spaced messages. Preserve clipped margins
  // at the raster edges, including partial-avatar candidates.
  func reducedPatternMargin(_ b: Box) -> Box {
    let d = Box.padding - 8
    guard b.x1 - b.x0 > d * 2, b.y1 - b.y0 > d * 2 else { return b }
    return Box(
      x0: b.x0 > 0 ? b.x0 + d : 0, y0: b.y0 > 0 ? b.y0 + d : 0,
      x1: b.x1 < width ? b.x1 - d : width, y1: b.y1 < height ? b.y1 - d : height)
  }

  func similarPatterns(to box: Box, plan: Plan) throws -> [Box] {
    do { return try patternMatches(box, plan: plan) }
    catch PatternSearch.lowDetail {
      // A low-detail square may still have four high-contrast sides.
      // Borrow a narrow rim for comparison only; return the original
      // margin. Never recalculate exact matches from an enlarged patch.
      guard let rim = comparisonRim(box) else { throw PatternSearch.lowDetail }
      let outer = Box(x0: box.x0-rim, y0: box.y0-rim, x1: box.x1+rim, y1: box.y1+rim)
      return try patternMatches(outer, plan: plan, bordered: true).compactMap { b in
        let inner = Box(x0: b.x0 > 0 ? b.x0+rim : 0, y0: b.y0 > 0 ? b.y0+rim : 0,
          x1: b.x1 < width ? b.x1-rim : width, y1: b.y1 < height ? b.y1-rim : height)
        return plan.boxes.contains { $0.rect.contains(inner.rect) } ? nil : inner
      }
    }
  }

  // Called only after patternPass has validated this selection and raster.
  // Refuse blank canvases, separator bars and unbounded colour fields.
  private func comparisonRim(_ b: Box) -> Int? {
    let x = b.x0 + Box.padding, y = b.y0 + Box.padding
    let w = b.x1 - b.x0 - 2 * Box.padding
    let h = b.y1 - b.y0 - 2 * Box.padding
    let rim = min(10, b.x0, b.y0, width-b.x1, height-b.y1)
    guard rim >= 4, max(w,h) <= 140, min(w,h) * 5 >= max(w,h) * 4 else { return nil }
    func contrast(_ ax: Int, _ ay: Int, _ bx: Int, _ by: Int) -> Bool {
      let a = (ay * width + ax) * 3
      let b = (by * width + bx) * 3
      var sum = 0
      for i in 0..<3 { sum += abs(Int(rgb[a+i]) - Int(rgb[b+i])) }
      return sum >= 105
    }
    var sides = [0,0,0,0]
    for i in 1...5 {
      let u = x + w*i/6, v = y + h*i/6
      if contrast(u,y+7,u,y-rim) { sides[0] += 1 }
      if contrast(u,y+h-8,u,y+h+rim-1) { sides[1] += 1 }
      if contrast(x+7,v,x-rim,v) { sides[2] += 1 }
      if contrast(x+w-8,v,x+w+rim-1,v) { sides[3] += 1 }
    }
    return sides.allSatisfy { $0 >= 4 } ? rim : nil
  }

  private func patternMatches(_ box: Box, plan: Plan, bordered: Bool = false) throws -> [Box] {
    var found = try patternPass(box, plan: plan, delta: 0, bordered: bordered)
    let w = box.x1 - box.x0 - 2 * Box.padding
    let h = box.y1 - box.y0 - 2 * Box.padding
    // A chat stitcher can round a nominally identical icon by one or two
    // pixels. Restrict resampling to near-square, moderately sized icons.
    guard max(w, h) <= 160 && min(w, h) * 5 >= max(w, h) * 4 else { return found }
    for delta in [1, -1, 2, -2] where min(w, h) + delta >= 24 {
      let alternatives: [Box]
      do { alternatives = try patternPass(box, plan: plan, delta: delta, bordered: bordered) } catch PatternSearch
        .lowDetail
      { continue }
      for b in alternatives {
        guard !found.contains(where: { abs($0.rect.midY - b.rect.midY) < CGFloat(h) / 2 }),
          !plan.boxes.contains(where: { $0.rect.contains(b.rect.insetBy(dx: 4, dy: 4)) })
        else { continue }
        found.append(b)
        guard found.count <= 512 else { throw Issue("超过 512 处候选，请分段处理。") }
      }
    }
    return found.sorted { $0.y0 < $1.y0 }
  }

  private func patternPass(_ box: Box, plan: Plan, delta: Int, bordered: Bool) throws -> [Box] {
    let pad = Box.padding
    let x = box.x0 + pad
    let y = box.y0 + pad
    let sw = box.x1 - box.x0 - 2 * pad
    let sh = box.y1 - box.y0 - 2 * pad
    let w = sw + delta
    let h = sh + delta
    guard !plan.reveal, !plan.omit, box.x0 >= 0, box.y0 >= 0,
      box.x1 <= width, box.y1 <= height, isLong, (24...256).contains(w),
      (24...256).contains(h), rgb.count == width * height * 3
    else {
      throw Issue("请贴着头像拖框。去掉四周余量后，宽高各需 24 到 256 像素。")
    }
    return try rgb.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> [Box] in
      let src = bytes.bindMemory(to: UInt8.self)
      let pitch = 3 * width
      let start = y * pitch + x * 3
      // Interpolate the reference only. No copy of the long raster is made.
      var template = [UInt8]()
      if delta != 0 {
        template.reserveCapacity(w * h * 3)
        for j in 0..<h {
          let v = max(0, min(Double(sh - 1), (Double(j) + 0.5) * Double(sh) / Double(h) - 0.5))
          let fy = v - Double(Int(v))
          for i in 0..<w {
            let u = max(0, min(Double(sw - 1), (Double(i) + 0.5) * Double(sw) / Double(w) - 0.5))
            let fx = u - Double(Int(u))
            let base = start + Int(v) * pitch
            for c in 0...2 {
              func blend(_ base: Int) -> Double {
                Double(src[base + Int(u) * 3 + c]) * (1 - fx) + Double(
                  src[base + min(sw - 1, Int(u) + 1) * 3 + c]) * fx
              }
              let next = Int(v) + 1 < sh ? base + pitch : base
              template.append(
                UInt8(clamping: Int((blend(base) * (1 - fy) + blend(next) * fy).rounded())))
            }
          }
        }
      }
      func value(_ k: Int) -> Int {
        if delta == 0 { return Int(src[k]) }
        let r = k - start
        return Int(template[(r / pitch) * w * 3 + r % pitch])
      }
      // Probe a 10 × 10 grid in order of contrast with the background.
      var probes = [Int]()
      for j in 0..<10 {
        for i in 0..<10 {
          probes.append(start + (h * (2 * j + 1) / 20) * pitch + (w * (2 * i + 1) / 20) * 3)
        }
      }
      func distance(_ a: Int, _ b: Int) -> Int {
        abs(value(a) - Int(src[b])) + abs(value(a + 1) - Int(src[b + 1]))
          + abs(value(a + 2) - Int(src[b + 2]))
      }
      let ref = probes[0]
      probes.sort { distance($0, ref) > distance($1, ref) }
      guard distance(probes[10], ref) > 64 else {
        throw PatternSearch.lowDetail
      }
      // Exclude clipped edges separately. A partial crop must not match
      // solely on uniform padding, even when the other half has detail.
      func textured(_ points: [Int]) -> Bool {
        guard let first = points.first else { return false }
        return points.filter { distance($0, first) > 64 }.count >= max(6, points.count / 10)
      }
      // A wide, smooth photograph can pass hundreds of neighbouring offsets.
      // Find distinct local minima on a sparse grid before spending the
      // bounded full-pixel budget. Keep all matching pixels on the original.
      func sample(_ offset: Int, limit: Int) -> Int? {
        var cost = 0
        for (i, k) in probes.enumerated() {
          cost += distance(k, k + offset)
          if cost > min(limit, 560 + 72 * i) { return nil }
        }
        // The coarse grid can give several perfect scores on a flat
        // patch. Rank those offsets with two full centre lines so the
        // first offset in the scan does not win by accident.
        if bordered {
          var cross = 0
          for j in 0..<h {
            let k = start + j * pitch + (w / 2) * 3
            cross += distance(k, k + offset)
          }
          for i in 0..<w {
            let k = start + (h / 2) * pitch + i * 3
            cross += distance(k, k + offset)
          }
          cost += cross * 12 / (w + h)
          if cost > limit { return nil }
        }
        return cost
      }
      var peaks = [(top: Int, dx: Int, cost: Int)]()
      for top in 0...(height - h) where abs(top - y) >= h {
        var minimum = 6401
        var shift = 0
        for dx in -3...3 where x + dx >= 0 && x + dx + w <= width {
          if let score = sample((top - y) * pitch + dx * 3, limit: minimum - 1) {
            minimum = score
            shift = dx
          }
        }
        guard minimum <= 6400 else { continue }
        if let last = peaks.last, top - last.top < max(4, h / 3) {
          if minimum < last.cost { peaks[peaks.count - 1] = (top, shift, minimum) }
        } else {
          peaks.append((top, shift, minimum))
        }
      }
      var remaining = 12_000_000
      func score(_ offset: Int, rows: Range<Int>) throws -> Int? {
        let limit = 50 * w * rows.count
        var diff = 0
        var outliers = 0
        for j in rows {
          remaining -= w
          guard remaining >= 0 else { throw Issue("图案过于重复，请缩小范围后重试。") }
          let base = start + j * pitch
          for k in stride(from: base, to: base + w * 3, by: 3) {
            let d = distance(k, k + offset)
            diff += d
            if d > 150 { outliers += 1 }
          }
          if diff > limit || outliers * 100 > 4 * w * rows.count { return nil }
        }
        // A small badge may have negligible whole-image error. Test mean
        // signed colour shifts in local tiles as well. JPEG ringing tends
        // to cancel here, whereas a new solid badge does not.
        let side = max(4, min(w, h) / 10)
        for sy in stride(from: rows.lowerBound, through: rows.upperBound - side, by: side) {
          for sx in stride(from: 0, through: w - side, by: side) {
            var r = 0
            var g = 0
            var b = 0
            for j in sy..<(sy + side) {
              let base = start + j * pitch + sx * 3
              for k in stride(from: base, to: base + side * 3, by: 3) {
                r += value(k) - Int(src[k + offset])
                g += value(k + 1) - Int(src[k + offset + 1])
                b += value(k + 2) - Int(src[k + offset + 2])
              }
            }
            if abs(r) + abs(g) + abs(b) > 135 * side * side { return nil }
          }
        }
        return diff
      }
      var best = [(Box, Int)]()
      for (top, dx, _) in peaks {
        let tx = x + dx
        guard let cost = try score((top - y) * pitch + dx * 3, rows: 0..<h) else { continue }
        let b = Box(
          x0: max(0, tx - pad), y0: max(0, top - pad),
          x1: min(width, tx + w + pad), y1: min(height, top + h + pad))
        if let last = best.last, b.y0 - last.0.y0 < h / 2 {
          if cost < last.1 { best[best.count - 1] = (b, cost) }
        } else {
          best.append((b, cost))
        }
      }
      // A scrolling capture can cut the first or last icon. Verify only
      // visible rows. Never compare out of bounds, or climb from a small
      // fragment to an automatic match. Both edges always require opt-in.
      for upper in [true, false] where delta == 0 {
        guard (upper ? y : height - y - h) >= h,
          !best.contains(where: { upper ? $0.0.y0 < h / 2 : $0.0.y1 > height - h / 2 })
        else { continue }
        var candidate: (cost: Int, top: Int, dx: Int, rows: Range<Int>)?
        for hidden in 1...max(1, h * 2 / 5) {
          let top = upper ? -hidden : height - h + hidden
          let rows = upper ? hidden..<h : 0..<(h - hidden)
          let points = probes.filter { rows.contains(($0 - start) / pitch) }
          guard textured(points) else { continue }
          for dx in -3...3 where x + dx >= 0 && x + dx + w <= width {
            let offset = (top - y) * pitch + dx * 3
            let cost = points.reduce(0) { $0 + distance($1, $1 + offset) } * 100 / points.count
            if cost < (candidate?.cost ?? 5600) {
              candidate = (cost, top, dx, rows)
            }
          }
        }
        if let c = candidate,
          let cost = try score((c.top - y) * pitch + c.dx * 3, rows: c.rows)
        {
          let b = Box(
            x0: max(0, x + c.dx - pad), y0: max(0, c.top - pad),
            x1: min(width, x + c.dx + w + pad), y1: min(height, c.top + h + pad))
          best.append((b, cost))
        }
      }
      let found = best.map { $0.0 }.sorted { $0.y0 < $1.y0 }.filter { b in
        !plan.boxes.contains { $0.rect.contains(b.rect) }
      }
      guard found.count <= 512 else { throw Issue("超过 512 处候选，请分段处理。") }
      return found
    }
  }
}
