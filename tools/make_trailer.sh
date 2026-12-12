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
# Always on top: macOS stops drawing a covered window, and Movie Maker then
# records the last drawn frame over and over (a frozen video). Leave the
# render window visible until it closes.
# If the window is hidden anyway, the reel holds still and lists the stale
# frames in skip_frames.txt; they're cut here so the video stays continuous.
godot --audio-driver Dummy --always-on-top --path . --write-movie "$PWD/$OUT/trailer_raw.avi" --fixed-fps "$FPS" -- --smoke --trailer $EXTRA
rm -f override.cfg
VF="null"
if [ -s "$OUT/skip_frames.txt" ]; then
	echo "Dropping $(wc -l < "$OUT/skip_frames.txt" | tr -d ' ') frames drawn while the window was hidden."
	EXPR=$(awk 'NR==1{a=$1;b=$1;next} $1==b+1{b=$1;next} {printf "+between(n,%d,%d)",a,b; a=$1;b=$1} END{printf "+between(n,%d,%d)",a,b}' "$OUT/skip_frames.txt")
	VF="select='not(${EXPR#+})',setpts=N/FRAME_RATE/TB"
fi
ffmpeg -y -loglevel error -i "$OUT/trailer_raw.avi" -i "$TRACK" \
	-vf "$VF" -map 0:v -map 1:a -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p -c:a aac -b:a 256k \
	-shortest -movflags +faststart "$OUT/gambling-below-rock-bottom-trailer.mp4"
rm -f "$OUT/trailer_raw.avi" "$OUT/trailer_raw.wav" "$OUT/skip_frames.txt"
echo "Wrote $OUT/gambling-below-rock-bottom-trailer.mp4"
# Catch a glitched render: no shot in the trailer holds still for 3 s.
FREEZES=$(ffmpeg -hide_banner -i "$OUT/gambling-below-rock-bottom-trailer.mp4" -vf "freezedetect=n=0.0005:d=3" -map 0:v -f null - 2>&1 | grep -c "freeze_start" || true)
if [ "$FREEZES" -gt 0 ]; then
	echo "WARNING: $FREEZES frozen stretch(es) of 3 s or more: the render window was probably covered. Re-render with it visible."
	exit 2
fi
echo "No frozen stretches."
