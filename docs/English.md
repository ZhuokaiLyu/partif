# Partif · Offline redaction for macOS

> The maintained English overview is now the repository [README](../README.md), with a separate [installation guide](Install.en.md). This page retains detailed RC17 workflow notes. RC18 bilingual source is a candidate, not a published or real-Mac-verified release.

[Download RC17 for Apple silicon](https://github.com/ZhuokaiLyu/partif/releases/download/v5.1.0-rc.17/Partif-5.1.0-rc.17-arm64.dmg) · [Illustrated installation guide](Install.md) · [Checksums and optional utilities](https://github.com/ZhuokaiLyu/partif/releases/tag/v5.1.0-rc.17)

RC17 has a Chinese interface. The RC18 source candidate adds English and Simplified Chinese with system-based selection and an in-app switch. Target: macOS 14+. Builds are ad hoc signed and not notarized. macOS may block them. Verify origin and checksum and follow [Apple’s guidance](https://support.apple.com/en-us/102445). Stop if macOS reports damage or malware. Never disable system protections.

For one PNG, use 仅公开所选 (⇧⌘E). Select one to four **public** regions. Preview the final image, check the edges, confirm, then save or copy. The optional disclosure note is based on your choices and cannot establish safety. The main window retains automatic detection, batch and manual editing, PDF and text. Always inspect every output before sharing.

**Share a support screenshot with the error code visible and your email and file path covered.**

In 5.1 RC, open 样式偏好 to pin a favorite, receive suggestions without changes, or allow automatic selection within a list. The optional local MCP server reads its own profile at startup via --style /absolute/path/Profiles/fixed.json. It does not inherit the GUI settings. The CLI and manual editor are independent.

Click 试用示例 and press Return. The Chinese command `遮住邮箱和路径，保留错误码` tells partif to cover the email and file path and keep the error code. Stop screen sharing before opening 预览与复制. Check that E407 is readable and both private rows are covered. Review the entire copy. Use 预订示例 for the separate booking example.

partif parses a limited Chinese grammar locally. A desktop assistant such as [Skydive](https://openai.com/index/meet-skydive/) may see the entire desktop. Choose inputs and a local destination before screen sharing. End the session before opening originals or results. No live Skydive test has been performed. For fully offline use, operate partif locally. The optional [CLI](CLI.md) reads JSON from stdin, supports dry runs and inherits the caller's permissions outside the GUI sandbox.

![Task mode with a synthetic example](tasks.png)

The GUI, CLI and local MCP server accept built-in keep labels. Missing labels, conflicts or failed readback can block a copy. Both passes use Apple Vision and can share blind spots. Use a dedicated inbox with MCP. Request categories and labels only. Receipts omit OCR text, but a client with filesystem or screen access may still see originals. [Try a fictional booking offline](try.html) after extracting the source package.

## Manual mode

For multiple inputs, use 批次清单 on the task card to jump to a result by status and input number. No filename or source image appears in the menu. A saved automatic draft may still contain sensitive information.

Fixed-position batch processing checks some whole detected rows against the open reference page. Position and ephemeral prefix comparisons can miss swaps. Graphics, unrecognized text and partial lines may still be masked by coordinates alone. Review every file.

When revealing one to three areas of a single image, check the actual crops before copying or saving. This also works for hand-drawn selections. Expansions have a separate review step. Look for adjacent digits, faint text and rows that belong to another transaction. The default button returns to review.

In the manual editor, choose 只公开框内 on an image with no masks or pins, then try 找错误码 or 找账单三项. Supported examples include “Error code E407” and a bill with isolated “Invoice number 123456789”, “Amount $36.42” and “Date 2026-07-18”. The formats are deliberately narrow. Draw your own rectangles if recognition fails. Only the manual suggestions accept these English phrases. Do not enter them as new CLI or MCP instructions.

To share only an invoice number, amount and date, try 账单示例 → 找账单三项 → 预览导出. The desktop editor proposes isolated Chinese fields and re-reads the rendered pixels. Check each crop, the entire copy and whether the values belong to one transaction. A keep label in an agent request may leave unrelated information visible.

Try 批量示例 and press Return. Correct the first image by masking the entire 内部代号 row. Review it, return it to the batch, then click 批量补遮. Check each candidate separately. Reuse adds masks only. Identical content previously revealed in another image still requires explicit approval here. Mixed batches can save only manually reviewed copies.

Choose 手动编辑 for visual adjustments. You blacked out a phone number in the first copy. Did it slip back into the next one?

![An orange highlight catches a number exposed by a second export. All data are fictional.](expanded.png)

Keep the same document open after saving a copy. Remove or shrink a mask, then preview again. partif highlights newly visible regions in orange and pauses saving and copying until you acknowledge the difference. The restore button keeps only the intersection of what both versions disclose. Comparison uses the most recent save or copy in this session. There is no persistent history or cross-file matching.

- Runs on Apple Silicon, macOS 14 or later. The user interface is in Simplified Chinese.
- Uses Apple Vision for local OCR, faces and barcodes. Choose rule categories or import a UTF-8 keyword list. Review suggestions manually. Detected text is covered by row.
- Combine seven presets or a six-digit RGB command with a solid fill, matte tape, frosted ink, dry brush, paper or synthetic pixels. A new opaque black raster receives only permitted RGB spans. Styles are generated independently of the source and applied over the cleared area. One finish applies to the entire document or batch.
- Mark required areas with ⌘K. Preview is blocked if any required rectangle is obscured. This checks geometry only. Use 复扫本页 on a preview to rescan with your selected rules. A match requires a decision. Batch output with residual matches is skipped. A template alone cannot detect residuals.
- Use **只公开框内** to keep selected areas and cover the rest. Right-click a box to remove it.
- Batch mode processes a selection or a folder, optionally applying fixed regions to pages with the exact same pixel dimensions. It generates **drafts for human review**. An unmarked page, a size mismatch with a template or a detected PDF annotation skips the file.
- For each masked page, partif inverts every hidden RGB channel and runs the mask and encoder again. Both encoded image payloads must match. It checks the visible pixels against the source raster and checks the saved bytes on readback. This cannot detect a missed secret or prevent contextual inference.
- Exports new opaque PNGs or image-only PDFs. PDF annotations, forms, links, text layers and digital signatures are not preserved. Check the rendered base page carefully.

Build with macOS SDK 26 or newer and Swift. No external runtime dependencies or online model downloads.

```sh
bash build.sh
bash build-cli.sh
../build/partif.app/Contents/MacOS/partif --self-test
```

Open the built app from Finder. Local ad hoc signature, no Apple notarization. The app runs in the macOS App Sandbox without network entitlements. The OS, sync services and clipboard managers are outside the app's control.

[Tests](Tests.md) · [Security](../SECURITY.md) · [MIT License](../LICENSE)

### Small text in chat screenshots

In desktop repair, use 查小字 to cycle through possible small reply rows. A blue outline only locates text. Draw a mask to cover it. In long screenshot repair for 姓名 or 引用昵称, zoom in and hold Option at mouse down to draw or redraw a text mask with a 4 px margin. Check the edges. Use a normal drag for avatar matching. Up to 512 rows can be shown per page. Some ordinary captions may be flagged, and missing OCR lines may have no hint. Inspect the entire copy locally before sending.

For very plain avatars, the local editor may compare the surrounding rim if all four sides are distinct. Similar suggestions require opt-in. A button or another sender may look identical. After stopping screen sharing, enable 查看候选周边原文 in the picker to inspect nearby text. This option starts off each time. The outline in this preview follows the proposed mask when switching margins. Use 看原框 to check the original mask and 看候选 to return to the candidate. This does not change your selection. Keep the 24 px margin if the 8 px option would expose an edge.

On a long screenshot, one remaining red flag is focused automatically. J and K step through flags. Click a red box during repair to cover it. 保留此处 keeps just the current item visible. 撤销保留 or ⌘Z restores the last decision on this page. Only eligible notification crops can be reviewed together. 严格复核 disables grouping. Inspect unflagged areas as well.
