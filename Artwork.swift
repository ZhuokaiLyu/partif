import Accelerate
import AppKit

enum Art {
  // Use the bundled illustration only. Never let source pixels enter the glass.
  static let photo: NSImage? = {
    guard let path = Bundle.main.url(forResource: "Alpine", withExtension: "png") else {
      return nil
    }
    return NSImage(contentsOf: path)
  }()
  // A pre-blurred slice of the bundled print, including its two edges. The
  // larger sampling area lets the lens refract into the white margins.
  static let lens: NSImage? = {
    guard let image = photo?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      return nil
    }
    let w = 976
    let h = 336
    func bitmap() -> CGContext? {
      CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
    guard let a = bitmap(), let b = bitmap(), let src = a.data, let dst = b.data else { return nil }
    a.scaleBy(x: 2, y: 2)
    a.setFillColor(NSColor(0xffffff).cgColor)
    a.fill(CGRect(x: 49, y: -100, width: 390, height: 500))
    a.clip(to: CGRect(x: 56, y: 0, width: 376, height: 168))
    a.interpolationQuality = .high
    // In print coordinates the centre of the lens is at 120.
    a.draw(
      image, in: CGRect(x: 56 - 536 * 462 / 1024.0, y: 84 + 120 - 231, width: 693, height: 462))
    var u = vImage_Buffer(
      data: src, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: w * 4)
    var v = vImage_Buffer(
      data: dst, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: w * 4)
    for _ in 0..<3 {
      guard
        vImageBoxConvolve_ARGB8888(&u, &v, nil, 0, 0, 35, 35, nil, vImage_Flags(kvImageEdgeExtend))
          == kvImageNoError
      else { return nil }
      swap(&u, &v)
    }
    guard let cg = b.makeImage() else { return nil }
    return NSImage(cgImage: cg, size: CGSize(width: 488, height: 168))
  }()
  static func image(_ rect: CGRect) {
    photo?.draw(
      in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
      hints: [.interpolation: NSImageInterpolation.high])
  }
  static func printSample(_ bounds: CGRect, scale: CGFloat, hover: Bool, finish: Finish? = nil) {
    transformed(bounds.midX, bounds.midY, scale: scale) {
      let paper = CGRect(x: -195, y: -238, width: 390, height: 476)
      lifted(18, 8, C.dark ? 0.42 : 0.115) { plate(paper, .white) }
      lifted(6, 2, 0.09) { plate(paper, .white) }
      NSGraphicsContext.saveGraphicsState()
      NSBezierPath(rect: paper.insetBy(dx: 7, dy: 7)).addClip()
      image(CGRect(x: -188 - 536 * 462 / 1024.0, y: -231, width: 693, height: 462))
      NSGraphicsContext.restoreGraphicsState()
      let strip = CGRect(x: -244, y: 70, width: 488, height: 100)
      let shape = NSBezierPath(roundedRect: strip, xRadius: 17, yRadius: 17)
      if C.solid {
        plate(strip, C.chrome, 17, C.line)
      } else {
        NSGraphicsContext.saveGraphicsState()
        let outside = NSBezierPath(
          rect: bounds.offsetBy(dx: -bounds.midX, dy: -bounds.midY).insetBy(dx: -100, dy: -100))
        outside.append(shape)
        outside.windingRule = .evenOdd
        outside.addClip()
        lifted(16, 7, 0.14) { plate(strip, .black, 17) }
        lifted(2, 1, 0.11) { plate(strip, .black, 17) }
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        plate(strip, C.tone(0xf8f9f7, 0x4b4c4b))
        lens?.draw(
          in: CGRect(x: -245, y: 35, width: 490, height: 170), from: .zero, operation: .sourceOver,
          fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGradient(colors: [
          NSColor(0xffffff, 0.37), NSColor(0xf4faff, 0.19), NSColor(0xe7f0ff, 0.12),
          NSColor(0xffffff, 0.25),
        ])?.draw(in: strip, angle: 90)
        let rim = NSBezierPath(
          roundedRect: strip.insetBy(dx: 1.4, dy: 1.4), xRadius: 16, yRadius: 16)
        rim.lineWidth = 2
        NSColor.white.withAlphaComponent(0.14).setStroke()
        rim.stroke()
        NSGraphicsContext.restoreGraphicsState()
        plate(strip, .clear, 17, NSColor(0xffffff, 0.8), 1)
      }
      transformed(-129, 120) {
        let pin = NSBezierPath()
        pin.move(to: CGPoint(x: 0, y: 10))
        pin.curve(
          to: CGPoint(x: -8, y: -2), controlPoint1: CGPoint(x: -5, y: 5),
          controlPoint2: CGPoint(x: -8, y: 1))
        pin.curve(
          to: CGPoint(x: 8, y: -2), controlPoint1: CGPoint(x: -8, y: -13),
          controlPoint2: CGPoint(x: 8, y: -13))
        pin.curve(
          to: CGPoint(x: 0, y: 10), controlPoint1: CGPoint(x: 8, y: 1),
          controlPoint2: CGPoint(x: 5, y: 5))
        pin.close()
        pin.appendOval(in: CGRect(x: -2.8, y: -4.8, width: 5.6, height: 5.6))
        pin.lineWidth = 1.65
        (C.solid ? C.ink : NSColor(0x101110)).setStroke()
        pin.stroke()
      }
      transformed(9, 120, angle: hover ? -3.5 : -2.0) {
        lifted(2, 1.5, 0.28) {
          let stripe=CGRect(x: -112, y: -18, width: 224, height: 36)
          if let finish {finish.drawSample(stripe)} else {tape(stripe, torn:true)}
        }
      }
    }
  }
  // This illustration contains fixed fictional values only. The button
  // loads the unredacted fixture below and goes through the real engine.
  static func supportCard(_ bounds: CGRect, scale: CGFloat, hover: Bool) {
    let ink = NSColor(0x172622), muted = NSColor(0x56645f), green = NSColor(0x11624e)
    transformed(bounds.midX, bounds.midY, scale: scale) {
      let card = CGRect(x:-207,y:-212,width:414,height:424)
      transformed(5,6,angle:4) { plate(card, NSColor(0xd4e3dc), 17) }
      lifted(hover ? 22 : 15, 7, 0.13) { plate(card, NSColor(0xfffdf8), 17) }
      mono("SUPPORT   /   01", -177,-180,12, muted,1.4)
      plate(CGRect(x:161,y:-180,width:13,height:13), C.orange, 6.5)
      text("同步失败", CGRect(x:-178,y:-147,width:200,height:40),26,.bold,ink)
      text(AppLanguage.isEnglish ? "Error" : "错误码", CGRect(x:-176,y:-94,width:84,height:28),15,.medium,muted)
      mono("E407",-86,-94,22,green,1)
      text("保留",CGRect(x:107,y:-95,width:68,height:28),14,.semibold,green,.right)
      for (i,label) in (AppLanguage.isEnglish ? ["Email","Path"] : ["邮箱","路径"]).enumerated() {
        let y = CGFloat(i*55)-44
        text(label, CGRect(x:-176,y:y,width:62,height:28),15,.medium,muted)
        plate(CGRect(x:-86,y:y+3,width:i == 0 ? 143 : 182,height:23), NSColor.black, 2)
        text("遮住",CGRect(x:107,y:y,width:68,height:28),14,.semibold,ink,.right)
      }
      plate(CGRect(x:-175,y:76,width:350,height:1),NSColor(0xdedfd8))
      text("报错截图  ·  效果示意",CGRect(x:-176,y:102,width:340,height:26),15,.medium,muted)
      text("试用后，请打开副本检查遮挡",CGRect(x:-176,y:139,width:342,height:32),18,.semibold,ink)
      symbol("arrow.up.right", CGRect(x:147,y:141,width:26,height:26), green, 18)
    }
  }
  static func supportTicket(step: Int? = nil) throws -> Source {
    let heading = step.map { ["操作前    /    同步设置","操作中    /    同步进度 70%","报错后    /    连接失败"][$0] } ?? "同步失败    /    虚构报错截图"
    let field = step.map { ["版本 6.2.1","时间 14:32","错误码 E407"][$0] } ?? "错误码 E407"
    let r = try Raster.draw(1248,476) { c in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      c.translateBy(x:0,y:476)
      c.scaleBy(x:1,y:-1)
      NSGraphicsContext.current = NSGraphicsContext(cgContext:c,flipped:true)
      plate(CGRect(x:0,y:0,width:1248,height:476), NSColor(0xffffff))
      let ink = NSColor(0x16262b)
      text(heading,CGRect(x:54,y:18,width:1100,height:52),24,.medium,ink)
      plate(CGRect(x:54,y:82,width:1136,height:2),NSColor(0x9da5aa))
      let rows = [field,"邮箱 help@example.org",
        ["","Users","demo","Reports","Q3-test.pdf"].joined(separator:"/")]
      for (i,row) in rows.enumerated() {
        text(row,CGRect(x:54,y:112+i*94,width:1140,height:58),32,.regular,ink)
      }
    }
    return Source(pages:[.init(raster:r,paper:r.size)],image:true,warning:nil)
  }
  static func bill(_ sequence: Int) throws -> Source {
    let r = try Raster.draw(1200,740) { c in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      c.translateBy(x:0,y:740)
      c.scaleBy(x:1,y:-1)
      NSGraphicsContext.current = NSGraphicsContext(cgContext:c,flipped:true)
      let ink = NSColor(0x16262b), teal = NSColor(0x146550)
      plate(CGRect(x:0,y:0,width:1200,height:740), NSColor(0xffffff))
      plate(CGRect(x:0,y:0,width:1200,height:12), teal)
      text("青屿工坊   /   收款记录", CGRect(x:64,y:34,width:690,height:70), 36,.semibold,ink)
      text((AppLanguage.isEnglish ? "Sample   0\(sequence)" : "虚构示例   0\(sequence)"),CGRect(x:804,y:40,width:325,height:58),26,.medium,teal,.right)
      plate(CGRect(x:64,y:126,width:1072,height:2),NSColor(0xbed3cd))
      let rows = [(AppLanguage.isEnglish ? "Invoice  INV-407\(sequence)" : "发票号  INV-407\(sequence)"), "邮箱  help@example.org", "金额  268.50 元",
                  "内部代号  北岸小组", "日期  2026-12-18"]
      for (i,row) in rows.enumerated() {
        text(row,CGRect(x:64,y:151+i*104,width:1060,height:64),36,.regular,ink)
      }
      plate(CGRect(x:64,y:680,width:1072,height:2),NSColor(0xbed3cd))
    }
    return Source(pages:[.init(raster:r,paper:r.size)],image:true,warning:nil)
  }
  static func ticket() throws -> Source {
    guard photo != nil else { throw Issue("找不到内置样片，请检查应用是否完整。") }
    let r = try Raster.draw(1320, 900) { c in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      c.translateBy(x: 0, y: 900)
      c.scaleBy(x: 2, y: -2)
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      let ink = NSColor(0x141a23)
      let muted = NSColor(0x565e69)
      plate(CGRect(x: 0, y: 0, width: 660, height: 450), NSColor(0xfcfbf7))
      NSGraphicsContext.saveGraphicsState()
      NSBezierPath(rect: CGRect(x: 320, y: 18, width: 322, height: 414)).addClip()
      image(CGRect(x: 51, y: 18, width: 621, height: 414))
      NSGraphicsContext.restoreGraphicsState()
      mono("ALPINE   /   01", 32, 33, 12, ink, 1.8)
      plate(CGRect(x: 274, y: 36, width: 12, height: 12), C.orange, 6)
      text("山湖旅舍", CGRect(x: 31, y: 78, width: 255, height: 49), 32, .bold, ink)
      text("预订确认单    /    虚构示例", CGRect(x: 33, y: 130, width: 265, height: 24), 14, .medium, muted)
      plate(CGRect(x: 33, y: 172, width: 253, height: 1), NSColor(0xadafb1))
      let rows = AppLanguage.isEnglish ? [
        ("Check-in", "08.16  –  08.18"), ("Name:", "Morgan Vale"), ("Phone:", "138 0000 0000"), ("Room", "Lake cabin   ×   1"),
      ] : [
        ("入住", "08.16  –  08.18"), ("姓名", "林小舟"), ("电话", "138 0000 0000"), ("房型", "湖景木屋   ×   1"),
      ]
      for (i, row) in rows.enumerated() {
        let y = 188 + i * 49
        text(row.0, CGRect(x: 33, y: y, width: 66, height: 31), 15, .regular, muted)
        text(row.1, CGRect(x: 121, y: y, width: 187, height: 31), 17, .semibold, ink)
      }
      plate(CGRect(x: 33, y: 385, width: 253, height: 1), NSColor(0xadafb1))
      mono("LAKESIDE    /    GUEST PASS", 33, 405, 11, muted, 1.4)
    }
    return Source(pages: [.init(raster: r, paper: r.size)], image: true, warning: nil)
  }
}
