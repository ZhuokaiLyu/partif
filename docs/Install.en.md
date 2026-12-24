# Install Partif on your Mac

**5.1 RC19 · Apple silicon · macOS 14 or later.** Check Apple menu → About This Mac. This build was tested on macOS 26.6.2. It does not run on Intel Macs, Windows or phones.

## 01  Download the disk image

[Download Partif-5.1.0-rc.19-arm64.dmg](https://github.com/ZhuokaiLyu/partif/releases/download/v5.1.0-rc.19/Partif-5.1.0-rc.19-arm64.dmg) from [ZhuokaiLyu/partif](https://github.com/ZhuokaiLyu/partif/releases/tag/v5.1.0-rc.19). No compiler, account or subscription is required. The Tools folder contains optional CLI and MCP programs.

This release is ad hoc signed. It has no Apple Developer ID signature or notarization. Verify the source. To check a download in your Downloads folder, run this in Terminal.

```sh
shasum -a 256 ~/Downloads/Partif-5.1.0-rc.19-arm64.dmg
```

Compare all 64 characters with the DMG entry in [SHA256SUMS.txt](https://github.com/ZhuokaiLyu/partif/releases/download/v5.1.0-rc.19/SHA256SUMS.txt). A matching checksum verifies the bytes only. Stop if it differs or you do not trust the source.

## 02  Drag the app into Applications

Open the DMG. If you have an earlier copy, quit and back it up first. Drag **partif.app** to **Applications**, eject the disk image, then open Partif from Applications.

![Drag partif.app to Applications](drag-en.svg)

## 03  First launch

If macOS cannot verify the developer, check the download first. Only if you trust the app and accept the risk, follow [Apple’s instructions](https://support.apple.com/en-us/102445). After trying to open Partif, go to **System Settings → Privacy & Security** and look for **Open Anyway** for this app. The diagram shows where to look.

![The app-specific Open Anyway option in System Settings](security-en.svg)

**Stop if macOS reports damage, malware or harm, or if the option is missing.** Do not remove quarantine or disable system protections. Managed Macs may block installation.

## 04  Choose a language and try a sample

Partif starts in Simplified Chinese on Chinese systems and English otherwise. Use **partif → 语言 → English** or **partif → Language → 简体中文** to switch. Advanced dialogs, review prompts and built-in samples use the selected language. Open a sample again to regenerate its pixels. Existing files and edits stay intact.

![English task screen with a fictional support sample](tasks-en.png)

Stop screen sharing. Click **Try Sample**, press Return, then choose **Preview & Copy**. Make sure E407 is readable and both the email and file path are covered. The initial card is an illustration. Always check the actual output.

For a PNG, choose **Reveal Areas → Chat Demo → Select Both Status Messages → Preview Actual Output**. Inspect every edge before confirming. **Save PNG…** writes evidence.png to a new subfolder. Everything inside a box stays visible. Review every copy before sharing.
