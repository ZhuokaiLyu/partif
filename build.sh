#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-../build}"
mkdir -p "$dest"
dest="$(cd "$dest" && pwd)"
if [[ -e "$dest/partif.app" ]]; then echo "目标中已有同名应用，请选一个新的输出目录。"; exit 1; fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/partif_build.XXXXXX")"
app="$scratch/partif.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Alpine.png "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
args=(-whole-module-optimization -swift-version 5 -O -target arm64-apple-macos14.0 -module-cache-path "$scratch/modules")
swiftc "${args[@]}" Localization.swift Pixel.swift Finish.swift Check.swift Output.swift Detect.swift Batch.swift Task.swift Preferences.swift Feedback.swift TaskDesk.swift TaskView.swift Handoff.swift Repair.swift Patterns.swift Style.swift Artwork.swift Gestures.swift Workspace.swift Desk.swift Tools.swift Evidence.swift EvidenceUI.swift Application.swift -o "$app/Contents/MacOS/partif"
if [[ -f partif.icns ]]; then
  cp partif.icns "$app/Contents/Resources/"
else
  mkdir -p "$scratch/partif.iconset"
  swiftc "${args[@]}" Localization.swift Pixel.swift Finish.swift Check.swift Style.swift Icon.swift -o "$scratch/icon"
  "$scratch/icon" "$scratch/partif.iconset"
  iconutil -c icns "$scratch/partif.iconset" -o "$app/Contents/Resources/partif.icns"
fi
codesign --force --sign - --timestamp=none --options runtime --entitlements App.entitlements "$app"
codesign --verify --deep --strict --verbose=2 "$app"
mv "$app" "$dest/"
echo "Built $dest/partif.app"
