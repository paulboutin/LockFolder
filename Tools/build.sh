#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/build.XXXXXXXX")
trap 'rm -r "$stage"' EXIT
app="$stage/Lock Directory.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/LockFolder.iconset"
plutil -lint Resources/Info.plist
cp Resources/Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
xcrun swift Resources/Icon.swift "$stage/LockFolder.iconset"
iconutil -c icns "$stage/LockFolder.iconset" -o "$app/Contents/Resources/LockFolder.icns"
target=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
for arch in arm64 x86_64; do
    xcrun swiftc -O -target "$arch-apple-macosx$target" Sources/*.swift -o "$stage/$arch"
done
xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$app/Contents/MacOS/LockFolder"
codesign --force --sign - --options runtime "$app"
codesign --verify --strict "$app"
ditto --norsrc --noextattr --noacl "$app" ".build/Lock Directory.app"
codesign --verify --strict ".build/Lock Directory.app"
