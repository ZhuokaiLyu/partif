# Install Partif on macOS (English)

This guide uses the existing fictional screenshots for orientation. They show the RC17 Chinese interface; the RC18 source candidate translates the same controls. No English screenshot is claimed until a real macOS capture is reviewed.

## Build the bilingual candidate

On an Apple-silicon Mac with macOS 14 or later and Xcode Command Line Tools:

```sh
git clone https://github.com/ZhuokaiLyu/partif.git
cd partif
git switch feature/partif-bilingual-rc18
bash build.sh ../partif-build
../partif-build/partif.app/Contents/MacOS/partif --self-test
python3 Tests/i18n.py
```

The result is `../partif-build/partif.app`. It is locally ad-hoc signed, not Developer ID signed, and not notarized.

## Open without weakening macOS security

1. Move `partif.app` to Applications if desired.
2. Open it normally from Finder.
3. If macOS blocks an unidentified developer build, use Finder's **Open** context action or follow [Apple's official guidance](https://support.apple.com/en-us/102445). Do not disable Gatekeeper or remove quarantine recursively.
4. Stop if macOS reports that the app is damaged or contains malware. Verify the source, commit, signature, and checksum instead.

![RC17 home screen using fictional artwork; RC18 English capture pending real Mac verification](home.png)

## Select English or Simplified Chinese

Partif follows the system on first launch: Simplified Chinese → Chinese; all other languages → English. Use **partif → Language → English** or **简体中文** to switch immediately. The choice is stored locally.

## First safe test

1. Choose **Try Sample**. The sample is fictional.
2. Enter `Hide email addresses and file paths, keep error codes.`
3. Run the instruction and wait for the local checks.
4. Stop screen sharing before opening **Preview Output**.
5. Confirm that error code E407 is readable and the email and path rows are fully covered.
6. Inspect the entire output, not only detected boxes. Save a new copy only after review.

![RC17 task layout using fictional data; controls occupy the same layout in the candidate](tasks.png)

## Uninstall

Quit Partif and move the app to Trash. The language and style preferences are stored in the app's local defaults container. Saved outputs are ordinary files in locations you selected and are not removed automatically.

