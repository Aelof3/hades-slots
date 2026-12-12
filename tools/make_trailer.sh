#!/bin/sh
# Renders the full trailer (scripts/debug/trailer.gd) frame-perfect with
# Godot's Movie Maker and muxes The Great Unwinding.
# Usage: tools/make_trailer.sh [fps] [WxH]   (draft: tools/make_trailer.sh 30 1280x720)
# Output: sizzle/gambling-below-rock-bottom-trailer.mp4
set -e
cd "$(dirname "$0")/.."
FPS=${1:-60}
RES=${2:-1920x1080}
OUT=sizzle
TRACK=assets/audio/music/sizzle-reel-long-version-track-song-1_The_Great_Unwinding.mp3
mkdir -p "$OUT"
W=${RES%x*}
H=${RES#*x}
printf '[display]\nwindow/size/window_width_override=%s\nwindow/size/window_height_override=%s\n[editor]\nmovie_writer/mjpeg_quality=0.97\n' "$W" "$H" > override.cfg
trap 'rm -f override.cfg' EXIT
godot --audio-driver Dummy --path . --write-movie "$PWD/$OUT/trailer_raw.avi" --fixed-fps "$FPS" -- --smoke --trailer
rm -f override.cfg
ffmpeg -y -loglevel error -i "$OUT/trailer_raw.avi" -i "$TRACK" \
	-map 0:v -map 1:a -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p -c:a aac -b:a 256k \
	-shortest -movflags +faststart "$OUT/gambling-below-rock-bottom-trailer.mp4"
rm -f "$OUT/trailer_raw.avi" "$OUT/trailer_raw.wav"
echo "Wrote $OUT/gambling-below-rock-bottom-trailer.mp4"
