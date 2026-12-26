#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -target "$(uname -m)-apple-macos14.0" -O Sources/Capture.swift Tests/main.swift -o "$work/test"
ffmpeg -loglevel error -f lavfi -i testsrc=size=1920x1080:rate=30 -f lavfi -i sine=frequency=440:sample_rate=48000 -t 120 -c:v h264_videotoolbox -pix_fmt yuv420p -b:v 2M -c:a aac "$work/input.mp4"
"$work/test" "$work/input.mp4" "$work/take.mov"
ffmpeg -v error -xerror -i "$work/take.mov" -f null -
ffprobe -v error -show_streams -of json "$work/take.mov" | python3 -c '
import sys,json
streams=json.load(sys.stdin)["streams"]
v,a=[next(s for s in streams if s["codec_type"]==kind) for kind in ["video","audio"]]
print(v["width"],v["height"],v["codec_name"],v["nb_frames"],v["duration"],a["codec_name"],a["duration"])
assert (v["width"],v["height"],v["codec_name"],int(v["nb_frames"]),a["codec_name"])==(1080,1920,"h264",3600,"aac")
assert all(abs(float(s["duration"])-120)<.05 for s in (v,a))
'
