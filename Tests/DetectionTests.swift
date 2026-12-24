import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

@main struct DetectTests {
  static func main() {
    do { try run() } catch {
      print("FAIL", error)
      exit(1)
    }
  }
  static func run() throws {
    let base = URL(fileURLWithPath: CommandLine.arguments[1])
    func file(_ path: String) -> URL { base.appendingPathComponent(path) }
    func check(_ yes: Bool, _ label: String) throws {
      if !yes { throw Issue("failed: " + label) }
      print("PASS", label)
    }
    let paths = Policy(kinds:[.path])
    try check(paths.reason("/sers/demo/Reports/Q3.pdf") == .path, "missing U in home root")
    try check(paths.reason("lopt/partif-demo/logs/partif-demo.log") == .path, "OCR slash read as l")
    for line in ["lopt/one", "https://host/lopt/demo/data", "Q3.pdf","/sers/demo","https://host/sers/demo/file.pdf"] {
      try check(paths.reason(line) == nil, "no path guess from incomplete root or URL")
    }
    let sample = Raster(width:240, height:60, rgb:Data(repeating:255,count:240*60*3))
    var changed = sample.rgb
    changed[(30*240+70)*3] = 0
    let altered = Raster(width:240,height:60,rgb:changed)
    var errorProof = KeepProof()
    errorProof.require("errorcode:e407",Box(x0:30,y0:10,x1:180,y1:48))
    try errorProof.retryErrorRow(original:sample,copy:altered)
    try check(!errorProof.complete, "changed error pixels cannot satisfy targeted readback")
    try errorProof.retryErrorRow(original:sample,copy:sample)
    try check(!errorProof.complete, "unchanged blank pixels alone cannot prove an error code")
    let document = PriorHeaders()
    try check(document.include(["余海"]) == ["余海"], "first header in one document")
    try check(document.include(["童书"]) == ["余海","童书"], "previous header for review only")
    try check(PriorHeaders().include(["童书"]) == ["童书"], "no anchors from another document")
    let anchors: Set<String> = ["周止澜", "吴南"]
    for line in ["2周止斓", "等待周止澜签收", "回复@周上澜:收到", "经办吴南"] {
      try check(Scanner.possibleMention(line,named:anchors), "known name needs review " + line)
    }
    for line in ["姓名周止澜", "已经送修", "2周三到", "周止斓", "@吴青", "周三完成", "第12项"] {
      try check(!Scanner.possibleMention(line,named:anchors), "weak signal alone " + line)
    }
    try check(!Scanner.possibleMention("@吴南",named:[]), "no cross-page name inference")
    for (input,prefix) in [("回复陆森:核对","回复陆森:"), ("「南风」消息","「南风」"),
      ("@陆森收到","@陆森"), ("◎陆林核对","◎陆林"), ("陆森:收到","陆森:"),
      ("回复@林舟:明天","回复@林舟:"), ("『南风』","『南风』")] {
      try check(Scanner.senderPrefix(input,named:["陆森"],explicit:true) == prefix,
        "sender boundary " + input)
    }
    for line in ["项目:图案","收件人:王五","电话:小王","邮箱:hello","https://test.invalid",
      "回复内容:收到","公开事项:12","普通消息","引用文件","12:30","@","姓名林舟","收到"] {
      try check(Scanner.senderPrefix(line,named:[],explicit:true) == nil, "public row " + line)
    }
    try check(Scanner.senderPrefix("林舟~明天见",named:[],explicit:true) == "林舟~" &&
      Scanner.senderPrefix("84kb~下完成",named:[],explicit:true) == nil,
      "tilde between a sender and message, not a file size and status")
    try check(Scanner.senderPrefix("林舟",named:[],explicit:true,repeated:true)=="林舟",
      "repeated standalone author with body")
    try check(Scanner.senderPrefix("林舟",named:[],explicit:false,repeated:true)==nil,
      "unknown repeated authors require the quote scope")
    for label in ["星期三09:05", "周五18:30", "23:59", "昨天下午3:00", "回复内容:已读",
      "会议通知", "更新记录查看详情", "订单状态", "费用:待核对"] {
      try check(Scanner.publicHeading(label), "public heading " + label)
    }
    for name in ["@会议通知", "回复李明:时间", "天天12:30", "周五25:30", "通知:明天",
      "引用小舟", "回复内容创作者:好"] {
      try check(!Scanner.publicHeading(name), "preserve speaker " + name)
    }
    // Identity, transfer metadata and geometry are independent evidence.
    // These unit tests bypass OCR so a recognition change cannot hide a regression.
    let canvas = CGSize(width:1000,height:1000)
    let title = CGRect(x:0.10,y:0.80,width:0.35,height:0.025)
    let detail = CGRect(x:0.11,y:0.76,width:0.24,height:0.022)
    func card(_ heading:String, _ status:String = "16mb已接收",
              at second:CGRect? = nil, named:Set<String> = [], masks:[Box] = []) -> Scanner.AttachmentRows {
      Scanner.attachments([heading,status],bounds:[title,second ?? detail],size:canvas,
                          named:named,masks:masks)
    }
    try check(card("文件名:会议纪要.pdf").publicRows == [0,1] &&
              card("debug.log","10kib").publicRows == [0,1] &&
              card("附件:安装指南_v2.1.pdf","2.5mb").publicRows == [0,1],
              "recognised caption with aligned transfer evidence")
    for value in ["文件名:陆森.pdf","附件:@许禾","attachment:install陆森.pdf",
                  "林宁.csv","文件名:操作指南13800138000.pdf","文件名:操作指南_v123456.pdf"] {
      try check(card(value).privateRows == [0], "retain unknown title " + value)
    }
    try check(card("文件:会议记录", named:["会议"]).privateRows == [0] &&
              card("文件:会议记录","21kb").publicRows.isEmpty &&
              card("文件:会议记录","李禾:收到").publicRows.isEmpty &&
              card("文件:会议记录","123458已保存").publicRows.isEmpty &&
              card("附件:安装指南",at:detail.offsetBy(dx:0.25,dy:0)).publicRows.isEmpty &&
              card("附件:安装指南",at:detail.offsetBy(dx:0,dy:-0.2)).publicRows.isEmpty,
              "label, number or unrelated status cannot waive a possible name")
    try check(card("文件名:操作指南","32kb@叶子").publicRows.contains(1)==false,
              "unknown status remains eligible for scanning")
    for (title, size) in [("文件名:陈河_资料docx","t9kb"), ("船长_入库、pptx","140kb已保存"),
                          ("file:湾湾_data.csy","618kb已接收"), ("文件:许叶签收,pdf","28kb.")] {
      try check(card(title,size).privateRows.contains(0), "damaged transfer evidence keeps private row")
    }
    try check(card("交接表.xlsx").publicRows.contains(0) &&
      card("交接表.xlsx",named:["交接"]).privateRows.contains(0) &&
      card("徐交接表.xlsx").privateRows.contains(0) &&
      card("交接表.xlsx","t9kb").publicRows.isEmpty, "only exact public tables with clear evidence")
    let applied = Box(x0:210,y0:173,x1:300,y1:202)
    try check(card("文件名:.pdf").privateRows == [0] &&
              card("文件名:.pdf",masks:[applied]).publicRows == [0,1] &&
              card("文件名:张.pdf",masks:[applied]).privateRows == [0],
              "only a masked stem with no residual name can leave a suffix")
    try check(card("文件:何洋_资料pdf","3mb").privateRows == [0] &&
      card("文件:许晴_材料-pdf","16mb").privateRows == [0] &&
      card("文件:何洋_资料pdf","待办事项").privateRows.isEmpty &&
      card("文件:许晴_材料-pdf","16mb").publicRows.isEmpty,
      "missing extension separators can add review, never exemption")
    try check(card("附件:采购计划.docx").publicRows == [0,1] &&
      card("附件:采购计划.docx",named:["采购"]).privateRows == [0] &&
      card("附件:采购计划林.pdf").privateRows == [0] &&
      card("附件:采购计划", "5mb").publicRows.isEmpty,
      "ordinary category requires matching type and transfer details")
    try check(card("附件:_清单.pdf").privateRows == [0] &&
      card("附件:_清单.pdf",masks:[applied]).publicRows == [0,1] &&
      card("附件:_芦雪.pdf",masks:[applied]).privateRows == [0] &&
      card("附件:_清单.pdf",named:["清单"],masks:[applied]).privateRows == [0] &&
      card("附件:沈_清单.pdf",masks:[applied]).privateRows == [0],
      "reviewed filename suffix must not hide a remaining name")
    let cue = Box(x0:158,y0:175,x1:208,y1:200)
    try check(Scanner.coveredMarker("引用",row:cue,masks:[applied]) &&
              !Scanner.coveredMarker("引用",row:cue,masks:[]) &&
              !Scanner.coveredMarker("引用陆森",row:cue,masks:[applied]) &&
              !Scanner.coveredMarker("回复",row:Box(x0:158,y0:120,x1:208,y1:145),masks:[applied]),
              "do not clear visible names, unrelated masks or unmarked originals")
    try check(Scanner.senderPrefix("回复文件:明天",named:[],explicit:true) == "回复文件:" &&
              Scanner.senderPrefix("「文件」我到了",named:[],explicit:true) == "「文件」" &&
              Scanner.senderPrefix("文件:明天",named:[],explicit:true) == nil,
              "a marked and delimited name can resemble a label")
    let headings = ["资料齐全","今日安排","正在上传","来自手机","王华"]
    let messages = headings.flatMap { [$0,"查看详情"] }
    let areas = headings.indices.flatMap { i in
      [title.offsetBy(dx:0,dy:CGFloat(i) * -0.1),detail.offsetBy(dx:0,dy:CGFloat(i) * -0.1)]
    }
    try check(Scanner.noticeRows(messages,bounds:areas,size:canvas) == Set(0..<8) &&
              Scanner.noticeRows(Array(messages.prefix(6)),bounds:Array(areas.prefix(6)),size:canvas).isEmpty,
              "an arbitrary author amongst repeated notices is still eligible")

    for field in ["金额:920","进质=85%","金骗一920","时间:周六","项目说明文字","版本4.1","回复内容:收到"] {
      try check(!Scanner.permitsInlineGuess(field), "no speculative split in " + field)
    }
    let parentRow = title.offsetBy(dx:0,dy:0.035)
    try check(Scanner.permitsInlineGuess("j.doe明天见") &&
      Scanner.unresolvedCaption("「宁夏再试一次",previous:parentRow,row:detail,size:canvas) &&
      Scanner.unresolvedCaption("alex57明天见",previous:parentRow,row:detail,size:canvas) &&
      !Scanner.unresolvedCaption("项目说明文字",previous:parentRow,row:detail,size:canvas) &&
      !Scanner.unresolvedCaption("「宁夏再试一次",previous:parentRow,row:detail.offsetBy(dx:0.25,dy:0),size:canvas),
      "blue review cue requires unresolved caption in the same column")

    try check(Scanner.listTag(title:"工作机032", column:nil)?.value == 32 &&
      Scanner.listTag(title:"设备第4件", column:"第4件")?.value == 4 &&
      Scanner.listTag(title:"订单", column:"12/19")?.value == 12 &&
      Scanner.listTag(title:"设备", column:"#107")?.value == 107, "recognise numbered lists")
    try check(Scanner.listTag(title:"第1项", column:nil) == nil &&
      Scanner.listTag(title:"11月7日", column:"11月7日") == nil &&
      Scanner.listTag(title:"正文", column:"13/12") == nil &&
      Scanner.listTag(title:"工作机03211月7日",column:"11月7日")?.value == 32,
      "reject dates alone, inverted fractions and isolated ordinals")
    func numbered(_ change: String) -> Bool {
      var lines = ["姓名陆森"]
      var boxes = [CGRect(x:0.08,y:0.95,width:0.15,height:0.01)]
      var ids = [Int:Scanner.ListTag]()
      var candidates = [Int]()
      for i in 0..<12 {
        let y = 0.86 - CGFloat(i)*0.06
        let tag = "第" + String(i+1 + (change == "gap" && i == 3 ? 1 : 0)) + "项"
        let label = (change == "reply" && i == 3 ? "回复陆森" : "交接设备") + tag
        ids[lines.count] = Scanner.listTag(title:label,column:tag)
        lines.append(label)
        boxes.append(CGRect(x:0.08,y:y,width:0.66,height:0.008))
        var body = ["等待检查","正在处理","提交申请","已经完成"][i%4]
        if change == "bare" && i%4 == 3 { body = "北海小舟" }
        if change == "marked" && i == 3 { body = "@林小雨" }
        if change == "single" && i == 4 { body = "桃花" }
        candidates.append(lines.count)
        lines.append(body)
        let x: CGFloat = change == "column" && i == 6 ? 0.28 : 0.08
        boxes.append(CGRect(x:x,y:y-0.015,width:0.12,height:0.008))
      }
      if change == "header" { candidates.append(0) }
      if change == "missing" { ids.removeValue(forKey:5) }
      return Scanner.numberedCaptions(candidates,lines:lines,boxes:boxes,numbers:ids,
        size:CGSize(width:828,height:3000))
    }
    try check(numbered("clean"),"well-formed repeated work statuses")
    for issue in ["gap","reply","bare","marked","single","column","header","missing"] {
      try check(!numbered(issue),"retain small-row warning " + issue)
    }
    func caption(_ value: String, x: CGFloat = 0.1, y: CGFloat = 0.85, height: CGFloat = 0.005) -> Bool {
      Scanner.possibleSmallReply(value, box: CGRect(x:x,y:y,width:0.15,height:0.005),
        previous: CGRect(x:0.1,y:0.866,width:0.2,height:height),
        size: CGSize(width:720,height:4000))
    }
    try check(caption("某用户:正文") && caption("m某用户正文"), "misread sender marker")
    try check(!caption("项目:山谷") && !caption("时间:周六") && !caption("12:30")
      && !caption("更新 1",height:0.009) && !caption("小云:文字",x:0.3) && !caption("小云:文字",y:0.65),
      "ignore public labels and unrelated lines")
    let tall = Raster(width: 720, height: 5632, rgb: Data())
    for alternate in [false, true] {
      let strips = ScanStrip.make(tall, alternate: alternate)
      try check(strips.first?.start == 0 && strips.last?.end == tall.height &&
        zip(strips, strips.dropFirst()).allSatisfy { a, b in
          a.end == b.start && a.bottom - b.top == 480
        }, "continuous strip coverage with 480px overlap")
      let strip = strips[1]
      let r = strip.global(CGRect(x: 0.1, y: 0.25, width: 0.35, height: 0.25))
      try check(abs((1-r.maxY)*5632 - CGFloat(strip.top+strip.bottom)/2) < 0.00001 &&
        r.minX == 0.1 && r.width == 0.35, "strip to original pixel mapping")
      let seam = CGRect(x: 0, y: 1 - CGFloat(strip.start+10)/5632, width: 1, height: 20.0/5632)
      try check(strips[0].owns(seam.offsetBy(dx: 0, dy: -1.0/5632)) &&
        strip.owns(seam.offsetBy(dx: 0, dy: 1.0/5632)), "OCR centre jitter at seam")
    }
    let stopBeforeScan = StopFlag()
    stopBeforeScan.cancel()
    do {
      _ = try Scanner.find(tall, policy: Policy(kinds:[.mail]), stop: stopBeforeScan)
      throw Issue("cancelled scan continued")
    } catch let issue as Issue where issue.errorDescription == "已停止" {
      print("PASS stop before first strip")
    }
    var proof = KeepProof()
    let rowA = Box(x0: 10, y0: 10, x1: 150, y1: 42)
    let rowB = Box(x0: 10, y0: 84, x1: 150, y1: 116)
    proof.require("金额268", rowA)
    proof.require("金额268", rowA)
    proof.observe("金额269", rowA)
    proof.observe("金额268", rowB)
    try check(proof.boxes == [rowA], "changed amount or correct value at wrong location rejected")
    proof.observe("金额268", rowA)
    try check(proof.complete, "exact protected line verified once")
    let orphan = try Source.plain(Data("姓名：\n日期 2026-12-18\n电话 13800000000".utf8)).pages[0].raster
    do {
      _ = try Scanner.find(orphan, policy: Policy(kinds: [.name, .phone]))
      throw Issue("unresolved name allowed")
    } catch is ScanConcern {}
    let remaining = try Scanner.residual(orphan, policy: Policy(kinds: [.name, .phone]))
    try check(
      Set(remaining.map(\.kind)) == [.name, .phone], "unresolved label and phone both flagged")
    let suite = try Source.plain(Data("南楼 807".utf8)).pages[0].raster
    try check(
      try Scanner.residual(suite, policy: Policy(kinds: [.address])).first?.kind == .address,
      "orphan room number flagged without street label")
    // No preceding street / main number survives on the flattened copy.
    for (sample, kind) in [("账号：", Kind.credential), ("学号：", .field),
                           ("备用邮箱：bob@", .mail), ("A座 12F-03", .address), ("分机 612", .phone),
                           ("备用号码 88776655", .phone), ("入住人：\n苏雪羽", .name)] {
      let frame = try Source.plain(Data(sample.utf8)).pages[0].raster
      try check(try !Scanner.residual(frame, policy: Policy(kinds: [kind])).isEmpty,
                "standalone residual: " + sample)
    }
    try check(Policy(kinds: [.name]).reason("入住人数：2") == nil, "guest count is not a name")
    var policy = Policy()
    policy.words = try Policy.parse("星 河 中学，客户甲\nRiver CITY,客户甲")
    let fixtures: [(String, Kind)] = [
      ("１３８ ００００ ００００", .phone), ("me@demo.example", .mail),
      ("4111 1111 1111 1111", .numbers), ("11010119981010333X", .numbers), ("家庭住址：示例路", .field),
      ("api_key = example", .credential), ("微信号：abc", .credential), ("192.0.2.1", .ip),
      ("星河中学", .word), ("river city", .word),
    ]
    for (s, kind) in fixtures { try check(policy.reason(s) == kind, "rule " + kind.rawValue) }
    try check(policy.reason("周末写生课") == nil, "benign line")
    let text = "姓名：林小舟\n138 0000 0000\nuser@example.org\n星河中学\nhello world\n"
    let doc = try Source.plain(Data(text.utf8))
    let r = doc.pages[0].raster
    let hits = try Scanner.find(r, policy: policy)
    print("Detected", hits.map { $0.kind.rawValue })
    for k in [Kind.field, .phone, .mail, .word] {
      try check(hits.contains { $0.kind == k }, "real OCR " + k.rawValue)
    }
    let code = CIFilter.qrCodeGenerator()
    code.message = Data("SYNTHETIC-CODE-0273".utf8)
    let qr = code.outputImage!.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
    let img = CIContext(options: [.useSoftwareRenderer: true]).createCGImage(qr, from: qr.extent)!
    let qrRaster = try Raster.draw(740, 620) { c in
      c.draw(img, in: CGRect(x: 100, y: 180, width: 320, height: 320))
    }
    let qhits = try Scanner.find(qrRaster, policy: policy)
    try check(
      qhits.contains { $0.kind == .code && $0.box.rect.contains(CGPoint(x: 260, y: 280)) },
      "real QR and coordinates")
    if CommandLine.arguments.count > 2 {
      let photo = try Source.load(URL(fileURLWithPath: CommandLine.arguments[2]))
      let fh = try Scanner.find(photo.pages[0].raster, policy: policy)
      try check(
        fh.contains { $0.kind == .face && $0.box.rect.contains(CGPoint(x: 225, y: 110)) },
        "real face and coordinates (skimage astronaut)")
    }
    let hide = Plan(boxes: [Box(x0: 50, y0: 55, x1: 500, y1: 220)])
    let revealed = Plan(reveal: true, boxes: [Box(x0: 150, y0: 55, x1: 500, y1: 220)])
    try check(
      Coverage.changes(from: hide, to: revealed, size: r.size) == [revealed.boxes[0].rect],
      "disclosure comparison")
    try check(Coverage.changes(from: hide, to: hide, size: r.size).isEmpty, "unchanged disclosure")
    for a in [hide, revealed, Plan(omit: true), Plan()] {
      for b in [hide, revealed, Plan(omit: true), Plan()] {
        let c = try Coverage.restrict(a, to: b, size: r.size)
        for y in [0, 54, 55, 100, 219, 220, 300] {
          let expected = Coverage.publicSpans(a, y: y, width: r.width).intersection(
            Coverage.publicSpans(b, y: y, width: r.width))
          guard Coverage.publicSpans(c, y: y, width: r.width) == expected else {
            throw Issue("intersection mismatch")
          }
        }
      }
    }
    print("PASS 16 combinations of current and prior exposure")
    let tested = try Coverage.challenge(r, hide, r.applying(hide))
    try check(tested.rgb != r.rgb, "challenge actually changes input")
    do {
      _ = try Coverage.challenge(r, hide, r)
      throw Issue("bad preview accepted")
    } catch let e as Issue {
      try check(e.errorDescription?.contains("非黑") == true, "reject unmasked preview")
    }
    let dest = file(UUID().uuidString)
    try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: false)
    try Data(text.utf8).write(to: file("record.txt"))
    try PackedPage(qrRaster, paper: qrRaster.size, image: true).png().write(to: file("qr.png"))
    try Data("hello world".utf8).write(to: file("public.txt"))
    let batch = [
      file("record.txt"), file("qr.png"), file("public.txt"), file("corrupt.png"), file("0.pdf"),
    ]
    let stats = Batch.run(files: batch, directory: dest, policy: policy, flag: StopFlag()) { _, _ in
    }
    print(stats.entries)
    try check(
      stats.saved == 2 && stats.skipped == 2 && stats.failed == 1,
      "mixed batch outputs, skip, failure isolation")
    let output = try Source.load(dest.appendingPathComponent("待复核-0001.pdf"))
    let residual = try Scanner.find(output.pages[0].raster, policy: policy)
    try check(residual.isEmpty, "rescan sample PDF")
    let publicLine = try Scanner.find(
      output.pages[0].raster, policy: Policy(kinds: [], words: ["helloworld"]))
    try check(!publicLine.isEmpty, "adjacent public line stays legible")
    let newQR = try Source.load(dest.appendingPathComponent("待复核-0002.png"))
    try check(try Scanner.find(newQR.pages[0].raster, policy: policy).isEmpty, "rescan sample QR")
    let layout = Policy(kinds: [], layout: LayoutMask(size: r.size, boxes: hide.boxes))
    let templated = Batch.run(
      files: [file("public.txt"), file("qr.png")],
      directory: base.appendingPathComponent(UUID().uuidString), policy: layout, flag: StopFlag()
    ) { _, _ in }
    try check(
      templated.failed == 1 && templated.skipped == 1,
      "missing output folder, incompatible template")
    let flag = StopFlag()
    flag.cancel()
    let cancelled = Batch.run(files: batch, directory: dest, policy: policy, flag: flag) { _, _ in }
    try check(cancelled.stopped && cancelled.saved == 0, "cancel batch")
    let t = dest.appendingPathComponent("template")
    try FileManager.default.createDirectory(at: t, withIntermediateDirectories: false)
    let working = Batch.run(
      files: [file("record.txt"), file("public.txt")], directory: t, policy: layout,
      flag: StopFlag()
    ) { _, _ in }
    try check(working.saved == 2, "reuse layout on same-size documents")
    let styleDest = dest.appendingPathComponent("styled")
    try FileManager.default.createDirectory(at: styleDest, withIntermediateDirectories: false)
    let styled = Batch.run(
      files: [file("record.txt")], directory: styleDest, policy: policy, flag: StopFlag(),
      finish: .frost
    ) { _, _ in }
    try check(styled.saved == 1, "styled batch with rescan")
    let checkStyle = try Source.load(styleDest.appendingPathComponent("待复核-0001.pdf"))
    try check(
      try Scanner.find(checkStyle.pages[0].raster, policy: policy).isEmpty,
      "no test matches after styled PDF roundtrip")
    try check(
      try Scanner.residual(r, policy: layout).isEmpty,
      "fixed template alone never pretends to detect residuals")
    print("ALL DETECTION TESTS PASSED")
  }
}
