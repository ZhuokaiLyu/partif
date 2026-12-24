import AppKit
import UniformTypeIdentifiers

enum Example30 {
  static let error = [Box(x0:40,y0:104,x1:300,y1:180)]
  static let flow = [Box(x0:80,y0:194,x1:610,y1:260), Box(x0:436,y0:324,x1:950,y1:386)]
  static func chat() throws -> Raster {
    try EvidenceRenderer.draw(1040,540) {
      let dark = NSColor(0x153633)
      plate(CGRect(x:0,y:0,width:1040,height:540),NSColor(0xf4f4ed))
      plate(CGRect(x:0,y:0,width:1040,height:82),dark)
      text("松岛工作室    /    出库群     ·     虚构对话",CGRect(x:54,y:0,width:940,height:82),26,.medium,.white)
      text("林小树     ·     客户编号   DEMO–073",CGRect(x:60,y:106,width:740,height:50),22,.medium,dark)
      plate(CGRect(x:56,y:166,width:610,height:118),.white,25)
      text("01    订单已复核，等待同步。",CGRect(x:88,y:194,width:510,height:66),30,.medium,dark)
      plate(CGRect(x:406,y:300,width:580,height:112),NSColor(0xc7ecda),25)
      text("02    同步超时，请稍后重试。",CGRect(x:442,y:324,width:494,height:62),30,.medium,dark)
      text("回访邮箱     team@example.org",CGRect(x:60,y:448,width:760,height:50),23,.regular,dark)
    }
  }
}

final class SelectionSurface: NSView {
  override var isFlipped:Bool { true }
  var image:NSImage?
  var boxes = [Box]()
  var start:CGPoint?, pending:Box?
  var pick: ((Box)->Void)?
  override func resetCursorRects() { if pick != nil { addCursorRect(bounds,cursor:.crosshair) } }
  func point(_ event:NSEvent)->CGPoint {
    let p = convert(event.locationInWindow,from:nil)
    return CGPoint(x:p.x*image!.size.width/bounds.width,y:p.y*image!.size.height/bounds.height)
  }
  override func mouseDown(with e:NSEvent) {
    if pick != nil && image != nil { start = point(e) }
  }
  override func mouseDragged(with e:NSEvent) {
    guard let start,let image else { return }
    pending = Box.make(start,point(e),size:image.size,reveal:true)
    needsDisplay = true
  }
  override func mouseUp(with e:NSEvent) {
    mouseDragged(with:e)
    start = nil
    if let pending { pick?(pending) }
    pending = nil
    needsDisplay = true
  }
  override func draw(_ dirtyRect:NSRect) {
    guard let image else { return }
    image.draw(in:bounds,from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.none.rawValue])
    for box in boxes + [pending].compactMap({$0}) {
      let r = box.rect.applying(CGAffineTransform(scaleX:bounds.width/image.size.width,y:bounds.height/image.size.height))
      let path = NSBezierPath(rect:r.insetBy(dx:-1.5,dy:-1.5))
      NSColor.white.setStroke(); path.lineWidth = 4; path.stroke()
      NSColor(0x006752).setStroke(); path.lineWidth = 2.5; path.stroke()
    }
  }
}

final class EvidenceView: NSView {
  override var isFlipped:Bool { true }
  let session = EvidenceSession()
  let paper = SelectionSurface(), scroll = NSScrollView(), stage = NSView()
  let style = NSPopUpButton(), category = NSPopUpButton(), scale = NSPopUpButton()
  let title = NSTextField(labelWithString:""), hint = NSTextField(wrappingLabelWithString:"")
  let status = NSTextField(wrappingLabelWithString:"")
  let header = NSTextField(labelWithString:"")
  let survey = NSButton()
  let demo = NSButton(), flow = NSButton(), openPNG = NSButton(), shortcut = NSButton()
  let undo = NSButton(), reset = NSButton(), main = NSButton(), revise = NSButton()
  let consent = NSButton(), saveButton = NSButton(), copyButton = NSButton(), listButton = NSButton()
  var sample = 0
  var listChecks = [NSButton](), listKeep = NSPopUpButton(), listWhy = NSPopUpButton()
  var summary = NSTextField(wrappingLabelWithString:""), listID = UUID()
  var didReview = false
  private var editingScale = 0

  override init(frame:NSRect) {
    super.init(frame:frame)
    let green = NSColor(0x176753)
    func button(_ b:NSButton,_ s:String,_ x:Int,_ y:Int,_ w:Int,_ action:Selector,_ primary:Bool=false) {
      b.title = T(s); b.target = self; b.action = action
      b.frame = CGRect(x:x,y:y,width:w,height:36); b.bezelStyle = .rounded; b.controlSize = .large
      if primary { b.bezelColor = green }
      addSubview(b)
    }
    func label(_ v:NSTextField,_ s:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ pt:CGFloat,_ wt:NSFont.Weight) {
      v.stringValue = T(s); v.font = .systemFont(ofSize:pt,weight:wt)
      v.frame = CGRect(x:x,y:y,width:w,height:h); addSubview(v)
    }
    func menu(_ v:NSPopUpButton,_ name:String,_ items:[String],_ x:Int,_ y:Int,_ w:Int,_ action:Selector) {
      v.frame = CGRect(x:x,y:y,width:w,height:32); v.addItems(withTitles:items.map(T))
      v.setAccessibilityLabel(T(name)); v.target = self; v.action = action; v.controlSize = .large; addSubview(v)
    }
    label(title,T("仅公开所选"),24,24,260,36,26,.bold)
    label(hint,"",24,70,256,68,14,.regular)
    button(demo,T("报错示例"),18,141,128,#selector(example))
    button(flow,T("对话示例"),154,141,128,#selector(chat))
    button(openPNG,T("打开PNG…"),18,179,264,#selector(loadPNG))
    button(shortcut,"",18,222,264,#selector(quick))
    button(undo,T("撤回一框"),18,260,128,#selector(removeLast))
    button(reset,T("清空选区"),154,260,128,#selector(clearBoxes))
    menu(style,T("成品版式"),LayoutKind.allCases.map{$0.title},20,304,260,#selector(changeStyle))
    menu(category,T("允许写在图上的类别"),DisclosureChoice.categories,20,340,260,#selector(changeCategory))
    button(main,T("预览实际成品"),18,390,264,#selector(review),true)
    button(consent,T("已逐处核对，允许导出"),Int(frame.width)-237,Int(frame.height)-63,218,#selector(confirm),true)
    consent.autoresizingMask = [.minXMargin,.minYMargin]
    button(revise,T("返回修改"),18,428,264,#selector(back))
    button(saveButton,T("另存 PNG…"),18,466,128,#selector(save))
    button(copyButton,T("复制图片"),154,466,128,#selector(copyImage))
    button(listButton,T("交割清单…"),18,504,264,#selector(openList))
    button(survey,T("体验反馈与本次统计…"),18,433,264,#selector(feedback))
    label(header,"",326,22,490,32,17,.semibold)
    menu(scale,T("画面缩放"),[T("适应窗口"),T("原大"),T("放大 2 倍")],Int(frame.width)-154,17,134,#selector(zoom))
    scale.autoresizingMask = [.minXMargin]
    label(status,"",326,Int(frame.height)-68,Int(frame.width)-356,60,14,.medium)
    status.autoresizingMask = [.width,.minYMargin]
    let notice = NSTextField(wrappingLabelWithString:"")
    label(notice,T("请先停止屏幕共享，用示例练习。框内内容会原样公开，关闭窗口将清空选区。"),24,553,254,62,13,.medium)
    scroll.frame = CGRect(x:320,y:70,width:frame.width-340,height:frame.height-152)
    scroll.hasVerticalScroller = true; scroll.hasHorizontalScroller = true; scroll.autohidesScrollers = true
    scroll.drawsBackground = false; scroll.autoresizingMask = [.width,.height]
    scroll.documentView = stage; stage.addSubview(paper); addSubview(scroll)
    example()
  }
  required init?(coder:NSCoder){ fatalError() }
  override func draw(_ dirtyRect:NSRect) {
    plate(bounds,C.desk); plate(CGRect(x:0,y:0,width:300,height:bounds.height),C.chrome)
    plate(CGRect(x:299,y:0,width:1,height:bounds.height),C.line)
    plate(CGRect(x:24,y:380,width:252,height:1),C.line)
  }
  override func layout() { super.layout(); fit() }
  @objc func feedback(){ session.feedback.present() }
  @objc func zoom(){ if session.preview == nil { editingScale = scale.indexOfSelectedItem }; fit(); scroll.contentView.scroll(to:NSPoint(x:0,y:max(0,stage.frame.height-scroll.contentSize.height))) }
  func fit(){
    let area = scroll.contentSize
    guard let size = paper.image?.size, area.width>1, area.height>1 else { return }
    let k = scale.indexOfSelectedItem == 0 ? min(1,area.width/size.width,area.height/size.height) : CGFloat(scale.indexOfSelectedItem)
    let w = size.width*k,h = size.height*k
    let s = CGSize(width:max(area.width,w),height:max(area.height,h))
    if stage.frame.size != s { stage.setFrameSize(s) }
    let f = CGRect(x:floor((s.width-w)/2),y:floor((s.height-h)/2),width:w,height:h)
    if paper.frame != f { paper.frame = f }
  }
  func refresh(_ msg:String = "") {
    let ready = session.approved, editing = session.preview == nil, loaded = session.input != nil
    let n = session.boxes.count, result = session.preview?.shown
    let r = result ?? session.input?.raster
    paper.start = nil; paper.pending = nil
    paper.image = r.map { NSImage(cgImage:$0.cgImage,size:$0.size) }
    paper.boxes = editing ? session.boxes : []
    paper.pick = nil
    if editing && loaded && n<4 { paper.pick = { [weak self] b in self?.append(b) } }
    paper.isHidden = !loaded; paper.needsDisplay = true
    paper.window?.invalidateCursorRects(for:paper)
    style.selectItem(at:session.choice.layout.rawValue); category.selectItem(at:session.choice.category)
    style.isEnabled = editing && loaded
    category.isHidden = session.choice.layout != .capsule; category.isEnabled = editing
    shortcut.isEnabled = editing && sample != 0
    shortcut.title = sample == 2 ? T("选取两条流程消息") : (sample == 1 ? T("仅选错误码 E407") : T("在原图上拖动框选"))
    reset.isEnabled = editing && n>0; undo.isEnabled = reset.isEnabled
    revise.isEnabled = !editing
    main.isEnabled = n>0 && editing
    consent.isEnabled = !editing && !ready
    consent.isHidden = !consent.isEnabled
    status.frame.size.width = bounds.width - (consent.isHidden ? 356 : 580)
    [shortcut,undo,reset,style,main].forEach{$0.isHidden = !editing}
    if !editing { category.isHidden = true }
    [revise,saveButton,copyButton,listButton].forEach{$0.isHidden = editing}
    survey.isHidden = !editing
    revise.frame.origin.y = 228
    saveButton.frame.origin.y = 280
    copyButton.frame.origin.y = 280
    listButton.frame.origin.y = 320
    saveButton.isEnabled = ready; copyButton.isEnabled = ready; listButton.isEnabled = session.canList
    title.stringValue = editing ? T("仅公开所选") : (ready ? T("保存或复制") : T("核对成品"))
    hint.stringValue = editing ? T("默认全隐藏。只框可公开的内容，最多 4 框。") : T("框内内容将完整保留。请核对文字和边缘。")
    header.stringValue = editing ? (loaded ? "本机原图   /   \(sample == 0 ? "PNG" : "虚构示例")     ·     已选 \(n) 处" : T("请选择一张PNG")) : (AppLanguage.isEnglish ? "Output   /   PNG     ·     \(result!.width) × \(result!.height)" : "实际成品   /   PNG     ·     \(result!.width) × \(result!.height)")
    var info = [T("片段按框选顺序排列，省去原位置。"),T("类别会写入成品。默认不标类别。"),T("保留原图尺寸和片段位置，可能暴露布局。")][session.choice.layout.rawValue]
    if editing && n == 0 { info = T("还没有选区。拖框或点示例选取按钮，然后预览。") }
    if !editing && !ready { info = session.choice.layout == .ink ? T("墨迹保留位置和原尺寸，可能暴露布局。") : T("请放大检查边缘、文字与图标，确认后才可保存。") }
    if ready { info = T("另存或复制后可预览交割清单。剪贴板可能被其他软件留存。") }
    if AppLanguage.isEnglish {
      shortcut.title = T(shortcut.title)
      title.stringValue = T(title.stringValue)
      hint.stringValue = editing ? "Everything starts hidden. Select up to four public regions." : "Everything in a box stays visible. Check every edge."
      header.stringValue = editing ? (loaded ? "Source PNG · \(n) selected" : "Choose one PNG") : "Output PNG · \(result!.width) × \(result!.height)"
    }
    status.stringValue = T(msg.isEmpty ? info : msg)
    if editing { scale.selectItem(at:editingScale) } else if !ready { scale.selectItem(at:0) }
    zoom()
  }
  // A failed export or stale checklist must never redisplay the input.
  // Reopen explicitly so that a reviewer cannot expose the original by accident.
  private func closeFailedReview() {
    session.replace(nil)
    sample = 0
    didReview = false
    refresh(T("操作失败或文件已变化。请重新打开、核对，勿粘贴旧内容。"))
  }
  func attempt(_ f:() throws -> Void) {
    let reviewing = session.preview != nil
    do { try f() } catch {
      if reviewing { closeFailedReview(); return }
      session.invalidate()
      if session.input == nil {
        refresh(T("未打开。请改用单张 8 位 RGB/RGBA PNG，最长边 4096。"))
      } else {
        refresh(T((error as? Issue)?.errorDescription ?? "操作失败，请重新核对。"))
      }
    }
  }
  @objc func example(){ use(1) }
  @objc func chat(){ use(2) }
  func use(_ number:Int){
    session.replace(nil); sample = 0; didReview = false
    attempt {
      let r = try number == 1 ? Art.supportTicket().pages[0].raster : Example30.chat()
      session.replace(EvidenceInput(r)); sample = number; refresh()
    }
  }
  @objc func loadPNG(){
    let p = NSOpenPanel()
    p.allowedContentTypes = [.png]; p.allowsMultipleSelection = false
    p.message = T("仅打开虚构样本，原图会完整显示。")
    if p.runModal() == .OK { load(p.urls) }
  }
  func load(_ urls:[URL]) {
    sample = 0; didReview = false; attempt { try session.load(urls); refresh() }
  }
  func change(_ boxes:[Box]) {
    if didReview { session.feedback.corrected() }
    session.select(boxes)
    let zoomIndex = scale.indexOfSelectedItem, origin = scroll.contentView.bounds.origin
    refresh(); scale.selectItem(at:zoomIndex); fit(); scroll.contentView.scroll(to:origin)
  }
  func append(_ box:Box){ if session.preview == nil && session.boxes.count<4 { change(session.boxes+[box]) } }
  @objc func quick(){ if sample != 0 { change(sample == 1 ? Example30.error : Example30.flow) } }
  @objc func removeLast(){ change(Array(session.boxes.dropLast())) }
  @objc func clearBoxes(){ change([]) }
  @objc func changeStyle(){
    guard let kind = LayoutKind(rawValue:style.indexOfSelectedItem) else { return }
    session.configure(DisclosureChoice(layout:kind)); refresh()
  }
  @objc func changeCategory(){ session.configure(DisclosureChoice(layout:.capsule,category:category.indexOfSelectedItem)); refresh() }
  @objc func review(){ guard session.preview == nil else { return }; attempt { try session.prepare(); didReview = true; refresh() } }
  @objc func confirm(){ attempt { try session.confirm(session.revision); refresh() } }
  @objc func back(){ session.invalidate(); refresh(T("原图仅供选取。之前的确认和交割清单已失效。")) }
  @objc func save(){
    let p = NSOpenPanel()
    p.canChooseFiles = false; p.canChooseDirectories = true; p.canCreateDirectories = true
    p.prompt = T("存入新子目录"); p.message = T("仅选本地非同步目录。新建独立目录保存 evidence.png。")
    guard p.runModal() == .OK, let parent = p.url else {
      refresh(T("已取消本次保存。"))
      return
    }
    saveAt(parent)
  }
  func saveAt(_ parent:URL){
    attempt {
      let dir = try session.save(session.revision,parent:parent)
      refresh(T("已另存至 ") + dir.lastPathComponent + T(" / evidence.png。可预览交割清单。"))
    }
  }
  @objc func copyImage(){ copyTo(.general) }
  func copyTo(_ board:NSPasteboard){
    attempt { try session.copyPNG(session.revision,board:board); refresh(T("图片已复制。先粘贴图片，再复制清单。")) }
  }
  @objc func openList(){ presentList(to:.general) }
  @objc func updateList(){
    let selected = Set(listChecks.indices.filter{listChecks[$0].state == .on})
    summary.stringValue = (try? session.checklist(listID,categories:selected,kept:listKeep.indexOfSelectedItem,reason:listWhy.indexOfSelectedItem)) ?? T("出件已失效，请取消并重新核对。")
  }
  func presentList(to board:NSPasteboard,show:SessionFeedback.Presenter = {$0.runModal()}) {
    guard session.canList else { return }
    let dialog = NSAlert()
    dialog.messageText = T("交割清单")
    dialog.informativeText = T("仅勾选你已核实遮挡、也愿意透露的类别。默认省略类别。复制将替换剪贴板，不会发送。")
    let v = NSView(frame:NSRect(x:0,y:0,width:410,height:238))
    listChecks = EvidenceSession.hidden.enumerated().map { i,s in
      let b = NSButton(checkboxWithTitle:T(s),target:self,action:#selector(updateList))
      b.frame = CGRect(x:i%3*134,y:206-i/3*32,width:132,height:26); v.addSubview(b); return b
    }
    for (i,m) in [listKeep,listWhy].enumerated(){
      let label = NSTextField(labelWithString:i == 0 ? T("已保留") : T("理由"))
      label.frame = CGRect(x:0,y:137-i*34,width:70,height:25); v.addSubview(label)
      m.removeAllItems(); m.addItems(withTitles:(i == 0 ? EvidenceSession.kept : EvidenceSession.reasons).map(T))
      m.target = self; m.action = #selector(updateList); m.setAccessibilityLabel(label.stringValue)
      m.frame = CGRect(x:76,y:137-i*34,width:328,height:28); v.addSubview(m)
    }
    if session.choice.category != 0 {
      listKeep.removeAllItems()
      listKeep.addItem(withTitle:T(DisclosureChoice.categories[session.choice.category])); listKeep.isEnabled = false
    } else { listKeep.isEnabled = true }
    summary.frame = CGRect(x:0,y:0,width:404,height:90)
    summary.font = .systemFont(ofSize:15,weight:.medium); v.addSubview(summary)
    listID = session.revision
    dialog.accessoryView = v; dialog.addButton(withTitle:T("取消")); dialog.addButton(withTitle:T("复制清单"))
    updateList()
    defer { summary.stringValue = ""; listChecks = [] }
    guard session.canList else { closeFailedReview(); return }
    let action = show(dialog)
    guard session.canList else { closeFailedReview(); return }
    if action == .alertSecondButtonReturn {
      attempt {
        try session.copyList(listID,categories:Set(listChecks.indices.filter{listChecks[$0].state == .on}),
          kept:listKeep.indexOfSelectedItem,reason:listWhy.indexOfSelectedItem,preview:summary.stringValue,board:board)
        refresh(T("清单已复制。发送前请核对对应图片。"))
      }
    }
  }
}
