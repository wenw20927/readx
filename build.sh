#!/bin/bash
# Usage: bash build.sh [output-directory]. Default is a universal application.
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
app="$out/readx.app"
cache="${DESK_CACHE:-$PWD/.module-cache}"
mkdir -p "$out" "$cache"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/readx.XXXXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
if [ -e "$app" ] && [ ! -e "$app/Contents/MacOS/readx" ]; then
    echo "目录已存在，请指定空的输出目录。" >&2
    exit 1
fi
stage="$tmp/readx.app"
mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Resources/Web"
cp Info.plist "$stage/Contents/"
cp Web/*.html Web/*.js Web/*.css "$stage/Contents/Resources/Web/"
cp readx.icns Sample.html LICENSE "$stage/Contents/Resources/"
bins=()
for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -target "$arch-apple-macos14.0" -module-cache-path "$cache" -O \
      -file-prefix-map "$PWD"=. *.swift -o "$tmp/$arch"
    bins+=("$tmp/$arch")
done
xcrun lipo -create "${bins[@]}" -output "$stage/Contents/MacOS/readx"
codesign --force --sign "${CODE_SIGN_IDENTITY:--}" --options runtime "$stage"
codesign --verify --strict --deep "$stage"
if [ -e "$app" ]; then mv "$app" "$tmp/previous.app"; fi
if ! mv "$stage" "$app"; then
    if [ -d "$tmp/previous.app" ]; then mv "$tmp/previous.app" "$app"; fi
    exit 1
fi
xcrun lipo -archs "$app/Contents/MacOS/readx"
echo "$app"
