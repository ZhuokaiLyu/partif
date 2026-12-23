import AppKit

@main struct RepairTests {
  static func main() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    func url(_ name: String) -> URL { dir.appendingPathComponent(name) }
    func verify(_ p: Bool, _ s: String) {
      guard p else {
        print("FAIL", s)
        exit(1)
      }
      print("PASS", s)
    }
    let nameBox = Box(x0: 70, y0: 65, x1: 150, y1: 90)
    let underneath = Box(x0: 88, y0: 98, x1: 163, y1: 109)
    let nextColumn = Box(x0: 150, y0: 98, x1: 192, y1: 109)
    let separate = Box(x0: 74, y0: 133, x1: 141, y1: 147)
    let rows = [underneath, nextColumn, separate]
    let queue = SmallRowOrder(rows, boxes: [nameBox])
    verify(queue.firstCount == 2 && queue.rows == [nextColumn, separate, underneath]
      && SmallRowOrder(rows, boxes: []).rows == rows, "small rows preserve all hints and column order")
    let only = SmallRowOrder([underneath], boxes: [nameBox])
    verify(only.firstCount == 0 && only.rows == [underneath],
      "a lone line under a mask remains reachable")
    // Fixed projection for exact edge assertions independent of screen scale.
    let scratch = Artboard()
    scratch.pixels = CGSize(width: 360, height: 260)
    scratch.display = CGRect(origin: .zero, size: scratch.pixels)
    let pt = CGPoint(x: 120, y: 90)
    let pt2 = CGPoint(x: 40, y: 40)
    scratch.start(pt, close: true)
    scratch.drag(pt2)
    verify(scratch.tentative == Box(x0:16,y0:16,x1:144,y1:114), "precision requires task opt-in")
    scratch.cancelDrag()
    scratch.allowsCloseText = true
    scratch.start(pt, close: true)
    scratch.drag(pt2)
    verify(scratch.tentative == Box(x0:36,y0:36,x1:124,y1:94), "reverse drag narrow extent")
    scratch.cancelDrag()
    scratch.start(pt)
    scratch.drag(.zero)
    verify(scratch.tentative == Box(x0:0,y0:0,x1:144,y1:114), "cancel clears narrow margin")
    scratch.marking = true
    scratch.start(pt, close:true)
    scratch.drag(pt2)
    verify(scratch.tentative == Box(x0:40,y0:40,x1:120,y1:90), "no margin applied to keep area")
    scratch.cancelDrag()
    let q = try Brief.parse("遮住引用昵称")
    let q2 = try Brief.resolve("再遮住引用昵称",previous:Brief.parse("遮住邮箱"))
    let q3 = try Brief.parse("用海蓝雾墨遮住姓名和引用昵称")
    let q4 = try Brief.parse(q3.command)
    verify(q.targets == [.quote] && q2.targets == [.mail,.quote] && q3.command == q4.command
      && !Brief.styleSyntax(q.request).contains("用") && Brief.styleSyntax(q3.command).contains("用"),
      "quote scope, style and revision round trip")
    let frame = NSRect(x: 0, y: 0, width: 1060, height: 708)
    let window = NSWindow(
      contentRect: frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    let root = Desk(frame: frame)
    window.contentView = root
    window.appearance = NSAppearance(named: .aqua)
    func shot(_ name: String) throws {
      root.layoutSubtreeIfNeeded()
      root.displayIfNeeded()
      let buttons = root.subviews.filter {
        $0 is Action || $0 is NSPopUpButton || $0 === root.jobs.field
      }
      for (i, item) in buttons.enumerated() {
        guard root.bounds.contains(item.frame),
          buttons.prefix(i).allSatisfy({ !$0.frame.intersects(item.frame) })
        else {
          throw Issue(
            "Overlapping or clipped control in " + name + " " + String(describing: item.frame))
        }
      }
      if root.doc != nil && root.scroll.frame.intersects(root.tray) {
        throw Issue("Zoom controls cover the document in " + name)
      }
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(root.width), pixelsHigh: Int(root.height),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
      root.cacheDisplay(in: root.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(to: url(name + ".png"))
    }
    func click(_ title: String) {
      let action = root.subviews.compactMap { $0 as? Action }.first { $0.title == title }!
      verify(action.isEnabled, "button " + title)
      action.clicked()
    }
    func settle() {
      let deadline = Date().addingTimeInterval(40)
      while root.busy && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.03))
      }
      verify(!root.busy, "local job returned")
    }
    func run(_ files: [String], _ request: String) {
      root.stage(files.map(url))
      root.jobs.field.stringValue = request
      root.taskChanged()
      root.executeTask()
      settle()
      print("items", root.jobs.receipt?.items.map { ($0.code, $0.masks, $0.edit?.original.first?.boxes ?? []) } ?? [])
    }
    func drag(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
      let r = root.board.project(CGRect(x:x,y:y,width:w,height:h))
      root.board.start(CGPoint(x:r.minX,y:r.minY))
      root.board.end(CGPoint(x:r.maxX,y:r.maxY))
    }
    let j = root.jobs, b = root.board
    root.agentMode = false
    for (name, button, count) in [
      ("repeat0", "找账单三项", 3), ("a", "找错误码", 1),
      ("duplicate", "找账单三项", 0), ("c", "找错误码", 0)
    ] {
      root.install(try Source.load(url(name + ".png")), "仅公开所需信息 · 虚构示例")
      root.mode(true)
      if name == "repeat0" { try shot("find-fields") }
      click(button)
      settle()
      verify(root.plans[0].boxes.count == count && root.plans[0].reveal && root.review == nil,
        "isolated fields \(name) expected \(count): \(root.message)")
      if count > 0 {
        verify(!root.canSuggestFields, "never replace existing selections")
        root.begin()
        try shot("disclose-" + name)
        var check = root.review!
        try check.confirm(shareWhole:false)!.write(to:url("suggested-" + name + ".png"))
        root.edit()
        let suggested = root.plans[0]
        verify(suggested.keep == suggested.boxes && !suggested.keep.isEmpty, "pin every verified field")
        root.remove(0)
        root.begin()
        verify(root.review == nil && root.conflictPage == 0 && root.board.marking, "lost field blocks delivery")
        root.togglePin()
        root.undo()
        root.appendBox(Box(x0:55,y0:332,x1:210,y1:380))
        root.begin()
        verify(!root.canConfirm && !root.board.extra.isEmpty && root.prior == nil,
          "first export still needs permission for additional disclosure")
        if name == "repeat0" { try shot("disclosure-warning") }
        root.restoreProtection()
        root.begin()
        verify(root.board.extra.isEmpty && root.canConfirm && root.review!.preview.rgb == check.preview.rgb,
          "restore produces the same permitted pixels")
        root.edit()
        root.undo()
        root.undo()
        root.undo()
        verify(root.canSuggestFields, "field suggestion is one edit")
        root.modify(suggested)
        var empty = suggested
        empty.boxes = []
        root.modify(empty)
        root.mode(false)
        verify(!root.plans[0].reveal && root.plans[0].initialDisclosure == suggested.boxes,
          "switching modes after clearing masks retains original public boundary")
        root.appendBox(Box(x0:44,y0:400,x1:360,y1:441))
        root.begin()
        verify(root.review != nil && !root.board.extra.isEmpty && !root.canConfirm,
          "wider ordinary mask mode needs explicit permission before export")
        root.edit()
      } else {
        verify(!root.canProceed && root.canSuggestFields, "no fallthrough to full disclosure")
        if name == "duplicate" {
          verify(root.message == "账单未初选", "manual bill fallback explains three selections")
          try shot("manual-fallback")
          for box in [Box(x0:40,y0:16,x1:442,y1:86), Box(x0:564,y0:210,x1:883,y1:282),
                      Box(x0:564,y0:295,x1:902,y1:372)] {
            root.appendBox(box)
          }
          click("逐框检查")
          verify(root.canConfirm && root.plans[0].initialDisclosure.isEmpty,
            "manual selections ready for final check")
          var prompted = false
          let allowed = root.confirmLimitedCopy(copy:false) { alert in
            prompted = true
            verify(alert.accessoryView?.subviews.count == 3 && alert.buttons.first?.title == "返回检查",
              "all hand-drawn fields shown before saving")
            return .alertFirstButtonReturn
          }
          verify(prompted && !allowed && root.prior == nil, "manual fallback respects cancel")
        }
      }
      root.clearCanvas()
    }
    root.agentMode = true
    j.profile = nil
    root.refresh()
    try shot("start-here")
    click("账单示例")
    verify(root.canSuggestFields, "bill practice opens with no disclosure")
    try shot("bill-open")
    click("找账单三项")
    settle()
    verify(root.plans.first?.boxes.count == 3, "built-in bill yields three fields")
    try shot("bill-selected")
    click("逐框检查")
    verify(root.inspectedArea == 0 && root.review != nil && !root.accepted,
      "directly locate first field without consent")
    root.edit()
    root.begin()
    verify(root.canConfirm, "bill ready to inspect")
    try shot("bill-preview")
    var bill = root.review!
    let originalBill = bill.preview.cgImage
    let expectedBill = try bill.confirm(shareWhole:false)!
    let local = NSPasteboard.withUniqueName()
    local.setString("private test",forType:.string)
    let untouched = local.changeCount
    var sawReview = false
    root.copyPreview(to:local) { panel in
      sawReview = true
      let images = panel.accessoryView?.subviews.compactMap { $0 as? NSImageView } ?? []
      verify(images.count == 3 && panel.buttons.first?.title == "返回检查", "show all published fields and default to cancel")
      for (i, view) in images.enumerated() {
        let part = originalBill.cropping(to:root.plans[0].boxes[i].rect)!
        let expected = NSImage(cgImage:part,size:view.frame.size)
        verify(view.image?.tiffRepresentation == expected.tiffRepresentation &&
          view.superview!.bounds.contains(view.frame), "field crop comes from reviewed pixels")
      }
      return .alertFirstButtonReturn
    }
    verify(sawReview && !root.busy && untouched == local.changeCount && root.prior == nil,
      "cancel never changes clipboard or records an export")
    verify(!root.confirmLimitedCopy(copy:false) { panel in
      verify(panel.buttons.last?.title == "已核对，继续另存", "save has its own confirmation")
      return .alertFirstButtonReturn
    }, "cancel blocks limited save")
    root.copyPreview(to:local) { _ in .alertSecondButtonReturn }
    settle()
    verify(local.data(forType:.png) == expectedBill && root.prior != nil,
      "approval copies the same limited PNG to an isolated clipboard")
    try local.data(forType:.png)!.write(to:url("bill-copy.png"))
    local.releaseGlobally()
    root.clearCanvas()
    root.taskMode()
    click("批量示例")
    verify(j.inputs.count == 3 && j.demo, "three fictional images")
    root.executeTask()
    settle()
    try shot("three-receipts")
    verify(j.receipt?.ready.count == 3, "batch practice complete")
    root.openRepair()
    settle()
    root.appendBox(Box(x0:44,y0:448,x1:493,y1:544))
    try shot("practice-repair")
    root.begin()
    settle()
    root.approveManual(copyTo:nil)
    settle()
    try shot("practice-transfer")
    verify(j.transfers().map(\.slot) == [1,2], "both practice targets available")
    root.saveTask(at:url("practice"))
    settle()
    root.clearTask()
    try transferChallenge(url)
    func key(_ code: UInt16, _ text: String) {
      let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: 0, windowNumber: window.windowNumber, context: nil,
        characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
      verify(root.command(event), "handled key " + String(code))
    }
    run(["a.png", "b.png"], "遮住邮箱")
    verify(j.receipt?.ready.count == 2 && j.canRepair, "both copies prepared")
    let other = j.receipt!.items[1].bytes!
    root.saveTask(at: url("old"))
    settle()
    verify(j.saved.count == 2, "baseline saved")
    try shot("start")
    root.openRepair()
    settle()
    verify(root.repair?.slot == 0 && j.receipt?.ready.count == 1, "withdraw only this item")
    let original = root.plans[0]
    verify(original.boxes.count == 2 && b.selection != nil, "inherited both boxes")
    let i = original.boxes[0].y0 < original.boxes[1].y0 ? 0 : 1
    b.selected = i
    try shot("edit")
    key(15, "r")
    b.start(CGPoint(x: b.display.midX, y: b.display.midY))
    key(53, "\u{1b}")
    verify(b.redrawIndex == nil && b.drawing == nil && root.plans[0] == original, "escape cancels redraw")
    key(9, "v")
    verify(b.outlines, "keyboard comparison")
    key(9, "v")
    click("对照原图")
    click("重画此框")
    try shot("redraw")
    drag(355,120,435,52)
    let corrected = root.plans[0]
    verify(corrected.boxes.count == 2 && corrected.boxes[1-i] == original.boxes[1-i] &&
      corrected.boxes[i].x0 > 315, "only wrong region replaced")
    root.undo()
    verify(root.plans[0] == original, "single undo restores original")
    root.undo(true)
    drag(54,326,320,52)
    let fixed = root.plans[0]
    verify(fixed.boxes.count == 3, "added a missed nickname")
    click("恢复本页识别框")
    verify(root.plans[0] == original, "restore initial page")
    root.undo()
    verify(root.plans[0] == fixed, "restore can be undone")
    b.selected = 2
    click("放大选框")
    let zoom = b.zoom
    verify(zoom > 1 && b.visibleRect.contains(b.project(fixed.boxes[2].rect)), "center chosen box")
    root.begin()
    settle()
    verify(b.zoom == 1, "preview shows full page")
    click("返回修改")
    verify(b.selected == 2 && b.zoom == zoom && b.visibleRect.contains(b.project(fixed.boxes[2].rect)),
      "editing focus restored")
    window.setContentSize(NSSize(width: 880, height: 608))
    root.refresh()
    try shot("compact")
    click("暂存并返回任务")
    verify(root.agentMode && j.unsavedCorrections && j.receipt?.items[0].bytes == nil &&
      root.doc == nil && b.pic == nil && root.plans.isEmpty && !j.field.isEnabled, "paused copy withheld and canvas cleared")
    try shot("paused")
    root.openRepair()
    settle()
    verify(root.plans[0] == fixed && root.prior == [original], "resume with original comparison")
    verify(b.selected == 2, "selected mask preserved across pause")
    b.selected = 1-i
    click("删除此框")
    root.begin()
    settle()
    verify(!root.residue.isEmpty && !root.canConfirm, "rescan finds deleted email and blocks")
    verify(root.board.currentWarning == root.residue[0].box, "single warning focused without approval")
    try shot("residual")
    click("补遮红框")
    verify(root.review == nil && root.plans[0].boxes.count == 3, "patch red box in place")
    root.undo()
    verify(root.plans[0].boxes.count == 2, "patch is one undo")
    root.undo()
    verify(root.plans[0] == fixed, "revert deletion")
    root.remove(1)
    root.remove(0)
    root.begin()
    settle()
    verify(root.residue.count == 2 && !root.canConfirm, "two independent red warnings")
    b.start(b.display.origin)
    verify(root.review != nil, "click outside warnings leaves preview alone")
    let hit = root.residue[1].box
    let rect = b.project(hit.rect)
    b.start(CGPoint(x:rect.midX, y:rect.midY))
    verify(root.review == nil && root.plans[0].boxes.count == 2 && b.selection == hit,
      "click exactly one of two red warnings")
    root.begin()
    settle()
    verify(root.residue.count == 1 && !root.canConfirm, "remaining warning still blocks")
    root.edit()
    root.undo()
    root.undo()
    root.undo()
    verify(root.plans[0] == fixed, "restore after selective patch")
    root.begin()
    settle()
    verify(!b.extra.isEmpty && !root.canConfirm && root.residue.isEmpty, "new exposure requires confirmation")
    try shot("review")
    click("允许新增公开区域")
    verify(root.canConfirm, "local review complete")
    let pb = NSPasteboard.withUniqueName()
    defer { pb.releaseGlobally() }
    root.recheckFailed = true
    root.approveManual(copyTo: pb)
    verify(!root.busy && root.repair != nil && !root.canConfirm, "failed rescan cannot be approved")
    root.recheckFailed = false
    root.approveManual(copyTo: pb)
    settle()
    verify(root.agentMode && j.receipt!.items[0].manual && !j.attempted && j.saved.isEmpty &&
      j.receipt!.items[0].bytes == pb.data(forType: .png) && j.receipt!.items[1].bytes == other,
      "manual copy returned, private clipboard, neighbor unchanged")
    try shot("result")
    root.saveTask(at: url("new"))
    settle()
    let again = try Data(contentsOf: url("new/partif-0002.png"))
    verify(again == other && !j.unsavedCorrections, "new set preserves neighbor")
    try reuseAndDisclosure(root, j, window, url, verify, shot, run, settle, click)
    let text = "邮箱 test@example.org\n" + String(repeating: "公开项目\n", count: 21) + "代号  北岸测试组"
    try Data(text.utf8).write(to: url("pages.txt"))
    run(["pages.txt"], "遮住邮箱")
    verify(j.canRepair && j.receipt?.items.first?.code == "empty_page", "blocked document is editable")
    root.openRepair()
    settle()
    verify(root.index == 1 && root.plans.count == 2 && root.plans[0].boxes.count == 1,
      "land on second page with first page intact")
    try shot("page2")
    root.begin()
    settle()
    verify(root.index == 0 && root.canConfirm, "review restarts at first page")
    root.approveManual(copyTo: nil)
    verify(!root.busy && root.repair != nil, "cannot bypass second page")
    root.saveOrNext()
    settle()
    verify(root.index == 1 && !root.canConfirm, "unmarked page needs explicit decision")
    root.edit()
    drag(80, 82, 420, 68)
    root.begin()
    settle()
    root.saveOrNext()
    settle()
    verify(root.index == 1 && root.canConfirm, "second page corrected")
    root.approveManual(copyTo: nil)
    settle()
    root.saveTask(at: url("multi"))
    settle()
    let saved = try Source.load(url("multi/partif-manual-0001.pdf"))
    verify(saved.pages.count == 2 && j.saved == [1], "both reviewed pages are in PDF")
    try Data("邮箱 test@example.org\n邮箱：".utf8).write(to: url("partial.txt"))
    run(["partial.txt"], "遮住邮箱")
    verify(j.receipt?.items.first?.code == "ambiguous_field" &&
      j.receipt?.items.first?.edit?.original[0].boxes.count == 1 &&
      j.receipt?.ready.isEmpty == true, "earlier hit survives ambiguous field, no automatic output")
    run(["seam.png"], "遮住账号，保留错误码")
    verify(j.receipt?.items[0].code == "keep_conflict" && j.canRepair,
      "narrow row conflict needs human decision")
    root.openRepair()
    settle()
    let overlap = root.plans[0]
    verify(root.conflictPage == 0 && b.selection != nil && overlap.keep.count == 1, "overlap focused")
    try shot("conflict")
    click("保留左侧")
    try shot("split")
    key(53, "\u{1b}")
    verify(root.plans[0] == overlap && b.trim == nil, "cancel keeps conflict")
    click("保留右侧")
    drag(227,143,0,0)
    verify(root.plans[0].boxes[0].x1 <= 228 && root.plans[0].keep[0].x0 >= 227, "opposite side")
    root.undo()
    verify(root.plans[0] == overlap && root.conflictPage == 0, "one undo restores both boxes")
    b.selected = 0
    click("保留左侧")
    drag(227,143,0,0)
    verify(root.conflictPage == nil && root.plans[0].boxes[0].x0 >= 226 &&
      root.plans[0].keep[0].x1 <= 227, "cut mask and original keep together")
    try shot("separated")
    root.begin()
    settle()
    verify(!root.canConfirm && !b.extra.isEmpty && root.residue.isEmpty, "confirm visible prefix")
    click("允许新增公开区域")
    root.approveManual(copyTo: nil)
    settle()
    root.saveTask(at: url("narrow"))
    settle()
    verify(j.saved == [1], "narrow correction saved")
    run(["tall.png"], "遮住邮箱")
    root.openRepair()
    settle()
    verify(root.repair != nil, "tall original opened")
    verify(root.plans[0].boxes.count == 1 && root.longView && b.zoom > 1, "detected at top and readable")
    let first = b.visibleRect
    click("下一屏")
    verify(b.visibleRect.minY > first.minY && b.visibleRect.intersects(first), "screen overlap")
    key(116,"\u{f72c}")
    key(119,"\u{f72b}")
    verify(b.visibleRect.maxY >= b.bounds.height - 1, "end reaches last row")
    key(115,"\u{f729}")
    verify(b.visibleRect.minY < 1, "home reaches first row")
    try shot("tall-start")
    let pane = Desk.previewPane(NSImage(contentsOf: url("tall.png"))!)
    verify(pane.magnification > 0.7 && pane.documentVisibleRect.maxY > 5398,
      "copy preview starts at top and near full width")
    drag(54,5255,326,54)
    click("放大选框")
    verify(b.visibleRect.contains(b.project(b.selection!.rect)), "navigate to bottom of long image")
    try shot("tall-end")
    root.begin()
    settle()
    verify(root.canConfirm, "long screenshot can be reviewed")
    root.approveManual(copyTo:nil)
    settle()
    root.saveTask(at:url("chat"))
    settle()
    verify(j.saved == [1], "long image saved")
    run(["tight.png"], "遮住邮箱")
    verify(j.receipt?.items.first?.code == "adjacent_row" && j.receipt!.ready.isEmpty, "stop adjacent row")
    root.openRepair()
    settle()
    let tight = root.plans[0]
    verify(root.edgeEdits.count == 5, "offer all narrow edges")
    try shot("tight-stopped")
    click("避开邻行")
    let adjusted = root.plans[0]
    verify(adjusted != tight && root.edgeEdits.isEmpty, "apply edge corrections once")
    root.undo()
    verify(root.plans[0] == tight, "undo all edge corrections")
    root.undo(true)
    root.remove(4)
    root.begin()
    settle()
    verify(!root.canConfirm && !root.residue.isEmpty, "rescan catches bottom deletion")
    click("定位红框")
    verify(b.visibleRect.intersects(b.project(root.residue.first!.box.rect)), "jump to residual")
    verify(b.bounds.insetBy(dx:-1,dy:-1).contains(root.scroll.contentView.bounds), "viewport stays on image")
    try shot("tight-residual")
    root.edit()
    root.undo()
    verify(root.plans[0] == adjusted, "undo missing bottom")
    root.begin()
    settle()
    verify(!root.canConfirm && root.reviewTargets.count == 5, "five exposures need approval")
    for r in root.reviewTargets {
      click("定位橙框")
      verify(b.visibleRect.intersects(b.project(r)), "check each exposed edge")
    }
    try shot("tight-edges")
    click("允许新增公开区域")
    root.approveManual(copyTo:nil)
    settle()
    root.saveTask(at:url("fixedRows"))
    settle()
    verify(j.saved == [1], "corrected rows saved")
    run(["avatars.png"], "遮住人脸")
    root.openRepair()
    settle()
    verify(root.plans[0].boxes.isEmpty, "non-face pattern not assumed to be face")
    drag(52,70,72,72)
    let solo = root.plans[0]
    let avatar = solo.boxes[0]
    let plane = root.doc!.pages[0].raster
    verify(root.subviews.compactMap { $0 as? Action }.contains {
      $0.title == "同列补遮" && $0.isEnabled }, "repeat search available")
    root.pickRepeats { picker in verify(picker.selected.count == 19, "19 further exact matches"); return [] }
    verify(root.plans[0] == solo, "cancel leaves one mask")
    var withKeep = solo
    withKeep.keep = [Box(x0:60, y0:308, x1:85, y1:325)]
    do {
      _ = try plane.repetitions(of:avatar, plan:withKeep)
      verify(false, "keep collision must not be ignored")
    } catch { verify(error.localizedDescription.contains("必留"), "stop at keep collision") }
    do {
      _ = try plane.repetitions(of:Box(x0:1,y0:145,x1:116,y1:254), plan:solo)
      verify(false, "plain patch accepted")
    } catch { verify(error.localizedDescription.contains("细节"), "flat patches rejected") }
    root.pickRepeats { $0.selected.count == 19 ? $0.selected : [] }
    verify(root.plans[0].boxes.count == 20 && b.selected == 1, "jump to first new mask")
    try shot("repeats")
    root.undo()
    verify(root.plans[0] == solo, "one undo removes all repeats")
    root.undo(true)
    let matches = try plane.repetitions(of:avatar, plan:root.plans[0])
    verify(matches.isEmpty, "existing protections not duplicated")
    root.begin()
    settle()
    verify(root.canConfirm, "review after repeated protection")
    root.approveManual(copyTo:nil)
    settle()
    root.saveTask(at:url("avatarsOut"))
    settle()
    verify(j.saved == [1], "repeated masks saved")
    run(["compressed.png"], "遮住人脸")
    root.openRepair()
    settle()
    drag(52,70,72,72)
    verify(!b.allowsCloseText, "unrelated long task keeps standard margin")
    let compressedPlan = root.plans[0]
    var previewed: Box?
    root.pickRepeats { picker in
      let exactOnly = try! root.doc!.pages[0].raster.repetitions(of:compressedPlan.boxes[0], plan:compressedPlan)
      verify(picker.selected == exactOnly && exactOnly.count < 20, "similar thumbnails initially unchecked")
      verify(!picker.narrowMargin, "keep wide margins by default")
      picker.narrow.state = .on
      picker.compare(6)
      verify(picker.comparing == 6 && picker.selected == exactOnly, "comparison does not select")
      let all = NSButton()
      all.tag = 0
      picker.toggleAll(all)
      verify(picker.selected.count == 20, "all twenty compressed candidates")
      all.tag = 1
      picker.toggleAll(all)
      verify(picker.selected.isEmpty, "clear all choices")
      all.tag = 0
      picker.toggleAll(all)
      let thumb = NSButton()
      thumb.tag = 1
      picker.toggleImage(thumb)
      verify(picker.selected.count == 19, "one exception via thumbnail")
      let protected = RepeatPicker(raster:root.doc!.pages[0].raster,anchor:compressedPlan.boxes[0],
        candidates:exactOnly,exact:exactOnly,keep:[exactOnly[0]])
      protected.toggleAll(all)
      verify(!protected.selected.contains(exactOnly[0]), "select all cannot touch protected crop")
      let sheet = NSWindow(contentRect:picker.bounds,styleMask:[.titled],backing:.buffered,defer:false)
      sheet.appearance = NSAppearance(named:.aqua)
      sheet.contentView = picker
      picker.layoutSubtreeIfNeeded()
      let rep = picker.bitmapImageRepForCachingDisplay(in:picker.bounds)!
      picker.cacheDisplay(in:picker.bounds,to:rep)
      try! rep.representation(using:.png,properties:[:])!.write(to:url("picker.png"))
      verify(!picker.showsContext && picker.contextBox == nil && picker.inspect.isHidden,
        "surrounding source text starts hidden")
      verify(picker.narrow.intrinsicContentSize.width <= picker.narrow.frame.width,
        "margin warning fits next to reference toggle")
      picker.showNearby.performClick(nil)
      picker.compare(4)
      verify(picker.showsContext && picker.selected.count == 19, "preview does not edit selection")
      let nearby = picker.bitmapImageRepForCachingDisplay(in:picker.bounds)!
      picker.cacheDisplay(in:picker.bounds,to:nearby)
      try! nearby.representation(using:.png,properties:[:])!.write(to:url("context.png"))
      let savedChoices = picker.selected
      let full = savedChoices[3]  // Candidate 2 was deselected.
      previewed = picker.contextBox
      verify(previewed == root.doc!.pages[0].raster.reducedPatternMargin(full),
        "context follows narrow selection")
      picker.narrow.performClick(nil)
      verify(picker.contextBox == full && picker.selected == savedChoices && picker.comparing == 4,
        "switching to full margin refreshes in place")
      let wide = picker.bitmapImageRepForCachingDisplay(in:picker.bounds)!
      picker.cacheDisplay(in:picker.bounds,to:wide)
      try! wide.representation(using:.png,properties:[:])!.write(to:url("context-wide.png"))
      picker.narrow.performClick(nil)
      verify(picker.contextBox == previewed && picker.selected == savedChoices,
        "switch back without changing choices")
      verify(!picker.inspect.isHidden, "reference button follows opt-in")
      picker.inspect.performClick(nil)
      let reference = compressedPlan.boxes[0]
      let inset = root.doc!.pages[0].raster.reducedPatternMargin(reference)
      verify(picker.contextBox == inset && picker.comparing == 4 && picker.selected == savedChoices,
        "inspect original margin without losing the candidate")
      let anchorView = picker.bitmapImageRepForCachingDisplay(in:picker.bounds)!
      picker.cacheDisplay(in:picker.bounds,to:anchorView)
      try! anchorView.representation(using:.png,properties:[:])!.write(to:url("anchor.png"))
      picker.narrow.performClick(nil)
      verify(picker.contextBox == reference, "full reference margin")
      picker.narrow.performClick(nil)
      verify(picker.contextBox == inset, "close reference margin")
      picker.inspect.performClick(nil)
      verify(picker.contextBox == previewed, "return to the same candidate")
      picker.inspect.performClick(nil)
      picker.compare(4)
      verify(picker.contextBox == previewed, "hover returns from reference to candidate")
      picker.inspect.performClick(nil)
      picker.showNearby.performClick(nil)
      verify(picker.inspect.isHidden && picker.contextBox == nil, "reference does not persist off")
      picker.showNearby.performClick(nil)
      verify(picker.contextBox == previewed && picker.selected == savedChoices,
        "reopening source returns to the candidate")
      picker.showNearby.performClick(nil)
      verify(!picker.showsContext && picker.contextBox == nil && picker.comparing == 4,
        "dismiss context, keep focus")
      return picker.selected
    }
    verify(root.plans[0].boxes.count == 20, "compressed repeated masks")
    verify(root.plans[0].boxes[4] == previewed, "preview matches the committed mask")
    verify(root.plans[0].boxes[0] == plane.reducedPatternMargin(compressedPlan.boxes[0])
      && root.plans[0].boxes[1].x0 >= 41, "explicit close crop for anchor and copies")
    root.undo()
    verify(root.plans[0] == compressedPlan, "compressed choices undo together")
    root.undo(true)
    root.begin()
    settle()
    verify(root.canConfirm, "compressed review")
    root.approveManual(copyTo:nil)
    settle()
    root.saveTask(at:url("chosen"))
    settle()
    verify(j.saved == [1], "compressed copy saved")

    run(["quotes.png"], "遮住引用昵称")
    verify(j.receipt?.items.first?.code == "repeated_name" && j.receipt?.ready.isEmpty == true,
      "quote suggestions withheld from automatic output")
    root.openRepair()
    settle()
    try shot("quote-edit")
    verify(root.plans[0].boxes.count == 12, "all 12 sender candidates")
    let allQuotes = root.plans
    root.remove(10)
    root.remove(6)
    let lessQuotes = root.plans
    root.begin()
    settle()
    let flags = root.reviewTargets
    verify(flags.count >= 2 && !root.canConfirm, "two missing senders stay blocked")
    func counter() -> String? {
      root.subviews.compactMap { $0 as? Action }.first { $0.title == "定位红框" }?.displayTitle
    }
    click("定位红框")
    verify(b.visibleRect.contains(b.project(flags[0])) && b.zoom > root.widthZoom,
      "inspect the first small sender with its edges visible")
    verify(counter() == "红框 1/" + String(flags.count), "red target counter")
    try shot("red-focus")
    key(40,"k")
    verify(root.nextArea == flags.count && b.visibleRect.contains(b.project(flags.last!))
      && root.plans == lessQuotes && !root.canConfirm, "K wraps to last unresolved flag")
    key(38,"j")
    verify(root.nextArea == 1 && !root.canConfirm, "J returns to first flag without approval")
    for n in 1...flags.count {
      click("定位红框")
      let target = flags[n % flags.count]
      verify(b.visibleRect.contains(b.project(target)) && root.plans == lessQuotes && !root.canConfirm,
        "inspect each sender without hiding or accepting")
    }
    verify(counter() == "红框 1/" + String(flags.count), "wrap red target counter")
    let pending = root.residue
    let originalExtra = b.extra
    let simulated = [Hit(box: nameBox, kind: .quote, noticeGroup:true),
      Hit(box: separate, kind:.quote, noticeGroup:true)]
    b.extra = []
    root.installWarnings(simulated + [pending[0]])
    verify(root.groupedWarnings.isEmpty && !root.canConfirm, "mixed risk blocks bulk approval")
    root.installWarnings(simulated)
    verify(root.groupedWarnings == [0,1], "two same-page status cues can be reviewed together")
    click("严格复核")
    verify(root.groupedWarnings.isEmpty && !root.canConfirm, "strict mode forbids grouping")
    click("严格复核")
    root.reviewNoticeGroup { alert in
      verify(alert.accessoryView?.subviews.count == 2, "show both group crops before a decision")
      return .alertFirstButtonReturn
    }
    verify(root.residue.count == 2 && !root.canConfirm, "cancelling group keeps every warning")
    root.reviewNoticeGroup { _ in .alertSecondButtonReturn }
    verify(root.residue.isEmpty, "accept only the group shown")
    click("撤销保留")
    verify(root.residue.count == 2 && !root.canConfirm, "undo grouped acceptance")
    b.extra = originalExtra
    root.installWarnings(pending)
    click("定位红框")
    click("保留此处")
    verify(root.residue.count == pending.count-1 && !root.canConfirm, "keep resolves one warning only")
    root.undo()
    verify(root.residue.count == pending.count && !root.canConfirm, "undo individual acceptance")
    click("适宽")
    verify(abs(b.zoom - root.widthZoom) < 0.01, "return from detail to fit width")
    root.edit()
    root.undo()
    root.undo()
    verify(root.plans == allQuotes, "undo both changes after review navigation")
    root.begin()
    settle()
    try shot("quote-review")
    verify(root.canConfirm, "sender review after rescan")
    root.approveManual(copyTo:nil)
    settle()
    root.saveTask(at:url("qout"))
    settle()
    verify(j.saved == [1], "quoted sender copy saved")
    run(["chat.png"], "遮住姓名")
    verify(j.receipt?.ready.isEmpty == true, "small uncertain chat cannot produce a draft copy")
    root.openRepair()
    settle()
    let initial = root.plans
    verify(root.smallRows.count >= 2, "local small text locations")
    key(40,"k")
    verify(b.smallHint == root.smallRows.last && root.plans == initial, "K starts at last hint")
    key(38,"j")
    verify(b.smallHint == root.smallRows.first && root.plans == initial, "J wraps to first hint")
    key(40,"k")
    click("查小字")
    verify(root.board.smallHint == root.smallRows[0] && root.plans == initial,
      "focus does not change coverage")
    try shot("small-hints")
    click("查小字")
    let hint = root.smallRows[1]
    verify(root.board.smallHint == hint && root.plans == initial, "second hint")
    drag(hint.x0,hint.y0,hint.x1-hint.x0,hint.y1-hint.y0)
    verify(root.board.smallHint == nil && root.plans[0].boxes.count == initial[0].boxes.count + 1,
      "only a drawn mask changes the plan")
    root.undo()
    verify(root.plans == initial, "undo manual correction")
    click("查小字")
    root.returnToTask(stash:true)
    verify(root.board.smallHint == nil && root.smallRows.isEmpty && j.receipt?.ready.isEmpty == true,
      "hints stay in local repair, no automated output")
    root.jobs.release()

    // Draw the exact labelled rectangles from the synthetic page. The
    // normal 24 px margin overlaps a public reply only 13 px away.
    run(["chat.png"], "遮住姓名")
    root.openRepair()
    settle()
    let targets = try JSONDecoder().decode([[Int]].self, from: Data(contentsOf: url("small.json")))
    verify(b.allowsCloseText, "manual long name repair allows precise drag")
    let firstRow = targets[0]
    verify(targets.count == 12 && firstRow[2] == 187, "compressed mention geometry")
    func drawRow(_ row: [Int], option: Bool, screenshot: Bool = false) throws {
      let r = b.project(CGRect(x:row[0],y:row[1],width:row[2]-row[0],height:row[3]-row[1]))
      let start = b.convert(CGPoint(x:r.minX,y:r.minY),to:nil)
      let end = CGPoint(x:r.maxX,y:r.maxY)
      let event = NSEvent.mouseEvent(with:.leftMouseDown, location:start,
        modifierFlags:option ? [.option,.shift] : [.shift], timestamp:0, windowNumber:window.windowNumber,
        context:nil,eventNumber:1,clickCount:1,pressure:1)!
      b.mouseDown(with:event)
      b.drag(end)
      if screenshot { try shot("precise-drag") }
      b.end(end)
    }
    click("查小字")
    try drawRow(firstRow,option:false)
    let standardRow = root.plans[0].boxes.last!
    verify(standardRow.x1 > 200, "default drag touches adjacent reply")
    root.redrawSelected()
    try drawRow(firstRow,option:true,screenshot:true)
    verify(b.selection!.x1 < 200 && b.selection!.x1 >= firstRow[2] + 4,
      "Option redraw preserves the adjacent reply")
    root.undo()
    verify(root.plans[0].boxes.last == standardRow, "undo precise redraw")
    root.undo()
    try drawRow(firstRow,option:true)
    try drawRow(targets[1],option:false)
    verify(b.selection!.x1 > 200, "next drag uses normal margin")
    root.undo()
    for row in targets.dropFirst() { try drawRow(row,option:true) }
    root.begin()
    settle()
    verify(!b.allowsCloseText && root.canConfirm, "twelve manual corrections pass normal recheck")
    root.approveManual(copyTo:nil)
    settle()
    root.saveTask(at:url("small-out"))
    settle()
    verify(j.saved == [1], "corrected tiny mentions saved")

    run(["a.png","c.png"], "遮住邮箱")
    root.saveTask(at: url("partial"))
    settle()
    let outputs = try FileManager.default.contentsOfDirectory(atPath: url("partial").path)
    verify(outputs == ["partif-0001.png"], "export only unblocked items")
    verify(j.selected == 1 && j.canRepair, "no-match is correctable")
    root.openRepair()
    settle()
    verify(!root.canProceed && root.plans[0].boxes.isEmpty, "blank correction cannot export")
    drag(54,326,320,52)
    root.returnToTask(stash:true)
    click("上一份")
    verify(j.nextBlocked == 1, "can jump to paused")
    click("下一份待处理")
    verify(j.selected == 1, "jumped")
    click("上一份")
    try Data(contentsOf: url("b.png")).write(to: url("a.png"))
    root.openRepair()
    settle()
    verify(root.agentMode && root.doc == nil && j.receipt!.ready.isEmpty && j.failed,
      "changed source of identical dimensions cannot reuse boxes")
    root.jobs.release()
    root.manualMode()
    root.install(try Source.load(url("avatars.png")), "手动长图")
    drag(52,70,72,72)
    try shot("manual-repeat")
    verify(root.subviews.compactMap { $0 as? Action }.contains {
      $0.title == "同列补遮" && $0.isEnabled }, "direct manual repeat search")
    root.pickRepeats { $0.selected.count == 19 ? $0.selected : [] }
    verify(root.plans[0].boxes.count == 20, "manual mode supports repeated patterns")
    root.install(try Source.load(url("simple.png")), "纯色头像")
    drag(54,92,72,72)
    let single = root.plans[0]
    let flat = root.doc!.pages[0].raster
    do {
      _ = try flat.similarPatterns(to:Box(x0:40,y0:180,x1:160,y1:300),plan:single)
      verify(false, "unbounded blank selection should be rejected")
    } catch PatternSearch.lowDetail { verify(true, "blank area has no four-sided boundary") }
    let flatMatches = try flat.similarPatterns(to:single.boxes[0], plan:single)
    verify(flatMatches.count == 5, "five bounded matches before opening picker")
    root.pickRepeats { picker in
      verify(picker.selected.isEmpty, "no preselection from colour boundaries")
      let all = NSButton()
      all.tag = 0
      picker.toggleAll(all)
      verify(picker.selected.count == 5, "ignore band, short control and opposite column")
      return picker.selected
    }
    verify(root.plans[0].boxes.count == 6, "bounded flat targets can be added")
    root.undo()
    verify(root.plans[0] == single, "undo bounded flat suggestions")
    root.install(try Source.load(url("large.png")), "超长对话")
    drag(52,70,72,72)
    root.pickRepeats { picker in
      verify(picker.selected.isEmpty && !picker.narrow.isEnabled, "no mass preselection above 64")
      let first = NSButton()
      first.tag = 0
      picker.toggleAll(first)
      verify(picker.selected.count == 64, "first batch limited to 64")
      return picker.selected
    }
    verify(root.plans[0].boxes.count == 65, "anchor plus 64")
    root.pickRepeats { picker in
      verify(picker.selected.count == 20, "remaining 20 exact matches")
      return picker.selected
    }
    verify(root.plans[0].boxes.count == 85, "85 icons in two batches")
    root.undo()
    verify(root.plans[0].boxes.count == 65, "undo only the last group")
  }

  // Counterfactual drafts in an isolated synthetic fixture directory, never app outputs.
  static func transferChallenge(_ url: (String) -> URL) throws {
    let files = (0..<10).map { LocalInput.file(url("mix\($0).png")) }
    let brief = Brief(targets:[.mail],finish:.solid,keep:["错误码"])
    var batch = try Workset.prepare(files,brief:brief,stop:StopFlag(),editable:true)
    let base = batch.items[0].edit!.original[0]
    let size = batch.items[0].edit!.singlePictureSize!
    let edits = [222,316,410].map { Box(x0:36,y0:$0-12,x1:356,y1:$0+69) }
    batch.items[0].edit?.confirmed = [Plan(boxes:base.boxes + edits,keep:base.keep)]
    batch.items[0].code = "manual_review"
    let session = TaskSession()
    session.inputs = files
    session.receipt = batch
    session.field.stringValue = brief.request
    let proposed = session.transfers()
    var data: [String:[Int]] = ["fixed":[], "anchors":[], "proposed":[]]
    for i in 1..<files.count {
      let item = batch.items[i]
      guard let seed = item.edit, seed.singlePictureSize == size, item.bytes != nil else { continue }
      let actual = seed.original[0]
      let fixed = Plan(boxes:actual.boxes + edits, keep:actual.keep)
      let anchors = MaskTransfer.propose(edits,original:base,size:size,target:actual,slot:i)
      let image = try files[i].load().pages[0].raster
      for (method, trial) in [("fixed",Optional(fixed)),("anchors",anchors?.proposed),
        ("proposed",proposed.first(where: { $0.slot == i })?.proposed)] {
        guard let trial else { continue }
        data[method]?.append(i)
        let rendered = try image.applying(trial)
        try PackedPage(rendered,paper:size,image:true).png().write(to:url("trial-\(method)-\(i).png"))
      }
    }
    try JSONEncoder().encode(data).write(to:url("transfer-report.json"))
    let guarded = url("checked-template")
    try FileManager.default.createDirectory(at:guarded,withIntermediateDirectories:false)
    let checked = Batch.run(files:[1,5,6,7,9].map { url("mix\($0).png") },directory:guarded,
      policy:Policy(kinds:[.mail],layout:LayoutMask(size:size,boxes:edits)),
      flag:StopFlag(),reference:try files[0].load().pages[0].raster) { _,_ in }
    guard checked.failed == 0, checked.saved == 1, checked.skipped == 4 else {
      throw Issue("changed template unexpectedly accepted or valid file skipped")
    }
    print("PASS fixed template checks reference rows before writing")
  }

  static func reuseAndDisclosure(_ root: Desk, _ j: TaskSession, _ window: NSWindow,
    _ url: (String) -> URL, _ verify: (Bool, String) -> Void, _ shot: (String) throws -> Void,
    _ run: ([String], String) -> Void, _ settle: () -> Void, _ click: (String) -> Void) throws {
    let first = Box(x0: 15, y0: 35, x1: 115, y1: 68)
    let second = Box(x0: 15, y0: 120, x1: 115, y1: 153)
    let extra = Box(x0: 20, y0: 226, x1: 355, y1: 285)
    let size = CGSize(width: 640, height: 320)
    func down(_ b: Box) -> Box {
      Box(x0: b.x0, y0: b.y0 + 14, x1: b.x1, y1: b.y1 + 14)
    }
    let original = Plan(boxes: [first, second])
    let line = Box(x0:40,y0:234,x1:222,y1:274)
    let longer = Box(x0:40,y0:234,x1:396,y1:274)
    func checkLayout(_ elements: [Box], label:String? = "小组 资料室") -> MaskTransfer? {
      MaskTransfer.propose([extra], original:original, size:size, target:original, slot:1,
        sourceLayout:[LayoutMark(line,text:"小组 设计组")],
        targetLayout:elements.map { LayoutMark($0,text:label) })
    }
    verify(checkLayout([line],label:"节点 华南区") == nil
      && checkLayout([line],label:nil)?.preselected == false,
      "swapped labels veto reuse and unknown marks are not preselected")
    verify(checkLayout([line])?.preselected == true && checkLayout([])?.preselected == false
      && checkLayout([down(line)]) == nil && checkLayout([longer]) == nil
      && checkLayout([first]) == nil && checkLayout([line,first])?.preselected == false,
      "same anchors still reject clipped text and body shift, uncertain layouts never preselected")
    func shifted(_ old: Plan, _ target: Plan, _ box: Box) -> MaskTransfer? {
      MaskTransfer.propose([box], original: old, size: size, target: target, slot: 1)
    }
    let scrolled = Plan(boxes: [down(second), down(first)])
    verify(shifted(original, scrolled, extra)?.proposed.boxes == scrolled.boxes + [down(extra)],
      "uniform translation, reordered anchors, original masks retained")
    let pinned = Plan(boxes: original.boxes, keep: [extra])
    let expanded = Plan(reveal:true,boxes:[first,second,extra],keep:[first,second],initialDisclosure:[first])
    verify(expanded.onlyKept(size)?.initialDisclosure == [first],
      "a re-applied shortcut never erases the first disclosure boundary")
    let overflow = Box(x0: 4, y0: 260, x1: 44, y1: 312)
    verify(shifted(original, Plan(boxes: [first, down(second)]), extra) == nil
      && shifted(Plan(boxes:[first]), Plan(boxes:[down(first)]), extra) == nil
      && shifted(original, scrolled, overflow) == nil && shifted(pinned,pinned,extra) == nil
      && shifted(original, original, first) == nil && shifted(Plan(),Plan(),extra) == nil
      && shifted(original, Plan(reveal:true,boxes:original.boxes),extra) == nil,
      "drift, lone shift, off-page, pins, redundant masks, no anchors and reveal rejected")
    let full = Plan(boxes: Array(repeating: first, count: 512))
    verify(shifted(full, full, extra) == nil, "transfer cap is atomic")
    verify(Plan(boxes:[first],keep:[first]).onlyKept(size) == nil
      && Plan(reveal:true,boxes:[first],keep:[extra]).onlyKept(size) == nil
      && Plan(omit:true,keep:[first]).onlyKept(size) == nil
      && Plan().onlyKept(size) == nil, "keep shortcut cannot reopen a blocked or absent pixel")
    let files = (0..<10).map { "repeat\($0).png" }
    run(files, "遮住邮箱")
    verify(j.receipt?.ready.count == 10, "ten synthetic drafts")
    root.openRepair()
    settle()
    let edits = [Box(x0:44,y0:205,x1:380,y1:278), Box(x0:44,y0:294,x1:380,y1:370),
                 Box(x0:44,y0:392,x1:380,y1:460)]
    for b in edits { root.appendBox(b) }
    root.begin()
    settle()
    verify(root.canConfirm, "first file can be confirmed")
    root.approveManual(copyTo:nil)
    settle()
    let transfers = j.transfers()
    verify(j.canOfferTransfer && transfers.count == 9 && transfers.allSatisfy {
      Array($0.proposed.boxes.suffix(3)) == edits
    }, "offer only the three new masks")
    try shot("batch-offer")
    verify(!j.stageTransfers(transfers, from:1) && !j.stageTransfers(Array(transfers.dropFirst()),from:0),
      "reject stale source and partial target set")
    root.requestTransfer { panel, checks in
      verify(checks.count == 9 && checks.allSatisfy { $0.state == .on } &&
        panel.accessoryView is NSScrollView, "can inspect every target")
      return .alertFirstButtonReturn
    }
    verify(j.receipt?.ready.count == 10, "cancel leaves existing outputs untouched")
    root.requestTransfer { _, checks in
      checks.forEach { $0.state = .off }
      return .alertSecondButtonReturn
    }
    verify(j.receipt?.ready.count == 10, "empty choice cannot stage")
    root.requestTransfer { _, checks in
      checks[8].state = .off
      return .alertSecondButtonReturn
    }
    verify(j.receipt?.ready.count == 2 && j.receipt?.items[9].bytes != nil, "excluded file stays available")
    j.selected = 0
    root.requestTransfer { _, checks in
      verify(checks.count == 1, "pending files cannot be overwritten")
      return .alertSecondButtonReturn
    }
    verify(!j.canOfferTransfer
      && j.receipt?.ready.count == 1 && j.receipt?.blocks == 9
      && j.receipt!.items.dropFirst().allSatisfy { $0.paused && $0.verifiedPages == 0 && $0.bytes == nil },
      "withdraw all affected copies, no automatic disclosure or save")
    try shot("batch-staged")
    func batchMenu() -> NSMenu {
      let popup = root.subviews.first { $0.identifier?.rawValue == "partif.batchIndex" } as! NSPopUpButton
      verify(popup.pullsDown && popup.isEnabled, "batch navigation is interactive")
      return popup.menu!
    }
    let stagedMenu = batchMenu()
    let entries = stagedMenu.items.filter { $0.action == #selector(Desk.jumpDraft(_:)) }
    verify(entries.map(\.tag) == Array(1...9)+[0] && entries.filter { $0.state == .on }.map(\.tag) == [9]
      && stagedMenu.items[1].title.contains("9 份")
      && stagedMenu.items.allSatisfy { !$0.title.contains("repeat") && !$0.title.contains("@") },
      "queued items first, original numbers, selected checkmark and no private titles")
    stagedMenu.performActionForItem(at:stagedMenu.index(of:entries[0]))
    verify(j.selected == 1 && root.agentMode && root.doc == nil && j.receipt!.blocks == 9,
      "jump to held draft without showing original or approving anything")
    root.jumpDraft(entries[2])
    verify(j.selected == 1, "stale batch menu ignored")
    root.openRepair()
    settle()
    for i in 1...9 {
      verify(root.repair?.slot == i && root.nextBorrowed == (i == 9 ? nil : i+1),
        "sequential review opens only a queued original from the same source")
      verify(root.plans[0].boxes.count == 4 && root.board.selection == edits[0], "focus first new mask")
      if i == 1 {
        try shot("batch-repair")
        root.undo()
        verify(root.plans[0].boxes.count == 1, "one undo removes the transfer only")
        root.undo(true)
      }
      root.begin()
      settle()
      verify(root.canConfirm && root.board.extra.isEmpty, "no new public area after rescan")
      root.approveManual(copyTo:nil, thenOpen:root.nextBorrowed)
      settle()
    }
    root.saveTask(at:url("reused"))
    settle()
    verify(j.saved.count == 10, "ten individually checked copies")
    run(["repeat0.png","repeat1.png","changed.png"], "遮住邮箱")
    // Seed known false positives independently of Vision. These two fields
    // are public in this test. The third file differs by one pixel.
    let publicRow = Box(x0:570,y0:208,x1:920,y1:278)
    let otherRow = Box(x0:570,y0:294,x1:920,y1:370)
    for i in 0..<3 {
      j.receipt?.items[i].edit?.original[0].boxes += [publicRow,otherRow]
    }
    root.openRepair()
    settle()
    root.remove(2)
    root.remove(1)
    root.begin()
    settle()
    verify(!root.canConfirm && !root.board.extra.isEmpty, "first exceptions need approval")
    click("允许新增公开区域")
    root.approveManual(copyTo:nil)
    settle()
    verify(j.receipt?.items[0].edit?.released.count == 2, "only approved patches are remembered")
    j.selected = 1
    root.openRepair()
    settle()
    let initial = root.plans[0]
    verify(root.similarMasks == [publicRow,otherRow] && initial.boxes.count == 3,
      "matching pixels never unmask by themselves")
    try shot("similar")
    root.strictReview = true
    verify(root.similarMasks.isEmpty, "no grouped suggestion in strict mode")
    root.strictReview = false
    root.checkSimilar { _, boxes in
      verify(boxes.allSatisfy { $0.state == .off }, "no pre-approved exceptions")
      boxes[0].state = .on
      return .alertFirstButtonReturn
    }
    verify(root.plans[0] == initial, "cancel unchanged")
    root.checkSimilar { _, _ in .alertSecondButtonReturn }
    verify(root.plans[0] == initial, "empty exception approval unchanged")
    root.checkSimilar { _, boxes in
      boxes[0].state = .on
      return .alertSecondButtonReturn
    }
    verify(!root.plans[0].boxes.contains(publicRow) && root.plans[0].boxes.contains(otherRow),
      "only checked patch removed")
    root.undo()
    verify(root.plans[0] == initial, "undo restores matching masks")
    root.checkSimilar { _, boxes in
      boxes.forEach { $0.state = .on }
      return .alertSecondButtonReturn
    }
    root.begin()
    settle()
    verify(!root.canConfirm && !root.board.extra.isEmpty, "second approval remains mandatory")
    click("允许新增公开区域")
    root.approveManual(copyTo:nil)
    settle()
    j.selected = 2
    root.openRepair()
    settle()
    verify(root.similarMasks == [otherRow], "one pixel difference prevents transfer")
    root.begin()
    settle()
    root.approveManual(copyTo:nil)
    settle()
    root.saveTask(at:url("exceptions"))
    settle()
    verify(j.saved.count == 3, "manual overrides saved separately")
    run(["repeat0.png"], "遮住邮箱")
    root.openRepair()
    settle()
    let pins = [Box(x0:44,y0:15,x1:520,y1:77),Box(x0:570,y0:208,x1:920,y1:278),
                Box(x0:570,y0:294,x1:920,y1:370)]
    root.toggleRepairMarks()
    for box in pins { root.appendBox(box) }
    let prior = root.plans[0]
    try shot("keep-ready")
    click("仅留必留区")
    verify(root.plans[0].boxes == pins && root.plans[0].reveal && !root.board.marking,
      "disclose just the pins")
    root.undo()
    verify(root.plans[0] == prior, "one undo restores ordinary masks and pins")
    root.undo(true)
    try shot("keep-only")
    root.begin()
    settle()
    verify(root.canConfirm && root.deliveryAreas == pins && root.board.extra.isEmpty,
      "restricted transfer has no new public pixels")
    try shot("delivery-check")
    for i in [0,1,2,0] {
      click("逐框查看公开内容")
      verify(root.inspectedArea == i && !root.accepted && !root.allowWhole, "cycle without approval")
    }
    try shot("delivery-zoom")
    root.approveManual(copyTo:nil)
    settle()
    verify(!j.canOfferTransfer, "never reuse disclosure grants")
    root.saveTask(at:url("limited"))
    settle()
    verify(j.saved.count == 1, "only kept areas exported")
    run(["repeat0.png","repeat1.png","c.png"], "遮住邮箱")
    j.selected = 1
    root.openRepair()
    settle()
    root.appendBox(edits[0])
    root.begin()
    settle()
    root.approveManual(copyTo:nil)
    settle()
    verify(j.transfers().map(\.slot) == [0], "never borrow into a blocked file")
    let parent = url("mixed")
    try FileManager.default.createDirectory(at:parent,withIntermediateDirectories:false)
    j.bindDestination(parent)
    root.chooseTaskOutput { panel in
      verify(panel.buttons.count == 3 && panel.buttons.first?.title == "取消"
        && panel.buttons[1].title == "仅存人工核对的 1 份", "safe split even with preselected destination")
      return .alertFirstButtonReturn
    }
    let empty = try FileManager.default.contentsOfDirectory(atPath:parent.path)
    verify(!j.attempted && empty.isEmpty, "cancel writes nothing")
    root.chooseTaskOutput { _ in .alertSecondButtonReturn }
    settle()
    let dirs = try FileManager.default.contentsOfDirectory(at:parent, includingPropertiesForKeys:nil)
    let names = try FileManager.default.contentsOfDirectory(atPath:dirs.first!.path)
    verify(j.skippedAutomatic && j.saved == [2] && dirs.count == 1 && names == ["partif-manual-0002.png"],
      "only human-reviewed file in new directory with original ordinal")
    j.selected = 0
    root.refresh()
    verify(root.currentCopy == nil && root.ticketCopy(j.receipt!.items[0]).title == "按选择未另存",
      "unchecked item is not a file write error")
    try shot("mixed-save")
    let mixedMenu = batchMenu()
    let states = mixedMenu.items.filter { !$0.isEnabled && !$0.title.isEmpty }.map(\.title)
    verify(states.contains { $0.contains("按选择未另存") }
      && states.contains { $0.contains("人工修正 · 已另存") }
      && states.contains { $0.contains("未通过检查") },
      "batch index separates skipped, saved and blocked outcomes")
    verify(mixedMenu.items.filter { $0.action == #selector(Desk.jumpDraft(_:)) }.map(\.tag) == [2,0,1],
      "skipped files stay reachable and separate from failed files")
    j.bindDestination(nil)
  }
}
