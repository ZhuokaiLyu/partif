#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
qa="${QA_DIR:-../qa}"
mkdir -p "$qa"
qa="$(cd "$qa" && pwd)"
py="${PYTHON:-python3}"
"$py" Tests/fixtures.py "$qa"
swiftc -O -swift-version 5 -module-cache-path "$qa/qaModulesV2" Pixel.swift Finish.swift Check.swift Output.swift Tests/EngineTests.swift Tests/Extra.swift -o "$qa/engine"
"$qa/engine" "$qa"
"$py" Tests/independent.py "$qa"
