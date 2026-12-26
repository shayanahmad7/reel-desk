#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -target "$(uname -m)-apple-macos14.0" -O Sources/{Capture,Captions,Export}.swift Tests/Export/main.swift -o "$work/test"
ffmpeg -v error -f lavfi -i color=black:size=1080x1920:rate=30 -f lavfi -i sine=frequency=440:sample_rate=48000 -t 3 -c:v h264_videotoolbox -pix_fmt yuv420p -c:a aac "$work/take.mov"
"$work/test" "$work"
movie=("$work"/Edit*/Review.mp4)
ffprobe -v error -show_entries stream=codec_name,width,height,avg_frame_rate,duration -of compact "${movie[0]}"
# Check actual rendered pixels before and within the first cue.
for t in 0.2 1; do
    ffmpeg -v error -ss "$t" -i "${movie[0]}" -frames:v 1 -vf "crop=884:216:68:1228,format=gray" -f rawvideo - | python3 -c 'import sys; data=sys.stdin.buffer.read(); assert len(data)==884*216 and (max(data)>200)==(sys.argv[1]=="1")' "$t"
done
