#!/bin/bash
# Requires a logged-in macOS graphical session. All fixtures are local.
set -euo pipefail
cd "$(dirname "$0")/../.."
temp="$(mktemp -d "${TMPDIR:-/tmp}/readx-ui.XXXXXXXX")"
trap 'rm -rf -- "$temp"' EXIT
app="$temp/Check.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Web" "$temp/data"
cp Info.plist "$app/Contents/"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier local.textdesk.isolated-checks' "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName readxTests' "$app/Contents/Info.plist"
cp Web/* "$app/Contents/Resources/Web/"
cp Sample.html tests/gui/*.js "$app/Contents/Resources/"
xcrun swiftc -swift-version 5 -D CHECK -target "$(uname -m)-apple-macos14" -module-cache-path "${DESK_CACHE:-$PWD/.module-cache}" *.swift tests/gui/Checks.swift -o "$app/Contents/MacOS/readx"
codesign --force --sign - "$app"
"$app/Contents/MacOS/readx" "$temp/data"
if [ -n "${SCREENSHOTS_DIR:-}" ]; then
    mkdir -p "$SCREENSHOTS_DIR"
    cp "$temp"/data/*.png "$SCREENSHOTS_DIR/"
fi
