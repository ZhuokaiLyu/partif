#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-../build}"
mkdir -p "$dest"
if [[ -e "$dest/partif-cli" ]]; then echo "目标中已有同名工具，请选新目录。"; exit 1; fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/partif_cli.XXXXXX")"
swiftc -whole-module-optimization -swift-version 5 -O -target arm64-apple-macos14.0 -module-cache-path "$scratch/modules" Localization.swift Pixel.swift Finish.swift Check.swift Output.swift Detect.swift Batch.swift Task.swift CommandLine.swift -o "$scratch/partif-cli"
codesign --force --sign - --timestamp=none --options runtime "$scratch/partif-cli"
codesign --verify --strict "$scratch/partif-cli"
mv "$scratch/partif-cli" "$dest/"
