#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/Lock Directory.app"
out=".build/release"
codesign --verify --deep --strict "$app"
binary="$app/Contents/MacOS/LockFolder"
archs=$(xcrun lipo -archs "$binary")
for arch in arm64 x86_64; do
    [[ " $archs " == *" $arch "* ]] || { echo "Missing $arch slice" >&2; exit 1; }
done
cmp LICENSE "$app/Contents/Resources/LICENSE"
test -s "$app/Contents/Resources/LockFolder.icns"
if LC_ALL=C grep -aFq '/Users/' "$binary"; then
    echo "A local build path appears in the executable." >&2
    exit 1
fi
mkdir -p "$out"
stage=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -r "$stage"' EXIT
mkdir "$stage/image"
ditto --norsrc --noextattr --noacl "$app" "$stage/image/Lock Directory.app"
codesign --verify --deep --strict "$stage/image/Lock Directory.app"
ln -s /Applications "$stage/image/Applications"
hdiutil create -volname "Lock Directory" -fs HFS+ -format UDZO -srcfolder "$stage/image" "$stage/LockFolder.dmg"
hdiutil verify "$stage/LockFolder.dmg"
(cd "$stage" && shasum -a 256 LockFolder.dmg > LockFolder.dmg.sha256)
mv "$stage/LockFolder.dmg" "$stage/LockFolder.dmg.sha256" "$out/"
(cd "$out" && shasum -a 256 -c LockFolder.dmg.sha256)
