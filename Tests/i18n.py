#!/usr/bin/env python3
"""Portable static regression for bilingual source. Does not claim macOS runtime coverage."""
from pathlib import Path
import json, plistlib, re, sys

ROOT = Path(__file__).resolve().parents[1]
failures = []
def require(value, note):
    if not value: failures.append(note)

task = (ROOT / "Task.swift").read_text()
ui = (ROOT / "Localization.swift").read_text()
agent = (ROOT / "Agent.swift").read_text()
cli = (ROOT / "CommandLine.swift").read_text()
app = (ROOT / "Application.swift").read_text()

fixtures = json.loads((ROOT / "Tests/i18n-fixtures.json").read_text())
positive = fixtures["positive_instructions"][:-1]
negative = fixtures["negative_instructions"]
for phrase in ["email addresses", "file paths", "error codes", "names", "addresses", "phone numbers"]:
    require(phrase in task, f"English grammar token missing: {phrase}")
for phrase in positive:
    require(phrase.split()[0].lower() in {"hide", "redact", "also"}, f"bad positive fixture: {phrase}")
for phrase in negative:
    unsupported = any(x in phrase.lower() for x in ["billing", "everything", "except", "send"])
    require(unsupported, f"negative fixture has no unsupported constraint: {phrase}")

require("Unsupported or incomplete English instruction" in task, "English safe rejection missing")
require("try canonicalEnglish(text) ?? text" in task, "Chinese compatibility path missing")
require("Brief.labels + Array(Brief.englishLabels.keys)" in agent, "MCP bilingual keep schema missing")
require("scope_zh_Hans" in cli and "example_zh_Hans" in cli, "CLI bilingual compatibility fields missing")
require("useEnglish" in app and "useChinese" in app, "manual language actions missing")
require("Locale.preferredLanguages" in ui and "preferred.hasPrefix(\"zh\") ? .zhHans : .english" in ui,
        "system language fallback missing")

with (ROOT / "Info.plist").open("rb") as fh: info = plistlib.load(fh)
require(set(info.get("CFBundleLocalizations", [])) >= {"en", "zh-Hans"}, "bundle localizations incomplete")
entitlements = plistlib.loads((ROOT / "App.entitlements").read_bytes())
require(not any("network" in key.lower() for key in entitlements), "unexpected network entitlement")
for script in ["build.sh", "build-cli.sh", "build-agent.sh"]:
    require("Localization.swift" in (ROOT / script).read_text(), f"{script} omits Localization.swift")

require(len(fixtures["fictional_records"]) == 4, "fictional fixture coverage changed")

if failures:
    print("FAIL bilingual static regression")
    for item in failures: print("-", item)
    sys.exit(1)
print(f"PASS bilingual static regression: {len(positive)} English positive, {len(negative)} negative, {len(fixtures['fictional_records'])} fictional records, 1 Chinese regression")
print("NOTE: parser/runtime/AppKit/Vision/installer checks still require a real Apple-silicon Mac.")

