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
    # Holds latch a wheel; releasing clicks it free; refusals clank.
    "hold":      (["metalLatch.ogg"], None),
    "release":   (["metalClick.ogg"], None),
    "deny":      (["Signal Negative Metal Fence A.wav", "Signal Negative Metal Fence B.wav"], 0.8),
    "chains":    (["Heavy Chains 001.wav", "Heavy Chains 002.wav"], 1.4),
    "nudge":     (["Medium Lever.wav", "Gun Gear Click.wav"], 0.6),
    # Tile mechanics (gameplay._present_tile_effects, the cursed coin).
    "bomb":      (["Combustion.wav", "Pot Explosion.wav", "Fiery Burst Long Tail A.wav"], 2.0),
    "plague":    (["Nightshade Curse.wav", "Necrotic Touch.wav"], 2.5),
    "shatter":   (["Window Break 002.wav", "Soul Shatter.wav"], 1.6),
    "cursed":    (["Dread Wave.wav", "Horrify.wav"], 2.5),
    "hourglass": (["Wind Up A.wav", "Wind Up B.wav", "Steampunk Clockworks A.wav"], 2.2),
    # Target reached; Overtime chosen.
    "overtime":  (["Orchestral Stage Complete.wav"], 3.5),
    "horn":      (["Warhorn B.wav", "Warhorn D.wav"], 3.0),
    # Hades' spells, one per Stage.cast kind ("spell_<kind>").
    "spell_bolt":   (["Shadow Bolt Cast A.wav", "Shadow Bolt Cast B.wav", "Shadow Bolt Cast C.wav"], 1.3),
    "spell_orb":    (["Frozen Echo.wav", "Light Bolt Cast A.wav", "Light Bolt Cast B.wav"], 1.3),
    "spell_spiral": (["Soul Siphon.wav", "Mistform.wav"], 2.2),
    "spell_beam":   (["Heavenly Flame.wav", "Moon Beam.wav"], 2.0),
    "spell_fire":   (["Fire Cast and Tail A.wav", "Fire Cast and Tail B.wav"], 1.8),
    # Cards, the Forge, menus.
    "pack":      (["cards-pack-open-1.ogg", "cards-pack-open-2.ogg"], None),
    "shuffle":   (["card-shuffle.ogg"], 1.2),
    "anvil":     (["Black Smith Hammer A.wav", "Black Smith Hammer B.wav", "Black Smith Hammer C.wav"], None),
    "page":      (["bookFlip1.ogg", "bookFlip2.ogg", "bookFlip3.ogg"], None),
    "equip":     (["Equip Amulet A.wav", "Equip Charm C.wav"], 1.6),
    "abyss":     (["Abyssal Pulse.wav"], 3.0),
    "achievement": (["Bells Discover.wav"], 3.0),
    "gong":      (["Steampunk Mecha Gong A.wav", "Steampunk Mecha Gong B.wav"], 3.5),
    "whoosh":    (["Whoosh Long Airy A.wav", "Whoosh Long Airy B.wav"], 2.0),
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

# `import_audio.py name ...` converts only those sounds (others stay untouched).
ONLY = sys.argv[1:]
if ONLY:
    MAP = {k: v for k, v in MAP.items() if k in ONLY}
    REEL = {}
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
