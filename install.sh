#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$HOME/Applications/Lock Directory.app"
if [[ -e "$app" ]]; then
    identifier=$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")
    case "$identifier" in
        in.paulbout.LockFolder|local.paulboutin.LockFolder) ;;
        *) echo "Another app exists at $app." >&2; exit 1 ;;
    esac
fi
Tools/build.sh
mkdir -p "$HOME/Applications"
ditto ".build/Lock Directory.app" "$app"
codesign --verify --strict "$app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app"
/System/Library/CoreServices/pbs -update
echo "Installed $app"
