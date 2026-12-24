#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dest="${1:?supply a fresh test directory}"
mkdir "$dest"
driver=Tests/ChatBench.swift
if [[ "${2:-}" == --review ]]; then driver=Tests/ReviewBench.swift; fi
swiftc -whole-module-optimization -O -swift-version 5 -module-cache-path "$dest/modules" \
  Localization.swift Pixel.swift Finish.swift Check.swift Output.swift Detect.swift Batch.swift Task.swift \
  Preferences.swift Feedback.swift TaskDesk.swift TaskView.swift Handoff.swift Repair.swift Patterns.swift Style.swift Artwork.swift \
  Gestures.swift Workspace.swift Desk.swift Tools.swift "$driver" -o "$dest/bench"
if [[ "${2:-}" == --review ]]; then
  exec "${PYTHON:-python3}" Tests/chat_review.py "$dest/bench" "$dest/review.jsonl"
fi
"${PYTHON:-python3}" Tests/chat_matrix.py "$dest/bench" 遮住姓名 0 6 "$dest/sample.jsonl" --export
