#!/bin/sh
# Smooths Hades' pixel art (body, head, hands): each ~3 px block is averaged
# and scaled back up with a Catmull-Rom filter, so blocks become smooth shapes
# and gradients, then the alpha edge is re-sharpened to a narrow anti-aliased
# band. The untouched originals live in assets/scene/hades_raw/ (.gdignore)
# and are always the input, so this can be re-run safely (re-run it after
# tools/bake_hades.gd). HadesRig draws the result mipmapped and linear.
#   tools/smooth_hades.sh
set -e
cd "$(dirname "$0")/.."
RAW=assets/scene/hades_raw
FACTOR=3
mkdir -p "$RAW"
[ -f "$RAW/.gdignore" ] || : > "$RAW/.gdignore"
for part in hades_body hades_head hades_hand_l hades_hand_r; do
	src="assets/scene/$part.png"
	[ -f "$RAW/$part.png" ] || cp "$src" "$RAW/$part.png"
	size=$(magick identify -format "%wx%h" "$RAW/$part.png")
	pct=$(python3 -c "print(100/$FACTOR)")
	magick "$RAW/$part.png" -filter Box -resize "${pct}%" -filter Catrom -resize "${size}!" \
		-channel A -level 38%,62% +channel "$src"
	echo "smoothed $part ($size)"
done
