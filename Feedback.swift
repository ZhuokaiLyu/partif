import AppKit

/// Owned by one desktop session. No references to files, instructions, or OCR.
final class SessionFeedback {
  private let fragments: Bool
  init(fragments: Bool = false) { self.fragments = fragments }
  private(set) var enabled = false
  private var ready = 0, blocked = 0, edits = 0
  private var durations = [0, 0, 0]

  func startTime() -> TimeInterval? {
    enabled ? ProcessInfo.processInfo.systemUptime : nil
  }

  func completed(_ start: TimeInterval?, ready: Int, blocked: Int) {
    guard enabled, let start else { return }
    self.ready += ready
    self.blocked += blocked
    let seconds = ProcessInfo.processInfo.systemUptime - start
    durations[seconds < 5 ? 0 : seconds < 30 ? 1 : 2] += 1
  }

  func corrected() {
    if enabled { edits += 1 }
  }

  private func clear() {
    enabled = false
    ready = 0
    blocked = 0
    edits = 0
    durations = [0, 0, 0]
  }

  var report: String? {
    guard enabled else { return nil }
    if AppLanguage.isEnglish {
      let heading = fragments ? "Selected areas" : "Local tasks"
      let unit = fragments ? "Previews" : "Files processed"
      let changes = fragments ? "Changes after review" : "Edits returned"
      let timing = fragments ? "Time per preview" : "Time per batch"
      return """
      Partif 5.1.0-rc.19 (34) · \(heading)
      \(unit) \(ready + blocked)    Drafts \(ready)    Blocked \(blocked)
      \(changes) \(edits)
      \(timing)    <5s \(durations[0])    5–<30s \(durations[1])    ≥30s \(durations[2])
      """
    }
    if fragments {
    return """
    Partif 5.1.0-rc.19 (34) · 仅公开所选
    预览次数 \(ready + blocked)    生成待核对图 \(ready)    拦截 \(blocked)
    复核后调整选区 \(edits) 次
    生成耗时   <5秒 \(durations[0])    5至不足30秒 \(durations[1])    ≥30秒 \(durations[2])
    """
    }
    return """
    Partif 5.1.0-rc.19 (34) · 本机任务
    处理份次 \(ready + blocked)    生成待复核副本 \(ready)    拦截 \(blocked)
    人工修改后放回 \(edits) 次
    每批处理耗时   <5秒 \(durations[0])    5至不足30秒 \(durations[1])    ≥30秒 \(durations[2])
    """

  }

  private static var questions: [(String, [String])] { [
    (T("用来做什么？"), [T("向 AI 提问"), T("报错求助"), T("分享资料"), T("只试了示例"), T("其他")]),
    (T("以前怎么处理？"), [T("裁剪"), T("手动画框"), T("其他工具"), T("不分享"), T("其他")]),
    (T("完成了吗？有漏遮或误遮吗？"), [T("完成，没发现问题"), T("修了漏遮才完成"), T("修了误遮才完成"), T("两类都修了才完成"),
       T("未完成，有漏遮"), T("未完成，有误遮"), T("未完成，两者都有"), T("未完成，其他原因"), T("未检查")]),
    (T("有需要还会用吗？为什么？"), [T("会，省时间"), T("会，可以本机处理"), T("会，方便核对"), T("不会，修正太多"), T("不会，原方法更快"), T("不会，仍有顾虑"), T("还不确定")])
  ] }
  typealias Presenter = (NSAlert) -> NSApplication.ModalResponse

  func present(to board: NSPasteboard = .general, show: Presenter = { $0.runModal() }) {
    let alert = NSAlert()
    alert.messageText = T("体验反馈与本次统计")
    alert.informativeText = T("仅在本机预览。复制会替换剪贴板，其他软件可能留存。不会自动发送。漏洞只走已核实的私密入口，未开通请等待。")
    alert.addButton(withTitle: T("取消"))
    alert.addButton(withTitle: T("体验四问…"))
    alert.addButton(withTitle: enabled ? T("查看本次统计…") : T("本次统计（关）…"))
    switch show(alert) {
    case .alertSecondButtonReturn: survey(board, show)
    case .alertThirdButtonReturn: statistics(board, show)
    default: break
    }
  }

  private func survey(_ board: NSPasteboard, _ show: Presenter) {
    let form = NSAlert()
    form.messageText = T("只复制这四项回答")
    form.informativeText = T("仅供本地回顾。公开反馈只写虚构步骤、期望与实际表现，勿附真实截图、日志、剪贴板内容或原件。")
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 430, height: 160))
    var menus = [NSPopUpButton]()
    for (i, question) in Self.questions.enumerated() {
      let y = 126 - i * 40
      let label = NSTextField(labelWithString: question.0)
      label.frame = NSRect(x: 0, y: y, width: 208, height: 22)
      view.addSubview(label)
      let menu = NSPopUpButton(frame: NSRect(x: 210, y: y, width: 218, height: 26))
      menu.setAccessibilityLabel(question.0)
      menu.addItems(withTitles: [T("跳过")] + question.1)
      view.addSubview(menu)
      menus.append(menu)
    }
    form.accessoryView = view
    form.addButton(withTitle: T("取消"))
    form.addButton(withTitle: T("复制回答"))
    guard show(form) == .alertSecondButtonReturn else { return }
    // Only serialize constants indexed by selection. Never export a control's text.
    let answers = zip(Self.questions, menus).map { question, menu -> String in
      let index = menu.indexOfSelectedItem - 1
      return question.0 + " " + (question.1.indices.contains(index) ? question.1[index] : T("跳过"))
    }
    copy(answers.joined(separator: "\n"), board, show)
  }

  private func statistics(_ board: NSPasteboard, _ show: Presenter) {
    let dialog = NSAlert()
    let snapshot = report
    dialog.messageText = enabled ? T("本次统计 · 复制内容预览") : T("本次统计默认关闭")
    dialog.informativeText = snapshot ?? T("仅从开启后按任务统计处理份次、生成与拦截数、修正次数与耗时区间。含示例和重试。退出或关闭统计即清空。")
    dialog.addButton(withTitle: T("取消"))
    if let snapshot {
      dialog.accessoryView = NSTextField(wrappingLabelWithString:
        T("仅含处理统计。生成副本仍需人工复核。清空任务不会清空统计。关闭统计无法撤回已复制内容。"))
      dialog.accessoryView?.frame = NSRect(x: 0, y: 0, width: 405, height: 54)
      dialog.addButton(withTitle: T("复制统计"))
      dialog.addButton(withTitle: T("关闭并清空"))
      switch show(dialog) {
      case .alertSecondButtonReturn: copy(snapshot, board, show)
      case .alertThirdButtonReturn: clear()
      default: break
      }
    } else {
      dialog.addButton(withTitle: T("仅本次开启"))
      if show(dialog) == .alertSecondButtonReturn { enabled = true }
    }
  }

  private func copy(_ text: String, _ board: NSPasteboard, _ show: Presenter) {
    let item = NSPasteboardItem()
    if item.setString(text, forType: .string),
       item.setString("", forType: .init("org.nspasteboard.ConcealedType")) {
      board.prepareForNewContents(with: [.currentHostOnly])
      if board.writeObjects([item]) { return }
    }
    let error = NSAlert()
    error.messageText = T("复制失败，请勿直接粘贴旧内容。")
    error.addButton(withTitle: T("返回"))
    _ = show(error)
  }
}
