import AppKit

@main struct HandoffTests {
  static let dir = URL(fileURLWithPath: CommandLine.arguments[1])
  static func check(_ ok: Bool, _ title: String) {
    if !ok {
      print("FAIL", title)
      exit(1)
    }
    print("PASS", title)
  }
  static func rejected(_ body: () throws -> Void) -> Bool {
    do {
      try body()
      return false
    } catch { return true }
  }
  static func main() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    if CommandLine.arguments.contains("--challenge") {
      let cases = dir.appendingPathComponent("challenge")
      for folder in try FileManager.default.contentsOfDirectory(
        at: cases, includingPropertiesForKeys: nil
      )
      .filter({ $0.lastPathComponent.hasPrefix("G") }).sorted(by: { $0.path < $1.path }) {
        try autoreleasepool { try challenge(folder) }
      }
      return
    }
    let root = Desk(frame: NSRect(x: 0, y: 0, width: 1060, height: 708))
    let window = NSWindow(
      contentRect: root.frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.contentView = root
    window.appearance = NSAppearance(named: .aqua)
    func settle() {
      let deadline = Date().addingTimeInterval(70)
      while root.busy && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.03))
      }
      check(!root.busy, "local job finished")
    }
    func shot(_ view: NSView, _ name: String) throws {
      view.layoutSubtreeIfNeeded()
      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent(name + ".png"))
    }
    func button(_ id: String) -> Action? {
      root.subviews.first { $0.identifier?.rawValue == "partif." + id } as? Action
    }
    let stop = StopFlag()
    check(
      Handoff.reference("工单号:z-187") == "z-187" && Handoff.reference("q25") == nil,
      "only explicitly labeled case numbers")
    check(
      Handoff.recognized("version:1.45", at: 0) && Handoff.recognized("time:12:56", at: 1)
        && Handoff.recognized("errorcode:429", at: 2), "English field forms")
    for (slot, bad) in [
      (0, "版本待定"), (1, "时间25:65"), (1, "时间未知"), (2, "错误码e407错误码e408"), (2, "错误码未知"),
    ] {
      check(!Handoff.recognized(bad, at: slot), "reject invalid field \(slot)")
    }
    func sensitiveLink(_ line: String) -> Bool {
      var check = Handoff.LinkCheck()
      check.observe(line, Box(x0: 0, y0: 0, x1: 1, y1: 1))
      return check.flagged
    }

    let first = Box(x0: 10, y0: 20, x1: 300, y1: 45)
    for (row, expected) in [
      (Box(x0: 15, y0: 54, x1: 190, y1: 80), true),
      (Box(x0: 215, y0: 54, x1: 390, y1: 80), false),
      (Box(x0: 15, y0: 350, x1: 190, y1: 375), false),
    ] {
      var hint = Handoff.LinkCheck()
      hint.observe("https://example.org/report", first)
      hint.observe("?session=demo", row)
      check(hint.flagged == expected, "check only near aligned URL continuation")
    }
    for query in [
      "?session=demo", "?view=1&invite=demo", "#access_token=demo", "?x-amz-signature=demo",
    ] {
      check(sensitiveLink("https://example.org/" + query), "sensitive link hint")
    }
    for line in [
      "session=demo", "https://example.org/?page=1", "https://example.org/?invite=",
      "https://example.org/?session_count=2", "https://example.org/?invites=open",
    ] {
      check(!sensitiveLink(line), "ordinary link or no value")
    }
    check(button("handoff") == nil, "no group action for empty task")
    button("caseDemo")!.clicked()
    check(root.jobs.inputs.count == 3, "three sample inputs")
    root.executeTask()
    settle()
    try shot(root, "task")
    guard let set = root.jobs.receipt else { throw Issue("receipt") }
    print("DEMO", set.items.map { $0.code })
    check(button("handoff") != nil && set.blocks == 0, "group action on ready images")
    var group = try Handoff(set, mode: .support, stop: stop)
    let revision = root.jobs.revision
    var prompts = [String]()
    root.beginHandoff { panel in
      guard let field = panel.accessoryView?.subviews.compactMap({ $0 as? NSSecureTextField }).first
      else {
        return .alertFirstButtonReturn
      }
      field.stringValue = "E407"
      return .alertSecondButtonReturn
    }
    settle()
    check(
      root.jobs.selected == 2 && root.jobs.failed && !root.jobs.status.contains("407"),
      "word check selects item without echoing the term")
    var warned = false
    root.chooseTaskOutput { alert in
      warned = alert.messageText.contains("疑点")
      return .alertFirstButtonReturn
    }
    check(
      warned && !root.busy && !root.jobs.attempted,
      "separate warning before draft after flagged group")
    try shot(root, "flag")
    let pair = Workset(brief: set.brief, items: Array(set.items.prefix(2)))
    let two = try Handoff(pair, mode: .common, stop: stop)
    check(
      two.images.count == 2 && two.strip != nil, "two-image generic flow without required fields")
    root.beginHandoff { a in
      if a.messageText.contains("之前有疑点") {
        warned = false
        return .alertSecondButtonReturn
      }
      prompts.append(a.messageText)
      if prompts.count == 1 { return .alertThirdButtonReturn }
      if prompts.count == 3 {
        return .init(rawValue: NSApplication.ModalResponse.alertThirdButtonReturn.rawValue + 1)
      }
      if a.messageText.contains("一起交付") {
        a.layout()
        if let content = a.window.contentView { try! shot(content, "summary") }
        return .alertFirstButtonReturn
      }
      if prompts.count == 2 {
        a.layout()
        if let content = a.window.contentView { try! shot(content, "preview") }
      }
      return .alertSecondButtonReturn
    }
    settle()
    check(
      prompts.count == 7 && prompts[1] == prompts[3] && prompts[2] == prompts[4]
        && prompts[5].contains("错误码") && prompts[6].contains("一起交付"),
      "review, back, recheck and cancel at summary")
    check(
      !warned && root.jobs.groupIssues[2] != nil,
      "earlier warning survives weaker check and cancellation")
    check(root.jobs.saved.isEmpty && !root.jobs.attempted, "no normal save state changed")
    let parent = dir.appendingPathComponent("screen")
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
    group.checked()
    check(
      rejected { try group.save(in: parent, folder: "partial") }, "cannot save unfinished review")
    group.checked()
    group.checked()
    group.back()
    check(!group.finished, "going back revokes completion")
    group.checked()
    check(
      rejected {
        try group.save(in: parent, folder: "failed") { data, url in
          if url.lastPathComponent.hasSuffix("02.png") { throw Issue("simulated interruption") }
          try data.write(to: url)
        }
      }, "write interruption")
    check(
      rejected {
        try group.save(in: parent, folder: "damaged") { _, url in
          try Data([0]).write(to: url)
        }
      }, "corruption")
    let left = try FileManager.default.contentsOfDirectory(atPath: parent.path)
    check(left.isEmpty, "cancel and failed writes leave no output")
    root.saveHandoff(group, in: parent, revision: revision)
    settle()
    let folders = try FileManager.default.contentsOfDirectory(atPath: parent.path)
    check(folders.count == 1 && folders[0].hasPrefix("partif-整组-"), "new reviewed folder")
    check(rejected { try group.save(in: parent, folder: folders[0]) }, "never replace directory")
    for (i, data) in group.images.enumerated() {
      let output = parent.appendingPathComponent(folders[0]).appendingPathComponent(Handoff.name(i))
      check(try Data(contentsOf: output) == data, "exact PNG \(i+1)")
    }
    check(
      group.strip != nil && root.jobs.groupFolder == folders.first, "strip present and group status"
    )
    root.saveHandoff(group, in: parent, revision: revision, joined: true)
    settle()
    check(root.jobs.groupFolder?.hasPrefix("partif-长图-") == true, "strip save")
    try shot(root, "saved")
    var broken = set
    broken.items[1].bytes = nil
    check(rejected { _ = try Handoff(broken, mode: .visual, stop: stop) }, "blocked item")
    broken.items[1].bytes = set.items[0].bytes
    check(rejected { _ = try Handoff(broken, mode: .visual, stop: stop) }, "duplicate output")
    broken = set
    broken.items[0].image = false
    check(rejected { _ = try Handoff(broken, mode: .visual, stop: stop) }, "no PDF")
    broken = set
    broken.items[2].bytes = group.images[0]
    broken.items[0].bytes = group.images[2]
    broken.items[2].code = "manual_review"
    check(
      rejected { _ = try Handoff(broken, mode: .support, stop: stop) },
      "manual change is checked again")
    let cancelled = StopFlag()
    cancelled.cancel()
    check(rejected { _ = try Handoff(set, mode: .support, stop: cancelled) }, "cancel stops group")
    root.jobs.saved = [1, 2]
    root.jobs.attempted = true
    root.beginHandoff { _ in fatalError("skipped item shown") }
    check(root.jobs.failed, "skipped or unverified cannot be included")
    root.jobs.saved = []
    root.jobs.attempted = false
    root.jobs.withdraw(1)
    check(!root.matchesHandoff(revision), "withdrawal invalidates review")
    root.jobs.receipt = set
    root.saveHandoff(group, in: parent, revision: revision)
    check(!root.busy, "same bytes in another revision cannot use old approval")
    var presented = 0
    root.beginHandoff { _ in
      presented += 1
      if presented == 1 { return .alertSecondButtonReturn }
      root.jobs.receipt = set
      return .alertSecondButtonReturn
    }
    settle()
    check(presented == 2, "mid-preview replacement stops review")
    root.beginHandoff { panel in
      guard let field = panel.accessoryView?.subviews.compactMap({ $0 as? NSSecureTextField }).first
      else {
        return .alertFirstButtonReturn
      }
      field.stringValue = "操作"
      return .alertSecondButtonReturn
    }
    settle()
    check(
      root.jobs.groupIssues.keys.sorted() == [0, 1] && root.jobs.selected == 0,
      "all implicated images in one scan")
    check(
      root.jobs.status.contains("2 张") && !root.jobs.status.contains("操作"),
      "summary exposes only count")
    try shot(root, "multiple")
    button("nextIssue")?.clicked()
    check(root.jobs.selected == 1 && root.jobs.nextGroupIssue == 0, "next issue and wrap")
    let before = root.jobs.revision
    root.jobs.withdraw(1)
    check(
      !root.matchesHandoff(before) && root.jobs.groupIssues.keys.sorted() == [0],
      "editing revokes approval and keeps other warnings")
    root.jobs.receipt = set
    check(root.jobs.groupIssues.keys.sorted() == [0], "no revival of replaced warning")
    root.jobs.receipt = nil
    check(root.jobs.groupIssues.isEmpty, "new task clears all reminders")
    root.jobs.receipt = set
    for invalid in [[0, 0, 2], [0, 2], [-1, 0, 1], [0, 1, 3]] {
      check(
        rejected { _ = try Handoff(set, mode: .visual, stop: stop, order: invalid) },
        "reject invalid delivery order")
    }
    let arranged = [2, 0, 1]
    var steps = [Int]()
    var sortedSummary = false
    root.beginHandoff { panel in
      if let arrange = panel.accessoryView?.subviews.first(where: {
        $0 is NSButton && !($0 is NSPopUpButton)
      }) as? NSButton {
        arrange.state = .on
        panel.layout()
        try! shot(panel.window.contentView!, "choose")
        return .alertSecondButtonReturn
      }
      if let grid = panel.accessoryView as? HandoffOrder {
        let move = grid.subviews.compactMap { $0 as? NSPopUpButton }[2]
        move.selectItem(at: 0)
        _ = move.sendAction(move.action, to: move.target)
        check(grid.slots == arranged, "moving one thumbnail shifts its neighbors")
        panel.layout()
        try! shot(panel.window.contentView!, "arrange")
        return .alertSecondButtonReturn
      }
      if panel.messageText.contains("一起交付") {
        sortedSummary = panel.informativeText.contains("3 → 1 → 2")
        return .alertFirstButtonReturn
      }
      steps.append(root.jobs.selected)
      return .alertSecondButtonReturn
    }
    settle()
    check(
      steps == arranged && sortedSummary && root.jobs.groupFolder == nil,
      "map previews to source and cancel")
    check(root.jobs.receipt?.items.compactMap(\.bytes) == group.images, "task order is intact")
    var changed = try Handoff(set, mode: .common, stop: stop, order: arranged)
    check(changed.images == arranged.map { group.images[$0] }, "reorder copies only")
    while !changed.finished { changed.checked() }
    root.saveHandoff(changed, in: parent, revision: root.jobs.revision)
    settle()
    check(
      root.jobs.groupOrder == arranged && root.ticketCopy(set.items[2]).detail.contains("0001.png"),
      "saved receipt indexes exported names by source")
    let moved = parent.appendingPathComponent(root.jobs.groupFolder!)
    for (i, slot) in arranged.enumerated() {
      check(
        try Data(contentsOf: moved.appendingPathComponent(Handoff.name(i))) == group.images[slot],
        "verify ordered data")
    }
    try shot(root, "ordered")
    check(
      rejected { _ = try Handoff(set, mode: .support, stop: stop, order: arranged) },
      "strict fields checked in delivery order")
    do {
      _ = try Handoff(set, mode: .common, stop: stop, excluded: "e407", order: arranged)
      check(false, "visible term after moving")
    } catch let p as Handoff.Problem {
      check(p.slot == 2, "moved warning points to original item")
    }
    root.jobs.withdraw(2)
    check(
      root.jobs.groupOrder.isEmpty && root.jobs.groupFolder == nil,
      "revoke reordered receipt when editing")
    let base = dir.appendingPathComponent("cases")
    root.jobs.release()
    root.jobs.profile = nil
    root.jobs.inputs = (1...3).map {
      LocalInput.file(base.appendingPathComponent("phone/\($0).png"))
    }
    root.jobs.field.stringValue = "用海蓝纯色遮住邮箱和电话"
    root.executeTask()
    settle()
    let strict = root.jobs.receipt!
    check(
      strict.blocks == 2 && strict.items[0].code == "missing_target",
      "mixed set does not change per-file contract")
    check(button("mixed") != nil && button("handoff") == nil, "mixed set suggestion only")
    try shot(root, "mixed")
    let prior = root.jobs.revision
    root.retryMixed { panel in
      panel.layout()
      try! shot(panel.window.contentView!, "explain")
      return .alertFirstButtonReturn
    }
    check(
      root.jobs.revision == prior && !root.busy && root.jobs.receipt?.blocks == 2,
      "cancel keeps all requirements")
    root.jobs.attempted = true
    check(root.jobs.mixedAlternative == nil, "no retry after save")
    root.jobs.attempted = false
    for command in ["遮住邮箱和路径", "遮住邮箱和电话，保留时间"] {
      let b = try Brief.parse(command)
      var rows = strict.items
      rows[1].counts["路径"] = 1
      root.jobs.field.stringValue = command
      root.jobs.receipt = Workset(brief: b, items: rows)
      check(
        root.jobs.mixedAlternative == nil, "no suggestion if category not covered or keep required")
    }
    root.jobs.field.stringValue = strict.brief.command
    root.jobs.receipt = strict
    root.jobs.withdraw(1)
    check(root.jobs.mixedAlternative == nil, "manual work never replaced")
    root.jobs.receipt = strict
    root.retryMixed { _ in
      root.jobs.receipt = strict
      return .alertSecondButtonReturn
    }
    check(!root.busy && root.jobs.receipt?.blocks == 2, "ignore out-of-date retry")
    root.retryMixed { _ in .alertSecondButtonReturn }
    settle()
    check(
      root.jobs.receipt?.blocks == 0 && root.jobs.receipt?.brief.targets.isEmpty == true
        && root.jobs.receipt?.brief.finish.caption == strict.brief.finish.caption,
      "explicit change reruns all files and preserves style")
    check(
      root.jobs.saved.isEmpty && root.jobs.groupFolder == nil && button("handoff") != nil,
      "fresh review required after request change")
    root.jobs.release()
    root.jobs.inputs = [.file(dir.appendingPathComponent("uncertain.png"))]
    root.jobs.field.stringValue = "遮住常规隐私"
    root.executeTask()
    settle()
    let noOutput = root.jobs.receipt!.items[0]
    check(
      noOutput.code == "ambiguous_field" && noOutput.bytes == nil
        && noOutput.edit?.original[0].boxes.count == 2,
      "held draft retains matches after doubtful label")
    let unattended = try Workset.prepare(root.jobs.inputs, brief: Brief.parse("遮住常规隐私"), stop: stop)
    check(
      unattended.items[0].code == "ambiguous_field" && unattended.ready.isEmpty,
      "unattended path remains blocked")
    root.openRepair()
    settle()
    check(
      root.smallRows.count == 1 && !root.longView && root.plans[0].boxes.count == 2,
      "two draft locations, one review hint")
    let pending = root.plans
    try shot(root, "holding")
    root.nextSmallRow()
    check(
      root.board.smallHint != nil && root.plans == pending && root.review == nil,
      "locate ambiguous row without changing draft")
    try shot(root, "doubt")
    root.returnToTask(stash: true)
    check(root.jobs.receipt?.ready.isEmpty == true, "stash after locating does not approve")
    for folder in try FileManager.default.contentsOfDirectory(
      at: base, includingPropertiesForKeys: nil
    ).sorted(by: { $0.path < $1.path }) {
      try autoreleasepool { try benchmark(folder) }
    }
  }

  static func challenge(_ folder: URL) throws {
    let inputs = (1...3).map { LocalInput.file(folder.appendingPathComponent("\($0).png")) }
    let stop = StopFlag()
    for (tag, cmd) in [("email", "遮住邮箱"), ("standard", "遮住常规隐私")] {
      let work = try Workset.prepare(inputs, brief: Brief.parse(cmd), stop: stop, editable: true)
      if !work.ready.isEmpty { _ = try work.saveNewFolder(folder.appendingPathComponent(tag)) }
      if tag == "standard" && work.blocks == 0 {
        // Known correct permutation is supplied by the operator, never inferred by Partif.
        if let num = Int(folder.lastPathComponent.dropFirst()), (1...48).contains(num), num % 8 == 2
        {
          var fixed = try Handoff(work, mode: .common, stop: stop, order: [0, 2, 1])
          while !fixed.finished { fixed.checked() }
          try fixed.save(in: folder, folder: "ordered")
          try fixed.save(in: folder, folder: "ordered-strip", joined: true)
        }
        // Simulate a user who knows one internal name before starting.
        // Use the same term on all groups in a language, including negatives.
        let en = ["G17", "G18", "G19", "G20", "G21", "G22", "G23", "G24"].contains(
          folder.lastPathComponent)
        for excluded in ["", en ? "oregano" : "五月专案"] {
          let key = excluded.isEmpty ? "common" : "with-term"
          do {
            var checked = try Handoff(work, mode: .common, stop: stop, excluded: excluded)
            while !checked.finished { checked.checked() }
            try checked.save(in: folder, folder: key)
            print(folder.lastPathComponent, key, "pending")
          } catch let failure as Handoff.Problem {
            print(folder.lastPathComponent, key, failure.note)
          }
        }
      }
      var outcome = "缺少副本"
      if work.blocks == 0 {
        do {
          var group = try Handoff(work, mode: .support, stop: stop)
          while !group.finished { group.checked() }  // blind pixel evaluation only
          try group.save(in: folder, folder: tag + "-guided")
          if group.strip != nil { try group.save(in: folder, folder: tag + "-strip", joined: true) }
          outcome = "待目检"
        } catch let failure as Handoff.Problem {
          outcome = failure.note
        } catch { outcome = "未完成识别或写入" }
      }
      print(folder.lastPathComponent, tag, work.items.map(\.code), outcome)
      fflush(stdout)
    }
  }

  static func benchmark(_ folder: URL) throws {
    let inputs = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil
    )
    .filter { $0.pathExtension == "png" }.sorted { $0.path < $1.path }.map(LocalInput.file)
    let stop = StopFlag()
    let brief = try Brief.parse("遮住邮箱")
    let plain = try Workset.prepare(inputs, brief: brief, stop: stop, editable: true)
    let all = try Workset.prepare(inputs, brief: Brief.parse("遮住邮箱，保留版本和时间和错误码"), stop: stop)
    var each = Workset(brief: brief)
    for (i, input) in inputs.enumerated() {
      let result = try Workset.prepare(
        [input], brief: Brief.parse("遮住邮箱，保留" + Handoff.fields[i]), stop: stop)
      var draft = Draft(index: i + 1)
      draft.bytes = result.items[0].bytes
      draft.image = true
      each.items.append(draft)
    }
    for (tag, set) in [("plain", plain), ("all", all), ("each", each)] where !set.ready.isEmpty {
      _ = try set.saveNewFolder(folder.appendingPathComponent(tag))
    }
    let start = Date()
    var reason = "pending"
    do {
      var test = try Handoff(plain, mode: .support, stop: stop)
      // Only for pixel comparison. This simulates approval, not user consent.
      while !test.finished { test.checked() }
      try test.save(in: folder, folder: "guided")
      try test.save(in: folder, folder: "strip", joined: true)
    } catch let e as Handoff.Problem { reason = e.note }
    print(
      "CASE", folder.lastPathComponent, plain.ready.count, all.ready.count, each.ready.count,
      Int(-start.timeIntervalSinceNow * 1000), reason)
  }
}
