#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
qa="$(cd "${QA_DIR:-../qa}" && pwd)"
swiftc -O -swift-version 5 -module-cache-path "$qa/qaModulesV2" Localization.swift Pixel.swift Finish.swift Output.swift Check.swift Detect.swift Batch.swift Tests/DetectionTests.swift -o "$qa/vision"
"$qa/vision" "$qa" "$@"
