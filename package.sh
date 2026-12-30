#!/bin/bash
# Package the standard build, optionally alongside the connected edition.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$work"' EXIT
names=("Reel Desk")
case "${1:-}" in
    "") ;;
    --with-ai) names+=("Reel Desk AI") ;;
    *) echo "Usage: ./package.sh [--with-ai]" >&2; exit 2 ;;
esac
archives=()
for name in "${names[@]}"; do
    app="dist/$name.app"
    archive="${name// /-}-Mac.zip"
    stage="$work/$name"
    mkdir -p "$stage/input" "$stage/extracted"
    codesign --verify --strict --all-architectures "$app"
    xcrun lipo "$app/Contents/MacOS/ReelDesk" -verify_arch arm64 x86_64
    [[ "$(plutil -extract CFBundleName raw "$app/Contents/Info.plist")" == "$name" ]]
    [[ "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" == "$(plutil -extract CFBundleShortVersionString raw Support/Info.plist)" ]]
    ditto --norsrc --noextattr --noacl "$app" "$stage/input/$name.app"
    sed "s/Reel Desk/$name/g;s@Movies/$name@Movies/Reel Desk@g" Support/Read-me-first.txt > "$stage/input/Read-me-first.txt"
    if [[ "$name" == "Reel Desk AI" ]]; then cat Support/AI.txt >> "$stage/input/Read-me-first.txt"; fi
    ditto -c -k --norsrc --noextattr --noacl "$stage/input" "$work/$archive"
    ditto -x -k "$work/$archive" "$stage/extracted"
    codesign --verify --strict --all-architectures "$stage/extracted/$name.app"
    diff -r "$stage/input" "$stage/extracted"
    mv "$work/$archive" dist/
    archives+=("$archive")
done
(cd dist && shasum -a 256 "${archives[@]}" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
