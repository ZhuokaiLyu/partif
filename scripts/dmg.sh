#!/bin/bash
# Build from the verified archives, never from an arbitrary local .app.
set -euo pipefail
archives="$(cd "${1:?path to RC18 archives}" && pwd)"
target="$archives/disk"
mkdir "$target"
cd "$(dirname "$0")/.."
stage="$(mktemp -d "${TMPDIR:-/tmp}/partif-image.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
disk="$stage/volume"
name=Partif-5.1.0-rc.18-arm64.dmg
version=partif-5.1.0-rc.18
(cd "$archives" && shasum -a 256 -c SHA256SUMS.txt)
for kind in macOS-arm64 cli-macOS-arm64 agent-macOS-arm64 source; do
    unzip -q "$archives/$version-$kind.zip" -d "$stage"
done
mkdir -p "$disk/Tools"
app="$stage/$version-macOS-arm64"
src="$stage/$version-source"
cp -R "$app/partif.app" "$disk/"
cp "$app"/{LICENSE,SECURITY.md,partif使用说明.txt} "$src/NOTICE.md" "$disk/"
cp -R "$app/docs" "$disk/"
cp "$stage/$version-cli-macOS-arm64/partif-cli" "$disk/Tools/"
cp -R "$stage/$version-agent-macOS-arm64/"{partif-agent,Profiles} "$disk/Tools/"
ln -s /Applications "$disk/Applications"
python3 "$src/scripts/guide.py" "$disk/安装指南.html"
python3 "$src/scripts/guide.py" "$disk/Install.html" en
for file in "$disk/partif.app" "$disk/Tools/partif-cli" "$disk/Tools/partif-agent"; do
    codesign --verify --strict --deep "$file"
done
hdiutil create -quiet -volname "Partif 5.1 RC18" -fs HFS+ -format UDZO -srcfolder "$disk" "$target/$name"
hdiutil verify "$target/$name"
(cd "$target" && shasum -a 256 "$name") > "$target/SHA256SUMS.txt"
cat "$archives/SHA256SUMS.txt" >> "$target/SHA256SUMS.txt"
