import Foundation

final class StopFlag: @unchecked Sendable {
  private let lock = NSLock()
  private var stop = false
  func cancel() {
    lock.lock()
    stop = true
    lock.unlock()
  }
  var cancelled: Bool {
    lock.lock()
    defer { lock.unlock() }
    return stop
  }
  func check() throws { if cancelled { throw Issue("已停止") } }
}

struct BatchResult {
  var saved = 0, skipped = 0, failed = 0
  var stopped = false
  var entries = [String]()
  var summary: String {
    if AppLanguage.isEnglish { return (stopped ? "Stopped · " : "") + "Saved \(saved), skipped \(skipped), failed \(failed)" }
    return "\(stopped ? "已停止 · " : "")已生成 \(saved) 份，跳过 \(skipped) 份，失败 \(failed) 份"
  }
}

enum Batch {
  static func run(
    files: [URL], directory: URL, policy: Policy, flag: StopFlag, finish: Finish = .solid,
    reference: Raster? = nil,
    notify: (Int, Int) -> Void
  ) -> BatchResult {
    var tally = BatchResult()
    var marks = [LayoutMark](), anchored = [Box]()
    if let layout = policy.layout, let reference {
      do {
        guard reference.size == layout.size else { throw Issue("参考页尺寸不符") }
        marks = try Scanner.templateMarks(reference,policy:policy,flag:flag)
        // Check only complete observations. Fixed graphics and intentionally
        // partial regions do not provide a reliable text anchor.
        anchored = layout.boxes.filter { box in
          let parts = marks.filter { box.rect.intersects($0.box.rect) }
          return !parts.isEmpty && parts.allSatisfy { box.rect.contains($0.box.rect) }
        }
      } catch {
        if flag.cancelled { tally.stopped = true; return tally }
        tally.skipped = files.count
        tally.entries = files.indices.map { String(format:"%04d",$0+1) + T("  跳过  无法核对模板参考页") }
        return tally
      }
    }
    for (offset, url) in files.enumerated() {
      if flag.cancelled {
        tally.stopped = true
        break
      }
      let seq = String(format: "%04d", offset + 1)
      do {
        let status = try autoreleasepool { () throws -> String? in
          notify(offset + 1, 0)
          let doc = try Source.load(url)
          if doc.warning != nil { return T("含批注或表单，需单独打开核对") }
          var plans = [Plan]()
          let previous = doc.pages.count > 1 ? PriorHeaders() : nil
          for (idx, page) in doc.pages.enumerated() {
            try flag.check()
            notify(offset + 1, idx + 1)
            if let m = policy.layout, m.size != page.raster.size {
              return (AppLanguage.isEnglish ? "Page \(idx+1) size differs from template" : "第 \(idx+1) 页尺寸与模板不同")
            }
            let hits: [Hit]
            do {
              var found: [LayoutMark]?
              let capture: (([LayoutMark]) -> Void)? = anchored.isEmpty ? nil : { found = $0 }
              hits = try autoreleasepool {
                try Scanner.find(page.raster, policy: policy, stop: flag, priorHeaders: previous,
                  captureLayout:capture)
              }
              if !anchored.isEmpty {
                guard let found, !anchored.contains(where: {
                  LayoutMark.compare(marks,found,in:$0) == .conflict
                }) else { return (AppLanguage.isEnglish ? "Page \(idx+1) may be misaligned near template masks. Check each." : "第 \(idx+1) 页固定位置附近的内容可能错位，请逐张核对") }
              }
            } catch let error as ScanConcern {
              return (AppLanguage.isEnglish ? "Page \(idx+1)" : "第 \(idx+1) 页") + " · " + T(error.errorDescription ?? "字段不确定")
            }
            if hits.contains(where: \.smallSenderRisk) { return (AppLanguage.isEnglish ? "Check small text on page \(idx+1)" : "第 \(idx+1) 页小字需核对") }
            if policy.kinds.contains(.quote) || hits.contains(where: \.repeatedName) { return (AppLanguage.isEnglish ? "Check names and quotes on page \(idx+1) screen by screen" : "第 \(idx+1) 页请逐屏核对昵称和引用") }
            if hits.contains(where: \.touchesRow) { return (AppLanguage.isEnglish ? "Check nearby rows or columns on page \(idx+1)" : "第 \(idx+1) 页可能压到邻行或邻列，请单独核对") }
            if hits.isEmpty { return (AppLanguage.isEnglish ? "Page \(idx+1) has no matches" : "第 \(idx+1) 页无匹配") }
            plans.append(Plan(boxes: hits.map(\.box)))
          }
          var review = try Review(doc, plans, finish: finish)
          while true {
            try flag.check()
            let residue = try autoreleasepool {
              try Scanner.residual(review.preview, policy: policy, stop: flag)
            }
            if !residue.isEmpty { return (AppLanguage.isEnglish ? "Page \(review.page+1) rescan: \(residue.count) flags to review" : "第 \(review.page+1) 页复扫仍有 \(residue.count) 处疑点，需手动检查") }
            if let data = try review.confirm(shareWhole: false) {
              try flag.check()
              let target = directory.appendingPathComponent(
                T("待复核-") + seq + (doc.image ? ".png" : ".pdf"))
              try Disk.save(data, to: target, image: doc.image)
              return nil
            }
          }
        }
        if let reason = status {
          tally.skipped += 1
          tally.entries.append(seq + T("  跳过  ") + T(reason))
        } else {
          tally.saved += 1
          tally.entries.append(seq + T("  已生成待复核副本"))
        }
      } catch {
        if flag.cancelled {
          tally.stopped = true
          break
        }
        tally.failed += 1
        let reason = (error as? Issue)?.errorDescription ?? T("读取、识别或写入失败")
        tally.entries.append(seq + T("  失败  ") + T(reason))
      }
    }
    return tally
  }
}
