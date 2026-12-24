import AppKit

/// The agent surface only renders Task receipts. It never installs a source
/// or a review image into Artboard, even for the first frame of a dropped file.
final class TaskSession {
  let feedback = SessionFeedback()
  let field = NSTextField(string: Brief.supportExample)
  var inputs = [LocalInput]()
  var access = [URL]()
  var demo = false
  private(set) var revision = UUID()
  var groupFolder: String?
  var groupOrder = [Int]()
  var groupIssues = [Int: String]()
  var groupWarning: String? {
    if groupIssues.count < 2 { return groupIssues.values.first }
    return (AppLanguage.isEnglish ? "\(groupIssues.count) images flagged. Check each by number." : "共 \(groupIssues.count) 张有疑点，可按编号逐一核对")
  }
  var nextGroupIssue: Int? {
    let other = groupIssues.keys.filter { $0 != selected }
    return other.filter { $0 > selected }.min() ?? other.min()
  }
  // Suggest a different request only for an untouched, unsaved batch.
  // The original contract remains strict unless the user explicitly replaces it.
  var mixedAlternative: Brief? {
    guard !attempted, !hasCorrections, saved.isEmpty, profile == nil, groupFolder == nil,
      let work = receipt, work.items.count > 1, inputs.count == work.items.count,
      work.brief.command == parsed?.command, work.brief.keep.isEmpty,
      work.brief.targets.count > 1, Set(work.brief.targets).isSubset(of: Policy().kinds),
      work.items.contains(where: { $0.code == "missing_target" }),
      work.items.allSatisfy({ item in
        item.image && (item.code == "missing_target" || item.code == "review")
          && item.counts.values.contains(where: { $0 > 0 })
      }),
      work.brief.targets.allSatisfy({ kind in
        work.items.contains { ($0.counts[kind.rawValue] ?? 0) > 0 }
      })
    else { return nil }
    return Brief(targets: [], finish: work.brief.finish)
  }
  var receipt: Workset? {
    didSet {
      revision = UUID()
      groupFolder = nil
      groupOrder.removeAll()
      // Keep reminders only for unchanged positions. Approval is never carried over.
      groupIssues = groupIssues.filter { i, _ in
        guard let old = oldValue?.items, let new = receipt?.items,
          old.indices.contains(i), new.indices.contains(i), let data = old[i].bytes
        else { return false }
        return new[i].bytes == data
      }
    }
  }
  var selected = 0
  var saved = [Int]()
  var attempted = false
  var skippedAutomatic = false
  var opening = false
  var failed = false
  var status = "拖入文件，也可先试用示例。"
  var previous: Brief?
  var destination: URL?
  var destinationScoped = false
  func bindDestination(_ url: URL?) {
    if destinationScoped { destination?.stopAccessingSecurityScopedResource() }
    destination = url
    destinationScoped = url?.startAccessingSecurityScopedResource() ?? false
  }
  static let policyKey = "partif.policy.v1"
  var profile: StyleProfile?
  static func exportInstructions(_ profile: StyleProfile) -> String {
    if AppLanguage.isEnglish {
      return """
      Settings exported. Your task is unchanged. The assistant is not connected automatically.

      1. In your trusted local assistant, pass --style followed by the absolute path of this file to partif-agent. Replace any existing --style path.
      2. Finish unsaved work, then reconnect the assistant and partif-agent.
      3. Refresh the tool list. Verify the partif_submit mode (\(profile.mode.rawValue)) and favorite (\(T(profile.favorite))) before relying on these settings.
      """
    }
    return """
    仅生成了配置文件。任务页未改变，助手不会自动接入。

    1. 在可信的本机助手中，为 partif-agent 的启动参数添加 --style 和所存文件的绝对路径。已有 --style 时替换其后的路径。
    2. 先处理完未保存的任务，再重启助手与 partif-agent 的连接。
    3. 请助手刷新工具列表，核对 partif_submit 说明中的模式（\(profile.mode.rawValue)）和常用款（\(profile.favorite)）。未确认前，请勿假定偏好已生效。
    """
  }
  var defaultCommand: String { AppLanguage.isEnglish ? Brief.englishSupportExample : Brief.supportExample }
  init() {
    field.stringValue = defaultCommand
    if let data = UserDefaults.standard.data(forKey: Self.policyKey) {
      profile = (try? StyleProfile.decode(data)) ?? .basic
      field.stringValue = defaultCommand
    }
  }
  var raw: Brief? { try? Brief.resolve(field.stringValue, previous: previous) }
  var decision: Decision? {
    guard let b = raw, let profile else { return nil }
    let t = (try? Brief.canonical(field.stringValue)) ?? field.stringValue
    let revision = ["换成", "改成", "再遮住"].contains(where: Policy.normalized(t).hasPrefix)
    return try? profile.resolve(
      t, base: b, scene: demo && b.targets == [.name, .phone] ? .travel : UseCase.inferred(b, files: inputs, keep: b.keep),
      revision: revision)
  }
  var parsed: Brief? { profile == nil ? raw : decision?.brief }
  var invalid: String { raw != nil && profile != nil ? T("该款未获许可，请省略款式或修改偏好。") : T("可输入「遮住邮箱和路径，保留错误码」。") }
  var hint: String {
    if hasCorrections { return T("含人工修正 · 重新执行将重置") }
    if let profile {
      if let suggestion = decision?.suggestion {
        return T("建议") + T(suggestion) + T(" · 仍用") + T(profile.favorite)
      }
      return T(profile.mode.title) + " · " + T(parsed?.finish.caption ?? profile.favorite)
    }
    return previous == nil ? T("⌘L  输入指令") : T("⌘L  继续说「换成朱红胶带」")
  }
  func invalidate() {
    receipt = nil
    selected = 0
    saved = []
    attempted = false
    skippedAutomatic = false
    failed = false
  }
  func release() {
    for u in access { u.stopAccessingSecurityScopedResource() }
    if let b = parsed, previous != nil || profile != nil {
      field.stringValue = profile == nil ? b.displayCommand : b.displayRequest
    }
    bindDestination(nil)
    previous = nil
    access = []
    inputs = []
    demo = false
    invalidate()
  }
  deinit {
    for u in access { u.stopAccessingSecurityScopedResource() }
    if destinationScoped { destination?.stopAccessingSecurityScopedResource() }
  }
}

extension Desk: NSTextFieldDelegate {
  @objc func taskMode() {
    guard !busy, doc == nil else { return }
    agentMode = true
    refresh()
    focusTask()
  }
  func manualMode() {
    guard !busy, doc == nil, confirmTaskReplacement() else { return }
    jobs.release()
    agentMode = false
    jobs.field.stringValue = jobs.defaultCommand
    jobs.status = "拖入文件，也可先试用示例。"
    window?.makeFirstResponder(self)
    refresh()
  }
  func clearTask() {
    guard !busy, agentMode, confirmTaskReplacement() else { return }
    jobs.release()
    jobs.field.stringValue = jobs.defaultCommand
    jobs.status = "已清空 · 请添加文件"
    refresh()
  }
  func taskHelp() {
    if AppLanguage.isEnglish {
      _ = alert("Instructions", """
      Press ⌘L, type “Hide email addresses and file paths, keep error codes.” and press Return. Use categories only, never personal details. Try “Also hide phone numbers.” or “Change to pine green tape.” after a run.

      Choose names, addresses, phone numbers, email addresses, faces, QR codes, long numbers, accounts, file paths, IPv4 or standard private data. Names and addresses need labels. Text is usually masked by row. A missing category, required field or unmatched page can block the copy.

      Stop screen sharing before opening an original or preview. Review every page, including mask edges. ⌘S saves a draft. Later edits never recall a saved file or clipboard copy.
      """)
      return
    }
    _ = alert(
      T("用一句指令打码"),
      "按 ⌘L，输入「用海蓝雾墨遮住姓名和电话」，再按回车。请只写类别，不要输入真实号码或姓名。同批次可继续输入「换成朱红胶带」或「再遮住邮箱」。⌘S 另存通过检查的待复核副本。\n\n可选姓名、引用昵称、地址、电话、邮箱、人脸、二维码、长号码、账号、路径、IPv4，或用「常规隐私」综合扫描。姓名与地址依赖标签，文字通常按整行遮挡。指定的每类都要匹配，且每页有匹配才会生成副本。颜色支持六位色值，如 #8039AE。\n\n例如「遮住邮箱和路径，保留错误码」。必留项只写标签，找不到时不会出图。任务页隐藏原图和文件名。外部助手可能看见屏幕或直接读取原件。请退出屏幕协作后在本机打开副本复核。\n\n修正本份会显示原件并暂停本份导出。拖框补遮，按 R 重画，V 对照原图。长图按 Page Down 逐屏查看，选中重复头像可试同列补遮。暂存仅限本次任务。人工核对后可放回批次，旧文件不会撤回。"
    )
  }
  func focusTask() {
    guard agentMode, !busy, !jobs.hasCorrections else { return }
    window?.makeFirstResponder(jobs.field)
    jobs.field.selectText(nil)
  }
  func taskStatus(_ text: String, failure: Bool = false) {
    jobs.status = text
    jobs.failed = failure
    needsDisplay = true
    subviews.first(where: { $0.identifier?.rawValue == "partif.status" })?.setAccessibilityValue(
      T(text))
    if let label = subviews.first(where: { $0.identifier?.rawValue == "partif.status" })
      as? NSTextField
    {
      label.stringValue = T(text)
      label.textColor = failure ? .systemRed : .labelColor
    }
  }
  func taskChanged() {
    guard !busy, agentMode else { return }
    if jobs.hasCorrections, let receipt = jobs.receipt {
      jobs.field.stringValue = receipt.brief.displayCommand
      return
    }
    jobs.invalidate()
    taskStatus(
      jobs.parsed == nil
        ? jobs.invalid : jobs.inputs.isEmpty ? T("拖入文件，也可先试用示例。") : T("指令已就绪 · 按回车执行"))
    refresh()
  }
  func controlTextDidChange(_ obj: Notification) {
    if (obj.object as? NSTextField) === jobs.field { taskChanged() }
  }
  func taskExample(support: Bool = false) {
    guard !busy, agentMode, confirmTaskReplacement() else { return }
    do {
      let sample = try support ? Art.supportTicket() : Art.ticket()
      jobs.release()
      jobs.inputs = [.memory(sample)]
      jobs.demo = true
      jobs.field.stringValue = support ? jobs.defaultCommand : AppLanguage.isEnglish ? (jobs.profile == nil ? "Use ocean blue frosted ink to hide names and phone numbers." : "Hide names and phone numbers.") :
        (jobs.profile == nil ? Brief.example : "遮住姓名和电话")
      taskStatus(support ? "已载入虚构报错图 · 按回车执行" : "已载入虚构预订单 · 按回车执行")
      refresh()
      focusTask()
    } catch { taskStatus("示例无法载入", failure: true) }
  }
  func billExample(batch: Bool) {
    guard !busy, agentMode, jobs.inputs.isEmpty, doc == nil else { return }
    do {
      if batch {
        let examples = try (1...3).map { LocalInput.memory(try Art.bill($0)) }
        jobs.release()
        jobs.inputs = examples
        jobs.demo = true
        jobs.field.stringValue = AppLanguage.isEnglish ? "Hide email addresses." : "遮住邮箱"
        taskStatus(localizedPrompt("3 份虚构账单 · 回车执行后，练习补遮内部代号", "3 sample invoices · Press Return, then mask the internal ID."))
        refresh()
        focusTask()
      } else {
        let bill = try Art.bill(1)
        manualMode()
        guard !agentMode else { return }
        install(bill,T("青屿工坊 · 虚构账单"))
        mode(true)
        message = "点「找账单三项」"
        refresh()
      }
    } catch { taskStatus("无法载入虚构账单",failure:true) }
  }
  func chooseInputs() {
    guard !busy, agentMode else { return }
    let p = NSOpenPanel()
    p.canChooseDirectories = true
    p.allowsMultipleSelection = true
    p.message = localizedPrompt("可多选。文件夹仅读取第一层支持的文件。系统窗口可能显示文件名和缩略图。", "Select files or a folder. Only the top level is read. File names and thumbnails may be visible.")
    p.prompt = localizedPrompt("加入任务", "Add to Task")
    if p.runModal() == .OK { stage(p.urls) }
  }
  func stage(_ urls: [URL]) {
    guard !busy, agentMode, confirmTaskReplacement() else { return }
    jobs.release()
    jobs.access = urls.filter { $0.startAccessingSecurityScopedResource() }
    do {
      var seen = Set<URL>()
      for url in urls {
        let attrs = try url.resourceValues(forKeys: [
          .isSymbolicLinkKey, .isDirectoryKey, .isPackageKey,
        ])
        guard url.isFileURL, attrs.isSymbolicLink != true, attrs.isPackage != true else {
          throw Issue("请选择本地文件或普通文件夹。")
        }
        let folder = attrs.isDirectory == true
        let files =
          try folder
          ? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: .skipsHiddenFiles
          ).sorted { $0.lastPathComponent < $1.lastPathComponent } : [url]
        for f in files where seen.insert(f.standardizedFileURL).inserted {
          let meta = try f.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
          guard meta.isRegularFile == true, meta.isSymbolicLink != true,
            Source.suffixes.contains(f.pathExtension.lowercased())
          else {
            if folder { continue }
            throw Issue("请选择图片、PDF 或 TXT。")
          }
          jobs.inputs.append(.file(f))
          if jobs.inputs.count > 100 { throw Issue("每次最多 100 份文件，请分批添加。") }
        }
      }
      guard !jobs.inputs.isEmpty else { throw Issue("未找到可处理的文件。") }
      taskStatus(localizedPrompt("已选 \(jobs.inputs.count) 份文件 · 按回车执行", "\(jobs.inputs.count) selected · Press Return"))
    } catch {
      jobs.release()
      taskStatus((error as? Issue)?.errorDescription ?? T("读取失败，请重新选择文件。"), failure: true)
    }
    refresh()
    focusTask()
  }
  func taskPaste(_ pb: NSPasteboard) {
    guard !busy, agentMode, confirmTaskReplacement() else { return }
    jobs.release()
    if let data = pb.data(forType: .png) ?? pb.data(forType: .tiff), data.count <= Source.maxBytes,
      let input = try? Source.picture(data)
    {
      jobs.inputs = [.memory(input)]
      taskStatus("已添加 1 张截图 · 按回车执行")
    } else {
      taskStatus("没有可用的图片，请复制 PNG 或 TIFF。", failure: true)
    }
    refresh()
    focusTask()
  }
  func retryMixed(present: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) {
    guard agentMode, !busy, let alternative = jobs.mixedAlternative,
      let original = jobs.receipt?.brief else { return }
    let revision = jobs.revision
    let alert = NSAlert()
    alert.messageText = localizedPrompt("每张图都应该有这些内容吗？", "Should each image contain every category?")
    alert.informativeText = """
      原指令要求每张图都找到\(original.targets.map(\.rawValue).joined(separator: "、"))。没有找到可能是漏识别。若每张都应该有，请返回逐张修正。

      如果这些内容分布在不同图里，可以改为「遮住常规隐私」重新处理整批。不再要求每张都找到原来的每一类，也可能多遮其他内容。请逐张核对。不会自动保存。
      """
    alert.addButton(withTitle: T("返回"))
    alert.addButton(withTitle: localizedPrompt("改用常规隐私并重试", "Retry with standard privacy"))
    if AppLanguage.isEnglish {
      alert.informativeText = "Each file must match \(original.scopeEnglish). If detection missed details, go back and edit the files. If categories vary across files, retrying will replace the original category requirements with standard privacy rules. Check for missed and extra masks. Nothing is saved automatically."
    }
    guard present(alert) == .alertSecondButtonReturn, agentMode, !busy, jobs.revision == revision,
      jobs.mixedAlternative?.command == alternative.command else { return }
    jobs.field.stringValue = alternative.displayCommand
    executeTask()
  }
  @objc func executeTask() {
    guard !busy, agentMode, confirmTaskReplacement() else { return }
    jobs.invalidate()
    guard let brief = jobs.parsed else {
      taskStatus("未执行 · " + jobs.invalid, failure: true)
      refresh()
      return
    }
    let inputs = jobs.inputs
    guard !inputs.isEmpty else {
      taskStatus("先选择文件、粘贴截图或试用示例。", failure: true)
      refresh()
      return
    }
    let started = jobs.feedback.startTime()
    let flag = StopFlag()
    busy = true
    task = flag
    window?.makeFirstResponder(self)
    if jobs.previous != nil
      && (jobs.profile == nil
        || Brief.isRevision(jobs.field.stringValue))
    {
      jobs.field.stringValue = brief.displayCommand
    }
    // A later style-only revision must retain all requested categories
    // even if this run is cancelled or blocked for a missing target.
    jobs.previous = brief
    taskStatus("本机识别中…")
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result {
        try Workset.prepare(inputs, brief: brief, stop: flag, editable: true) { n, page in
          DispatchQueue.main.async {
            if self.task === flag && !flag.cancelled {
              self.taskStatus(localizedPrompt("正在处理 \(n) / \(inputs.count)", "Processing \(n) / \(inputs.count)") + (page > 0 ? localizedPrompt("  ·  第 \(page) 页", "  ·  Page \(page)") : ""))
            }
          }
        }
      }
      DispatchQueue.main.async {
        guard self.task === flag else { return }
        self.busy = false
        self.task = nil
        if flag.cancelled {
          self.taskStatus("任务已停止 · 未写入文件")
        } else if let work = try? result.get() {
          self.jobs.feedback.completed(started, ready: work.ready.count, blocked: work.blocks)
          self.jobs.receipt = work
          self.jobs.selected = work.items.firstIndex(where: { $0.bytes == nil }) ?? 0
          let practice = self.jobs.demo && work.items.count == 3 && work.blocks == 0
          let prompt = brief.targets.contains(.path) ? localizedPrompt("点「整组核对」→「三图报障」，检查版本、时间和错误码", "Review Set → Support Trio to check version, time and error.") : localizedPrompt("点「修正本份」补遮内部代号，核对后试「批量补遮」", "Edit This Copy to mask internal IDs, then apply to the batch.")
          self.taskStatus(practice ? prompt : work.summary,
            failure: work.blocks > 0)
        } else {
          self.taskStatus("未完成 · 请检查输入后重试", failure: true)
        }
        self.refresh()
      }
    }
  }
  func chooseDestination() {
    guard !busy, agentMode, !jobs.inputs.isEmpty else { return }
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.prompt = T("预选位置")
    panel.message = AppLanguage.isEnglish ? "For this task only. Saving creates a new subfolder. Choose a local folder that does not sync." : "仅用于当前任务。此刻不写入文件，另存时新建独立子文件夹。建议选择本机未同步的目录。"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    jobs.bindDestination(url)
    refresh()
  }
  func chooseTaskOutput(present: (NSAlert) -> NSApplication.ModalResponse = { $0.partifRunModal() }) {
    guard !busy, agentMode, let work = jobs.receipt, !work.ready.isEmpty, !jobs.attempted else {
      return
    }
    if let issue = jobs.groupWarning {
      let alert = NSAlert()
      alert.messageText = localizedPrompt("整组检查有疑点，只能另存草稿", "Group review flagged an issue. Drafts only.")
      alert.informativeText = issue + localizedPrompt("。草稿仍可能泄露隐私或缺少必要内容，请勿直接分享。", ". Drafts may reveal private details or omit required information. Do not share them yet.")
      alert.addButton(withTitle:T("取消"))
      alert.addButton(withTitle:localizedPrompt("只存待复核草稿", "Save Drafts Only"))
      let revision = jobs.revision
      guard present(alert) == .alertSecondButtonReturn, jobs.revision == revision else { return }
    }
    let checked = work.ready.filter(\.manual).count
    let remaining = work.ready.count - checked
    var manualOnly = false
    if (checked > 0 && remaining > 0) || work.blocks > 0 {
      let alert = NSAlert()
      let split = checked > 0 && remaining > 0
      alert.messageText = split ? localizedPrompt("这批还有未人工核对的副本", "Some copies still need manual review") : localizedPrompt("本次只能另存部分文件", "Some files cannot be saved")
      alert.informativeText = localizedPrompt("人工核对 \(checked) 份，自动待复核 \(remaining) 份，另有 \(work.blocks) 份未生成或正在修正。\n自动副本可能漏遮，未必包含你的补遮。请先核对再分享。另存后要继续修正才可重新另存。", "Reviewed \(checked), automatic drafts \(remaining), unavailable \(work.blocks). Drafts may miss private details or edits. Check each copy before sharing. Further changes are needed to save again.")
      alert.addButton(withTitle:T("取消"))
      if split { alert.addButton(withTitle:localizedPrompt("仅存人工核对的 \(checked) 份", "Save \(checked) Reviewed")) }
      alert.addButton(withTitle: localizedPrompt("另存可用的 \(work.ready.count) 份", "Save \(work.ready.count) Available"))
      let choice = present(alert)
      guard choice == .alertSecondButtonReturn || (split && choice == .alertThirdButtonReturn) else { return }
      manualOnly = split && choice == .alertSecondButtonReturn
    }
    if let directory = jobs.destination {
      let sub = T("partif-待复核-") + UUID().uuidString.prefix(8)
      saveTask(at: directory.appendingPathComponent(String(sub), isDirectory: true), manualOnly:manualOnly)
      return
    }
    let p = NSOpenPanel()
    p.canChooseFiles = false
    p.canChooseDirectories = true
    p.canCreateDirectories = true
    p.prompt = localizedPrompt("另存待复核副本", "Save for Review")
    let total = manualOnly ? checked : work.ready.count
    p.message = localizedPrompt("另存 \(total) 份，其中 \(checked) 份人工核对。跳过 \(work.items.count-total) 份。请选未同步的本地目录，新建子文件夹，不覆盖原件。", "Saving \(total), including \(checked) reviewed. Skipping \(work.items.count-total). Choose an unsynced folder. Copies go in a new subfolder. Originals stay unchanged.")
    guard p.runModal() == .OK, let parent = p.url else { return }
    let scoped = parent.startAccessingSecurityScopedResource()
    let sub = T("partif-待复核-") + UUID().uuidString.prefix(8)
    saveTask(at: parent.appendingPathComponent(String(sub), isDirectory: true), manualOnly:manualOnly) {
      if scoped { parent.stopAccessingSecurityScopedResource() }
    }
  }
  func saveTask(at url: URL, manualOnly: Bool = false, completion: @escaping () -> Void = {}) {
    guard agentMode, !busy, !jobs.attempted, var selection = jobs.receipt, !selection.ready.isEmpty,
      !manualOnly || selection.ready.contains(where: \.manual),
      let parsed = jobs.parsed, parsed.command == selection.brief.command
    else {
      completion()
      return
    }
    if manualOnly { selection.items.removeAll { !$0.manual } }
    let work = selection
    busy = true
    taskStatus("正在保存并回读…")
    refresh()
    DispatchQueue.global(qos: .userInitiated).async {
      let ids = try? work.saveNewFolder(url)
      DispatchQueue.main.async {
        defer { completion() }
        self.busy = false
        if let ids {
          self.jobs.saved = ids
          self.jobs.attempted = true
          self.jobs.skippedAutomatic = manualOnly
          let problem = ids.count != work.ready.count
          let folder = url.lastPathComponent
          let suffix =
            folder.range(of: #"^partif-(?:待复核|review)-[A-F0-9]{8}$"#, options: .regularExpression) == nil
            ? "" : " · " + folder
          self.taskStatus(
            problem
              ? localizedPrompt("\(ids.count) / \(work.ready.count) 份回读一致，其余请勿分享", "\(ids.count) of \(work.ready.count) verified. Do not share the others.")
              : (manualOnly ? localizedPrompt("仅人工核对项 · ", "Manually reviewed only · ") : "") + localizedPrompt("\(ids.count) 份回读一致", "\(ids.count) saved and verified") + suffix, failure: problem)
        } else {
          self.taskStatus(localizedPrompt("无法新建文件夹，请换一个位置。", "Cannot create a folder. Choose another location."), failure: true)
        }
        self.refresh()
      }
    }
  }
  func setTaskBrief(_ brief: Brief) {
    guard !busy else { return }
    window?.makeFirstResponder(self)
    jobs.field.stringValue = brief.displayCommand
    taskChanged()
  }
  @objc func changeTexture(_ sender: NSPopUpButton) {
    guard var next = jobs.parsed else { return }
    next.finish = Finish(Texture.allCases[sender.indexOfSelectedItem], next.finish.ink)
    setTaskBrief(next)
  }
  static let keepOptions = [
    [String](), ["错误码"], ["版本"], ["错误码", "版本"], ["日期", "金额"],
    ["金额"], ["订单号"], ["入住", "房型"], ["发票号", "金额", "日期"]
  ]
  @objc func changeKeep(_ sender: NSPopUpButton) {
    let n = sender.indexOfSelectedItem
    guard !busy, var b = jobs.parsed, Self.keepOptions.indices.contains(n) else { return }
    b.keep = Self.keepOptions[n]
    if jobs.profile != nil && !Brief.styleSyntax((try? Brief.canonical(jobs.field.stringValue)) ?? jobs.field.stringValue).contains("用") {
      jobs.field.stringValue = b.displayRequest
      taskChanged()
    } else {
      setTaskBrief(b)
    }
  }

  // Only expose the verified in-memory PNG. Never reopen a source or an output path.
  var currentCopy: Data? {
    guard agentMode, !busy, let w = jobs.receipt,
      jobs.parsed?.command == w.brief.command, w.items.indices.contains(jobs.selected)
    else { return nil }
    let item = w.items[jobs.selected]
    guard item.image, item.code == "review" || item.manual, item.verifiedPages == 1,
      !jobs.attempted || jobs.saved.contains(item.index) else { return nil }
    return item.bytes
  }
  static func previewPane(_ image: NSImage) -> NSScrollView {
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 560, height: 310))
    scroll.hasHorizontalScroller = true
    scroll.hasVerticalScroller = true
    scroll.borderType = .lineBorder
    scroll.allowsMagnification = true
    let view = NSImageView(frame: NSRect(origin: .zero, size: image.size))
    view.image = image
    view.isEditable = false
    view.allowsCutCopyPaste = false
    scroll.documentView = view
    scroll.minMagnification = min(1, 530 / image.size.width, 280 / image.size.height)
    scroll.maxMagnification = 4
    let tall = image.size.height >= 2400 && image.size.height >= 2 * image.size.width
    scroll.magnification = tall ? min(1, 530 / image.size.width) : scroll.minMagnification
    if tall {
      let clip = scroll.contentView
      clip.scroll(to: CGPoint(x: 0, y: view.isFlipped ? 0 : max(0, view.bounds.height - clip.bounds.height)))
      scroll.reflectScrolledClipView(clip)
    }
    return scroll
  }
  func previewCopy() {
    let i = jobs.selected
    let warning = jobs.groupWarning.map { T("整组核对有疑点。") + $0 + "。" } ?? ""
    guard let bytes = currentCopy,
      alert(T("确认已结束屏幕共享？"), warning + T("即将显示处理后的图片，仍可能有漏遮。先退出远程协作，再检查每个角落。"), T("查看副本")),
      i == jobs.selected, currentCopy == bytes, let image = NSImage(data: bytes)
    else { return }
    let panel = NSAlert()
    panel.messageText = (AppLanguage.isEnglish ? "Review copy \(i + 1)" : "人工核对第 \(i + 1) 份副本")
    panel.informativeText = T("请滚动检查整张图，可用触控板放大。确认私密内容已遮住，所需信息仍可读。剪贴板管理器可能保留副本。")
    panel.accessoryView = Self.previewPane(image)
    if image.size.height >= 2400 && image.size.height >= 2 * image.size.width {
      panel.informativeText = T("长图按宽度显示。请从图首滚动到图尾，核对漏遮和误遮。剪贴板管理器可能留存副本。")
    }
    panel.addButton(withTitle: T("返回"))
    panel.addButton(withTitle: T("已核对，复制图片"))
    panel.addButton(withTitle: T("修正本份"))
    let answer = panel.partifRunModal()
    guard i == jobs.selected, currentCopy == bytes else { return }
    if answer == .alertThirdButtonReturn { requestRepair(); return }
    guard answer == .alertSecondButtonReturn else { return }
    do {
      try Self.writeLocalPNG(bytes, to: .general)
      taskStatus(localizedPrompt("已复制第 \(i + 1) 份处理图 · 仅本机剪贴板", "Copy \(i+1) on local clipboard"))
    } catch { taskStatus(localizedPrompt("复制失败，请勿直接粘贴旧内容", "Copy failed. Do not paste old clipboard contents."), failure: true) }
  }

  static let commonScopes: [[Kind]] = [
    [], [.name, .phone], [.phone, .mail], [.face, .code], [.phone], [.mail], [.face], [.code],
    [.name, .address, .phone], [.credential, .ip], [.mail, .path], [.path], [.quote], [.name, .quote],
  ]
  @objc func changeScope(_ sender: NSPopUpButton) {
    let n = sender.indexOfSelectedItem
    guard Self.commonScopes.indices.contains(n) else { return }
    guard let current = jobs.parsed else { return }
    let b = Brief(targets: Self.commonScopes[n], finish: current.finish, keep: current.keep)
    if jobs.profile != nil {
      jobs.field.stringValue = b.displayRequest
      taskChanged()
    } else {
      setTaskBrief(b)
    }
  }
  @objc func changeInk(_ sender: NSPopUpButton) {
    guard Ink.palette.indices.contains(sender.indexOfSelectedItem) else { return }
    setFinish(finish.tinted(Ink.palette[sender.indexOfSelectedItem]))
  }
}

// The favorite is always available. The locked checkmark must not grant
// permission to use the previous favorite as an alternative.
private final class StyleOptions: NSView {
  var checks = [NSButton]()
  private var priorState: NSControl.StateValue = .off
  @objc func changeFavorite(_ menu: NSPopUpButton) {
    if let previous = checks.first(where: { !$0.isEnabled }) {
      previous.isEnabled = true
      previous.state = priorState
      previous.setAccessibilityLabel(previous.title)
      previous.toolTip = nil
    }
    guard let selected = checks.first(where: { $0.title == menu.titleOfSelectedItem }) else {
      return
    }
    priorState = selected.state
    selected.state = .on
    selected.isEnabled = false
    selected.setAccessibilityLabel(selected.title + T("，常用款，始终可用"))
    selected.toolTip = T("常用款始终可用。要更换，请使用上方的常用款菜单。")
  }
}

extension Desk {
  func policyForm(_ current: StyleProfile) -> (NSView, () -> StyleProfile) {
    var list = StyleProfile.catalog
    for n in [current.favorite, jobs.parsed?.finish.caption].compactMap({ $0 }) {
      if let f = StyleProfile.decodeName(n), !list.contains(f) { list.append(f) }
    }
    let rows = (list.count + 2) / 3
    let height = CGFloat(rows * 72 + 119)
    let body = StyleOptions(frame: NSRect(x: 0, y: 0, width: 405, height: height))
    let options = StyleProfile.Mode.allCases
    func menu(y: CGFloat, name: String, items: [String]) -> NSPopUpButton {
      let label = NSTextField(labelWithString: name)
      label.frame = NSRect(x: 0, y: y + 4, width: 80, height: 21)
      let m = NSPopUpButton(frame: NSRect(x: 89, y: y, width: 307, height: 28))
      m.setAccessibilityLabel(name)
      m.addItems(withTitles: items)
      body.addSubview(label)
      body.addSubview(m)
      return m
    }
    let mode = menu(y: height - 33, name: localizedPrompt("选款权限", "Mode"), items: options.map(\.title))
    mode.selectItem(at: options.firstIndex(of:current.mode) ?? 0)
    if AppLanguage.isEnglish {
      for (item,value) in zip(mode.itemArray,["Favorite only","Suggest only","Auto within allowed styles"]) { item.title = value }
    }
    let style = menu(y: height - 73, name: localizedPrompt("常用款", "Favorite"), items: list.map { T($0.caption) })
    style.selectItem(at: list.firstIndex { $0.caption == current.favorite } ?? 0)
    let label = NSTextField(labelWithString: localizedPrompt("常用款已勾选并锁定，其余勾选项为备选款", "Your favorite stays selected. Check allowed alternatives."))
    label.frame = NSRect(x: 0, y: height - 110, width: 405, height: 21)
    label.textColor = .secondaryLabelColor
    body.addSubview(label)
    for (i, f) in list.enumerated() {
      let pic = NSImage(
        cgImage: f.sample(width: 104, height: 34).cgImage, size: NSSize(width: 52, height: 17))
      style.item(at: i)?.image = pic
      let x = CGFloat(i % 3) * 135
      let y = CGFloat(rows - 1 - i / 3) * 72
      let sample = NSImageView(frame: NSRect(x: x, y: y + 30, width: 111, height: 31))
      sample.image = NSImage(
        cgImage: f.sample(width: 222, height: 62).cgImage, size: sample.frame.size)
      sample.setAccessibilityElement(false)
      body.addSubview(sample)
      let b = NSButton(checkboxWithTitle: T(f.caption), target: nil, action: nil)
      b.state = current.allowed.contains(f.caption) ? .on : .off
      b.font = .systemFont(ofSize: 12)
      b.frame = NSRect(x: x, y: y + 6, width: 133, height: 24)
      body.checks.append(b)
      body.addSubview(b)
    }
    style.target = body
    style.action = #selector(StyleOptions.changeFavorite(_:))
    body.changeFavorite(style)
    return (
      body,
      {
        let favorite = list[style.indexOfSelectedItem].caption
        return StyleProfile(
          mode: options[mode.indexOfSelectedItem], favorite: favorite,
          allowed: zip(body.checks, list).compactMap { box, option in
            box.state == .on && option.caption != favorite ? option.caption : nil
          })
      }
    )
  }

  func editPolicy() {
    guard !jobs.hasCorrections else { return }
    guard agentMode, !busy else { return }
    let current =
      jobs.profile
      ?? StyleProfile(mode: .fixed, favorite: jobs.parsed?.finish.caption ?? T("素笺"), allowed: [])
    let panel = NSAlert()
    panel.messageText = localizedPrompt("样式偏好", "Styles")
    panel.informativeText = localizedPrompt("只建议时仍用常用款。允许自动选择时，才会在勾选范围内换款。外观不影响识别范围或保存权限。导出只生成配置文件，不会连接助手。", "Suggest keeps your favorite. Auto chooses only allowed styles. Styles do not change detection or saving permissions. Export creates a settings file without connecting to an assistant.")
    let (body, selection) = policyForm(current)
    panel.accessoryView = body
    for title in [localizedPrompt("应用到任务页", "Apply"), "取消", localizedPrompt("导出给 AI…", "Export Profile…"), localizedPrompt("恢复自由指定", "Reset to Manual")] { panel.addButton(withTitle: title) }
    let action =
      panel.partifRunModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    guard [0, 2, 3].contains(action) else { return }
    let profile = selection()
    guard let blob = try? JSONEncoder().encode(profile), (try? StyleProfile.decode(blob)) != nil
    else {
      _ = alert(T("未更改偏好"), T("所选款式无法保存。请重新选择。"))
      return
    }
    if action == 2 {
      let save = NSSavePanel()
      save.nameFieldStringValue = "Style.json"
      save.message = T("仅保存样式配置。助手需通过 --style 加载并重启连接。请选择本机未同步的位置。")
      guard save.runModal() == .OK, let url = save.url else { return }
      do {
        try blob.write(to: url, options: .atomic)
        _ = alert(T("样式配置已导出"), TaskSession.exportInstructions(profile))
      } catch {
        _ = alert(T("未导出"), T("请选择可写的本机位置。"))
      }
      return
    }
    let scope = jobs.parsed?.request
    jobs.profile = action == 3 ? nil : profile
    UserDefaults.standard.set(action == 3 ? nil : blob, forKey: TaskSession.policyKey)
    jobs.previous = nil
    if let scope { jobs.field.stringValue = scope }
    taskChanged()
  }
}

extension Brief {
  var displayCommand: String { AppLanguage.isEnglish ? commandEnglish : command }
  var displayRequest: String { AppLanguage.isEnglish ? Brief(targets:targets,finish:.solid,keep:keep).commandEnglish : request }
}
