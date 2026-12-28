#!/bin/bash
# Builds "dist/Paint for Mac Blood.app". Signed ad hoc, which names no developer: it is not notarised.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PATH:$HOME/.blood/bin"
command -v blood >/dev/null || { echo "Blood is not installed. See https://github.com/anomalyco/blood" >&2; exit 1; }
version=$(sed -n 's/^    version: "\(.*\)"$/\1/p' package.blood)
blood_home="$HOME/.blood/toolchains/v$(sed -n 's/^    toolchain: "\(.*\)"$/\1/p' package.blood)"
app="dist/Paint for Mac Blood.app"
log=$(mktemp); trap 'rm -f "$log"' EXIT
mkdir -p build "$app/Contents/MacOS" "$app/Contents/Resources"
blood pkg fetch >/dev/null
blood build --release -o build/paint >"$log" 2>&1 || { grep -E "rejected|unsupported|error" "$log" | head -20; exit 1; }
cp art/icon.icns "$app/Contents/Resources/icon.icns"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
cp THIRD-PARTY-NOTICES.md "$app/Contents/Resources/"
cp art/fonts/OFL.txt "$app/Contents/Resources/Selawik-OFL.txt"
cp "$blood_home/LICENSE" "$app/Contents/Resources/Blood-LICENSE.txt"
cp "$blood_home/THIRD-PARTY-NOTICES.md" "$app/Contents/Resources/Blood-notices.md"
cp "$blood_home/UNICODE-LICENSE.txt" "$app/Contents/Resources/Blood-Unicode-LICENSE.txt"
# Moved over the old one, so that a copy that is running keeps its own.
cp build/paint "$app/Contents/MacOS/paint.new"
strip -x "$app/Contents/MacOS/paint.new" 2>/dev/null || true
mv "$app/Contents/MacOS/paint.new" "$app/Contents/MacOS/paint"
sed "s/@VERSION@/$version/" mac/Info.plist >"$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
du -sh "$app"
