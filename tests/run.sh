#!/bin/bash
# macOS 14+, Xcode or Command Line Tools. Everything runs locally.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d -t readx-tests)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/cache" "$tmp/fixtures/word"
(
    cd "$tmp/fixtures"
    unset ZIPOPT
    printf '%s' '<Types/>' > '[Content_Types].xml'
    printf '%s' '<document/>' > word/document.xml
    printf '%s' '<document/>' > content.xml
    printf '%s' 'application/vnd.oasis.opendocument.text' > mimetype
    /usr/bin/zip -q -X structure.docx '[Content_Types].xml' word/document.xml
    /usr/bin/zip -q -X structure.odt mimetype content.xml
    /usr/bin/zip -q -X unrelated.zip word/document.xml
)
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macos14.0" \
    -module-cache-path "$tmp/cache" -o "$tmp/tests" \
    Recents.swift Import.swift Epub.swift BookDownload.swift \
    tests/main.swift tests/Sidebar.swift tests/Downloads.swift tests/Documents.swift
"$tmp/tests" "$tmp/fixtures"
