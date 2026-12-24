#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-../build}"
mkdir -p "$dest"
if [[ -e "$dest/partif-agent" ]]; then echo "目标中已有同名工具，请选新目录。"; exit 1; fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/partif_agent.XXXXXX")"
swiftc -whole-module-optimization -swift-version 5 -O -target arm64-apple-macos14.0 -module-cache-path "$scratch/modules" Localization.swift Pixel.swift Finish.swift Check.swift Output.swift Detect.swift Batch.swift Task.swift Preferences.swift Agent.swift -o "$scratch/partif-agent"
codesign --force --sign - --timestamp=none --options runtime "$scratch/partif-agent"
codesign --verify --strict "$scratch/partif-agent"
mv "$scratch/partif-agent" "$dest/"
