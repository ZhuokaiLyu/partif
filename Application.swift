import AppKit

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
  var window: NSWindow!
  var desk: Desk!
  var closing = false
  var pendingFiles = [URL]()

  @objc private func useChinese() { changeLanguage(.zhHans) }
  @objc private func useEnglish() { changeLanguage(.english) }
  private func changeLanguage(_ language: AppLanguage) {
    AppLanguage.select(language)
    installMenu()
    window.title = T("Partif · 离线打码")
    desk.refresh()
  }

  private func installMenu() {
    let main = NSMenu()
    func menu(_ name: String) -> NSMenu {
      let item = main.addItem(withTitle: T(name), action: nil, keyEquivalent: "")
      let menu = NSMenu(title: T(name))
      item.submenu = menu
      return menu
    }
    func item(
      _ menu: NSMenu, _ name: String, _ command: Selector, _ key: String,
      _ modifiers: NSEvent.ModifierFlags = [.command]
    ) {
      let it = menu.addItem(withTitle: T(name), action: command, keyEquivalent: key)
      it.target = self
      it.keyEquivalentModifierMask = modifiers
    }
    let app = menu("partif")
    app.addItem(withTitle: T("关于 partif"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    item(app, "体验反馈与本次统计…", #selector(feedback), ",", [.command, .shift])
    item(app, "partif 使用说明", #selector(help), "?")
    let language = NSMenu(title: T("语言"))
    let languageItem = NSMenuItem(title: T("语言"), action: nil, keyEquivalent: "")
    languageItem.submenu = language
    let zh = language.addItem(withTitle: T("简体中文"), action: #selector(useChinese), keyEquivalent: "")
    let en = language.addItem(withTitle: T("英语"), action: #selector(useEnglish), keyEquivalent: "")
    zh.target = self; en.target = self
    zh.state = AppLanguage.current == .zhHans ? .on : .off
    en.state = AppLanguage.current == .english ? .on : .off
    app.addItem(languageItem)
    app.addItem(.separator())
    app.addItem(withTitle: T("隐藏 partif"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(withTitle: T("退出 partif"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let file = menu("文件")
    item(file, "仅公开所选 PNG…", #selector(fragments), "e", [.command, .shift])
    item(file, "输入处理指令", #selector(instruction), "l")
    item(file, "执行处理指令", #selector(execute), "\r")
    item(file, "停止任务", #selector(stop), ".")
    file.addItem(.separator())
    item(file, "打开…", #selector(choose), "o"); item(file, "批量处理…", #selector(pickBatch), "b")
    file.addItem(.separator())
    item(file, "自动识别", #selector(scan), "r")
    item(file, "粘贴截图", #selector(pastePicture), "v", [.command, .shift])
    item(file, "标记必留区", #selector(pin), "k"); item(file, "预览成品", #selector(review), "s")
    item(file, "关闭文件", #selector(resetFile), "w")
    let edit = menu("编辑")
    item(edit, "撤销本页修改", #selector(undo), "z"); item(edit, "重做本页修改", #selector(redo), "z", [.command, .shift])
    edit.addItem(.separator())
    edit.addItem(withTitle:T("剪切"),action:#selector(NSText.cut(_:)),keyEquivalent:"x")
    edit.addItem(withTitle:T("复制"),action:#selector(NSText.copy(_:)),keyEquivalent:"c")
    edit.addItem(withTitle:T("粘贴"),action:#selector(NSText.paste(_:)),keyEquivalent:"v")
    edit.addItem(withTitle:T("全选"),action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
    let view = menu("显示")
    item(view,"放大",#selector(zoomIn),"="); item(view,"缩小",#selector(zoomOut),"-")
    item(view,"适应窗口",#selector(fit),"0"); item(view,"上一页",#selector(prev),"[")
    item(view,"下一页",#selector(next),"]"); item(view,"显示或收起工具栏",#selector(focus),"\\")
    let wm = menu("窗口")
    wm.addItem(withTitle:T("最小化"),action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
    wm.addItem(withTitle:T("缩放"),action:#selector(NSWindow.performZoom(_:)),keyEquivalent:"")
    NSApp.windowsMenu = wm
    NSApp.mainMenu = main
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let rect = NSRect(x: 0, y: 0, width: 1120, height: 732)
    window = NSWindow(
      contentRect: rect, styleMask: [.titled, .closable, .resizable, .miniaturizable],
      backing: .buffered, defer: false)
    window.title = T("Partif · 离线打码")
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.backgroundColor = .windowBackgroundColor
    window.collectionBehavior.insert(.fullScreenPrimary)
    window.isRestorable = false
    window.isReleasedWhenClosed = false
    window.contentMinSize = NSSize(width: 880, height: 608)
    window.tabbingMode = .disallowed
    desk = Desk(frame: rect)
    desk.openFragments = { [weak self] in self?.fragments() }
    window.contentView = desk
    window.delegate = self
    window.center()
    /* Menu construction is centralized so a language change can apply immediately.
    let main = NSMenu()
    func menu(_ name: String) -> NSMenu {
      let item = main.addItem(withTitle: name, action: nil, keyEquivalent: "")
      let menu = NSMenu(title: name)
      item.submenu = menu
      return menu
    }
    func item(
      _ menu: NSMenu, _ name: String, _ command: Selector, _ key: String,
      _ modifiers: NSEvent.ModifierFlags = [.command]
    ) {
      let it = menu.addItem(withTitle: name, action: command, keyEquivalent: key)
      it.target = self
      it.keyEquivalentModifierMask = modifiers
    }
    let app = menu("partif")
    app.addItem(
      withTitle: "关于 partif", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "")
    item(app, "体验反馈与本次统计…", #selector(feedback), ",", [.command, .shift])
    item(app, "partif 使用说明", #selector(help), "?")
    app.addItem(.separator())
    app.addItem(
      withTitle: "隐藏 partif", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(
      withTitle: "退出 partif", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let file = menu("文件")
    item(file, "仅公开所选 PNG…", #selector(fragments), "e", [.command, .shift])
    item(file, "输入处理指令", #selector(instruction), "l")
    item(file, "执行处理指令", #selector(execute), "\r")
    item(file, "停止任务", #selector(stop), ".")
    file.addItem(.separator())
    item(file, "打开…", #selector(choose), "o")
    item(file, "批量处理…", #selector(pickBatch), "b")
    file.addItem(.separator())
    item(file, "自动识别", #selector(scan), "r")
    item(file, "粘贴截图", #selector(pastePicture), "v", [.command, .shift])
    item(file, "标记必留区", #selector(pin), "k")
    item(file, "预览成品", #selector(review), "s")
    item(file, "关闭文件", #selector(resetFile), "w")
    let edit = menu("编辑")
    item(edit, "撤销本页修改", #selector(undo), "z")
    item(edit, "重做本页修改", #selector(redo), "z", [.command, .shift])
    edit.addItem(.separator())
    edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    let view = menu("显示")
    item(view, "放大", #selector(zoomIn), "=")
    item(view, "缩小", #selector(zoomOut), "-")
    item(view, "适应窗口", #selector(fit), "0")
    item(view, "上一页", #selector(prev), "[")
    item(view, "下一页", #selector(next), "]")
    item(view, "显示或收起工具栏", #selector(focus), "\\")
    let wm = menu("窗口")
    wm.addItem(
      withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    wm.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    NSApp.windowsMenu = wm
    NSApp.mainMenu = main */
    installMenu()
    if CommandLine.arguments.contains("--self-test") {
      do {
        // Noninteractive test of the packaged application. No supplied file paths are used.
        guard Art.lens != nil else { throw Issue("无法渲染内置示例的玻璃效果") }
        guard desk.agentMode, try Brief.parse(Brief.example).finish.ink == Ink.palette[1] else {
          throw Issue("指令初始化失败")
        }
        let english = try Brief.parse(Brief.englishSupportExample)
        let revised = try Brief.resolve("Also hide phone numbers.", previous: english)
        let restyled = try Brief.resolve("Change to pine green tape.", previous: english)
        guard english.targets == [.mail, .path], english.keep == ["错误码"],
          revised.targets == [.mail, .path, .phone], restyled.finish.texture == .tape,
          restyled.finish.ink.name == "松绿",
          (try? Brief.parse("Hide billing email addresses, keep invoice numbers.")) == nil,
          (try? Brief.parse("遮住邮箱和路径，保留错误码"))?.targets == [.mail, .path]
        else { throw Issue("中英文安全指令回归失败") }
        print("PASS packaged app: strict English instruction and original Chinese instruction")
        let simulated = try Workset.prepare(
          [.memory(try Art.ticket())], brief: try Brief.parse(Brief.example), stop: StopFlag())
        guard simulated.ready.count == 1, simulated.masks == 2 else { throw Issue("任务模式示例检查失败") }
        print("PASS packaged app: AI task, local Vision, name and phone, verified two masks")
        let support = try Workset.prepare(
          [.memory(try Art.supportTicket())], brief: try Brief.parse(Brief.supportExample), stop: StopFlag())
        guard support.ready.count == 1, support.masks == 2 else { throw Issue("报错示例检查失败") }
        print("PASS packaged app: email, path, required error code")
        let bill = try Art.bill(1)
        guard let plan = try Scanner.suggest(.invoice,on:bill.pages[0].raster,finish:.solid),
          plan.reveal, plan.boxes.count == 3, plan.keep == plan.boxes else {
          throw Issue("账单三项复读失败")
        }
        var limited = try Review(bill,[plan])
        guard try limited.confirm(shareWhole:false) != nil else { throw Issue("账单副本核验失败") }
        print("PASS packaged app: bill preview, three protected fields, limited disclosure")
        desk.manualMode()
        desk.example()
        guard desk.doc != nil else { throw Issue("示例初始化失败") }
        let f = desk.board.project(CGRect(x: 245, y: 460, width: 430, height: 170))
        desk.board.start(f.origin)
        desk.board.end(CGPoint(x: f.maxX, y: f.maxY))
        guard desk.plans[0].boxes.count == 1 else { throw Issue("画框测试失败") }
        var test = try Review(desk.doc!, desk.plans)
        guard let png = try test.confirm(shareWhole: false) else { throw Issue("导出测试失败") }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString + ".png")
        try Disk.save(png, to: target, image: true)
        let d = try Source.load(target)
        try FileManager.default.removeItem(at: target)
        guard d.pages[0].raster.rgb == test.preview.rgb else { throw Issue("成品像素不一致") }
        print(
          "PASS packaged app: off-screen window, example, selection, PNG save/readback, decoded RGB"
        )
        let detected = try Scanner.find(desk.doc!.pages[0].raster, policy: Policy())
        guard detected.contains(where: { $0.kind == .phone }) else { throw Issue("未在示例中匹配电话") }
        print("PASS packaged app: local Vision, demo telephone, hit count", detected.count)
        let fragments = EvidenceView(frame:rect)
        fragments.chat()
        fragments.quick()
        fragments.review()
        guard fragments.session.preview != nil, fragments.session.boxes.count == 2,
              !fragments.session.approved, !fragments.saveButton.isEnabled else { throw StrictPNG.bad }
        fragments.confirm()
        guard fragments.saveButton.isEnabled else { throw StrictPNG.bad }
        fragments.back()
        guard fragments.session.preview == nil, !fragments.saveButton.isEnabled else { throw StrictPNG.bad }
        print("PASS packaged app: two selected fragments, review, approval and cancellation")
        exit(0)
      } catch {
        print("FAIL", error)
        exit(1)
      }
    }
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(desk)
    NSApp.activate()
    if !pendingFiles.isEmpty {
      receive(pendingFiles)
      pendingFiles = []
    }
  }
  func application(_ application: NSApplication, open urls: [URL]) {
    if desk == nil { pendingFiles.append(contentsOf: urls) } else { receive(urls) }
  }
  func receive(_ urls: [URL]) {
    guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL }) else { return }
    guard !desk.busy, desk.repair == nil, NSApp.modalWindow == nil else {
      NSSound.beep()
      return
    }
    if desk.agentMode {
      desk.stage(urls)
      return
    }
    if urls.count == 1 {
      desk.open(urls[0])
    } else if desk.review == nil {
      desk.startBatch(urls)
    } else {
      _ = desk.alert("请先结束预览", "返回修改或关闭文件后可批量处理。")
    }
  }
  // Keep the original task and its approval state separate from the single-PNG workflow.
  private weak var fragmentWindow: NSWindow?
  @objc func fragments() {
    guard !desk.busy, desk.board.drawing == nil, NSApp.modalWindow == nil else { return }
    let frame = NSRect(x:0, y:0, width:1080, height:700)
    let panel = NSWindow(contentRect:frame, styleMask:[.titled,.closable,.resizable],
                         backing:.buffered, defer:false)
    panel.isReleasedWhenClosed = false
    panel.isRestorable = false
    panel.tabbingMode = .disallowed
    panel.contentMinSize = NSSize(width:960,height:620)
    panel.title = T("Partif · 仅公开所选 PNG")
    panel.contentView = EvidenceView(frame:frame)
    panel.delegate = self
    fragmentWindow = panel
    panel.center()
    NSApp.runModal(for:panel)
    panel.orderOut(nil)
    fragmentWindow = nil
    window.makeKeyAndOrderFront(nil)
  }
  func windowWillClose(_ note: Notification) {
    if let panel = fragmentWindow, note.object as? NSWindow === panel, NSApp.modalWindow === panel {
      NSApp.stopModal()
    }
  }
  @objc func feedback() { desk.jobs.feedback.present() }
  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    guard let desk else { return false }
    if item.action == #selector(stop) { return desk.task != nil }
    guard !desk.busy, desk.board.drawing == nil else { return false }
    if desk.repair != nil {
      if [#selector(choose), #selector(pastePicture), #selector(pickBatch), #selector(scan)]
        .contains(where: { $0 == item.action }) { return false }
    }
    if item.action == #selector(instruction) || item.action == #selector(execute) {
      return desk.agentMode && (item.action == #selector(execute) || !desk.jobs.hasCorrections)
    }
    if desk.agentMode {
      if item.action == #selector(review) {
        item.title = "另存待复核副本…"
        return desk.jobs.receipt?.ready.isEmpty == false && !desk.jobs.attempted
      }
      if item.action == #selector(resetFile) {
        item.title = "清空任务"
        return true
      }
    } else if item.action == #selector(resetFile) {
      item.title = desk.repair == nil ? "关闭文件" : "暂存并返回任务"
    }
    let open = desk.doc != nil
    let editing = open && desk.review == nil
    switch item.action {
    case #selector(review):
      item.title = desk.review.map { $0.last ? (desk.repair == nil ? "导出副本…" : "核对并放回任务") : "确认并查看下一页" } ?? "预览成品"
      if desk.review != nil { return desk.canConfirm }
      return open && (desk.canProceed || desk.conflictPage != nil)
    case #selector(pickBatch): return desk.review == nil
    case #selector(pin): return editing && !desk.plans[desk.index].omit
    case #selector(scan), #selector(focus): return editing
    case #selector(undo):
      return desk.review != nil ? !desk.keptWarnings.isEmpty : editing && !desk.past[desk.index].isEmpty
    case #selector(redo): return editing && !desk.future[desk.index].isEmpty
    case #selector(prev): return editing && desk.index > 0
    case #selector(next): return editing && desk.index + 1 < desk.plans.count
    case #selector(zoomIn), #selector(zoomOut), #selector(fit): return open
    default: return true
    }
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if sender === fragmentWindow { return true }
    closing = desk.discardOK()
    return closing
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    closing || desk == nil || desk.discardOK() ? .terminateNow : .terminateCancel
  }
  @objc func instruction() { desk.focusTask() }
  @objc func execute() { desk.executeTask() }
  @objc func stop() { desk.task?.cancel() }
  @objc func pickBatch() { desk.pickBatch() }
  @objc func scan() { desk.scan() }
  @objc func pastePicture() { desk.pastePicture() }
  @objc func help() { desk.help() }
  @objc func choose() { desk.choose() }
  @objc func review() {
    if desk.agentMode {
      desk.chooseTaskOutput()
      return
    }
    if desk.review == nil { desk.begin() } else { desk.saveOrNext() }
  }
  @objc func focus() { desk.toggleFocus() }
  @objc func pin() { desk.togglePin() }
  @objc func resetFile() {
    if desk.agentMode {
      desk.clearTask()
      return
    }
    if desk.doc == nil { window.performClose(nil) } else { desk.reset() }
  }
  @objc func undo() { desk.undo() }
  @objc func redo() { desk.undo(true) }
  @objc func zoomIn() { desk.zoomBy(1.5) }
  @objc func zoomOut() { desk.zoomBy(1 / 1.5) }
  @objc func fit() { desk.zoomBy(0) }
  @objc func prev() { desk.move(desk.index - 1) }
  @objc func next() { desk.move(desk.index + 1) }
}

@main struct Partif {
  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(CommandLine.arguments.contains("--self-test") ? .prohibited : .regular)
    let controller = Controller()
    app.delegate = controller
    withExtendedLifetime(controller) { app.run() }
  }
}
