#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
qa="$(cd "${QA_DIR:-../qa}" && pwd)"
cp Alpine.png "$qa/"
swiftc -whole-module-optimization -O -swift-version 5 -module-cache-path "$qa/qaModulesV2" Localization.swift Pixel.swift Finish.swift Check.swift Output.swift Detect.swift Batch.swift Task.swift Preferences.swift Feedback.swift TaskDesk.swift TaskView.swift Handoff.swift Repair.swift Patterns.swift Style.swift Artwork.swift Gestures.swift Workspace.swift Desk.swift Tools.swift Tests/ScreenTests.swift -o "$qa/screens"
"$qa/screens" "$qa" "$@"
