import Darwin
import Foundation

typealias Object = [String: Any]
let version = "1.3.0"
func encoded(_ x: Object) -> Data {
  try! JSONSerialization.data(withJSONObject: x, options: [.sortedKeys, .withoutEscapingSlashes])
}
func json(_ x: Object) -> String { String(decoding: encoded(x), as: UTF8.self) }
func folder(_ path: String) throws -> URL {
  guard path.hasPrefix("/") else { throw Issue("absolute_paths_required") }
  let u = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    .resolvingSymlinksInPath()
  let m = try u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
  guard m.isDirectory == true, m.isPackage != true, u.path != "/" else {
    throw Issue("invalid_folder")
  }
  return u
}
// One trusted, dedicated inbox. Capture bytes once so later conversational
// revisions cannot silently process a newer file with the same name.
func capture(_ root: URL, single: Bool) throws -> [LocalInput] {
  let dir = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
  guard dir >= 0 else { throw Issue("inbox_unavailable") }
  defer { close(dir) }
  let list = try FileManager.default.contentsOfDirectory(
    at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
  let names = list.filter { Source.suffixes.contains($0.pathExtension.lowercased()) }.sorted {
    $0.lastPathComponent < $1.lastPathComponent
  }
  guard !names.isEmpty, names.count <= 100 else { throw Issue("expected_1_to_100_inputs") }
  guard !single || names.count == 1 else { throw Issue("multiple_inputs_specify_batch") }
  var remaining = Workset.limit
  return try names.map { u in
    let fd = openat(dir, u.lastPathComponent, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
    guard fd >= 0 else { throw Issue("input_unavailable") }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? file.close() }
    var info = stat()
    guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
      info.st_size > 0,
      info.st_size <= min(remaining, Source.maxBytes)
    else { throw Issue("input_type_or_size") }
    let count = Int(info.st_size)
    guard let data = try file.read(upToCount: count + 1), data.count == count else {
      throw Issue("read_failed")
    }
    remaining -= count
    return LocalInput.snapshot(data, u.pathExtension.lowercased())
  }
}

final class Run: @unchecked Sendable {
  let decision: Decision
  let mode: String
  let job = UUID().uuidString
  let flag = StopFlag()
  let brief: Brief, inputs: [LocalInput]
  private let lock = NSLock()
  private var current = 0, page = 0, finished = false
  private var work: Workset?
  // The main request loop owns all writes; the serial queue only prepares.
  private var saved: [Int]?
  private var destination: String?
  init(_ inputs: [LocalInput], _ decision: Decision, _ mode: String) {
    self.decision = decision
    self.mode = mode
    self.inputs = inputs
    self.brief = decision.brief
  }
  func start(_ queue: DispatchQueue) {
    queue.async { [weak self] in
      guard let self, !self.flag.cancelled else { return }
      let result = try? Workset.prepare(inputs, brief: brief, stop: flag) {
        [self] n, p in
        self.lock.withLock {
          self.current = n
          self.page = p
        }
      }
      self.lock.withLock {
        self.work = result
        self.finished = true
      }
    }
  }
  var done: Bool { lock.withLock { finished } }
  func report() -> Object {
    lock.withLock {
      var r: Object = [
        "job": job, "instruction": brief.commandEnglish, "instruction_zh_Hans": brief.command,
        "keep": brief.keepEnglish, "keep_zh_Hans": brief.keep, "files": inputs.count,
        "current": current, "page": page, "requires_review": true, "saved": saved?.count ?? 0,
      ]
      r["style"] = [
        "mode": mode, "applied": brief.finish.caption, "source": decision.source,
        "scene": decision.scene?.rawValue ?? "unspecified", "suggestion": decision.suggestion ?? "",
      ]
      guard let work else {
        r["state"] = finished ? "failed" : "processing"
        return r
      }
      r["state"] =
        saved != nil
        ? (saved?.count == work.ready.count ? "saved_for_review" : "write_unverified")
        : (work.blocks > 0 ? (work.ready.isEmpty ? "blocked" : "partial") : "ready")
      r["ready"] = work.ready.count
      r["blocked"] = work.blocks
      r["regions"] = work.masks
      if let destination { r["folder"] = destination }
      r["results"] = work.items.map { d -> Object in
        var x: Object = [
          "index": d.index, "pages": d.pages, "state": d.code, "matches": d.counts,
          "regions": d.masks, "detail": d.detail, "checks": d.checks,
        ]
        if saved?.contains(d.index) == true {
          x["file"] = d.output
          x["state"] = "saved_for_review"
        } else if saved != nil && d.bytes != nil {
          x["state"] = "write_unverified"
          x["detail"] = "写入未核验"
        }
        return x
      }
      return r
    }
  }
  func save(_ root: URL, partial: Bool) throws -> Object {
    if saved != nil { return report() }
    guard done, let work, !work.ready.isEmpty else { throw Issue("nothing_ready") }
    guard partial || work.blocks == 0 else { throw Issue("partial_requires_explicit_permission") }
    let name = "partif-" + job
    guard try folder(root.path).path == root.path else { throw Issue("output_changed") }
    saved = try work.saveNewFolder(root.appendingPathComponent(name, isDirectory: true))
    destination = name
    return report()
  }
}

let jobSpec: Object = [
  "type": "string", "description": "Use the latest job ID from this connection.",
]
let instructionSpec: Object = [
  "type": "string",
  "description":
    "Use a strict instruction such as 'Hide email addresses and file paths, keep error codes.' Chinese remains supported. Quoted display names identify possible reply authors for local human review only. Categories: names, quoted display names, addresses, phone numbers, email addresses, file paths, long ID numbers, accounts and secrets, IPv4 addresses, faces, QR codes. Never enter actual private values. Unsupported or ambiguous conditions are rejected, never weakened.",
]
func tool(_ name: String, _ description: String, _ props: Object, _ required: [String]) -> Object {
  [
    "name": name, "description": description,
    "inputSchema": [
      "type": "object", "properties": props, "required": required, "additionalProperties": false,
    ] as Object,
  ]
}
let tools: [Object] = [
  tool(
    "partif_submit",
    "Read the configured inbox once. Default single refuses multiple files. With explicit consent use batch for all supported files. Returns immediately after capture. Does not save. Poll partif_status. Optional keep labels must be detected on visible rows. No OCR text returned.",
    [
      "instruction": instructionSpec,
      "scene": [
        "type": "string", "enum": UseCase.allCases.map(\.rawValue),
        "description":
          "Optional use context. Omit appearance in the instruction to follow the user’s style policy. Never send private details.",
      ] as Object,
      "selection": ["type": "string", "enum": ["single", "batch"]] as Object,
      "keep": [
        "type": "array", "uniqueItems": true, "maxItems": 8,
        "items": ["type": "string", "enum": Brief.labels + Array(Brief.englishLabels.keys).sorted()] as Object,
      ] as Object,
    ], ["instruction"]),
  tool(
    "partif_status",
    "Get progress, category counts, verified pages, preserved row counts and blocked items. Ready means awaiting human review. Do not infer that an unmatched file is safe.",
    ["job": jobSpec], ["job"]),
  tool(
    "partif_revise",
    "Only style changes such as 'Change to pine green tape', or cumulative additions such as 'Also hide email addresses'. Chinese equivalents remain supported. Keep labels and input bytes remain fixed. Returns a NEW job id. No save. Do not drop requirements to bypass a block.",
    ["job": jobSpec, "instruction": instructionSpec], ["job", "instruction"]),
  tool(
    "partif_save",
    "After user asks to save, write verified drafts once to a new folder in the configured outbox. Only set allow_partial=true if explicitly authorized to save a subset. No sharing.",
    ["job": jobSpec, "allow_partial": ["type": "boolean"]], ["job"]),
  tool(
    "partif_clear",
    "Cancel or release this job before starting a different set. Does not erase saved files.",
    ["job": jobSpec], ["job"]),
]
@main final class Agent {
  let inbox: URL, outbox: URL
  let queue = DispatchQueue(label: "partif.vision", qos: .utility)
  let profile: StyleProfile?
  var active: Run?
  var phase = 0
  init(_ input: URL, _ output: URL, _ profile: StyleProfile?) {
    self.profile = profile
    inbox = input
    outbox = output
  }
  // Publish the effective choices to the client before it submits a job.
  // Only canonical, parser-validated pigment/texture names are interpolated.
  private var advertisedTools: [Object] {
    guard let profile else { return tools }
    let names = profile.mode == .auto ? profile.permits : [profile.favorite]
    let policy =
      " Read-only style policy: \(profile.mode.rawValue). Favorite: \(profile.favorite). Permitted for application: \(names.joined(separator: ", ")). "
    let guidance =
      profile.mode == .auto
      ? "Supply scene and omit style to use local rules. If asked to decide yourself, choose only a permitted style based on stated purpose. Do not inspect pixels."
      : "Omit appearance. Never replace the favorite or apply a suggestion."
    return tools.map { item in
      guard let name = item["name"] as? String, ["partif_submit", "partif_revise"].contains(name)
      else { return item }
      var def = item
      let detail =
        name == "partif_revise"
        ? "Revise only the finish or add a category with 再遮住邮箱. Preserve prior requirements. Return a new job id, no save."
        : (item["description"] as? String ?? "")
      def["description"] = detail + policy + guidance
      return def
    }
  }
  func call(_ name: String, _ a: Object) throws -> Object {
    guard let def = tools.first(where: { $0["name"] as? String == name }),
      let schema = def["inputSchema"] as? Object, let props = schema["properties"] as? Object,
      Set(a.keys).isSubset(of: Set(props.keys))
    else { throw Issue("unknown_tool_or_parameter") }
    func begin(
      _ inputs: [LocalInput], _ b: Brief, _ scene: UseCase?, _ text: String,
      revision: Bool = false
    ) throws -> Object {
      let decision =
        try profile?.resolve(text, base: b, scene: scene, revision: revision)
        ?? Decision(brief: b, scene: scene, source: "instruction", suggestion: nil)
      let run = Run(inputs, decision, profile?.mode.rawValue ?? "manual")
      active = run
      let answer = run.report()
      run.start(queue)
      return answer
    }
    if name == "partif_submit" {
      guard active == nil else { throw Issue("clear_previous_job_first") }
      guard let text = a["instruction"] as? String, var b = try? Brief.parse(text) else {
        throw Issue("bad_instruction")
      }
      guard let option = (a["selection"] ?? "single") as? String,
        ["single", "batch"].contains(option), b.acceptKeep(a["keep"])
      else { throw Issue("bad_selection_or_keep") }
      var scene: UseCase?
      if let supplied = a["scene"] {
        guard let id = supplied as? String, let value = UseCase(rawValue: id) else {
          throw Issue("bad_scene")
        }
        scene = value
      }
      let files = try capture(inbox, single: option == "single")
      return try begin(files, b, scene ?? UseCase.inferred(b, files: files, keep: b.keep), text)
    }
    guard let run = active, run.job == a["job"] as? String else {
      throw Issue("unknown_or_superseded_job")
    }
    switch name {
    case "partif_status": return run.report()
    case "partif_clear":
      run.flag.cancel()
      active = nil
      return ["state": "cleared"]
    case "partif_save":
      let value = a["allow_partial"] ?? false
      guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else {
        throw Issue("boolean_required")
      }
      return try run.save(outbox, partial: n.boolValue)
    case "partif_revise":
      guard run.done else { throw Issue("still_processing") }
      guard let text = a["instruction"] as? String,
        ["换成", "改成", "再遮住"].contains(where: Policy.normalized(text).hasPrefix),
        let b = try? Brief.resolve(text, previous: run.brief),
        Set(run.brief.targets).isSubset(of: Set(b.targets))
      else { throw Issue("unsupported_revision") }
      return try begin(run.inputs, b, run.decision.scene, text, revision: true)
    default: throw Issue("unknown_tool")
    }
  }
  func handle(_ line: String) {
    let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? Object
    let id = message?["id"] ?? NSNull()
    func send(_ key: String, _ data: Object) {
      var response: Object = ["id": id, "jsonrpc": "2.0"]
      response[key] = data
      FileHandle.standardOutput.write(encoded(response) + Data([10]))
    }
    func fail(_ code: Int, _ reason: String) { send("error", ["code": code, "message": reason]) }
    guard let message else { return fail(-32700, "Parse error") }
    guard message["jsonrpc"] as? String == "2.0", let method = message["method"] as? String else {
      return fail(-32600, "Invalid Request")
    }
    if message["id"] == nil {
      if method == "notifications/initialized" && phase == 1 { phase = 2 }
      return
    }
    guard id is String || (id is NSNumber && CFGetTypeID(id as CFTypeRef) != CFBooleanGetTypeID())
    else { return fail(-32600, "Invalid id") }
    let p = message["params"] as? Object ?? [:]
    if method == "ping" { return send("result", [:]) }
    if method == "initialize" && phase == 0 {
      guard let v = p["protocolVersion"] as? String else {
        return fail(-32602, "Missing protocolVersion")
      }
      let supported = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
      phase = 1
      return send(
        "result",
        [
          "protocolVersion": supported.contains(v) ? v : supported[0],
          "capabilities": ["tools": ["listChanged": false]],
          "serverInfo": ["name": "partif-agent", "version": version],
        ])
    }
    guard phase == 2 else { return fail(-32600, "Initialize first") }
    if method == "tools/list" { return send("result", ["tools": advertisedTools]) }
    guard method == "tools/call" else { return fail(-32601, "Method not found") }
    guard let name = p["name"] as? String, let a = (p["arguments"] ?? Object()) as? Object else {
      return fail(-32602, "Invalid params")
    }
    var body: Object
    var isFailure = false
    do { body = try call(name, a) } catch let e as Issue {
      isFailure = true
      body = ["error": e.localizedDescription]
    } catch {
      isFailure = true
      body = ["error": "local_io_failed"]
    }
    send("result", ["content": [["type": "text", "text": json(body)]], "isError": isFailure])
  }
  static func main() {
    let a = CommandLine.arguments
    guard a.count == 5 || a.count == 7, a[1] == "--inbox", a[3] == "--outbox",
      let input = try? folder(a[2]),
      let output = try? folder(a[4]),
      !(input.path + "/").hasPrefix(output.path + "/"),
      !(output.path + "/").hasPrefix(input.path + "/")
    else {
      FileHandle.standardError.write(
        Data(
          "partif-agent --inbox /absolute/in --outbox /absolute/out [--style /absolute/Style.json] (separate directories)\n"
            .utf8))
      exit(1)
    }
    var preferences: StyleProfile?
    if a.count == 7 {
      guard a[5] == "--style", a[6].hasPrefix("/"), let handle = FileHandle(forReadingAtPath: a[6]),
        let data = try? handle.read(upToCount: 4097), let loaded = try? StyleProfile.decode(data)
      else {
        FileHandle.standardError.write(Data("Invalid local style profile. No jobs started.\n".utf8))
        exit(1)
      }
      try? handle.close()
      preferences = loaded
    }
    let server = Agent(input, output, preferences)
    while let line = readLine() { autoreleasepool { server.handle(line) } }
    server.active?.flag.cancel()
  }
}
