#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
    "") ;;
    --live) echo "Sending generated test speech through your ChatGPT allowance." ;;
    *) echo "Usage: ./Tests/connect.sh [--live]" >&2; exit 2 ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macos14.0" -D CONNECTED Sources/{Capture,Captions,Audio,Codex,Export}.swift Tests/Connect/main.swift -o "$work/test"
say -v Samantha -o "$work/speech.aiff" "Today we will talk about learning."
ffmpeg -v error -f lavfi -i color=black:size=1080x1920:rate=30 -i "$work/speech.aiff" -metadata title=PRIVATE-TEST-FIELD -af apad -t 3 -c:v h264_videotoolbox -pix_fmt yuv420p -c:a aac "$work/test.mov"
"$work/test" "$work/test.mov" "${1:-}"
