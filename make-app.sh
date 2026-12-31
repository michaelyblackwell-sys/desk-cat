#!/bin/bash
# Makes Desk Cat.app for Apple and Intel Macs, and the zip people download. usage: bash make-app.sh <new folder>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; out="$1"; mkdir -p "$out/build" "$out/Desk Cat"
app="$out/Desk Cat/Desk Cat.app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
for chip in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -target "$chip-apple-macos15.0" -sdk "$sdk" -module-name DeskCat "$here/Source/main.swift" -o "$out/build/DeskCat-$chip" -framework AppKit -framework WebKit
done
lipo -create "$out/build/DeskCat-arm64" "$out/build/DeskCat-x86_64" -output "$app/Contents/MacOS/DeskCat"
cp "$here/Source/App-Info.plist" "$app/Contents/Info.plist"
cp "$here/Source/page.html" "$here/Source/Nunito font license.txt" "$app/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(date -u +%Y%m%d%H%M)" "$app/Contents/Info.plist"
mkdir -p "$out/build/icon.iconset"
for size in 16 32 128 256 512; do
  sips -z $size $size "$here/Source/icon.png" --out "$out/build/icon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$here/Source/icon.png" --out "$out/build/icon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$out/build/icon.iconset" -o "$app/Contents/Resources/icon.icns"
xattr -cr "$app"
codesign --force --timestamp=none --sign - "$app"        # signed by nobody in particular: no certificate and no name in it
codesign --verify --strict "$app"
cp "$here/How to open Desk Cat.txt" "$out/Desk Cat/"
ditto -c -k --keepParent "$out/Desk Cat" "$out/Desk Cat.zip"
