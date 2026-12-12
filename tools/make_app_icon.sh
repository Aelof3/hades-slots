#!/usr/bin/env bash
# Builds the app icon (Hades' dark silhouette, glowing eyes, gold-lit crown)
# from the rig art: assets/scene/hades_body.png + hades_head.png.
# Writes assets/icon/{app_icon_1024,app_icon_192,adaptive_fg_432,adaptive_bg_432}.png
# Needs ImageMagick 7 (magick). Run from the project root: tools/make_app_icon.sh
set -euo pipefail
T=$(mktemp -d); X0=528; W=480; TOP=90
K=$(python3 -c "print(1024/$W)")
EX1=$(python3 -c "print(int((745-$X0)*$K))"); EX2=$(python3 -c "print(int((791-$X0)*$K))")
EY=$(python3 -c "print(int((181+$TOP)*$K))"); CX=$(python3 -c "print(int((768-$X0)*$K))"); CY=$(python3 -c "print(int((70+$TOP)*$K))")
magick assets/scene/hades_body.png assets/scene/hades_head.png -geometry +630+0 -composite -crop ${W}x$((W-TOP))+${X0}+0 +repage \
  -background none -gravity south -extent ${W}x${W} -resize 1024x1024! $T/figure.png
magick $T/figure.png -fill "#08030f" -colorize 93% $T/sil.png
magick $T/figure.png -alpha extract -blur 0x26 -level 0,45% \( +clone -fill "#8a5ae6" -colorize 100 \) +swap -compose CopyOpacity -composite $T/aura.png
magick -size 1024x1024 radial-gradient:"#2c1650"-"#07020d" $T/bg.png
magick -size 1024x1024 gradient:"rgba(7,2,13,0)"-"rgba(7,2,13,1)" -sigmoidal-contrast 7,72% $T/fade.png
magick -size 1024x1024 xc:none -fill "#f4c95d" -draw "ellipse $CX,$CY 170,80 0,360" -blur 0x44 $T/crown.png
magick -size 1024x1024 xc:none -fill "#b89cff" -draw "ellipse $EX1,$EY 40,18 0,360" -draw "ellipse $EX2,$EY 40,18 0,360" -blur 0x18 $T/bloom.png
magick -size 1024x1024 xc:none -fill "#f6f0ff" -draw "ellipse $EX1,$EY 20,7 0,360" -draw "ellipse $EX2,$EY 20,7 0,360" -blur 0x1.4 $T/core.png
magick $T/bg.png $T/aura.png -composite $T/crown.png -composite $T/sil.png -composite $T/fade.png -composite \
  $T/bloom.png -compose screen -composite $T/bloom.png -compose screen -composite $T/core.png -compose over -composite -alpha off assets/icon/app_icon_1024.png
magick assets/icon/app_icon_1024.png -resize 192x192 assets/icon/app_icon_192.png
# Android adaptive: the icon inside the 288 px safe zone over the same dark.
magick -size 432x432 xc:"#07020d" assets/icon/adaptive_bg_432.png
magick -size 432x432 xc:none \( assets/icon/app_icon_1024.png -resize 300x300 \) -gravity center -composite assets/icon/adaptive_fg_432.png
rm -rf "$T"
echo "wrote assets/icon/*"
