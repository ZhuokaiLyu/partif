#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
q="$(mktemp -d "${QA_DIR:-${TMPDIR:-/tmp}}/window.XXXXXX")"
cp Alpine.png "$q/"
sed '/^@main struct Partif {/,$d' Application.swift > "$q/Controller.swift"
swiftc -Onone -swift-version 5 -module-cache-path "$q/modules" Localization.swift Pixel.swift Finish.swift Check.swift Output.swift Detect.swift Batch.swift Task.swift Preferences.swift Feedback.swift TaskDesk.swift TaskView.swift Handoff.swift Repair.swift Patterns.swift Style.swift Artwork.swift Gestures.swift Workspace.swift Desk.swift Tools.swift Evidence.swift EvidenceUI.swift "$q/Controller.swift" "${driver:-Tests/WindowTests.swift}" -o "$q/integration"
"$q/integration" "$q"
if [[ -n "${driver:-}" ]]; then exit 0; fi
cmp "$q"/Partif-*/evidence.png demo/flow-card.png
echo 'PASS saved card matches the example'
