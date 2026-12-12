#!/bin/sh
# Shared by make_trailer.sh and make_sizzle.sh: turns Movie Maker's AVI into
# the final MP4.
#   - Cuts frames written while the window was hidden (sizzle/skip_frames.txt,
#     listed by the reel), from the picture and the recorded sound alike.
#   - Mixes the recorded sound effects (the game's, plus the captions'
#     whooshes and thuds) under the music track; the music dips a little
#     under the big hits (sidechain), and a limiter keeps the peaks clean.
# Usage: tools/mux_reel.sh RAW.avi TRACK.mp3 OUT.mp4 FPS
set -e
RAW=$1; TRACK=$2; OUT=$3; FPS=$4
SKIP=sizzle/skip_frames.txt
VSEL="null"
ASEL="anull"
if [ -s "$SKIP" ]; then
	echo "Dropping $(wc -l < "$SKIP" | tr -d ' ') frames drawn while the window was hidden."
	VEXPR=$(awk 'NR==1{a=$1;b=$1;next} $1==b+1{b=$1;next} {printf "+between(n,%d,%d)",a,b; a=$1;b=$1} END{printf "+between(n,%d,%d)",a,b}' "$SKIP")
	AEXPR=$(awk -v f="$FPS" 'function o(a,b){printf "+between(t,%.6f,%.6f)",a/f,(b+1)/f-0.000001} NR==1{a=$1;b=$1;next} $1==b+1{b=$1;next} {o(a,b); a=$1;b=$1} END{o(a,b)}' "$SKIP")
	VSEL="select='not(${VEXPR#+})',setpts=N/FRAME_RATE/TB"
	ASEL="aselect='not(${AEXPR#+})',asetpts=N/SR/TB"
fi
SFX_VOL=${SFX_VOL:-0.9}   # effects sit ~7 dB under the music; raise to taste
ffmpeg -y -loglevel error -i "$RAW" -i "$TRACK" -filter_complex "\
[0:v]$VSEL[v];\
[0:a]$ASEL,volume=$SFX_VOL,asplit[s1][s2];\
[1:a]aresample=48000[m0];\
[m0][s1]sidechaincompress=threshold=0.06:ratio=3:attack=4:release=280[m];\
[m][s2]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.95[a]" \
	-map "[v]" -map "[a]" -c:v libx264 -preset slow -crf 16 -pix_fmt yuv420p -c:a aac -b:a 256k \
	-shortest -movflags +faststart "$OUT"
rm -f "$SKIP"
