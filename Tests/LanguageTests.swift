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
    try shot("tasks-en")
    root.taskExample(support:true)
    let cmd = root.jobs.field.stringValue
    verify(cmd == Brief.englishSupportExample, "sample instruction")
    try shot("loaded-en")
    root.executeTask()
    settle()
    try shot("result-en")
    verify(root.jobs.receipt?.ready.count == 1 && root.jobs.receipt?.masks == 2,"support sample ready")
    let count = root.jobs.inputs.count
    root.jobs.field.stringValue = "Also hide phone numbers."
    switchTo("useChinese")
    verify(AppLanguage.current == .zhHans && NSApp.mainMenu?.item(withTitle:"文件") != nil,"Chinese menu")
    verify(root.jobs.inputs.count == count && root.jobs.field.stringValue == "Also hide phone numbers.", "keep edits and inputs")
    switchTo("useEnglish")
    root.manualMode()
    try shot("manual-en")
    root.example()
    try shot("edit-en")
    let booking = try Workset.prepare([.memory(try Art.ticket())], brief:try Brief.parse("Hide names and phone numbers."), stop:StopFlag())
    verify(booking.ready.count == 1 && booking.masks == 2, "English booking OCR")
    let card = EvidenceView(frame:frame)
    window.contentView = card
    card.chat()
    card.quick()
    card.review()
    verify(!card.saveButton.isEnabled && card.session.boxes.count == 2,"English review gate")
    card.confirm()
    verify(card.saveButton.isEnabled,"English approval")
    let rep = card.bitmapImageRepForCachingDisplay(in:card.bounds)!
    card.cacheDisplay(in:card.bounds,to:rep)
    try rep.representation(using:.png,properties:[:])!.write(to:url("card-en.png"))
    AppLanguage.select(.zhHans)
  }
}
