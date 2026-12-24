#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
q="$(mktemp -d "${QA_DIR:-${TMPDIR:-/tmp}}/evidence.XXXXXX")"
echo "Evidence QA: $q"
py="${PYTHON:-python3}"
"$py" Tests/evidence.py "$q" prepare
swiftc -D EVIDENCE -whole-module-optimization -O -swift-version 5 -module-cache-path "$q/modules" Localization.swift Pixel.swift Finish.swift Check.swift Output.swift Style.swift Artwork.swift Feedback.swift Evidence.swift EvidenceUI.swift Tests/EvidenceTests.swift -o "$q/exercise"
if [[ -x /usr/bin/sandbox-exec ]]; then
  /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$q/exercise" "$q"
  echo 'PASS strict AppKit test under deny network*'
else
  "$q/exercise" "$q"
  echo 'SKIP strict process-level network denial'
fi
"$py" Tests/evidence.py "$q" verify
