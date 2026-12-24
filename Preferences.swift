import Foundation

enum UseCase: String, CaseIterable, Codable {
  case document, chat, travel, photo, support
  var title: String {
    switch self {
    case .document: return "正式文件"
    case .chat: return "对话截图"
    case .travel: return "行程分享"
    case .photo: return "照片"
    case .support: return "技术反馈"
    }
  }
  static func inferred(_ brief: Brief, files: [LocalInput], keep: [String]) -> UseCase? {
    if keep.contains(where: { ["金额", "日期", "合计", "总计", "单价", "合计金额", "Total"].contains($0) }) {
      return .document
    }
    if keep.contains(where: { ["入住", "房型"].contains($0) }) { return .travel }
    if keep.contains(where: { ["版本", "错误码", "错误代码", "Error"].contains($0) })
      || brief.targets.contains(.credential) || brief.targets.contains(.ip) || brief.targets.contains(.path)
    {
      return .support
    }
    if files.contains(where: { file in
      switch file {
      case .file(let u): return ["pdf", "txt"].contains(u.pathExtension.lowercased())
      case .snapshot(_, let ext): return ["pdf", "txt"].contains(ext)
      case .memory(let source): return !source.image
      }
    }) {
      return .document
    }
    if brief.targets.contains(.face) { return .photo }
    return nil
  }
}

// One direction only: a human-controlled profile constrains a job; a job
// never updates the profile. There is no file history or content learning.
struct StyleProfile: Codable, Equatable {
  enum Mode: String, Codable, CaseIterable {
    case fixed, suggest, auto
    var title: String {
      switch self {
      case .fixed: return "只用常用款"
      case .suggest: return "只建议，不代换"
      case .auto: return "在许可内自动选择"
      }
    }
  }
  let mode: Mode
  let favorite: String
  let allowed: [String]
  static let catalog: [Finish] = [
    .solid, .paper, .paper.tinted(Ink.palette[1]), .tape, .tape.tinted(Ink.palette[2]), .frost,
    .frost.tinted(Ink.palette[1]), .brush.tinted(Ink.palette[3]), .tiles.tinted(Ink.palette[1]),
  ]
  static let basic = StyleProfile(mode: .fixed, favorite: "素笺", allowed: [])
  static func decode(_ data: Data) throws -> StyleProfile {
    guard data.count <= 4096,
      let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      Set(raw.keys) == ["mode", "favorite", "allowed"],
      let p = try? JSONDecoder().decode(StyleProfile.self, from: data),
      p.allowed.count <= 16, Set(p.allowed).count == p.allowed.count,
      p.allowed.allSatisfy({ $0 != p.favorite }),
      ([p.favorite] + p.allowed).allSatisfy({ decodeName($0) != nil })
    else { throw Issue("invalid_style_profile") }
    return p
  }
  static func decodeName(_ token: String) -> Finish? {
    guard let f = try? Brief.parse("用" + token + "遮住电话").finish, f.caption == token else {
      return nil
    }
    return f
  }
  var permits: [String] { [favorite] + (mode == .fixed ? [] : allowed) }
  func choice(_ scene: UseCase?) -> String {
    let ranking: [String]
    switch scene {
    case .document: ranking = ["纯黑", "素笺"]
    case .travel: ranking = ["海蓝雾墨", "松绿胶带", "雾墨", "素笺"]
    case .photo: ranking = ["海蓝像素", "朱红飞白", "胶带"]
    case .chat: ranking = ["素笺", "海蓝素笺", "松绿胶带"]
    case .support: ranking = ["胶带", "纯黑", "素笺"]
    case nil: ranking = []
    }
    return ranking.first(where: permits.contains) ?? favorite
  }
  func resolve(_ text: String, base: Brief, scene: UseCase?, revision: Bool = false) throws
    -> Decision
  {
    let proposed = choice(scene)
    var result = base
    let explicit = Brief.styleSyntax(try Brief.canonical(text)).contains("用") || revision
    if explicit {
      guard (mode == .auto ? permits : [favorite]).contains(base.finish.caption) else {
        throw Issue("style_not_permitted")
      }
    } else {
      let chosen = mode == .auto ? proposed : favorite
      guard let f = Self.decodeName(chosen) else { throw Issue("invalid_style_profile") }
      result.finish = f
    }
    let suggestion =
      mode == .suggest && proposed != result.finish.caption && !explicit ? proposed : nil
    return Decision(
      brief: result, scene: scene,
      source: explicit
        ? "explicit"
        : (mode == .auto && scene != nil && proposed != favorite ? "scene" : "favorite"),
      suggestion: suggestion)
  }
}
struct Decision {
  let brief: Brief
  let scene: UseCase?
  let source: String
  let suggestion: String?
}
