#!/usr/bin/env python3
"""Writes CHRONICLE_CUTSCENES.md from data/cutscenes.json + data/chronicle.json.
Run after editing the cutscene script:  python3 tools/gen_cutscene_doc.py"""
import json, os
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cuts = json.load(open(os.path.join(root, "data/cutscenes.json")))
chron = json.load(open(os.path.join(root, "data/chronicle.json")))
chapters = chron if isinstance(chron, list) else chron.get("chapters", chron)
if isinstance(chapters, dict):
    chapters = list(chapters.values())
ROMAN = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV"]

L = []
L.append("# Chronicle cutscenes\n")
L.append("Every Chronicle chapter opens with a short cutscene: **five cinematic snapshots** of the event, each held for several seconds while its line of narration types in along the bottom of the screen. It ends on **the toll**: the historical death toll in words, then the number of souls the chapter sends you counting up fast. The player can click (or press Space/Enter) to move on, or Skip straight to the toll.\n")
L.append("The script lives in `data/cutscenes.json`; this file is generated from it by `python3 tools/gen_cutscene_doc.py`, so edit the JSON and re-run the script rather than editing this file.\n")
L.append("## How it plays\n")
L.append("- **Snapshots**: each image slowly pushes in and drifts (a Ken Burns move, a different direction per shot). The next image burns in through drifting smoke with a thin glowing ember edge, rather than a plain fade.")
L.append("- **Text**: a dark band across the bottom carries the narration. The outgoing line sinks and fades; the new line types on letter by letter with a soft glow, centred, in the body font. A small roman numeral (I to V) marks the shot.")
L.append("- **Title**: over the first shot, the chapter title, era and place fade in at the top left.")
L.append("- **Effects**: each shot has animated atmosphere drawn over the image (the `fx` list in `data/cutscenes.json`, drawn by `scripts/visual/cutscene_fx.gd`): rain, rain_light, lightning, lightning_far, mist, dust, godrays, bubbles, souls, embers, smoke, fireglow, torchglow, flicker, ash, quake (camera shake), water, sparks, flash, snow, spray, gas, petals, redsky; and post-processing that reworks the picture itself (one pass, `shaders/cutscene_post.gdshader`): heat (heat haze), caustics (underwater light), lens_rain (drops on the lens), shockwave, firelight, smoke_drift (smoke creeping in from the edges), fever (a pulsing sickly vignette), ghost (drifting double images), grief (colour draining away), film (grain, flicker, gate weave), aberration (colour split on impacts), bloom, lightshafts (from the image's brightest spot). They fade in with the shot and out with it; reduced motion / flashing tones them down.")
L.append("- **The toll**: the screen sinks to black with rising embers, *THE TOLL* in the title font, the historical line beneath it, then the souls you must judge count up quickly from zero, with ticking, to the chapter's total. Then **Begin the judgment**.\n")
L.append("## Asset spec\n")
L.append("- **5 images per chapter, 70 in all.** 1920x1080 PNG (16:9), no text or logos in the image.")
L.append("- **Path**: `assets/chronicle/cutscenes/<chapter id>/shot_<n>.webp` (or `.png`), n = 1 to 5 (for example `assets/chronicle/cutscenes/troy/shot_3.webp`). The repo keeps WebP (quality 92); the PNG originals stay local in `assets/chronicle/cutscenes_png/` (git-ignored). The game picks them up automatically. Until an image exists, the chapter's background stands in, with a different crop and colour grade per shot.")
L.append("- **Style**: the game's painted gothic look (like `assets/scene/backgrounds/*.png`): dramatic light, muted palette with violet shadows, cinematic wide framing. Keep the **bottom quarter** fairly calm and dark (the narration sits there) and leave some room around the subject (the camera slowly pushes in about 10%).")
L.append("- **Tone**: these are real catastrophes. Show scale, fear and grief, not gore. Distant figures, silhouettes, shrouded bodies, smoke and light carry it.\n")
L.append("## The chapters\n")
for i, c in enumerate(chapters):
    cid = c["id"]
    cs = cuts.get(cid)
    if not cs:
        continue
    scale = float(c.get("scale", 1.0))
    total = sum(max(1, int(round(float(w["target"]) * scale))) for w in c.get("waves", []))
    L.append("### %s. %s\n" % (ROMAN[i + 1] if i + 1 < len(ROMAN) else i + 1, c["title"]))
    L.append("*%s, %s.* Chapter id `%s`.\n" % (c.get("era", ""), c.get("place", ""), cid))
    L.append("| Shot | Snapshot (image) | Narration (text on screen) | Effects |")
    L.append("|---|---|---|---|")
    for n, s in enumerate(cs["slides"]):
        L.append("| %d | %s<br>`assets/chronicle/cutscenes/%s/shot_%d.webp` | %s | %s |" % (n + 1, s["shot"], cid, n + 1, s["text"], ", ".join(s.get("fx", [])) or "none"))
    L.append("")
    L.append("**The toll:** \"%s\" Then the counter: **%s souls** await your judgment.\n" % (cs["toll"], f"{total:,}"))
open(os.path.join(root, "CHRONICLE_CUTSCENES.md"), "w").write("\n".join(L))
print("wrote CHRONICLE_CUTSCENES.md")
