import Foundation

// Separate optional executable. It runs with the invoking user's file access,
// not with the GUI application's App Sandbox grants. Uses stdin, not a daemon.
@main struct PartifCLI {
  static func reply(_ value: [String: Any], _ status: Int32) -> Never {
    guard
      let data = try? JSONSerialization.data(
        withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
    else { exit(1) }
    FileHandle.standardOutput.write(data + Data([10]))
    exit(status)
  }
  static func fail(_ id: String) -> Never { reply(["version": 1, "error": id], 1) }
  static func main() {
    if CommandLine.arguments.count == 2, CommandLine.arguments[1] == "--help" {
      reply(
        [
          "version": 1,
          "example": ["instruction": Brief.englishSupportExample, "inputs": ["/absolute/input.png"]],
          "example_zh_Hans": ["instruction": Brief.supportExample, "inputs": ["/absolute/input.png"]],
          "optional": "output must be an absolute new directory. Omit for a dry run.",
          "keep": Array(Brief.englishLabels.keys).sorted(), "keep_zh_Hans": Brief.labels,
          "targets": Array(Brief.englishKinds.keys).sorted(),
          "targets_zh_Hans": Array(Brief.aliases.keys).sorted() + ["常规隐私"],
          "colors": Ink.palette.map(\.name) + ["#RRGGBB"],
          "finishes": Texture.allCases.map { $0 == .solid ? "纯色" : $0.rawValue },
        ], 0)
    }
    guard CommandLine.arguments.count == 1 else { fail("use_stdin_or_help") }
    // Pipes may deliver a request in several chunks. Never execute a valid
    // prefix before the caller has finished sending the complete request.
    var raw = Data()
    do {
      while raw.count <= 65536,
        let chunk = try FileHandle.standardInput.read(upToCount: 65537 - raw.count), !chunk.isEmpty
      {
        raw.append(chunk)
      }
    } catch {
      fail("read_error")
    }
    guard raw.count <= 65536,
      let request = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
      Set(request.keys).isSubset(of: ["instruction", "inputs", "output", "keep"]),
      let sentence = request["instruction"] as? String, let paths = request["inputs"] as? [String],
      !paths.isEmpty, paths.count <= 100, Set(paths).count == paths.count,
      paths.allSatisfy({ $0.hasPrefix("/") && !$0.contains("\0") })
    else { fail("bad_request") }
    guard var brief = try? Brief.parse(sentence) else { fail("bad_instruction") }
    guard brief.acceptKeep(request["keep"]) else { fail("bad_keep") }
    var directory: URL?
    if request["output"] != nil {
      guard let path = request["output"] as? String, path.hasPrefix("/"), !path.contains("\0"),
        !FileManager.default.fileExists(atPath: path)
      else { fail("new_directory_required") }
      directory = URL(fileURLWithPath: path, isDirectory: true)
    }
    do {
      let set = try Workset.prepare(
        paths.map { .file(URL(fileURLWithPath: $0)) }, brief: brief, stop: StopFlag())
      var saved = [Int]()
      if let directory, !set.ready.isEmpty {
        do { saved = try set.saveNewFolder(directory) } catch { fail("new_directory_required") }
      }
      let rows = set.items.map { item -> [String: Any] in
        var row: [String: Any] = [
          "index": item.index, "pages": item.pages, "matches": item.counts, "regions": item.masks,
          "state": item.code, "detail": item.detail, "checks": item.checks,
        ]
        if saved.contains(item.index) {
          row["file"] = item.output
          row["state"] = "saved_for_review"
        } else if directory != nil && item.bytes != nil {
          row["state"] = "write_unverified"
          row["detail"] = "写入未核验"
        }
        return row
      }
      let failed = set.blocks > 0 || (directory != nil && saved.count != set.ready.count)
      reply(
        [
          "version": 1, "dry_run": directory == nil, "requires_review": true, "saved": saved.count,
          "scope": brief.scope, "keep": brief.keep, "scope_en": brief.scopeEnglish, "scope_zh_Hans": brief.scope,
          "keep_en": brief.keepEnglish, "keep_zh_Hans": brief.keep, "color": brief.finish.ink.hex, "style": brief.finish.rawValue,
          "results": rows,
        ], failed ? 2 : 0)
    } catch { fail("task_failed") }
  }
}
