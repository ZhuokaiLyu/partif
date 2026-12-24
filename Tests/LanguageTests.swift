import AppKit

@main struct LanguageTests {
  static func main() throws {
    AppLanguage.select(.zhHans)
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
    func english(_ str: String) {
      guard str.range(of: #"[㐀-䶿一-鿿豈-﫿]"#, options: .regularExpression) == nil else {
        print("FAIL English UI:", str)
        exit(1)
      }
    }
    func inspect(_ view: NSView) {
      guard !view.isHidden else { return }
      if let b = view as? NSButton { english(b.accessibilityLabel() ?? b.title) }
      if let m = view as? NSPopUpButton { m.itemTitles.forEach(english) }
      if let field = view as? NSTextField { english(field.stringValue) }
      english(view.toolTip ?? "")
      view.subviews.forEach(inspect)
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
      if AppLanguage.isEnglish { inspect(root) }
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
    let owner = Controller()
    owner.window = window
    owner.desk = root
    try shot("tasks-zh")
    func switchTo(_ name: String) {
      let action = NSSelectorFromString(name)
      verify(owner.responds(to:action), "language action")
      owner.perform(action)
    }
    switchTo("useEnglish")
    verify(AppLanguage.current == .english && NSApp.mainMenu?.item(withTitle:"File") != nil, "English menu")
    verify(root.jobs.field.stringValue == Brief.englishSupportExample, "English instruction")
    for key in Array(englishUI.keys) + Array(additionalUI.keys) {
      english(T(key))
    }
    for field in Kind.allCases { english(T(field.rawValue)) }
    for field in Brief.labels { english(T(field)) }
    for key in ["第 12 页无匹配","第 3 页请核对昵称、引用和正文边界","未找到姓名、电话",
                "第 2 页姓名疑似断行或缺值，请对照原件手动框选","本页没有遮挡。请明确确认是否公开整页。"] {
      english(T(key))
    }
    for kind in Texture.allCases {
      for color in Ink.palette { english(T(Finish(kind, color).caption)) }
    }
    for profile in [StyleProfile.basic, StyleProfile(mode:.suggest, favorite:"海蓝雾墨",allowed:["松绿胶带"])] {
      let (panel, read) = root.policyForm(profile)
      inspect(panel)
      english(TaskSession.exportInstructions(profile))
      let after = read()
      verify(after.favorite == profile.favorite && after.allowed == profile.allowed && after.mode == profile.mode,
             "localized menu preserves profile keys")
    }
    verify(Desk.keepOptions.contains(["错误码"]), "canonical keep fields")
    for node in NSApp.mainMenu!.items {
      for item in node.submenu?.items ?? [] {
        if item.target === owner { _ = owner.validateMenuItem(item) }
        english(item.title)
      }
    }
    inspect(RuleOptions(policy: Policy(), canUseTemplate: true, batch: true, finish: .solid))
    for option in [NSApplication.ModalResponse.alertSecondButtonReturn, .alertThirdButtonReturn] {
      var dialogs = 0
      root.jobs.feedback.present { alert in
        dialogs += 1
        english(alert.messageText)
        english(alert.informativeText)
        alert.buttons.forEach { english($0.title) }
        if let view = alert.accessoryView { inspect(view) }
        return dialogs == 1 ? option : .alertFirstButtonReturn
      }
      verify(dialogs == 2, "English feedback dialog")
    }
    try shot("tasks-en")
    root.taskExample(support:true)
    let cmd = root.jobs.field.stringValue
    verify(cmd == Brief.englishSupportExample, "sample instruction")
    try shot("loaded-en")
    switchTo("useChinese")
    verify(root.jobs.field.stringValue == Brief.supportExample, "Chinese sample instruction")
    switchTo("useEnglish")
    inspect(root)
    root.executeTask()
    settle()
    try shot("result-en")
    switchTo("useChinese")
    verify(root.jobs.receipt?.masks == 2, "language change preserves results")
    switchTo("useEnglish")
    inspect(root)
    verify(root.jobs.receipt?.ready.count == 1 && root.jobs.receipt?.masks == 2,"support sample ready")
    let count = root.jobs.inputs.count
    root.jobs.field.stringValue = "Also hide phone numbers."
    switchTo("useChinese")
    verify(AppLanguage.current == .zhHans && NSApp.mainMenu?.item(withTitle:"文件") != nil,"Chinese menu")
    verify(root.jobs.inputs.count == count && root.jobs.field.stringValue == "Also hide phone numbers.", "keep edits and inputs")
    switchTo("useEnglish")
    let alert = Handoff.Problem(slot: 0, note: "第 2 张有内部标记，请核对可公开范围")
    english(translatedState(alert.note))
    let samples = try (0...2).map { LocalInput.memory(try Art.supportTicket(step:$0)) }
    let trio = try Workset.prepare(samples, brief:try Brief.parse("Hide email addresses and file paths."), stop:StopFlag())
    verify(trio.ready.count == 3 && trio.masks == 6, "English support trio OCR")
    let group = try Handoff(trio, mode:.support, stop:StopFlag())
    english(group.prompt)
    let bill = try Art.bill(1)
    try NSBitmapImageRep(cgImage:bill.pages[0].raster.cgImage).representation(using:.png,properties:[:])!.write(to:url("invoice-en.png"))
    let invoice = try Scanner.suggest(.invoice,on:bill.pages[0].raster,finish:.solid)
    verify(invoice?.boxes.count == 3, "English invoice readback")
    root.manualMode()
    try shot("manual-en")
    root.example()
    try shot("edit-en")
    let booking = try Workset.prepare([.memory(try Art.ticket())], brief:try Brief.parse("Hide names and phone numbers."), stop:StopFlag())
    verify(booking.ready.count == 1 && booking.masks == 2, "English booking OCR")
    let card = EvidenceView(frame:frame)
    window.contentView = card
    card.example()
    card.quick()
    card.review()
    inspect(card)
    let demo = card.session.preview!.shown
    try NSBitmapImageRep(cgImage:demo.cgImage).representation(using:.png,properties:[:])!.write(to:url("error-en.png"))
    card.back()
    card.chat()
    inspect(card)
    card.quick()
    card.review()
    verify(!card.saveButton.isEnabled && card.session.boxes.count == 2,"English review gate")
    inspect(card)
    card.confirm()
    inspect(card)
    verify(card.saveButton.isEnabled,"English approval")
    let rep = card.bitmapImageRepForCachingDisplay(in:card.bounds)!
    card.cacheDisplay(in:card.bounds,to:rep)
    try rep.representation(using:.png,properties:[:])!.write(to:url("card-en.png"))
    AppLanguage.select(.zhHans)
  }
}
