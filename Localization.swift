import Foundation

enum AppLanguage: String, CaseIterable {
  case zhHans = "zh-Hans"
  case english = "en"

  private static let key = "partif.language.v1"
  static var current: AppLanguage {
    if let saved = UserDefaults.standard.string(forKey: key), let value = AppLanguage(rawValue: saved) {
      return value
    }
    let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
    return preferred.hasPrefix("zh") ? .zhHans : .english
  }
  static func select(_ value: AppLanguage) {
    UserDefaults.standard.set(value.rawValue, forKey: key)
  }
  static var isEnglish: Bool { current == .english }
}

private let englishUI: [String: String] = [
  "Partif · 离线打码": "Partif · Offline redaction",
  "Partif · 仅公开所选 PNG": "Partif · Reveal selected PNG regions",
  "关于 partif": "About partif", "文件": "File", "编辑": "Edit", "显示": "View", "窗口": "Window",
  "体验反馈与本次统计…": "Feedback and session statistics…", "partif 使用说明": "Partif Help",
  "隐藏 partif": "Hide partif", "退出 partif": "Quit partif", "简体中文": "Simplified Chinese",
  "英语": "English", "语言": "Language", "跟随系统": "Follow System",
  "仅公开所选 PNG…": "Reveal Selected PNG Regions…", "输入处理指令": "Enter Redaction Instruction",
  "执行处理指令": "Run Instruction", "停止任务": "Stop Task", "打开…": "Open…",
  "批量处理…": "Batch Process…", "自动识别": "Detect Automatically", "粘贴截图": "Paste Screenshot",
  "标记必留区": "Mark Required Region", "预览成品": "Preview Output", "关闭文件": "Close File",
  "撤销本页修改": "Undo Page Edit", "重做本页修改": "Redo Page Edit", "剪切": "Cut", "复制": "Copy",
  "粘贴": "Paste", "全选": "Select All", "放大": "Zoom In", "缩小": "Zoom Out",
  "适应窗口": "Fit to Window", "上一页": "Previous Page", "下一页": "Next Page",
  "显示或收起工具栏": "Show or Hide Toolbar", "最小化": "Minimize", "缩放": "Zoom",
  "AI 任务": "AI Task", "返回 AI 任务": "Back to AI Task", "批量处理": "Batch",
  "处理中…": "Processing…", "打开文件": "Open File",
  "打开示例照片": "Open Sample Photo", "试用示例": "Try Sample", "遮得干净，留得漂亮。": "Hide precisely. Reveal beautifully.",
  "松开以打开文件": "Drop to open", "拖入图片、PDF 或文本": "Drop an image, PDF, or text file",
  "仅在本机处理": "Processed only on this Mac", "停止": "Stop", "返回编辑": "Back to Edit",
  "暂存返回": "Save Edits Temporarily", "返回修改": "Back to Edit",
  "三图报障示例": "Three-file Support Sample", "不同图有不同隐私？": "Different private data in each file?",
  "定位缺少的副本": "Find Incomplete Copies", "整组核对": "Review Set", "仅公开所选": "Reveal Selected",
  "批量补遮": "Add Masks to Batch", "样式偏好": "Style Preferences", "手动编辑": "Manual Edit",
  "指令帮助": "Instruction Help", "选择文件": "Choose Files", "更换文件": "Change Files",
  "账单示例": "Billing Sample", "批量示例": "Batch Sample", "预订示例": "Booking Sample",
  "清空任务": "Clear Task", "示例清单": "Sample List", "批次清单": "Batch List",
  "知道了": "OK", "取消": "Cancel", "返回": "Back", "完成": "Done", "删除": "Delete",
  "未完成操作": "Operation Not Completed", "选择需要处理的文件": "Choose files to process",
  "保存已打码副本": "Save redacted copy", "选择多份文件或文件夹": "Choose files or a folder",
  "选择输出文件夹…": "Choose Output Folder…", "保存设置": "Save Settings", "在访达中查看": "Show in Finder",
  "自定义词 · 每行一个或用逗号分隔": "Custom terms · one per line or comma-separated",
  "本次使用，退出后不保留。命中敏感词将遮住整行。": "Used for this session only. A matching sensitive term hides its entire line.",
  "批次遮挡样式": "Batch redaction style", "返回检查": "Back to Review", "修正本份": "Edit This Copy",
  "暂存并返回任务": "Save Edits Temporarily and Return",
  "另存待复核副本…": "Save Draft for Review…", "导出副本…": "Export Copy…",
  "核对并放回任务": "Confirm and Return to Task", "确认并查看下一页": "Confirm and View Next Page",
  "拖入文件，也可先试用示例。": "Drop files here, or start with a sample.", "已清空 · 请添加文件": "Cleared · Add files",
  "打码画布": "Redaction canvas", "按处理状态跳转": "Jump by processing status",
  "用一句指令打码": "Redact with one instruction", "常规隐私": "standard private data",
  "姓名": "names", "引用昵称": "quoted display names", "地址": "addresses", "电话": "phone numbers",
  "邮箱": "email addresses", "路径": "file paths", "人脸": "faces", "二维码": "QR codes",
  "长号码": "long ID numbers", "账号": "accounts and secrets", "IPv4": "IPv4 addresses",
  "错误码": "error codes", "错误代码": "error codes", "日期": "dates", "时间": "times", "金额": "amounts",
  "合计": "totals", "总计": "totals", "入住": "check-in", "房型": "room type", "订单号": "order numbers",
  "版本": "versions", "项目": "items", "数量": "quantities", "单价": "unit prices", "合计金额": "total amounts",
  "发票号": "invoice numbers", "黑色": "Black", "海蓝": "Ocean Blue", "松绿": "Pine Green",
  "朱红": "Vermilion", "鸢紫": "Iris Purple", "琥珀": "Amber", "白色": "White",
  "纯色": "Solid", "胶带": "Tape", "雾墨": "Frosted Ink", "飞白": "Dry Brush", "素笺": "Paper", "像素": "Pixels",
  "本页不导出": "Do not export this page", "窄框留 4 像素，请查字边": "4 px margin · check character edges",
  "报错示例": "Support Sample", "对话示例": "Dialogue Sample", "打开PNG…": "Open PNG…",
  "撤回一框": "Undo Box", "清空选区": "Clear Selections", "预览实际成品": "Preview Actual Output",
  "已逐处核对，允许导出": "Every region reviewed · export enabled",
  "另存 PNG…": "Save PNG…", "复制图片": "Copy Image", "交割清单…": "Disclosure Note…",
  "逐框检查": "Review Each Box",
  "补回上次遮挡": "Restore Previous Masks", "允许新增公开区域": "Allow Newly Revealed Regions",
  "确认公开本页全部内容": "Confirm Revealing the Entire Page", "遮挡方式": "Redaction Mode",
  "全篇样式": "Document Style", "交付检查": "Delivery Review", "同列补遮": "Mask Matching Items in Column",
  "试用报错截图，遮住邮箱和路径，保留错误码": "Try a support screenshot: hide email addresses and file paths, keep error codes",
  "遮住隐私，留下有用的信息。": "Hide private data. Keep what matters.",
  "拖入截图、PDF 或文本，核对后再分享。": "Drop screenshots, PDFs, or text. Review before sharing.",
  "处理指令": "Redaction instruction", "本机处理 · 任务页隐藏原图和文件名": "Processed locally · originals and filenames stay off the task screen",
  "点击试用报错截图 · 全部内容均为虚构": "Try the support sample · all content is fictional",
  "松开以替换任务文件": "Drop to replace task files", "同步失败": "Sync failed", "保留": "Keep", "遮住": "Hide",
  "报错截图  ·  效果示意": "Support screenshot · output preview", "试用后，请打开副本检查遮挡": "After trying it, open the copy and inspect every mask",
  "青屿工坊   /   收款记录": "Blue Isle Studio   /   Payment record", "山湖旅舍": "Lakeview Lodge",
  "预订确认单    /    虚构示例": "Booking confirmation    /    Fictional sample"
]

private let chineseUI: [String: String] = englishUI.reduce(into: [:]) { result, pair in
  if result[pair.value] == nil { result[pair.value] = pair.key }
}

func T(_ source: String) -> String {
  let table = AppLanguage.isEnglish ? englishUI : chineseUI
  if let exact = table[source] { return exact }
  if AppLanguage.isEnglish {
    if source.hasPrefix("第 "), source.contains(" 页") { return source.replacingOccurrences(of: "第 ", with: "Page ").replacingOccurrences(of: " 页", with: "") }
    if source.hasPrefix("共 "), source.contains(" 份") { return source.replacingOccurrences(of: "共 ", with: "Total ").replacingOccurrences(of: " 份", with: " files") }
  }
  return source
}


