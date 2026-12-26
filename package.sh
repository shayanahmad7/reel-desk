#!/bin/bash
# Package exactly the app and the first-launch note. Run build.sh first.
set -euo pipefail
cd "$(dirname "$0")"
app='dist/Reel Desk.app'
archive=dist/Reel-Desk-Mac.zip
work=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$work"' EXIT
mkdir "$work/input" "$work/extracted"
codesign --verify --strict --all-architectures "$app"
xcrun lipo "$app/Contents/MacOS/ReelDesk" -verify_arch arm64 x86_64
ditto --norsrc --noextattr --noacl "$app" "$work/input/Reel Desk.app"
cp Support/Read-me-first.txt "$work/input/"
ditto -c -k --norsrc --noextattr --noacl "$work/input" "$work/Reel-Desk-Mac.zip"
ditto -x -k "$work/Reel-Desk-Mac.zip" "$work/extracted"
codesign --verify --strict --all-architectures "$work/extracted/Reel Desk.app"
diff -r "$work/input" "$work/extracted"
mv "$work/Reel-Desk-Mac.zip" "$archive"
(cd dist && shasum -a 256 Reel-Desk-Mac.zip > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
