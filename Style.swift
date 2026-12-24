import AppKit

extension NSColor {
  convenience init(_ hex: Int, _ a: CGFloat = 1) {
    self.init(
      srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: a)
  }
}
enum C {
  static var dark: Bool {
    NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
  }
  static var solid: Bool {
    NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
      || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
  }
  static func tone(_ day: Int, _ night: Int, _ opacity: CGFloat = 1) -> NSColor {
    NSColor(dark ? night : day, opacity)
  }
  static var ink: NSColor { tone(0x151614, 0xf4f4ef) }
  static var muted: NSColor { solid ? ink : tone(0x61645f, 0xbcbfbb) }
  static var line: NSColor { tone(0x1d2019, 0xf4f5ef, solid ? 0.50 : 0.13) }
  static var accent: NSColor { tone(0xae3712, 0xff9971) }
  static var warn: NSColor { tone(0x8e320e, 0xffc6a3) }
  static var amber: NSColor { tone(0xffeadb, 0x492a20) }
  static var frost: NSColor { tone(0xeceeea, 0x333432) }
  static var home: NSColor { tone(0xf6f6f2, 0x191a19) }
  static var desk: NSColor { tone(0xeceeeb, 0x1c1d1e) }
  static var chrome: NSColor { tone(0xfbfbf9, 0x242524) }
  static let orange = NSColor(0xf55630)
}
func plate(
  _ r: NSRect, _ color: NSColor, _ radius: CGFloat = 0, _ border: NSColor? = nil,
  _ thickness: CGFloat = 1
) {
  let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
  color.setFill()
  path.fill()
  if let color = border {
    color.setStroke()
    path.lineWidth = thickness
    path.stroke()
  }
}
func text(
  _ str: String, _ r: NSRect, _ size: CGFloat, _ weight: NSFont.Weight = .regular,
  _ color: NSColor = C.ink, _ align: NSTextAlignment = .left, _ wrap: Bool = false
) {
  let style = NSMutableParagraphStyle()
  style.alignment = align
  style.lineBreakMode = wrap ? .byWordWrapping : .byTruncatingTail
  style.lineSpacing = 3
  let options: NSString.DrawingOptions =
    wrap
    ? [.usesLineFragmentOrigin, .usesFontLeading]
    : [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
  let attributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
    .paragraphStyle: style,
  ]
  let val = NSAttributedString(string: T(str), attributes: attributes)
  let h = ceil(
    val.boundingRect(with: NSSize(width: r.width, height: 1000), options: options).height)
  let adjust = wrap ? 0 : max(0, floor((r.height - h) / 2))
  val.draw(
    with: NSRect(x: r.minX, y: r.minY + adjust, width: r.width, height: min(r.height, h + 3)),
    options: options)
}
func symbol(_ name: String, _ frame: NSRect, _ color: NSColor, _ point: CGFloat = 14) {
  guard
    let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(.init(pointSize: point, weight: .medium))
  else { return }
  let im = sym.withSymbolConfiguration(.init(paletteColors: [color])) ?? sym
  let s = im.size
  let f = min(1, frame.width / s.width, frame.height / s.height)
  im.draw(
    in: NSRect(
      x: round(frame.midX - s.width * f / 2), y: round(frame.midY - s.height * f / 2),
      width: s.width * f, height: s.height * f),
    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}
func lifted(_ radius: CGFloat, _ offset: CGFloat, _ strength: CGFloat, _ body: () -> Void) {
  NSGraphicsContext.saveGraphicsState()
  let s = NSShadow()
  s.shadowColor = NSColor(0x141711, strength)
  s.shadowBlurRadius = radius
  s.shadowOffset = CGSize(width: 0, height: -offset)
  s.set()
  body()
  NSGraphicsContext.restoreGraphicsState()
}
func transformed(
  _ x: CGFloat, _ y: CGFloat, scale: CGFloat = 1, angle: CGFloat = 0, _ body: () -> Void
) {
  NSGraphicsContext.saveGraphicsState()
  let t = NSAffineTransform()
  t.translateX(by: x, yBy: y)
  t.scale(by: scale)
  t.rotate(byDegrees: angle)
  t.concat()
  body()
  NSGraphicsContext.restoreGraphicsState()
}
// Draw the same wordmark at print, toolbar, and thumbnail scales. Glyph paths
// let us replace the dot without painting over a background or embedding a font.
func wordmark(_ x: CGFloat, _ y: CGFloat, size: CGFloat = 26, color: NSColor = C.ink) {
  let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, 100, nil)
  transformed(x, y, scale: size / 100) {
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.translateBy(x: 0, y: CTFontGetAscent(font) - 10)
    ctx.scaleBy(x: 1, y: -1)
    var cursor: CGFloat = -5
    for (index, char) in "partif".utf16.enumerated() {
      var code = char
      var glyph = CGGlyph()
      guard CTFontGetGlyphsForCharacters(font, &code, &glyph, 1),
        let path = CTFontCreatePathForGlyph(font, glyph, nil)
      else { continue }
      ctx.saveGState()
      ctx.translateBy(x: cursor, y: 0)
      let box = path.boundingBoxOfPath
      ctx.setFillColor(color.cgColor)
      if index == 4 {
        ctx.fill(CGRect(x: box.minX, y: 0, width: box.width, height: CTFontGetXHeight(font)))
        ctx.setFillColor(C.orange.cgColor)
        ctx.fill(
          CGRect(x: box.minX, y: box.maxY - box.width + 1, width: box.width, height: box.width))
      } else {
        ctx.addPath(path)
        ctx.fillPath()
      }
      ctx.restoreGState()
      let advance = CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, nil, 1)
      cursor += advance - [4.4, 4.4, -2.7, 3.1, 2.5, 0][index]
    }
  }
}
func brand(_ r: CGRect) {
  transformed(r.minX, r.minY, scale: r.width / 100) {
    let p = NSBezierPath(
      roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), xRadius: 23, yRadius: 23)
    NSGradient(colors: [NSColor(0xffffff), NSColor(0xe3e4de)])?.draw(in: p, angle: 68)
    // Restrict the icon shadow to its silhouette.
    NSShadow().set()
    plate(p.bounds, .clear, 23, NSColor(0xffffff, 0.86), 1)
    let ink = NSColor(0x141513)
    plate(CGRect(x: 24, y: 23, width: 14, height: 60), ink)
    plate(CGRect(x: 28, y: 22, width: 49, height: 48), ink, 24)
    plate(CGRect(x: 40, y: 34, width: 24, height: 24), NSColor(0xf3f4ee), 12)
    plate(CGRect(x: 70, y: 15, width: 13, height: 13), C.orange, 1.5)
    transformed(49, 50, angle: -7) {
      lifted(2, 1.4, 0.2) { tape(CGRect(x: -40, y: -7, width: 80, height: 14), torn: true) }
    }
  }
}
func mono(
  _ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor, _ track: CGFloat = 0.8
) {
  (s as NSString).draw(
    at: CGPoint(x: x, y: y),
    withAttributes: [
      .font: NSFont.monospacedSystemFont(ofSize: size, weight: .medium), .foregroundColor: color,
      .kern: track,
    ])
}
// Decorative torn tape used only on the bundled print and the application icon.
// Editor masks use the same coordinate-dependent material as the exported image.
func tape(_ r: CGRect, torn: Bool = false) {
  let path = NSBezierPath()
  if torn {
    for side in 0...1 {
      for i in 0...24 {
        let v = side == 0 ? i : 24 - i
        let offset = CGFloat((v * 17 + v * v * 5 + side * 7) % 11) * 0.21
        let p = CGPoint(
          x: side == 0 ? r.minX + offset : r.maxX - offset, y: r.minY + CGFloat(v) * r.height / 24)
        if side == 0 && i == 0 { path.move(to: p) } else { path.line(to: p) }
      }
    }
    path.close()
  } else {
    path.appendRect(r)
  }
  NSColor.black.setFill()
  path.fill()
  if r.width < 5 || r.height < 4 || !r.width.isFinite { return }
  NSGradient(colors: [NSColor(0x303031), NSColor(0x151516), NSColor(0x242426), NSColor(0x0a0a0b)])?
    .draw(in: path, angle: 85)
  NSGraphicsContext.saveGraphicsState()
  path.addClip()
  let n = min(105, Int(r.height * 1.7))
  for i in 0..<n {
    let y = r.minY + r.height * CGFloat(i) / CGFloat(n)
    let x = r.minX + r.width * CGFloat((i * 37) % 71) / 120
    plate(
      CGRect(x: x, y: y, width: r.width * CGFloat((i * 23) % 31 + 7) / 85, height: 0.48),
      NSColor(0xffffff, CGFloat((i * 13) % 9) / 175))
  }
  for x in [0.10, 0.12, 0.77, 0.93] as [CGFloat] {
    let edge = NSBezierPath()
    edge.move(to: CGPoint(x: r.minX + r.width * x, y: r.minY))
    edge.relativeLine(to: CGPoint(x: 2, y: min(16, r.height * 0.42)))
    NSColor(0xffffff, 0.085).setStroke()
    edge.stroke()
  }
  plate(CGRect(x: r.minX, y: r.minY, width: r.width, height: 1), NSColor(0xffffff, 0.13))
  NSGraphicsContext.restoreGraphicsState()
}
class TopView: NSView {
  override var isFlipped: Bool { true }
}
enum Look { case filled, plain, outline, active, caution, segment, chosen }
final class Action: NSButton {
  var onTap: (() -> Void)?
  var look: Look = .outline
  var icon = ""
  var hovered = false
  var swatch: Finish?
  var keyHint = ""
  var displayTitle: String?
  var artwork: ((NSRect, Bool) -> Void)?
  private var tracker: NSTrackingArea?
  override var isFlipped: Bool { true }
  init(_ name: String, _ sf: String, _ style: Look, _ invoke: @escaping () -> Void) {
    super.init(frame: .zero)
    title = name
    icon = sf
    look = style
    onTap = invoke
    isBordered = false
    setButtonType(.momentaryChange)
    focusRingType = .exterior
    target = self
    action = #selector(clicked)
    setAccessibilityLabel(T(name))
  }
  required init?(coder: NSCoder) { fatalError() }
  @objc func clicked() { if isEnabled { onTap?() } }
  override func updateTrackingAreas() {
    if let t = tracker { removeTrackingArea(t) }
    let t = NSTrackingArea(
      rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
      owner: self, userInfo: nil)
    addTrackingArea(t)
    tracker = t
    super.updateTrackingAreas()
  }
  override func mouseEntered(with event: NSEvent) {
    hovered = true
    needsDisplay = true
  }
  override func mouseExited(with event: NSEvent) {
    hovered = false
    needsDisplay = true
  }
  override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .pointingHand) } }
  override func draw(_ dirtyRect: NSRect) {
    let b = bounds.insetBy(dx: 1, dy: 1)
    let hi = (hovered || isHighlighted) && isEnabled
    if let artwork {
      artwork(bounds, hi)
      return
    }
    if let swatch {
      let active = look == .active
      let box = CGRect(x: b.minX + 2, y: b.minY + 2, width: b.width - 4, height: b.height - 26)
      let r = box.insetBy(dx: 3, dy: 3)
      NSGraphicsContext.saveGraphicsState()
      NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5).addClip()
      swatch.drawSample(r)
      NSGraphicsContext.restoreGraphicsState()
      plate(r, .clear, 5, C.line, 0.65)
      if active || hi { plate(box, .clear, 8, active ? C.ink : C.line, active ? 1.3 : 1) }
      let y = box.maxY + 2
      text(
        swatch.rawValue, CGRect(x: 0, y: y, width: b.width + 2, height: 20),
        12, active ? .semibold : .regular, active || hi ? C.ink : C.muted, .center)
      if active {
        plate(CGRect(x: b.midX - 23, y: y + 7.5, width: 5, height: 5), C.orange, 2.5)
      }
      return
    }
    let destructive = icon == "trash" || self.title == T("清空")
    if icon == "trash" { plate(CGRect(x: 0, y: b.midY - 8, width: 1, height: 16), C.line) }
    let title = T(displayTitle ?? self.title)
    let active = look == .active || look == .chosen
    let strong = look == .filled
    let radius: CGFloat = b.height > 42 ? 12 : 8
    let tint = (destructive ? NSColor.systemRed : C.ink).withAlphaComponent(hi ? 0.07 : 0)
    let fg: NSColor
    if !isEnabled {
      fg = C.muted.withAlphaComponent(0.60)
    } else if strong {
      fg = C.chrome
    } else if (hi && destructive) || look == .caution {
      fg = C.warn
    } else {
      fg = C.ink
    }
    switch look {
    case .filled:
      plate(b, isEnabled ? (hi ? C.tone(0x353633, 0xddddda) : C.ink) : C.frost, radius)
    case .outline:
      plate(b, tint, radius, hi ? C.muted : C.line)
    case .chosen:
      lifted(2, 1, 0.10) { plate(b, C.tone(0xffffff, 0x50514e), radius - 1) }
      plate(b, .clear, radius - 1, C.line, 0.5)
    case .caution: plate(b, C.amber, radius)
    case .active: plate(b, C.frost, radius, C.ink, 1)
    case .plain, .segment: plate(b, tint, radius)
    }
    if isHighlighted && isEnabled { plate(b, C.ink.withAlphaComponent(0.09), radius) }
    var size: CGFloat = b.height > 43 ? 15 : 13
    let weight: NSFont.Weight = strong || active ? .semibold : .medium
    if AppLanguage.isEnglish {
      let available = b.width - (icon.isEmpty ? 10 : 30) - (keyHint.isEmpty ? 0 : 66)
      while size > 10 && (title as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:weight)]).width > available { size -= 0.5 }
    }
    let tw = ceil(
      (title as NSString).size(withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight)
      ]).width)
    let trailing = icon == "arrow.up.right"
    let sw: CGFloat = icon.isEmpty ? 0 : title.isEmpty ? 20 : 24
    let x: CGFloat = keyHint.isEmpty ? floor(b.midX - (tw + sw) / 2) : 15
    if !icon.isEmpty {
      let sx = trailing ? x + tw + 11 : x
      symbol(
        icon, CGRect(x: sx, y: b.midY - 11, width: 20, height: 22), fg,
        trailing ? size + 1 : title.isEmpty ? 15 : 14)
    }
    if !title.isEmpty {
      let tx = x + (trailing ? 0 : sw)
      text(
        title, CGRect(x: tx, y: b.midY - 13, width: min(tw + 4, b.width - tx), height: 26), size,
        weight, fg)
    }
    if !keyHint.isEmpty {
      text(
        keyHint, CGRect(x: b.maxX - 60, y: b.midY - 11, width: 46, height: 22), 12, .medium,
        strong && isEnabled ? fg.withAlphaComponent(0.74) : C.muted, .right)
    }
  }
}

final class Artboard: TopView {
  var finish: Finish = .solid
  var currentWarning: Box? { didSet { needsDisplay = true } }
  var residual = [Box]()
  var pic: NSImage?
  var plan = Plan() {
    didSet {
      if plan != oldValue {
        cancelDrag()
        selected = nil
      }
    }
  }
  var marking = false {
    didSet {
      selected = nil
      cancelDrag()
    }
  }
  var items: [Box] { marking ? plan.keep : plan.boxes }
  // Capture the modifier at mouse down. Only a new mask or a redraw
  // uses this margin, never a grip, trim, reveal or protected area.
  var allowsCloseText = false
  private var closeText = false
  var smallHint: Box? { didSet { needsDisplay = true } }
  var outlines = false { didSet { needsDisplay = true } }
  // Only available for ordinary masks while repairing a task.
  enum Side { case left, right }
  var trim: Side? { didSet { needsDisplay = true; window?.invalidateCursorRects(for: self) } }
  var onTrim: ((Int, Box, Side) -> Void)?
  var redrawIndex: Int? { didSet { needsDisplay = true; window?.invalidateCursorRects(for: self) } }
  var selected: Int? {
    didSet {
      needsDisplay = true
      if selected != redrawIndex { redrawIndex = nil }
      if selected != oldValue { trim = nil }
      onSelect?()
      window?.invalidateCursorRects(for: self)
    }
  }
  var onReplace: ((Int, Box) -> Void)?
  var onSelect: (() -> Void)?
  struct Grip {
    let x: Int, y: Int  // -1 = leading, +1 = trailing, 0 = unchanged
    static let center = Grip(x: 0, y: 0)
    var moving: Bool { x == 0 && y == 0 }
    static let anchors = [(-1, -1), (1, -1), (1, 1), (-1, 1), (0, -1), (1, 0), (0, 1), (-1, 0)].map
    { Grip(x: $0.0, y: $0.1) }
    func position(_ r: CGRect) -> CGPoint {
      CGPoint(x: r.midX + CGFloat(x) * r.width / 2, y: r.midY + CGFloat(y) * r.height / 2)
    }
    func apply(_ b: Box, _ dx: Int, _ dy: Int, _ size: CGSize) -> Box {
      let w = Int(size.width)
      let h = Int(size.height)
      if moving {
        let a = max(-b.x0, min(dx, w - b.x1))
        let v = max(-b.y0, min(dy, h - b.y1))
        return Box(x0: b.x0 + a, y0: b.y0 + v, x1: b.x1 + a, y1: b.y1 + v)
      }
      return Box(
        x0: x < 0 ? max(0, min(b.x1 - 1, b.x0 + dx)) : b.x0,
        y0: y < 0 ? max(0, min(b.y1 - 1, b.y0 + dy)) : b.y0,
        x1: x > 0 ? min(w, max(b.x0 + 1, b.x1 + dx)) : b.x1,
        y1: y > 0 ? min(h, max(b.y0 + 1, b.y1 + dy)) : b.y1)
    }
  }
  var grip: Grip?
  var selection: Box? {
    guard let i = selected, items.indices.contains(i) else { return nil }
    return items[i]
  }
  func cancelDrag() {
    closeText = false
    drawing = nil
    tentative = nil
    grip = nil
    needsDisplay = true
  }
  func grips(_ r: CGRect) -> [Grip] {
    Grip.anchors.filter { ($0.x != 0 || r.width >= 34) && ($0.y != 0 || r.height >= 34) }
  }
  var locked = false
  var previewing = false
  var extra = [CGRect]()
  var markChanges = true
  var onFinding: ((CGPoint) -> Void)?
  var onRemove: ((CGPoint) -> Void)?
  override func rightMouseDown(with event: NSEvent) {
    if !locked { onRemove?(point(convert(event.locationInWindow, from: nil))) }
  }
  var onAdd: ((Box) -> Void)?
  var drawing: NSPoint?
  var tentative: Box?
  var display = CGRect.zero
  var pixels = CGSize.zero
  var zoom: CGFloat = 1
  var percentage: Int { Int(round(display.width / max(1, pixels.width) * 100)) }
  func set(_ r: Raster) {
    pic = NSImage(cgImage: r.cgImage, size: r.size)
    selected = nil
    pixels = r.size
    cancelDrag()
  }
  func fit(_ size: NSSize) {
    guard pixels.width > 0, size.width > 0, size.height > 0 else { return }
    let scale = min((size.width - 64) / pixels.width, (size.height - 64) / pixels.height) * zoom
    let w = max(1, round(pixels.width * scale))
    let h = max(1, round(pixels.height * scale))
    setFrameSize(NSSize(width: max(w + 64, size.width), height: max(h + 64, size.height)))
    display = CGRect(
      x: floor((bounds.width - w) / 2), y: floor((bounds.height - h) / 2), width: w, height: h)
    needsDisplay = true
    window?.invalidateCursorRects(for: self)
  }
  override func resetCursorRects() {
    guard !locked, !plan.omit else { return }
    addCursorRect(display, cursor: .crosshair)
    guard redrawIndex == nil, trim == nil else { return }
    for b in items where project(b.rect).intersects(visibleRect) {
      addCursorRect(project(b.rect).intersection(visibleRect), cursor: .openHand)
    }
    if let b = selection {
      let r = project(b.rect)
      for g in grips(r) {
        let p = g.position(r)
        addCursorRect(
          CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10),
          cursor: g.x == 0 ? .resizeUpDown : g.y == 0 ? .resizeLeftRight : .crosshair)
      }
    }
  }
  func point(_ p: CGPoint) -> CGPoint {
    CGPoint(
      x: (p.x - display.minX) * pixels.width / display.width,
      y: (p.y - display.minY) * pixels.height / display.height)
  }
  func project(_ r: CGRect) -> CGRect {
    CGRect(
      x: display.minX + r.minX * display.width / pixels.width,
      y: display.minY + r.minY * display.height / pixels.height,
      width: r.width * display.width / pixels.width,
      height: r.height * display.height / pixels.height)
  }
  func start(_ p: CGPoint, forceNew: Bool = false, close: Bool = false) {
    if previewing && !residual.isEmpty {
      onFinding?(point(p))
      return
    }
    guard !locked, !plan.omit else { return }
    cancelDrag()
    if trim != nil {
      if let b = selection, project(b.rect).contains(p) { drawing = point(p) }
      return
    }
    let compact = close && allowsCloseText && !marking && !plan.reveal
    if redrawIndex != nil {
      if display.contains(p) {
        drawing = point(p)
        closeText = compact
      }
      return
    }
    if !forceNew, let b = selection {
      let r = project(b.rect)
      if let anchor = grips(r).first(where: {
        let v = $0.position(r)
        return abs(p.x - v.x) < min(7, max(2, r.width * 0.4))
          && abs(p.y - v.y) < min(7, max(2, r.height * 0.4))
      }) {
        drawing = point(p)
        grip = anchor
        return
      }
    }
    selected = nil
    if display.contains(p) {
      drawing = point(p)
      if !forceNew, let hit = items.lastIndex(where: { project($0.rect).contains(p) }) {
        selected = hit
        grip = .center
      } else {
        closeText = compact
      }
    }
  }
  func drag(_ p: CGPoint) {
    guard !locked, !plan.omit, let a = drawing else { return }
    let q = point(p)
    if let trim, let b = selection {
      let x = trim == .left ? Int(floor(q.x)) : Int(ceil(q.x))
      if x <= b.x0 || x >= b.x1 { tentative = nil }
      else {
        tentative = Box(x0: trim == .left ? x : b.x0, y0: b.y0,
          x1: trim == .right ? x : b.x1, y1: b.y1)
      }
    } else if let grip, let b = selection {
      tentative = grip.apply(b, Int((q.x - a.x).rounded()), Int((q.y - a.y).rounded()), pixels)
    } else {
      tentative = Box.make(a, q, size: pixels, reveal: plan.reveal || marking,
        margin: closeText ? 4 : Box.padding)
    }
    needsDisplay = true
  }
  func end(_ p: CGPoint) {
    guard drawing != nil else { return }
    drag(p)
    let box = tentative
    let adjusting = grip != nil
    cancelDrag()
    if let box, !locked, !plan.omit {
      if let side = trim, let i = selected, items.indices.contains(i) {
        trim = nil
        onTrim?(i, box, side)
      } else if let i = redrawIndex, items.indices.contains(i) {
        redrawIndex = nil
        onReplace?(i, box)
      } else if adjusting, let i = selected {
        onReplace?(i, box)
      } else if !adjusting { onAdd?(box) }
    }
  }
  override var acceptsFirstResponder: Bool { true }
  var onCommand: ((NSEvent) -> Bool)?
  var onZoom: ((CGFloat, CGPoint) -> Void)?
  override func keyDown(with event: NSEvent) {
    if onCommand?(event) != true { super.keyDown(with: event) }
  }
  override func magnify(with event: NSEvent) {
    onZoom?(max(0.1, 1 + event.magnification), convert(event.locationInWindow, from: nil))
  }
  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    start(
      convert(event.locationInWindow, from: nil), forceNew: event.modifierFlags.contains(.shift),
      close: event.modifierFlags.contains(.option))
  }
  override func mouseDragged(with event: NSEvent) {
    if drawing != nil { autoscroll(with: event) }
    drag(convert(event.locationInWindow, from: nil))
  }
  override func mouseUp(with event: NSEvent) { end(convert(event.locationInWindow, from: nil)) }
  override func draw(_ dirtyRect: NSRect) {
    guard let pic, !display.isEmpty else { return }
    lifted(12, 4, C.dark ? 0.26 : 0.12) { plate(display, .white) }
    plate(display, .clear, 0, C.line, 0.7)
    func drawPic() {
      pic.draw(
        in: display, from: .zero, operation: .copy, fraction: 1, respectFlipped: true,
        hints: [.interpolation: NSImageInterpolation.high])
    }
    drawPic()
    if previewing {
      if markChanges {
        for change in extra {
          plate(project(change), NSColor(0xff6a21, 0.47), 0, NSColor(0xbe4b0e), 1)
        }
      }
      // Draw last so an overlapping exposure cannot hide a rescan warning.
      for box in residual {
        let r = project(box.rect)
        plate(r, NSColor(0xe31c42, 0.10), 0, .white, 3)
        let path = NSBezierPath(rect: r)
        if box != currentWarning { path.setLineDash([7, 3], count: 2, phase: 0) }
        path.lineWidth = 2.5
        NSColor(0xc41239).setStroke()
        path.stroke()
      }
      return
    }
    if plan.omit {
      plate(display, NSColor(0x252c35))
      text("本页不导出", display, 16, .semibold, .white, .center)
      return
    }
    var all = plan.boxes
    var pins = plan.keep
    func state(_ list: inout [Box]) {
      if let tentative {
        if let i = selected, list.indices.contains(i), grip != nil || redrawIndex != nil || trim != nil {
          list[i] = tentative
        } else { list.append(tentative) }
      }
    }
    if marking { state(&pins) } else { state(&all) }
    if plan.reveal {
      if !outlines { plate(display, NSColor(0x080d13, 0.65)) }
      if !all.isEmpty {
        NSGraphicsContext.saveGraphicsState()
        let path = NSBezierPath()
        for box in all { path.appendRect(project(box.rect)) }
        path.addClip()
        drawPic()
        NSGraphicsContext.restoreGraphicsState()
      }
      for box in all { plate(project(box.rect), .clear, 0, .white, 1.5) }
    } else {
      for (i, box) in all.enumerated() where project(box.rect).intersects(dirtyRect) {
        let r = project(box.rect)
        if outlines || (!marking && (redrawIndex == i || (trim != nil && i == selected))) {
          plate(r, NSColor(0xff8922, 0.12), 0, NSColor(0xc5490b), 1.5)
          continue
        }
        finish.drawSample(r, box: box, layers: all.count)
        if finish.texture == .solid && finish.ink.value == 0xffffff {
          // Guide only. White-on-white fills otherwise disappear on deselection.
          plate(r.insetBy(dx: 0.5, dy: 0.5), .clear, 0, NSColor(0x707982), 1)
        }
      }
    }
    if let hint = smallHint, drawing == nil, !marking, !plan.reveal {
      let r = project(hint.rect).insetBy(dx: -4, dy: -3)
      plate(r, .clear, 3, .white, 4)
      plate(r, .clear, 3, NSColor(0x195dbf), 2)
    }
    var current = plan
    current.boxes = all
    for p in pins {
      let conflict = !current.coversRequired(p, size: pixels)
      let r = project(p.rect)
      let col = conflict ? C.orange : NSColor(0x007e68)
      plate(r, col.withAlphaComponent(0.12), 0, col, 2)
      if r.minX > 24 && r.height > 18 {
        plate(CGRect(x: r.minX - 22, y: r.midY - 9, width: 18, height: 18), col, 4)
        symbol(
          conflict ? "exclamationmark" : "pin.fill",
          CGRect(x: r.minX - 21, y: r.midY - 8, width: 16, height: 16), .white, 10)
      }
    }
    if let b = tentative ?? selection {
      let r = project(b.rect)
      let stroke = marking ? NSColor(0x008777) : C.orange
      if closeText && tentative != nil {
        let area = visibleRect
        let x = max(area.minX + 3, min(area.maxX - 163, r.midX - 80))
        let y = r.minY >= area.minY + 35 ? r.minY - 32 : r.maxY + 8
        let note = CGRect(x: x, y: y, width: 160, height: 24)
        if area.contains(note) {
          plate(note, C.ink, 6)
          text("窄框留 4 像素，请查字边", note, 12, .medium, .white, .center)
        }
      }
      plate(r, .clear, 0, stroke, 1.5)
      for g in grips(r) {
        let p = g.position(r)
        plate(CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7), .white, 2, stroke, 1.2)
      }
    }
  }
}

extension Finish {
  func drawSample(_ r: CGRect, box: Box? = nil, layers: Int = 1) {
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: r).addClip()
    plate(r, .black)
    if self != .solid {
      let ctx = NSGraphicsContext.current!.cgContext
      ctx.translateBy(x: r.minX, y: r.maxY)
      ctx.scaleBy(x: 1, y: -1)
      ctx.interpolationQuality = texture == .tiles ? .none : .high
      let raster = box.map { material($0, layers: layers) }
        ?? sample(width: max(1, Int(r.width * 2)), height: max(1, Int(r.height * 2)))
      ctx.draw(raster.cgImage, in: CGRect(origin: .zero, size: r.size))
    }
    NSGraphicsContext.restoreGraphicsState()
  }
}

/// Bilingual prompts with runtime counts. Keep file contents and identifiers intact.
func localizedPrompt(_ chinese: String, _ english: String) -> String {
  AppLanguage.isEnglish ? english : chinese
}
