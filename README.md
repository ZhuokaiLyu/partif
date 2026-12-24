# Partif · Offline redaction for macOS

Partif hides private information in screenshots, PDFs, long images, batches, and text **on your Mac**. It can keep fields the recipient needs—for example, an error code—while covering email addresses and file paths. No document content is sent to Partif or to an online model.

**[Download Partif for Mac · RC19](https://github.com/ZhuokaiLyu/partif/releases/download/v5.1.0-rc.19/Partif-5.1.0-rc.19-arm64.dmg)** · [All downloads and checksums](https://github.com/ZhuokaiLyu/partif/releases/tag/v5.1.0-rc.19)

Apple silicon · macOS 14+ target · ad hoc signed, without Apple notarization. Read the first-open instructions below. Switch between English and Simplified Chinese in the partif menu. The choice applies to editing, review, feedback and built-in samples. Reopen a sample to render new pixels. File contents, custom instructions and saved outputs stay unchanged.

[中文说明](README.zh-CN.md) · [English installation guide](docs/Install.en.md) · [CLI](docs/CLI.md) · [Local MCP server](docs/Background.md) · [Test plan](docs/Tests.md) · [Security boundaries](SECURITY.md)

![Partif task screen using fictional data](docs/tasks-en.png)

## What stays available

- Desktop task mode, manual editing, selected-fragment cards, PNG/JPEG/HEIC/TIFF/WebP input, image-only PDF output, long-image review, batch processing, CLI, and local MCP.
- Simplified Chinese and English. The first launch follows macOS: Chinese systems use Chinese; every other system defaults to English. Change it immediately from **partif → Language**.
- Chinese instructions remain compatible. English uses the same strict local parser. Example: `Hide email addresses and file paths, keep error codes.`
- Unsupported, ambiguous, or partially recognized instructions are rejected as a whole. Partif never silently drops an unknown condition and runs a weaker request.
- Processing remains local. The app sandbox has no network entitlement. CLI and MCP inherit the invoking process's file permissions, so use dedicated folders.

## Quick start

1. Follow the [illustrated installation guide](docs/Install.en.md). Drag partif.app to Applications. No Xcode, account or subscription required.
2. Open the fictional support sample.
3. Enter `Hide email addresses and file paths, keep error codes.`
4. Stop screen sharing before opening the preview. Confirm that E407 is visible and that both private rows are fully covered.
5. Review every page and edge before saving or sharing. A successful automatic scan does not prove that an output is safe.

## Optional local build

Requirements: Apple silicon, macOS 14+, Xcode/Command Line Tools with the macOS SDK, Swift, and Python 3. No package download or paid service is required.

```sh
bash build.sh
bash build-cli.sh
bash build-agent.sh
../build/partif.app/Contents/MacOS/partif --self-test
python3 Tests/i18n.py
```

The app is ad-hoc signed and not notarized. Do not disable macOS security protections. See [release verification](docs/Release.md) before distributing a build.

## English instruction boundary

Try these instructions with fictional files.

```text
Hide names and addresses.
Hide billing email addresses, keep invoice numbers.  # rejected: “billing” is an unsupported condition
Hide email addresses and file paths, keep error codes.
Also hide phone numbers.
```

The second line is intentionally rejected. Partif accepts only the documented categories and keep labels; it does not infer business meaning. Real names, addresses, account values, paths, or messages should never be placed in an instruction.

## Privacy and output responsibility

OCR, face detection, barcode detection, masking, and export run locally with Apple frameworks. A client that can already read your filesystem, screen, clipboard, or dedicated MCP inbox may still see originals. Outputs are drafts for human review. OCR and rule-based detection can miss text, infer the wrong row, or reveal context even when the requested categories were found.

Partif writes new opaque PNGs or image-only PDFs and does not overwrite originals. PDF annotations, forms, links, text layers, and signatures are not preserved. Clipboard managers and sync services remain outside Partif's control.

MIT licensed. All included demonstrations and bilingual regression fixtures use fictional data.

