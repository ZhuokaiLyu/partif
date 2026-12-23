import AppKit

@main struct EvidenceTests {
  static var refused = 0
  static func reject(_ f:() throws -> Void){
    do { try f(); fatalError("unexpected success at rejection \(refused+1)") } catch { refused += 1 }
  }
  static func main() throws {
    let root = URL(fileURLWithPath:CommandLine.arguments[1])
    func file(_ name:String)->URL { root.appendingPathComponent(name) }
    let fm = FileManager.default
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let ui = EvidenceView(frame:NSRect(x:0,y:0,width:1080,height:700)), s = ui.session
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.setString("unchanged",forType:.string)
    let a = file("private-A.png"), b = file("private-B.png")
    let before = try StrictPNG.read(a), before2 = try StrictPNG.read(b)
    let boxes = [Box(x0:0,y0:0,x1:1,y1:1),Box(x0:6,y0:7,x1:24,y1:22),
      Box(x0:18,y0:15,x1:28,y1:26),Box(x0:63,y0:35,x1:64,y1:36)]
    let whole = Box(x0:0,y0:0,x1:64,y1:36)
    try s.load([a])
    for invalid in [[],[whole],[Box(x0:-1,y0:0,x1:4,y1:1)],boxes+boxes,
       [Box(x0:0,y0:0,x1:33,y1:36),Box(x0:32,y0:0,x1:64,y1:36)]] {
      s.select(invalid); reject {try s.prepare()}; precondition(s.preview == nil && !s.approved)
    }
    for bad in ["bad-crc","trailer","animated","oversize","indexed","jpg","link","short"] {
      reject{ try s.load([file(bad+".png")]) }; precondition(s.input == nil)
    }
    ui.load([a]); ui.append(boxes[0]); ui.review(); ui.confirm()
    ui.load([a,file("bad-crc.png")])
    precondition(s.input == nil && !ui.saveButton.isEnabled && !s.canList)
    reject{ try s.load([a,b]) }
    precondition(s.input == nil)
    ui.load([a]); ui.scale.selectItem(at:2); ui.zoom()
    precondition(ui.paper.frame.width == 128)
    let fractional = Box.make(CGPoint(x:11.8/2,y:13.7/2),CGPoint(x:49.8/2,y:45.4/2),size:s.input!.raster.size,reveal:true)
    precondition(fractional == boxes[1])
    let long = file("long.png")
    let selections = [("support",Example30.error,1),("flow",Example30.flow,3),("edge",boxes,1),
      ("long",[Box(x0:1,y0:3960,x1:32,y1:4000)],2)]
    var pairs = 0
    for (name,areas,tag) in selections {
      if name == "edge" { try s.load([a]) }
      else if name == "long" { try s.load([long]) }
      else { ui.use(name=="support" ? 1 : 2); ui.quick(); precondition(s.boxes == areas) }
      let src = s.input!.raster
      try StrictPNG.encode(src).write(to:file(name+"-before.png"))
      var variant = Data(src.rgb.map{$0 ^ 255})
      for r in areas {
        for y in r.y0..<r.y1 {
          let i = (y*src.width+r.x0)*3,j = (y*src.width+r.x1)*3
          variant.replaceSubrange(i..<j,with:src.rgb[i..<j])
        }
      }
      let other = try name == "edge" ? EvidenceInput(files:[b]).raster : Raster(width:src.width,height:src.height,rgb:variant)
      for kind in LayoutKind.allCases {
        for option in (kind == .capsule ? [0,tag] : [0]) {
          let choice = DisclosureChoice(layout:kind,category:option)
          let label = name + "-" + (kind == .capsule && option == 0 ? "plain" : String(describing:kind))
          s.select(areas); s.configure(choice); try s.prepare()
          let result = s.preview!, id = s.revision
          reject { try s.copyPNG(id,board:board) }
          reject { _ = try s.save(id,parent:root) }
          try s.confirm(id)
          reject { _ = try s.checklist(id,categories:[],kept:0,reason:0) }
          let directory = try s.save(id,parent:root)
          let disk = try StrictPNG.read(directory.appendingPathComponent("evidence.png"))
          let names = try fm.contentsOfDirectory(atPath:directory.path)
          precondition(names == ["evidence.png"] && disk == result.png)
          let alt = try EvidenceRenderer.render(other,areas,choice)
          precondition(alt.png == disk)
          try disk.write(to:file(label+".png"))
          pairs += 1
          let note = try s.checklist(id,categories:[1,3],kept:0,reason:1)
          precondition(note.contains("联系方式、文件路径") && !note.contains("private") && !note.contains(result.digest))
          if name == "support" && kind == .card {
            try Data(note.utf8).write(to:file("list.txt"))
            try before.write(to:directory.appendingPathComponent("evidence.png"))
            reject { try s.copyList(id,categories:[1,3],kept:0,reason:1,preview:note,board:board) }
            precondition(!s.canList)
          }
        }
      }
    }
    print("PASS \(pairs)/16 paired PNG comparisons from saved files, four layouts/label states × four fixtures")
    precondition(board.string(forType:.string) == "unchanged")
    ui.example()
    precondition(!ui.main.isEnabled && !ui.consent.isEnabled && !s.canList && !s.feedback.enabled)
    ui.shortcut.performClick(nil); ui.main.performClick(nil); ui.main.performClick(nil)
    precondition(ui.consent.isEnabled && !ui.saveButton.isEnabled && !ui.copyButton.isEnabled)
    let id = s.revision
    ui.consent.performClick(nil)
    precondition(ui.saveButton.isEnabled && !ui.listButton.isEnabled)
    ui.revise.performClick(nil)
    reject { try s.confirm(id) }
    ui.review(); ui.confirm(); let prior = s.revision
    s.select(boxes); reject { try s.copyPNG(prior,board:board) }
    ui.example(); ui.quick(); ui.review(); ui.confirm()
    s.configure(DisclosureChoice(layout:.capsule,category:999)); reject { try s.prepare() }
    ui.chat(); ui.quick(); ui.review(); ui.confirm()
    ui.copyTo(board)
    precondition(board.data(forType:.png) == s.preview!.png && board.string(forType:.string) == nil && ui.listButton.isEnabled)
    let count = board.changeCount
    ui.presentList(to:board){ _ in
      precondition(ui.summary.stringValue == "已保留：所选片段。\n已隐藏：其余区域。")
      ui.listChecks[0].performClick(nil)
      return .alertFirstButtonReturn
    }
    precondition(count == board.changeCount)
    ui.presentList(to:board){ _ in
      precondition(ui.listChecks.allSatisfy{$0.state == .off})
      for i in 0...2 { ui.listChecks[i].performClick(nil) }
      ui.listKeep.selectItem(at:2); ui.updateList()
      return .alertSecondButtonReturn
    }
    let copied = board.string(forType:.string)!
    precondition(copied == "已保留：流程状态。\n已隐藏：其余区域，包括联系人姓名、联系方式、客户编号。" && board.data(forType:.png) == nil)
    try Data(copied.utf8).write(to:file("chat-list.txt"))
    precondition(!s.canList)
    ui.copyTo(board)
    reject { try s.copyList(s.revision,categories:[],kept:0,reason:0,preview:copied,board:board) }
    reject { _ = try s.checklist(s.revision,categories:[-1],kept:0,reason:1) }
    board.clearContents(); board.setString(copied,forType:.string)
    reject { _ = try s.checklist(s.revision,categories:[],kept:0,reason:0) }
    precondition(!s.canList)
    let old = s.revision
    ui.example()
    reject { _ = try s.checklist(old,categories:[1],kept:1,reason:1) }
    ui.quick(); ui.review(); ui.confirm(); ui.saveAt(a)
    precondition(!s.canList && !s.approved && ui.paper.image == nil && ui.paper.isHidden)
    let changed = file("scratch.png")
    try before.write(to:changed)
    ui.load([changed]); ui.change(boxes); ui.review(); try before2.write(to:changed); ui.confirm()
    precondition(!s.approved && s.preview == nil)
    ui.load([changed]); ui.change(boxes); ui.review(); ui.confirm(); try before.write(to:changed)
    ui.copyTo(board)
    precondition(!s.approved && !s.canList && copied == board.string(forType:.string))
    ui.example()
    let unsafe = Box(x0:40,y0:205,x1:550,y1:274)
    ui.change([unsafe]); ui.review()
    let wanted = s.input!.raster, actual = s.preview!.shown
    for y in 0..<69 {
      let i = ((205+y)*wanted.width+40)*3, j = ((24+y)*actual.width+24)*3
      precondition(wanted.rgb[i..<i+1530] == actual.rgb[j..<j+1530])
    }
    precondition(!s.approved && !s.canList)
    print("PASS counterexample: explicitly selected synthetic email remains visible")
    // Repeat from real controls with a dedicated pasteboard, never the user's.
    let tmp = file("handoff")
    try fm.createDirectory(at:tmp,withIntermediateDirectories:false)
    let alias = file("destination-link")
    try fm.createSymbolicLink(at:alias,withDestinationURL:tmp)
    ui.example()
    precondition(s.boxes.isEmpty && !s.canList && !ui.saveButton.isEnabled && ui.scale.indexOfSelectedItem == 2)
    ui.shortcut.performClick(nil); ui.undo.performClick(nil)
    precondition(!ui.main.isEnabled && s.boxes.isEmpty)
    ui.shortcut.performClick(nil); ui.main.performClick(nil)
    precondition(ui.scale.indexOfSelectedItem == 0)
    ui.consent.performClick(nil)
    let first = s.revision
    ui.revise.performClick(nil)
    ui.style.selectItem(at:1); ui.changeStyle()
    precondition(!ui.saveButton.isEnabled && !s.canList && ui.category.indexOfSelectedItem == 0)
    reject { _ = try s.save(first,parent:tmp) }
    ui.demo.performClick(nil); ui.shortcut.performClick(nil); ui.main.performClick(nil); ui.consent.performClick(nil)
    ui.saveAt(alias)
    let empty = try fm.contentsOfDirectory(atPath:tmp.path)
    precondition(empty.isEmpty && !s.approved && ui.paper.isHidden && ui.paper.image == nil)
    ui.demo.performClick(nil); ui.shortcut.performClick(nil); ui.main.performClick(nil); ui.consent.performClick(nil)
    let permit = s.revision
    ui.saveAt(tmp)
    let folders = try fm.contentsOfDirectory(at:tmp,includingPropertiesForKeys:nil)
    precondition(folders.count == 1 && folders[0].lastPathComponent.hasPrefix("Partif-") && s.canList)
    let saved = folders[0].appendingPathComponent("evidence.png")
    let png = try StrictPNG.read(saved)
    precondition(png == s.preview!.png)
    ui.presentList(to:board){ _ in
      ui.listChecks[1].performClick(nil); ui.listChecks[3].performClick(nil)
      ui.listKeep.selectItem(at:1); ui.updateList()
      return .alertSecondButtonReturn
    }
    let quickList = board.string(forType:.string)!
    precondition(quickList == "已保留：报错信息。\n已隐藏：其余区域，包括联系方式、文件路径。")
    try Data(quickList.utf8).write(to:file("E407.txt"))
    ui.copyTo(board)
    precondition(permit == s.revision && board.data(forType:.png) == png && board.data(forType:.fileURL) == nil && board.string(forType:.string) == nil)
    precondition(board.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true)
    ui.saveAt(tmp)
    let two = try fm.contentsOfDirectory(at:tmp,includingPropertiesForKeys:nil)
    precondition(two.count == 2)
    let latest = two.first{$0.lastPathComponent != folders[0].lastPathComponent}!.appendingPathComponent("evidence.png")
    let priorBoard = board.changeCount
    ui.presentList(to:board){ _ in
      try! before.write(to:latest)
      return .alertSecondButtonReturn
    }
    precondition(board.changeCount == priorBoard && !s.approved && !s.canList && ui.paper.image == nil && ui.paper.isHidden)
    let savedAgain = try StrictPNG.read(saved)
    precondition(savedAgain == png)
    print("PASS isolated clipboard exact PNG, concealed marker, no file URL, same revision save/copy, fixed text, undo, style reset, symlink refusal, stale output clears screen")
    let now = try StrictPNG.read(a), now2 = try StrictPNG.read(b)
    precondition(now == before && now2 == before2)
    print("PASS \(refused) expected rejections; defaults, preview repeat, revision, source, mixed batch, clipboard, cancellation, list, tampered output, originals")
  }
}
