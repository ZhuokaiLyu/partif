import AppKit

@main struct ScreenTests {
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
    verify(
      root.agentMode && root.jobs.field.accessibilityLabel() == "处理指令",
      "initial mode, accessible task field")
    for t in Texture.allCases {
      for c in Ink.palette + [Ink(value: 0x879A21)] {
        let expected = Brief(targets: [.name, .phone], finish: Finish(t, c))
        guard try Brief.parse(expected.command).finish == expected.finish else {
          throw Issue("roundtrip")
        }
      }
    }
    let base = try Brief.parse(Brief.example)
    let revised = try Brief.resolve("换成朱红胶带", previous: base)
    let added = try Brief.resolve("再遮住邮箱", previous: revised)
    verify(
      revised.targets == base.targets && revised.finish == .tape.tinted(Ink.palette[3])
        && added.targets == [.name, .phone, .mail] && added.finish == revised.finish,
      "constrained revisions keep targets and add without removing")
    let request = try Brief.parse("遮住邮箱和路径，保留错误码和版本")
    let recolored = try Brief.resolve("换成松绿", previous: request)
    let expanded = try Brief.resolve("再遮住电话", previous: recolored)
    let reparsed = try Brief.parse(expanded.command)
    verify(reparsed.targets == [.mail, .path, .phone] && reparsed.keep == ["错误码", "版本"],
      "keep survives color, scope extension and command roundtrip")
    verify(!Brief.hasValue("错误码", in: "错误码:") && Brief.hasValue("错误码", in: "错误码:e441"),
      "an empty label alone cannot prove retention")
    let everything = Brief(
      targets: [.numbers, .credential, .ip, .face, .mail, .name, .phone, .address, .code],
      finish: .solid)
    let again = try Brief.parse(everything.command)
    verify(
      again.targets == everything.targets && (try? Brief.resolve("换成朱红胶带", previous: nil)) == nil,
      "compound target roundtrip; no revision without a previous task")
    print("PASS all 42 preset combinations and six custom colour commands roundtrip")
    try shot("tasks")
    let session = root.jobs
    func receiptText() -> String {
      let status = root.subviews.first { $0.identifier?.rawValue == "partif.status" }
      return status?.accessibilityValue() as? String ?? ""
    }
    session.profile = StyleProfile(mode: .suggest, favorite: "素笺", allowed: ["纯黑", "海蓝雾墨"])
    session.field.stringValue = "遮住姓名和电话"
    root.taskExample()
    verify(
      session.parsed?.finish == .paper && session.decision?.suggestion == "海蓝雾墨",
      "suggestion is separate from actual appearance")
    try shot("profile")
    let (form, selection) = root.policyForm(session.profile!)
    do {
      let preview = NSWindow(
        contentRect: form.bounds, styleMask: .borderless, backing: .buffered, defer: false)
      preview.contentView = form
      preview.appearance = NSAppearance(named: .aqua)
      form.layoutSubtreeIfNeeded()
      guard let bitmap = form.bitmapImageRepForCachingDisplay(in: form.bounds) else {
        throw Issue("form")
      }
      form.cacheDisplay(in: form.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])!.write(to: url("policy-form.png"))
      verify(
        selection().favorite == "素笺" && selection().mode == .suggest
          && Set(selection().allowed) == Set(["纯黑", "海蓝雾墨"]), "choice reflection")
      let menus = form.subviews.compactMap { $0 as? NSPopUpButton }
      let checks = form.subviews.compactMap { $0 as? NSButton }.filter { !($0 is NSPopUpButton) }
      func locked(_ name: String) -> Bool {
        let locked = checks.filter { !$0.isEnabled }
        return locked.count == 1 && locked[0].title == name && locked[0].state == .on
          && locked[0].accessibilityLabel()?.contains("常用款") == true
      }
      func pick(_ name: String) {
        menus[1].selectItem(withTitle: name)
        _ = menus[1].sendAction(menus[1].action, to: menus[1].target)
      }
      verify(locked("素笺"), "favorite is visibly checked, locked and labeled")
      let guidance = TaskSession.exportInstructions(selection())
      verify(
        ["不会自动接入", "--style", "重启", "partif_submit", "suggest", "素笺"].allSatisfy(guidance.contains)
          && !guidance.contains(dir.path),
        "export explains separate setup and verification without a path")
      menus[0].selectItem(at: 2)
      pick("海蓝雾墨")
      verify(
        locked("海蓝雾墨") && selection().mode == .auto && selection().favorite == "海蓝雾墨"
          && selection().allowed == ["纯黑"], "changed preferences exclude favorite from alternatives"
      )
      pick("松绿胶带")
      verify(
        locked("松绿胶带") && Set(selection().allowed) == Set(["纯黑", "海蓝雾墨"]),
        "changing favorite restores only previously approved alternatives")
      pick("素笺")
      verify(
        locked("素笺") && Set(selection().allowed) == Set(["纯黑", "海蓝雾墨"]),
        "changing back does not grant another style")
    }

    // Exercise a long doubt and a failed readback with a simulated receipt.
    window.setContentSize(NSSize(width: 880, height: 608))
    let simulated = session.parsed!
    var doubt = Draft(index: 1)
    doubt.pages = 12
    doubt.detail = "第 12 页复扫仍有疑点，可能含电话、姓名、地址、邮箱或二维码及条码"
    session.receipt = Workset(brief: simulated, items: [doubt])
    session.status = session.receipt!.summary
    root.refresh()
    verify(receiptText().contains(doubt.detail), "full page-specific reason read by accessibility")
    try shot("task-doubt-simulated")
    doubt.bytes = Data([1])
    session.receipt = Workset(brief: simulated, items: [doubt])
    session.attempted = true
    session.status = "0 / 1 份回读一致，其余请勿分享"
    root.refresh()
    verify(
      receiptText().contains("保存未核验") && !receiptText().contains(doubt.detail),
      "failed write is not called a saved copy")
    try shot("task-write-failed-simulated")
    session.invalidate()
    window.setContentSize(frame.size)

    session.field.stringValue = "用海蓝雾墨遮住电话"
    verify(session.parsed == nil, "explicit override denied in suggestions mode")
    session.field.stringValue = "遮住姓名和电话"
    session.profile = StyleProfile(mode: .auto, favorite: "素笺", allowed: ["纯黑", "海蓝雾墨"])
    verify(session.parsed?.finish == .frost.tinted(Ink.palette[1]), "approved automatic appearance")
    session.profile = nil
    root.clearTask()
    window.setContentSize(NSSize(width: 880, height: 608))
    root.refresh()
    try shot("tasks-small")
    window.appearance = NSAppearance(named: .darkAqua)
    try shot("tasks-dark")
    window.appearance = NSAppearance(named: .aqua)
    window.setContentSize(frame.size)
    root.refresh()
    click("预订示例")
    try shot("task-staged")
    verify(
      root.doc == nil && root.board.pic == nil && root.scroll.isHidden,
      "no source on canvas after staging")
    let field = root.jobs.field
    field.stringValue = "用蓝色遮住姓名但保留电话"
    root.taskChanged()
    click("执行")
    verify(root.jobs.receipt == nil && !root.busy, "unsupported request never executes")
    field.stringValue = Brief.example
    root.taskChanged()
    click("松绿")
    verify(
      root.jobs.parsed?.finish.ink == Ink.palette[2], "palette edits request without running it")
    click("海蓝")
    if CommandLine.arguments.contains("--vision-test") {
      root.focusTask()
      if let editor = field.currentEditor() {
        editor.insertText(Brief.example)
        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
      }
      verify(root.busy, "Return from focused field executes")
      try shot("task-busy")
      settle()
      guard let receipt = root.jobs.receipt, let first = receipt.ready.first, let data = first.bytes
      else {
        throw Issue("no demo result " + (root.jobs.receipt?.items.first?.detail ?? "none"))
      }
      verify(
        first.masks == 2 && first.counts == ["姓名": 1, "电话": 1] && root.board.pic == nil,
        "AI mode two matches, concealed source")
      try shot("task-receipt")
      verify(root.currentCopy == data, "preview uses verified bytes")
      if CommandLine.arguments.contains("--clipboard-test") {
        let pb = NSPasteboard.withUniqueName()
        defer { pb.releaseGlobally() }
        try Desk.writeLocalPNG(data, to: pb)
        verify(pb.data(forType: .png) == data && pb.types?.contains(
          NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true,
          "private task pasteboard has exact PNG and concealment marker")
      }
      verify(
        receiptText().contains("尚未保存") && receiptText().contains("自动检查完成")
          && receiptText().contains("人工核对"), "automatic checks still require human review")
      let parent = url(UUID().uuidString)
      try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
      root.jobs.bindDestination(parent)
      root.refresh()
      click("另存待复核副本")
      settle()
      let made = try FileManager.default.contentsOfDirectory(
        at: parent, includingPropertiesForKeys: nil)
      verify(made.count == 1, "preselected output creates one new directory")
      try shot("task-saved")
      verify(root.jobs.saved == [1], "save verified copy from desktop workflow")
      verify(
        receiptText().contains("回读一致") && receiptText().contains("人工核对")
          && !receiptText().contains(parent.path),
        "saved receipt distinguishes readback from review")
      let saved = try Data(contentsOf: made[0].appendingPathComponent(first.output))
      verify(data == saved, "stored bytes match verified draft")
      try saved.write(to: url("task-output.png"))
      root.saveTask(at: url("never-write"))
      verify(
        !root.busy && !FileManager.default.fileExists(atPath: url("never-write").path),
        "duplicate save suppressed")
      let feedback = root.jobs.feedback
      let board = NSPasteboard.withUniqueName()
      defer { board.releaseGlobally() }
      board.setString("PRIVATE_canary", forType: .string)
      let originalCount = board.changeCount
      func choose(_ index: Int, _ action: Int, preview: String? = nil) {
        var step = 0
        feedback.present(to: board) { panel in
          step += 1
          if step == 1 { return NSApplication.ModalResponse(rawValue: 1000 + index) }
          precondition(step == 2)
          if let text = preview { verify(text == panel.informativeText, "exact preview") }
          if index == 1 {
            let controls = panel.accessoryView!.subviews.compactMap { $0 as? NSPopUpButton }
            verify(controls.count == 4, "four feedback questions")
            for menu in controls {
              menu.selectItem(at: 1)
              menu.selectedItem?.title = "PRIVATE_canary"
            }
          }
          return NSApplication.ModalResponse(rawValue: 1000 + action)
        }
        precondition(step == 2)
      }
      verify(feedback.report == nil && feedback.startTime() == nil, "feedback defaults off after processing")
      choose(2, 0)
      choose(1, 0)
      verify(board.changeCount == originalCount && feedback.report == nil, "cancel leaves clipboard and counters alone")
      choose(2, 1)
      verify(feedback.report?.contains("处理份次 0") == true, "no retrospective collection")
      root.focusTask()
      field.currentEditor()?.insertText("换成朱红胶带")
      verify(
        root.jobs.receipt == nil && root.jobs.saved.isEmpty && root.currentCopy == nil,
        "actual edit invalidates previous receipt")
      click("执行")
      click("停止")
      settle()
      verify(
        root.jobs.receipt == nil
          && !FileManager.default.fileExists(atPath: url("never-write").path),
        "stopped job drops outputs")
      verify(
        root.jobs.previous?.finish == .tape.tinted(Ink.palette[3]),
        "cancel drops output and retains last valid instruction")
      root.focusTask()
      field.currentEditor()?.insertText("再遮住邮箱")
      click("执行")
      settle()
      verify(
        root.jobs.receipt?.items.first?.code == "missing_target",
        "new requested category absent, no draft")
      verify(
        root.jobs.previous?.targets == [.name, .phone, .mail],
        "blocked run is the base for further revisions")
      root.focusTask()
      field.currentEditor()?.insertText("换成松绿")
      verify(
        root.jobs.parsed?.targets == [.name, .phone, .mail]
          && root.jobs.parsed?.finish == .tape.tinted(Ink.palette[2]),
        "style revision retains a blocked category")
      click("执行")
      settle()
      verify(
        root.jobs.receipt?.ready.isEmpty == true
          && root.jobs.receipt?.items.first?.code == "missing_target",
        "a palette change cannot bypass a missing target")
      try shot("task-missing")
      root.focusTask()
      field.currentEditor()?.insertText("用朱红胶带遮住姓名和电话")
      let secret = url("PRIVATE-name.txt")
      let publicPage = url("no-matches.txt")
      try Data("姓名：林小舟\n138 0000 0000\nPUBLIC".utf8).write(to: secret)
      try Data("PUBLIC".utf8).write(to: publicPage)
      root.stage([secret, publicPage])
      verify(
        root.jobs.destination == nil && root.jobs.previous == nil,
        "different file clears output grant and revision context")
      verify(
        !root.jobs.status.contains("PRIVATE") && root.label.isEmpty && root.doc == nil,
        "source names absent from task model labels")
      try shot("task-batch")
      click("执行")
      settle()
      verify(
        root.jobs.receipt?.ready.count == 1 && root.jobs.receipt?.blocks == 1
          && root.jobs.selected == 1, "batch selects first blocked item")
      window.setContentSize(NSSize(width: 880, height: 608))
      root.refresh()
      try shot("task-blocked")
      verify(
        receiptText().contains(root.jobs.receipt!.items[1].detail)
          && !receiptText().contains("PRIVATE") && !receiptText().contains("no-matches"),
        "batch accessibility reports only the reason, not source names")
      click("上一份")
      verify(
        !receiptText().contains("林小舟") && !receiptText().contains("138")
          && receiptText().contains("尚未保存"), "switching items refreshes the non-content receipt")
      try shot("task-pass")
      window.setContentSize(frame.size)
      root.refresh()
      click("清空任务")
      verify(
        root.jobs.receipt == nil && root.jobs.inputs.isEmpty && root.jobs.access.isEmpty,
        "clear releases inputs")
      do {
        click("试用示例")
        verify(field.stringValue == Brief.supportExample && root.jobs.demo, "support preset")
        let sample = try Art.supportTicket().pages[0].raster
        try PackedPage(sample,paper:sample.size,image:true).png().write(to:url("support.png"))
        click("执行")
        settle()
        guard let first = root.currentCopy else { throw Issue("support preset failed " + (root.jobs.receipt?.items.first?.detail ?? "no receipt")) }
        let summary = receiptText()
        verify(["help@", "example.org", "Q3-test", "E407", "同步失败"].allSatisfy { !summary.contains($0) },
          "desktop receipt omits source values and paths")
        try first.write(to:url("support-preset.png"))
        try shot("support-preset-receipt")
        click("清空任务")
        root.stage([url("support.png")])
        field.stringValue = "遮住邮箱和路径"
        root.taskChanged()
        guard let menu = root.subviews.compactMap({ $0 as? NSPopUpButton })
          .first(where: { $0.itemTitles.contains("保留 错误码") }) else { throw Issue("keep menu") }
        menu.selectItem(withTitle: "保留 错误码")
        root.changeKeep(menu)
        click("执行")
        settle()
        verify(root.currentCopy != nil && receiptText().contains("错误码"),
          "keep menu, support task, verified PNG, accessible receipt")
        try shot("support-receipt")
        try root.currentCopy!.write(to: url("support-output.png"))
        let original = try Data(contentsOf: url("support.png"))
        let outbox = url("synthetic-out")
        try FileManager.default.createDirectory(at: outbox, withIntermediateDirectories: false)
        root.jobs.bindDestination(outbox)
        root.refresh()
        click("另存待复核副本")
        settle()
        let made = try FileManager.default.contentsOfDirectory(at: outbox, includingPropertiesForKeys: nil)
        let saved = try Data(contentsOf: made[0].appendingPathComponent(root.jobs.receipt!.ready[0].output))
        let reread = try Data(contentsOf: url("support.png"))
        verify(saved == root.currentCopy && made.count == 1 && original == reread, "actual support export and unchanged original")
        try saved.write(to: url("support-saved.png"))
        root.openRepair()
        settle()
        var plan = root.plans[0]
        plan.boxes.append(Box(x0: 900, y0: 390, x1: 990, y1: 450))
        root.modify(plan)
        root.begin()
        settle()
        root.approveManual(copyTo: nil)
        settle()
        verify(root.agentMode && root.jobs.receipt?.items[0].manual == true, "changed repair returned")
        let snapshot = feedback.report!
        let lines = snapshot.components(separatedBy: "\n")
        verify(lines.count == 4 && lines[0] == "Partif 5.1.0-rc.19 (34) · 本机任务"
          && lines[1] == "处理份次 6    生成待复核副本 3    拦截 3"
          && lines[2] == "人工修改后放回 1 次" && lines[3].range(
            of: #"^每批处理耗时   <5秒 [0-5]    5至不足30秒 [0-5]    ≥30秒 [0-5]$"#,
            options: .regularExpression) != nil, "strict allowlist, mixed batch and manual correction")
        verify(lines[3].split(separator:" ").compactMap { Int($0) }.reduce(0,+) == 5, "cancelled task excluded")
        choose(2, 0, preview: snapshot)
        verify(board.changeCount == originalCount && feedback.report == snapshot, "preview then cancel is read only")
        choose(2, 1, preview: snapshot)
        verify(board.string(forType: .string) == snapshot && board.data(forType: .png) == nil &&
          board.types!.contains(.init("org.nspasteboard.ConcealedType")), "clipboard export exact, concealed, no image")
        choose(1, 1)
        let survey = board.string(forType: .string)
        verify(survey == "用来做什么？ 向 AI 提问\n以前怎么处理？ 裁剪\n完成了吗？有漏遮或误遮吗？ 完成，没发现问题\n有需要还会用吗？为什么？ 会，省时间", "survey ignores injected strings and excludes report")
        choose(2, 2)
        verify(feedback.report == nil && board.string(forType:.string) == survey, "disable and clear without clipboard changes")
        choose(2, 1)
        verify(feedback.report!.contains("处理份次 0") && feedback.report!.contains("放回 0 次"), "restart empty")
        choose(2, 2)
        root.jobs.release()
        click("清空任务")
      }
    }
    click("手动编辑")
    try shot("home")
    for size in [
      NSSize(width: 1120, height: 732), NSSize(width: 1440, height: 900),
      NSSize(width: 1260, height: 608),
    ] {
      window.setContentSize(size)
      root.refresh()
      try shot("home-\(Int(size.width))")
    }
    window.setContentSize(frame.size)
    root.refresh()
    root.floating = true
    root.needsDisplay = true
    try shot("drop")
    root.floating = false
    root.refresh()
    click("打开示例照片")
    verify(root.doc?.pages.first?.raster.width == 1320, "clicking the photo opens the demo")
    click("关闭文件")
    verify(root.doc == nil, "back to cover")

    window.appearance = NSAppearance(named: .darkAqua)
    try shot("dark-home")
    window.appearance = NSAppearance(named: .aqua)
    window.setContentSize(NSSize(width: 880, height: 608))
    root.refresh()
    try shot("small-home")
    window.setContentSize(frame.size)
    root.refresh()
    click("试用示例")
    try shot("sample")
    func drag(_ box: CGRect) {
      let r = root.board.project(box)
      root.board.start(CGPoint(x: r.maxX, y: r.maxY))
      root.board.drag(CGPoint(x: r.minX, y: r.minY))
      root.board.end(CGPoint(x: r.minX, y: r.minY))
    }
    let area = CGRect(x: 252, y: 466, width: 346, height: 162)
    drag(area)
    verify(root.plans[0].boxes.first!.rect.contains(area), "draw at fit")
    try shot("marked")
    let menu = root.subviews.compactMap { $0 as? NSPopUpButton }.first!
    menu.selectItem(at: 3)
    root.changeInk(menu)
    verify(root.finish.ink == Ink.palette[3], "editor applies colour across all swatches")
    click("飞白")
    try shot("color-editor")
    verify(root.finish == .brush.tinted(Ink.palette[3]), "material change preserves ink")
    root.setFinish(.tiles.tinted(Ink.palette[1]))
    try shot("blue-tiles")
    root.begin()
    try shot("blue-tiles-preview")
    let tileBytes = try root.review!.confirm(shareWhole: false)!
    try tileBytes.write(to: url("blue-tiles-output.png"))
    root.edit()
    root.setFinish(.solid.tinted(Ink.palette[6]))
    root.board.selected = nil
    try shot("white-editor")
    root.begin()
    let whiteBytes = try root.review!.confirm(shareWhole: false)!
    try whiteBytes.write(to: url("white-output.png"))
    root.edit()
    root.setFinish(.solid)
    let initial = root.plans[0]
    func maxChannel(_ name: String, at point: CGPoint) throws -> UInt8 {
      let sample = try Source.load(url(name + ".png")).pages[0].raster
      let x = Int(point.x)
      let y = Int(point.y)
      var high: UInt8 = 0
      for row in (y - 8)...(y + 8) {
        let start = (row * sample.width + x - 8) * 3
        high = max(high, sample.rgb[start..<(start + 51)].max()!)
      }
      return high
    }
    let midpoint = root.board.convert(
      root.board.project(CGRect(x: area.midX, y: area.midY, width: 0, height: 0)).origin, to: root)
    let solid1 = try maxChannel("marked", at: midpoint)
    click("胶带")
    try shot("taped")
    let tape = try maxChannel("taped", at: midpoint)
    click("纯黑")
    try shot("solid-again")
    let solid2 = try maxChannel("solid-again", at: midpoint)
    verify(
      solid1 == 0 && tape > 0 && solid2 == 0 && root.plans[0] == initial,
      "pure black to tape and back, fixed region, actual display pixels")
    verify(
      root.subviews.compactMap { $0 as? Action }.contains { $0.title == "下一个" && !$0.isEnabled },
      "single selection disables cycling")
    root.begin()
    let data = try root.review!.confirm(shareWhole: false)!
    try data.write(to: url("solid-verified.png"))
    let pure = try maxChannel("solid-verified", at: CGPoint(x: area.midX, y: area.midY))
    verify(pure == 0, "same black interior in actual output")
    click("返回编辑")
    verify(
      root.doc != nil && root.review == nil && root.plans[0] == initial,
      "back from preview preserves edits")
    let originalScale = root.board.percentage
    root.zoomBy(1.6)
    verify(
      root.board.percentage > originalScale
        && root.subviews.contains {
          let action = $0 as? Action
          return action?.title == "缩放比例" && action?.displayTitle == "\(root.board.percentage)%"
        }, "visible zoom label follows pinch")
    click("适应窗口")
    verify(root.board.zoom == 1, "fit toolbar resets zoom")
    verify(root.subviews.contains { ($0 as? NSButton)?.title == "雾墨" }, "visible frosted ink style")
    click("雾墨")
    try shot("frost")
    root.begin()
    verify(root.review?.finish == .frost, "finish carried to preview")
    try shot("frost-preview")
    let styledBytes = try root.review!.confirm(shareWhole: false)!
    try styledBytes.write(to: url("frost-output.png"))
    root.edit()
    click("纯黑")
    let original = root.plans[0].boxes[0]
    let mid = root.board.project(original.rect)
    let origin = CGPoint(x: mid.midX, y: mid.midY)
    let moved = CGPoint(x: origin.x + 18, y: origin.y + 14)
    root.board.start(origin)
    root.board.drag(moved)
    root.board.end(moved)
    verify(
      root.plans[0].boxes.count == 1 && root.plans[0].boxes[0].x0 > original.x0
        && root.plans[0].boxes[0].rect.size == original.rect.size,
      "move existing strip without adding another")
    root.undo()
    verify(root.plans[0].boxes == [original], "one undo restores previous position")
    verify(
      root.subviews.contains { ($0 as? Action)?.title == "标记必留区" }, "can mark a region to preserve")
    let rect = root.board.project(original.rect)
    root.board.start(origin)
    root.board.end(origin)
    root.board.start(CGPoint(x: rect.maxX, y: rect.maxY))
    root.board.end(CGPoint(x: rect.maxX + 30, y: rect.maxY + 14))
    let bigger = root.plans[0].boxes[0]
    verify(
      bigger.x0 == original.x0 && bigger.y0 == original.y0 && bigger.x1 > original.x1
        && bigger.y1 > original.y1, "drag the corner to resize")
    root.undo()
    func key(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) {
      let e = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "",
        charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
      root.board.keyDown(with: e)
    }
    key(48)
    key(124)
    key(126, .shift)
    verify(
      root.plans[0].boxes[0].x0 == original.x0 + 1 && root.plans[0].boxes[0].y0 == original.y0 - 10,
      "Tab and 1/10 pixel nudges")
    key(51)
    verify(root.plans[0].boxes.isEmpty, "delete selected")
    root.undo()
    root.undo()
    root.undo()
    verify(root.plans[0].boxes == [original], "undo nudges and delete")
    root.board.start(origin, forceNew: true)
    root.board.end(moved)
    verify(root.plans[0].boxes.count == 2, "stack overlapping masks with Shift")
    root.undo()
    click("标记必留区")
    drag(CGRect(x: 248, y: 410, width: 96, height: 90))
    verify(root.plans[0].keep.count == 1 && root.conflictPage == 0, "pin detects overlap")
    root.begin()
    verify(root.review == nil && root.board.marking, "conflict stops review")
    try shot("pin")
    click("删除")
    drag(CGRect(x: 238, y: 375, width: 230, height: 61))
    verify(root.conflictPage == nil && root.plans[0].keep.count == 1, "valid date stays visible")
    try shot("kept")
    root.begin()
    verify(root.review != nil, "valid pin allows preview")
    root.edit()
    root.undo()
    verify(root.plans[0].keep.isEmpty && root.plans[0].boxes == [original], "undo pin only")
    root.install(try Art.ticket(), "山湖旅舍 · 练习.png")
    drag(area)
    window.appearance = NSAppearance(named: .darkAqua)
    try shot("dark-editor")
    window.appearance = NSAppearance(named: .aqua)
    root.toggleFocus()
    try shot("focus")
    root.toggleFocus()
    root.busy = true
    root.refresh()
    try shot("busy")
    verify(root.board.locked && !root.board.previewing, "busy editor retains mask overlay")
    root.busy = false
    root.refresh()
    click("撤销")
    verify(root.plans[0].boxes.isEmpty, "undo")
    click("重做")
    let d = root.plans[0].boxes[0].rect
    verify(d.contains(area), "redo")
    click("预览并逐页核对")
    try shot("review")
    verify(root.canConfirm, "review can be confirmed before a failed rescan")
    root.recheckFailed = true
    root.refresh()
    let disabled = root.subviews.compactMap { $0 as? Action }.filter { !$0.isEnabled }.map(\.title)
    verify(
      !root.canConfirm && disabled.contains("复制处理图") && disabled.contains("确认并导出副本"),
      "simulated rescan failure blocks confirmation, copy and export")
    root.recheckFailed = false
    root.refresh()
    window.setContentSize(NSSize(width: 880, height: 608))
    root.refresh()
    try shot("review-small")
    window.setContentSize(frame.size)
    root.refresh()
    let real = try root.review!.confirm(shareWhole: false)!
    try real.write(to: url("practice.png"))
    if CommandLine.arguments.contains("--clipboard-test") {
      let pb = NSPasteboard.withUniqueName()
      defer { pb.releaseGlobally() }
      root.copyPreview(to: pb)
      let deadline = Date().addingTimeInterval(10)
      while root.busy && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
      }
      verify(!root.busy, "copy completed")
      verify(pb.data(forType: .png) == real, "isolated clipboard has exact protected data")
      let dest = Desk(frame: frame)
      dest.manualMode()
      dest.pastePicture(from: pb)
      verify(dest.doc?.pages[0].raster.rgb == root.review?.preview.rgb, "paste protected copy")
    } else {
      root.rememberExport()
    }
    click("返回修改")
    click("清空")
    drag(CGRect(x: 235, y: 465, width: 380, height: 60))
    root.begin()
    verify(!root.board.extra.isEmpty && !root.accepted, "new area requires explicit confirmation")
    try shot("expanded")
    window.setContentSize(NSSize(width: 880, height: 608))
    root.refresh()
    try shot("expanded-small")
    window.setContentSize(frame.size)
    root.refresh()
    if CommandLine.arguments.contains("--vision-test") {
      verify(
        root.subviews.contains { ($0 as? Action)?.title == "复扫本页" },
        "can scan the actual preview for residual phone")
    }
    click("允许新增公开区域")
    verify(root.accepted, "acknowledge disclosure")
    if CommandLine.arguments.contains("--vision-test") {
      // Fail before AppKit can open a modal error alert in an offscreen session.
      let exposed = try Scanner.residual(root.review!.preview, policy: root.rules)
      verify(
        exposed.contains { $0.categories.contains(.phone) },
        "standalone rescan detects exposed phone beside masked name")
      click("复扫本页")
      let deadline = Date().addingTimeInterval(30)
      while root.busy && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      }
      verify(
        !root.busy && !root.canConfirm && root.residue.contains { $0.kind == .phone },
        "rescan exposed phone prevents copy and export")
      try shot("residue")
    }
    click("补回上次遮挡")
    verify(
      Coverage.changes(from: root.prior![0], to: root.plans[0], size: root.board.pixels).isEmpty,
      "restore old while preserving new")
    root.undo()
    root.removeBox(CGPoint(x: 300, y: 470))
    verify(root.plans[0].boxes.isEmpty, "remove a single mask")
    root.prior = nil
    click("只公开框内")
    root.zoomBy(1.5)
    drag(CGRect(x: 69, y: 373, width: 642, height: 92))
    let v = root.plans[0].boxes[0].rect
    verify(
      v.minX >= 69 && v.minY >= 373 && v.maxX <= 711 && v.maxY <= 465 && v.width >= 640,
      "reveal while zoomed")
    try shot("zoom")
    root.zoomBy(0)
    root.begin()
    try shot("reveal")
    let doc = try Source.load(url("0.pdf"))
    root.install(doc, "三页测试文件.pdf")
    drag(CGRect(x: 150, y: 170, width: 526, height: 117))
    root.move(1)
    click("不导出此页")
    try shot("skip")
    root.move(0)
    verify(root.plans[1].omit && root.board.plan.boxes.count == 1, "page-local masks")
    root.begin()
    var r = root.review!
    _ = try r.confirm(shareWhole: false)
    root.review = r
    root.showPage()
    window.setContentSize(NSSize(width: 880, height: 608))
    root.refresh()
    try shot("unmarked")
    let b = root.subviews.compactMap { $0 as? Action }.first { $0.title == "确认并导出副本" }!
    verify(!b.isEnabled && root.board.locked, "unmarked locked")
    click("确认公开本页全部内容")
    verify(root.allowWhole, "confirm unmarked")
    root.edit()
    try shot("small")
    root.install(try Art.ticket(), "山湖旅舍 · 练习.png")
    root.board.start(root.board.project(CGRect(x: 70, y: 320, width: 1, height: 1)).origin)
    root.board.drag(root.board.project(CGRect(x: 240, y: 400, width: 1, height: 1)).origin)
    key(53)
    verify(root.board.tentative == nil && root.plans[0].boxes.isEmpty, "escape cancels the draft")
    root.zoomBy(2)
    let anchor = CGPoint(
      x: root.scroll.contentView.bounds.midX + 32, y: root.scroll.contentView.bounds.midY + 5)
    let beforeZoom = root.board.point(anchor)
    let relative = anchor.x - root.scroll.contentView.bounds.minX
    root.zoomBy(1.4, anchor: anchor)
    let resultX =
      root.board.project(CGRect(origin: beforeZoom, size: .zero)).minX
      - root.scroll.contentView.bounds.minX
    verify(abs(resultX - relative) < 1.1, "pinch zoom anchored to cursor")
    root.zoomBy(0)
    if CommandLine.arguments.contains("--vision-test") {
      window.setContentSize(frame.size)
      root.scan()
      let timeout = Date().addingTimeInterval(30)
      while root.busy && Date() < timeout {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      }
      verify(!root.busy && !root.plans[0].boxes.isEmpty, "scan and add suggestions in editor")
      try shot("auto")
      click("雾墨")
      try shot("auto-glass")
      root.begin()
      try shot("auto-preview")
      click("复扫本页")
      let deadline = Date().addingTimeInterval(30)
      while root.busy && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      }
      verify(
        !root.busy && root.canConfirm && root.residue.isEmpty,
        "no residual match in example under frosted ink")
      try root.review!.confirm(shareWhole: false)!.write(to: url("ticket.png"))
    }
    try styles(url("styles.png"))
    try styles(url("palette.png"), colors: true)
    print(
      "PASS layout bounds, pairwise control separation and unobscured canvas across all captures")
    print("SCREENS OK")
  }
  static func styles(_ file: URL, colors: Bool = false) throws {
    let variants = Finish.allCases.enumerated().map { idx, item in
      colors ? item.tinted(Ink.palette[[1, 2, 1, 3, 5, 4][idx]]) : item
    }
    let rect = try Raster.draw(1200, 654) { c in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      c.translateBy(x: 0, y: 654)
      c.scaleBy(x: 1, y: -1)
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      plate(CGRect(x: 0, y: 0, width: 1200, height: 654), NSColor(0xf6f6f2))
      NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance {
        transformed(50, 34, scale: 1.7) { wordmark(0, 0) }
        text(
          colors ? "你说遮什么，AI 来操作。" : "遮得干净，留得漂亮。", CGRect(x: 647, y: 34, width: 510, height: 52),
          28, .semibold, C.ink, .right)
        for (i, style) in variants.enumerated() {
          let x = 50 + (i % 2) * 572
          let y = 123 + (i / 2) * 174
          text(style.caption, CGRect(x: x, y: y, width: 180, height: 34), 21, .bold)
          text(
            style.scene, CGRect(x: x + 85, y: y, width: 440, height: 34), 17, .medium, C.muted,
            .right)
        }
      }
    }
    var composite = rect
    for (i, finish) in variants.enumerated() {
      let x = 50 + (i % 2) * 572
      let y = 169 + (i / 2) * 174
      let page = Source(
        pages: [.init(raster: composite, paper: composite.size)], image: true, warning: nil)
      var r = try Review(
        page, [Plan(boxes: [Box(x0: x, y0: y, x1: x + 526, y1: y + 94)])], finish: finish)
      composite = try Source.picture(r.confirm(shareWhole: false)!).pages[0].raster
    }
    try PackedPage(composite, paper: composite.size, image: true).png().write(to: file)
  }
}
