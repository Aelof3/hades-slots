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
# Always on top: macOS stops drawing a hidden window. If it is hidden anyway,
# the reel holds still and lists the stale frames in skip_frames.txt; they're
# cut here so the video stays continuous and on the beat.
godot --audio-driver Dummy --always-on-top --path . --write-movie "$PWD/$OUT/raw.avi" --fixed-fps "$FPS" -- --smoke --sizzle $EXTRA
rm -f override.cfg
tools/mux_reel.sh "$OUT/raw.avi" "$TRACK" "$OUT/gambling-below-rock-bottom-sizzle.mp4" "$FPS"
rm -f "$OUT/raw.avi"
echo "Wrote $OUT/gambling-below-rock-bottom-sizzle.mp4"
# Catch a glitched render: no shot holds still for 3 s.
FREEZES=$(ffmpeg -hide_banner -i "$OUT/gambling-below-rock-bottom-sizzle.mp4" -vf "freezedetect=n=0.0005:d=3" -map 0:v -f null - 2>&1 | grep -c "freeze_start" || true)
if [ "$FREEZES" -gt 0 ]; then
	echo "WARNING: $FREEZES frozen stretch(es) of 3 s or more."
	exit 2
fi
echo "No frozen stretches."
