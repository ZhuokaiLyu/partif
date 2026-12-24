"""Build or verify the four local preview archives. Never publishes or runs the app."""
import argparse
import hashlib
import os
from pathlib import Path
import plistlib
import posixpath
import re
import stat
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = "5.1.0-rc.19"
SWIFT = """Localization Evidence EvidenceUI Feedback Agent Application Artwork Batch Check CommandLine Desk Detect Finish Gestures Icon
           Output Pixel Preferences Style Task TaskDesk TaskView Handoff Repair Patterns Tools Workspace""".split()
BUILD = ["build.sh", "build-cli.sh", "build-agent.sh"]
APP = "partif.app/Contents/"
MAIN = APP + "MacOS/partif"
CLI, AGENT = "partif-cli", "partif-agent"
APP_FILES = {APP + p for p in ["Info.plist", "Resources/Alpine.png", "Resources/partif.icns",
                               "_CodeSignature/CodeResources", "MacOS/partif"]}
PROFILES = {"Profiles/" + p + ".json" for p in ["fixed", "suggest", "auto"]}
DOCS = {"LICENSE", "SECURITY.md", "docs/Background.md", "docs/Skydive.md",
        "docs/Appearance.md", "docs/CLI.md", "docs/Art.md"}
# Match common absolute developer paths without embedding any of them in this file.
PRIVATE = re.compile(rb"/(?:Users|home|private/var/folders|var/folders|Volumes)/[^/\s]+/")
LOCAL_LINK = re.compile(r'\]\(([^)]+)\)')


def require(ok, note):
    if not ok:
        raise ValueError(note)


def manifests():
    source = {"README.md", "README.zh-CN.md", "CONTRIBUTING.md", "partif使用说明.txt", ".gitignore",
              "scripts/release.py", "App.entitlements", "Info.plist", "Alpine.png",
              "partif.icns", "Tests/booking.png", "docs/Release.md", "docs/Tests.md",
              "docs/English.md", "docs/Install.en.md", "docs/try.html", *BUILD, *DOCS, *PROFILES,
              ".github/workflows/bilingual-macos.yml"}
    source.update({"NOTICE.md", "docs/Install.md", "docs/drag-en.svg", "docs/security-en.svg", "docs/tasks-en.png", "docs/drag.svg", "docs/security.svg",
                   ".github/ISSUE_TEMPLATE/config.yml", ".github/ISSUE_TEMPLATE/experience.md",
                   "scripts/dmg.sh", "scripts/guide.py"})
    source.update(f"demo/{scene}-{view}.png" for scene in ("flow","support")
                  for view in ("before","card","capsule","ink"))
    source.update(s + ".swift" for s in SWIFT)
    source.update("docs/" + s + ".png" for s in
                  "expanded home marked palette scenes styles task-receipt tasks support-output bill-preview".split())
    source.update("Tests/" + name for name in """
                  EvidenceTests.swift evidence.sh evidence.py WindowTests.swift window.sh DetectionTests.swift EngineTests.swift Extra.swift Scenes.swift ScreenTests.swift RepairTests.swift longshot.py chat_context.py repair.py repair.sh
                  ChatBench.swift ReviewBench.swift chat_review.py chat_bench.sh chat_matrix.py chat_delivery.py avatar_matrix.py chat_variants.py
                  chat_cards.py chat_mixed.py record_layouts.py ordinary.py
                  agent.py background.py boundary.py fixtures.py independent.py styles.py workflow.py receipts.py fields.py support.py delivery.py
                  Disclosure.swift disclosure.py adjacent.py cents.py HandoffTests.swift handoff.sh handoff.py handoff_holdout.py
                  run.sh scenes.sh screens.sh vision.sh i18n.py english.py english_pixels.py LanguageTests.swift i18n-fixtures.json""".split())
    return {"source": source, "macOS-arm64": DOCS | APP_FILES | {"partif使用说明.txt"},
            "cli-macOS-arm64": DOCS | {CLI}, "agent-macOS-arm64": DOCS | PROFILES | {AGENT}}


def check_tree(ref, files):
    """Compare an in-memory source snapshot to a commit without updating Git's index."""
    commit = subprocess.check_output(["git", "rev-parse", "--verify", "--end-of-options",
                                      ref + "^{commit}"], cwd=ROOT).decode().strip()
    tree = subprocess.check_output(["git", "ls-tree", "-rz", "--full-tree", commit], cwd=ROOT)
    expected = {}
    for entry in tree.rstrip(b"\0").split(b"\0"):
        meta, path = entry.split(b"\t", 1)
        permissions, kind, oid = meta.split()
        require(kind == b"blob" and permissions in {b"100644", b"100755"}, "unsupported Git entry")
        expected[path.decode()] = oid.decode()
    require(files.keys() == expected.keys(),
            f"Git manifest differs: {len(files.keys() - expected.keys())} missing, "
            f"{len(expected.keys() - files.keys())} extra")
    for name, content in files.items():
        blob = f"blob {len(content)}\0".encode() + content
        hashfn = hashlib.sha1 if len(expected[name]) == 40 else hashlib.sha256
        require(hashfn(blob).hexdigest() == expected[name], f"Git content differs: {name}")
    print(f"OK Git tree {commit} ({len(files)} files)")


def read(root, name, manifest):
    item = root / name
    require(item.is_file() and item.resolve() == item and item.stat().st_size <= 32 << 20,
            f"missing, linked or oversized file: {name}")
    data = item.read_bytes()
    require(not PRIVATE.search(data), f"local path in {name}")
    if name.endswith(".md"):
        for link in LOCAL_LINK.findall(data.decode("utf-8")):
            link = link.split("#")[0]
            if link and not link.startswith(("https://", "http://", "mailto:")):
                target = posixpath.normpath(posixpath.join(posixpath.dirname(name), link))
                require(target in manifest, f"unresolved link in {name}: {link}")
    return data


def mode(name):
    return 0o755 if name in {MAIN, CLI, AGENT} or name.endswith(".sh") else 0o644


def check_programs(folder):
    for name in [MAIN, CLI, AGENT]:
        binary = folder / name
        target = folder / "partif.app" if name == MAIN else binary
        subprocess.run(["codesign", "--verify", "--deep", "--strict", target], check=True)
        sig = subprocess.check_output(["codesign", "-dvv", target], stderr=subprocess.STDOUT)
        require(b"Signature=adhoc" in sig and b"runtime)" in sig, f"unexpected signature: {name}")
        require(subprocess.check_output(["lipo", "-archs", binary]).strip() == b"arm64",
                f"wrong architecture: {name}")
        if name == MAIN:
            ent = subprocess.check_output(["codesign", "-d", "--entitlements", ":-", target],
                                          stderr=subprocess.DEVNULL)
            require(plistlib.loads(ent) == {"com.apple.security.app-sandbox": True,
                    "com.apple.security.files.user-selected.read-write": True}, "unexpected entitlements")


def archive(folder, kind, manifest, files, verify_only):
    stem = f"partif-{VERSION}-{kind}"
    path = folder / (stem + ".zip")
    if not verify_only:
        with zipfile.ZipFile(path, "x") as z:
            for name in sorted(manifest):
                info = zipfile.ZipInfo(stem + "/" + name)
                info.create_system = 3
                info.external_attr = (stat.S_IFREG | mode(name)) << 16
                z.writestr(info, files[name], compress_type=zipfile.ZIP_DEFLATED)
    require(path.is_file() and not path.is_symlink(), f"missing archive: {stem}")
    with zipfile.ZipFile(path) as z:
        require(z.namelist() == [stem + "/" + p for p in sorted(manifest)] and not z.comment,
                f"unexpected zip entries: {stem}")
        for name in sorted(manifest):
            info = z.getinfo(stem + "/" + name)
            require(not info.extra and not info.comment and
                    info.external_attr >> 16 == stat.S_IFREG | mode(name) and
                    info.file_size == len(files[name]) and z.read(info) == files[name],
                    f"archive mismatch: {name}")
    print(f"OK {path.name} ({len(manifest)} files)")
    return hashlib.sha256(path.read_bytes()).hexdigest() + "  " + path.name + "\n"


def run(args, temp):
    sets = manifests()
    snapshot = temp / "source"
    files = {}
    for name in sorted(sets["source"]):
        files[name] = read(ROOT, name, sets["source"])
        item = snapshot / name
        item.parent.mkdir(parents=True, exist_ok=True)
        item.write_bytes(files[name])
    if args.git_ref:
        check_tree(args.git_ref, files)
    version = plistlib.loads(files["Info.plist"])["CFBundleShortVersionString"]
    require(plistlib.loads(files["Info.plist"])["CFBundleVersion"] == "34", "wrong build")
    require(version == VERSION.split("-")[0], "wrong release version in Info.plist")
    if args.bin:
        binaries = args.bin.resolve()
        print("Reusing binaries. No compilation or source-to-binary provenance check.")
    else:
        binaries = temp / "built"
        # Some macOS Swift drivers trap when TMPDIR contains non-ASCII
        # characters. Keep the snapshot/output in the requested location.
        # The compiler alone gets a private, auto-removed scratch directory.
        parent = temp if str(temp).isascii() else Path("/private/tmp")
        with tempfile.TemporaryDirectory(dir=parent, prefix="partif-build-") as scratch:
            for script in BUILD:
                subprocess.run(["bash", script, binaries], cwd=snapshot, check=True,
                               env={**os.environ, "TMPDIR": scratch + "/"})
    # Reconstruct exactly the allowlisted bundle, excluding extended attributes and extra files.
    staged = temp / "programs"
    for name in sorted(APP_FILES | {CLI, AGENT}):
        data = read(binaries, name, set())
        if name.endswith(("Info.plist", "Alpine.png", "partif.icns")):
            require(data == files[Path(name).name], f"stale bundle resource: {name}")
        files[name] = data
        item = staged / name
        item.parent.mkdir(parents=True, exist_ok=True)
        item.write_bytes(data)
        item.chmod(mode(name))
    check_programs(staged)
    dest = args.output.resolve()
    result = dest if args.verify else temp / "archives"
    if not args.verify:
        result.mkdir()
    for manifest in list(sets.values())[1:]:
        for name in manifest & sets["source"]:
            require(read(ROOT, name, manifest) == files[name], f"source changed: {name}")
    hashes = "".join(archive(result, kind, manifest, files, args.verify)
                     for kind, manifest in sets.items())
    sums = result / "SHA256SUMS.txt"
    if not args.verify:
        sums.write_bytes(hashes.encode())
    require(not sums.is_symlink() and sums.read_bytes() == hashes.encode(), "SHA256SUMS mismatch")
    if not args.verify:
        dest.mkdir()
        for item in result.iterdir():
            item.rename(dest / item.name)
    print("OK SHA256SUMS.txt")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="new directory, or existing directory for --verify")
    parser.add_argument("--bin", type=Path, help="reuse local preview binaries instead of rebuilding")
    parser.add_argument("--git-ref", help="require source paths and bytes to match a local Git commit or tag")
    parser.add_argument("--verify", action="store_true", help="compare archives to this checkout and build")
    args = parser.parse_args()
    try:
        if not args.verify:
            require(not os.path.lexists(args.output), "choose a new output directory")
        with tempfile.TemporaryDirectory(dir=args.output.resolve().parent, prefix=".preview-") as tmp:
            run(args, Path(tmp))
    except (ValueError, OSError, subprocess.CalledProcessError, zipfile.BadZipFile) as exc:
        parser.error(str(exc))
