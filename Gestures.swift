import AppKit

extension Desk {
  func appendBox(_ box: Box) {
    guard !busy, review == nil, plans.indices.contains(index), !plans[index].omit else { return }
    var p = plans[index]
    if board.marking {
      guard p.keep.count < 32 else {
        _ = alert(T("本页必留区已满"), T("最多可标记 32 处。"))
        return
      }
      p.keep.append(box)
    } else {
      guard p.boxes.count < 512 else {
        _ = alert(T("本页选区已满"), T("最多可添加 512 个选区。"))
        return
      }
      p.boxes.append(box)
    }
    modify(p)
    board.selected = board.items.count - 1
    needsDisplay = true
  }
  func replaceBox(_ i: Int, _ box: Box) {
    guard !busy, review == nil, plans.indices.contains(index), !plans[index].omit,
      board.items.indices.contains(i)
    else { return }
    var p = plans[index]
    if board.marking { p.keep[i] = box } else { p.boxes[i] = box }
    modify(p)
    board.selected = i
    needsDisplay = true
  }
  func removeBox(_ p: CGPoint) {
    guard let i = board.items.lastIndex(where: { $0.rect.contains(p) }) else { return }
    remove(i)
  }
  func remove(_ i: Int) {
    guard !busy, review == nil, plans.indices.contains(index), !plans[index].omit,
      board.items.indices.contains(i)
    else { return }
    var p = plans[index]
    if board.marking { p.keep.remove(at: i) } else { p.boxes.remove(at: i) }
    modify(p)
    if repair != nil && !board.items.isEmpty {
      board.selected = min(i, board.items.count - 1)
      if let b = board.selection { board.scrollToVisible(board.project(b.rect)) }
    }
  }
  func togglePin() {
    guard !busy, review == nil, plans.indices.contains(index), !plans[index].omit else { return }
    board.redrawIndex = nil
    board.marking.toggle()
    message = ""
    refresh()
    window?.makeFirstResponder(board)
  }
  func selectNext(_ step: Int) {
    guard !board.locked, !board.plan.omit, !board.items.isEmpty else { return }
    let n = board.items.count
    let next = ((board.selected ?? (step > 0 ? -1 : 0)) + step + n) % n
    board.selected = next
    if repair != nil { refresh() }
    board.scrollToVisible(board.project(board.items[next].rect).insetBy(dx: -24, dy: -24))
    needsDisplay = true
    window?.makeFirstResponder(board)
  }
  func command(_ e: NSEvent) -> Bool {
    guard doc != nil, !busy, !e.modifierFlags.contains(.command),
      !e.modifierFlags.contains(.control)
    else { return false }
    // J/K navigate without altering a mask or accepting a warning. Keep
    // redraw and trim gestures intact, and never consume a modified key.
    if longView || !smallRows.isEmpty, repair != nil, board.drawing == nil, !board.marking,
      board.trim == nil, board.redrawIndex == nil,
      !e.modifierFlags.contains(.option),
      let key = e.charactersIgnoringModifiers?.lowercased(), key == "j" || key == "k" {
      let back = key == "k"
      if !reviewTargets.isEmpty {
        if !e.isARepeat { nextReviewTarget(back: back) }
        return true
      }
      if !smallRows.isEmpty {
        if !e.isARepeat { nextSmallRow(back: back) }
        return true
      }
    }
    if longView && board.drawing == nil {
      switch e.keyCode {
      case 116: stepLong(-1); return true
      case 121: stepLong(1); return true
      case 115: stepLong(-1, edge: true); return true
      case 119: stepLong(1, edge: true); return true
      default: break
      }
    }
    if e.keyCode == 53 {
      if review != nil {
        edit()
      } else if board.drawing != nil {
        board.cancelDrag()
        board.trim = nil
        board.redrawIndex = nil
        refresh()
      } else if board.trim != nil || board.redrawIndex != nil {
        board.trim = nil
        board.redrawIndex = nil
        refresh()
      } else if board.outlines {
        board.outlines = false
        refresh()
      } else if board.selected != nil {
        board.selected = nil
        needsDisplay = true
      } else if board.marking {
        togglePin()
      } else if focusMode {
        toggleFocus()
      }
      return true
    }
    guard review == nil, board.drawing == nil else { return false }
    if repair != nil && e.modifierFlags.intersection([.option, .command, .control]).isEmpty {
      switch e.charactersIgnoringModifiers?.lowercased() {
      case "r": if !e.isARepeat { redrawSelected() }; return true
      case "v": if !e.isARepeat { toggleOutlines() }; return true
      default: break
      }
    }
    if e.keyCode == 48 && !board.items.isEmpty {
      selectNext(e.modifierFlags.contains(.shift) ? -1 : 1)
      return true
    }
    if [51, 117].contains(e.keyCode), let i = board.selected {
      remove(i)
      return true
    }
    if let i = board.selected, let box = board.selection, (123...126).contains(e.keyCode) {
      let offset = e.modifierFlags.contains(.shift) ? 10 : 1
      let dx = e.keyCode == 123 ? -offset : e.keyCode == 124 ? offset : 0
      let dy = e.keyCode == 125 ? offset : e.keyCode == 126 ? -offset : 0
      replaceBox(i, Artboard.Grip.center.apply(box, dx, dy, board.pixels))
      if let b = board.selection {
        board.scrollToVisible(board.project(b.rect).insetBy(dx: -10, dy: -10))
      }
      return true
    }
    if e.keyCode == 123 || e.keyCode == 124 {
      move(index + (e.keyCode == 123 ? -1 : 1))
      return true
    }
    return false
  }
  func toggleFocus() {
    guard doc != nil, !busy, review == nil else { return }
    focusMode.toggle()
    refresh()
    window?.makeFirstResponder(board)
  }
  func zoomBy(_ factor: CGFloat, anchor: CGPoint? = nil) {
    guard !busy, doc != nil, board.drawing == nil else { return }
    let visible = scroll.contentView.bounds
    let loc = anchor ?? CGPoint(x: visible.midX, y: visible.midY)
    let center = board.point(loc)
    board.zoom = factor == 0 ? 1 : max(1, min(zoomLimit, board.zoom * factor))
    board.fit(scroll.contentSize)
    for b in subviews.compactMap({ $0 as? Action }) {
      if b.title == T("缩放比例") {
        b.displayTitle = "\(board.percentage)%"
        b.needsDisplay = true
      }
      if b.icon == "minus" { b.isEnabled = board.zoom > 1 }
      if b.icon == "plus" { b.isEnabled = board.zoom < zoomLimit }
    }
    let p = board.project(CGRect(origin: center, size: .zero))
    scrollCanvas(x: p.minX - loc.x + visible.minX, y: p.minY - loc.y + visible.minY)
    needsDisplay = true
  }
}

extension Desk {
  var longView: Bool {
    guard let doc, doc.pages.indices.contains(index) else { return false }
    return doc.pages[index].raster.isLong
  }

  // Show a readable strip without resizing the exported raster. The position
  // indicator describes the viewport, never the amount "verified" by a person.
  var widthZoom: CGFloat {
    let w = max(1, scroll.contentSize.width - 64)
    let h = max(1, scroll.contentSize.height - 64)
    let scale = min(w / board.pixels.width, h / board.pixels.height)
    return max(1, min(2, w / board.pixels.width) / scale)
  }
  var zoomLimit: CGFloat { longView ? max(32, widthZoom * 1.5) : 32 }

  @objc func longPositionChanged(_ notice: Notification) {
    if longView { setNeedsDisplay(CGRect(x: 0, y: height - 65, width: split, height: 65)) }
  }

  func scrollCanvas(x: CGFloat, y: CGFloat) {
    let clip = scroll.contentView
    clip.scroll(to: NSPoint(x: max(0, min(x, board.bounds.width - clip.bounds.width)),
      y: max(0, min(y, board.bounds.height - clip.bounds.height))))
    scroll.reflectScrolledClipView(clip)
  }

  func fitLong(top: Bool = false) {
    guard longView, !busy, board.drawing == nil else { return }
    zoomBy(widthZoom / board.zoom)
    let v = scroll.contentView
    v.scroll(to: NSPoint(x: 0, y: top ? 0 : v.bounds.minY))
    scroll.reflectScrolledClipView(v)
  }

  func stepLong(_ direction: Int, edge: Bool = false) {
    guard longView, !busy, board.drawing == nil else { return }
    if board.zoom == 1 { fitLong(top: true) }
    let v = scroll.contentView
    let last = max(0, board.bounds.height - v.bounds.height)
    let y = edge ? (direction < 0 ? 0 : last) :
      min(last, max(0, v.bounds.minY + CGFloat(direction) * floor(v.bounds.height * 0.8)))
    v.scroll(to: NSPoint(x: v.bounds.minX, y: y))
    scroll.reflectScrolledClipView(v)
    window?.makeFirstResponder(board)
  }

  func targetIndex(previous: Int?, count: Int, back: Bool) -> Int {
    guard let previous else { return back ? count-1 : 0 }
    return (previous + (back ? count-1 : 1)) % count
  }

  var reviewTargets: [CGRect] {
    guard longView, review != nil else { return [] }
    if !residue.isEmpty { return residue.map { $0.box.rect } }
    let areas = accepted ? [] : board.extra
    return areas.sorted { a, b in a.minY == b.minY ? a.minX < b.minX : a.minY < b.minY }
  }
  func nextReviewTarget(back: Bool = false) {
    let targets = reviewTargets
    guard !busy, !targets.isEmpty else { return }
    let n = targetIndex(previous: nextArea == 0 ? nil : nextArea-1,
      count: targets.count, back: back)
    let r = targets[n]
    nextArea = n + 1
    board.currentWarning = residue.indices.contains(n) ? residue[n].box : nil
    fitLong()
    if longSenderRepair && !residue.isEmpty {
      // Leave context around narrow sender hits. A full line should never
      // be magnified past the viewport or mistaken for an accepted mask.
      let box = board.project(r)
      let view = scroll.contentSize
      let factor = min(2, view.width * 0.8 / max(1, box.width),
        view.height * 0.7 / max(1, box.height))
      if factor > 1 { zoomBy(factor) }
    }
    centerCanvas(CGPoint(x: r.midX, y: r.midY))
    if !residue.isEmpty { refresh() }
    message = (residue.isEmpty ? T("新增公开 ") : T("复扫疑点 ")) + "\(n+1) / \(targets.count)"
    needsDisplay = true
  }
}
