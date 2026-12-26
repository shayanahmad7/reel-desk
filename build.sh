#!/bin/bash
# Build a self-contained universal app with the current Apple command line tools.
set -euo pipefail
cd "$(dirname "$0")"
umask 022
mkdir -p dist .build
work=$(mktemp -d .build/bundle.XXXXXX)
trap 'rm -rf "$work"' EXIT
app="$work/Reel Desk.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res" "$work/Desk.iconset"
cp Support/Info.plist "$app/Contents/"
cp docs/fonts/{Atkinson-Medium.ttf,Atkinson-OFL.txt} "$res/"
for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -target "$arch-apple-macos14.0" -O -file-prefix-map "$PWD"=. Sources/*.swift -o "$work/$arch"
done
xcrun lipo -create "$work"/{arm64,x86_64} -output "$app/Contents/MacOS/ReelDesk"
xcrun swift Support/Icon.swift "$work/original.png"
for size in 16 32 128 256 512; do
    sips -Z "$size" "$work/original.png" --out "$work/Desk.iconset/icon_${size}x${size}.png" >/dev/null
    sips -Z "$((size*2))" "$work/original.png" --out "$work/Desk.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil --convert icns "$work/Desk.iconset" -o "$res/Desk.icns"
codesign --force --sign - --options runtime --entitlements Support/Sandbox.plist "$app"
codesign --verify --strict --all-architectures "$app"
if [[ -e 'dist/Reel Desk.app' ]]; then mv 'dist/Reel Desk.app' "$work/previous.app"; fi
mv "$app" dist/
echo "Built dist/Reel Desk.app"
