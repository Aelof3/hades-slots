#!/bin/sh
# Renders the sizzle reel frame-perfect with Godot's Movie Maker and muxes
# the soundtrack. Usage: tools/make_sizzle.sh [fps] [WxH]
# Output: sizzle/gambling-below-rock-bottom-sizzle.mp4
# Records to MJPEG AVI (keeps every frame; a PNG sequence can drop frames at
# 1080p) at high quality, then transcodes to H.264 with the track.
set -e
cd "$(dirname "$0")/.."
FPS=${1:-60}
RES=${2:-1920x1080}
OUT=sizzle
TRACK=assets/audio/music/sizzle-reel-track-song-1_Requiem_of_the_Iron_Choir.mp3
mkdir -p "$OUT"
# Movie Maker records at the window size: override it for the render only.
W=${RES%x*}
H=${RES#*x}
printf '[display]\nwindow/size/window_width_override=%s\nwindow/size/window_height_override=%s\n[editor]\nmovie_writer/mjpeg_quality=0.97\n' "$W" "$H" > override.cfg
trap 'rm -f override.cfg' EXIT
godot --path . --write-movie "$PWD/$OUT/raw.avi" --fixed-fps "$FPS" -- --smoke --sizzle
rm -f override.cfg
ffmpeg -y -loglevel error -i "$OUT/raw.avi" -i "$TRACK" \
	-map 0:v -map 1:a -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p -c:a aac -b:a 256k \
	-movflags +faststart "$OUT/gambling-below-rock-bottom-sizzle.mp4"
rm -f "$OUT/raw.avi" "$OUT/raw.wav"
echo "Wrote $OUT/gambling-below-rock-bottom-sizzle.mp4"
