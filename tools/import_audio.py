#!/usr/bin/env python3
"""Copies the chosen sounds from the local audio packs (~/Downloads/assets/AUDIO)
into assets/audio/, converted to Ogg Vorbis (and trimmed where noted).
Re-run after changing MAP. Sfx (scripts/autoload/sfx.gd) loads every
assets/audio/sfx/<name>_<n>.ogg as variants of <name>."""
import os, subprocess, glob, sys
SRC = os.path.expanduser("~/Downloads/assets/AUDIO")
DST = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")

# name -> ([file names searched anywhere in the packs], max seconds or None)
MAP = {
    "tick":      (["scroll_001.ogg", "scroll_002.ogg", "scroll_003.ogg"], None),
    "stop":      (["impactMetal_heavy_000.ogg", "impactMetal_heavy_001.ogg", "impactMetal_heavy_002.ogg"], 1.2),
    "slam":      (["Impacts A.wav", "Impacts B.wav", "Impacts C.wav"], 1.6),
    "charge":    (["Big Lever A.wav", "Big Lever B.wav", "Big Lever C.wav"], 1.5),
    # A crisp mechanical switch click (select_002 sounded like a suction cup).
    "ui":        (["Light Switch On A.wav", "Light Switch On B.wav"], 0.15),
    # Plain buttons keep the soft synthesised "hover" blip; cards slide.
    "card_hover": (["card-slide-3.ogg", "card-slide-5.ogg"], None),
    "commit":    (["Lock.wav", "Small Lever A.wav"], 1.0),
    "coin":      (["chips-stack-1.ogg", "chips-stack-2.ogg", "chips-stack-3.ogg"], None),
    "card":      (["card-slide-1.ogg", "card-slide-2.ogg", "card-fan-1.ogg"], None),
    "trigger":   (["chip-lay-1.ogg", "chip-lay-2.ogg", "chip-lay-3.ogg"], None),
    "upgrade":   (["Holy Light.wav"], 2.5),
    "elysium":   (["Bells Magic Box A.wav", "Bells Magic Box B.wav"], 3.0),
    "asphodel":  (["Illuminate.wav"], 2.0),
    "tartarus":  (["Fire Impact A.wav", "Fire Impact B.wav"], 2.0),
    "fail":      (["Perc Horror A.wav"], 4.0),
    "win":       (["Bells Fairy Tale A.wav"], 4.0),
    "jackpot":   (["Big Win.wav"], 4.0),
    "boom":      (["Epic Landing 001.wav", "Epic Landing 002.wav"], 2.5),
    "riser":     (["Devil Tremolo 001.wav"], 2.2),
    "salvation": (["Holy Nova.wav"], 3.0),
    "refund":    (["Positive Effect.wav"], 2.0),
    "flip":      (["dice-shake-1.ogg", "dice-shake-2.ogg"], None),
    "laugh":     (["Evil Laugh.wav"], 3.0),
    "combo":     (["Something Mysterious Unlock.wav"], 2.5),
}
# Reel-spin sound presets (Settings > Reel sound): a loop that runs while the
# wheels turn ("reel_<preset>", played looping) and an optional per-tile tick.
REEL = {
    "gears":   (["Wheeled Mechanism Loop 001.wav"], 6.0, ["Dial Turn A.wav", "Dial Turn B.wav"]),
    "ratchet": (["Crank A Loop.wav"], 6.0, ["tick_001.ogg", "tick_002.ogg"]),
    "gacha":   (["Gatcha Even Speed.wav"], None, []),
    "clock":   (["Wood Ticking Loop.wav"], 6.0, []),
    "rotary":  (["Rotary Phone A.wav"], None, ["tick_004.ogg"]),
}

# Music is the game's own soundtrack (assets/audio/music/song-*.mp3, see
# Sfx.PLAYLISTS); nothing is imported from the packs.
MUSIC = {}

def find(name):
    hits = glob.glob(os.path.join(SRC, "**", name), recursive=True)
    if not hits:
        sys.exit("missing in packs: " + name)
    return hits[0]

def convert(src, dst, limit=None, q="4"):
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-i", src]
    if limit:
        cmd += ["-t", str(limit), "-af", "afade=t=out:st=%s:d=0.25" % max(0.0, limit - 0.25)]
    cmd += ["-c:a", "libvorbis", "-q:a", q, dst]
    subprocess.run(cmd, check=True)

os.makedirs(os.path.join(DST, "sfx"), exist_ok=True)
os.makedirs(os.path.join(DST, "music"), exist_ok=True)
for name, (files, limit) in MAP.items():
    for i, f in enumerate(files):
        convert(find(f), os.path.join(DST, "sfx", "%s_%d.ogg" % (name, i + 1)), limit)
for preset, (loops, limit, ticks) in REEL.items():
    for i, f in enumerate(loops):
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-i", find(f)]
        if limit:
            cmd += ["-t", str(limit)]
        cmd += ["-c:a", "libvorbis", "-q:a", "4", os.path.join(DST, "sfx", "reel-%s_%d.ogg" % (preset, i + 1))]
        subprocess.run(cmd, check=True)
    for i, f in enumerate(ticks):
        convert(find(f), os.path.join(DST, "sfx", "tick-%s_%d.ogg" % (preset, i + 1)), 0.6)
for name, f in MUSIC.items():
    convert(find(f), os.path.join(DST, "music", name + ".ogg"), None, "3")
print("imported", sum(len(v[0]) for v in MAP.values()), "sfx and", len(MUSIC), "music tracks")
