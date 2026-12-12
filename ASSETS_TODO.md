# Assets to generate

A checklist of art and audio that is still missing or uses a placeholder. Tick items off as they land.

**Image art generated (2026-12-10):** [Visual catalog](output/imagegen/remaining-assets/index.html) · [Asset index and usage](output/imagegen/remaining-assets/README.md). Includes optional image items. Checkmarks below mean the artwork is generated **and wired into the game** (2026-12-10): `tools/import_generated_assets.gd` cuts it into `assets/` (`godot --headless --path . -s tools/import_generated_assets.gd`; re-run after replacing any sheet). Audio and music are still to do.

Nothing is missing for the sound effects already in use (each has a recorded file) or for the four machine portraits.

**Suggested order:** tile sheet → new upgrade icons → backgrounds.

---

## 1. Tile sheet: 14 new tiles (must have)

These currently borrow another icon and recolour it (the `tint` field in `data/tiles.json`).

- **Style:** match `assets/source/slot-tiles.png` (1254x1254 sheet, 3x3 tiles) and `slot-tiles-extra-20.png`. Same framing, symbol centred, transparent background.
- **Size:** cropped tile icons end up about 260–400 px square in `assets/icons/tiles/` or `assets/icons/extra/`.
- **Slicing:** sheets are cut by alpha projection (`tools/analyze_sprites.gd`), so leave clear transparent gaps between tiles. They don't need to sit on an exact grid.
- **Hooking it up:** once the art is in, point each tile's `icon` at it and delete its `tint`.

### Special tiles

- [x] **Charon's Lantern**: Charon's lantern with a green soul-flame. *(placeholder: lantern)*
- [x] **Fury**: a winged Erinys or a whip, red. *(placeholder: bat)*
- [x] **Mirror of Lethe**: silver hand-mirror with river-water glass. *(placeholder: urn)*
- [x] **Pomegranate**: split pomegranate with glowing seeds. *(the current art could stay)*
- [x] **Head of Cerberus**: one snarling hound head. *(placeholder: cerberus)*
- [x] **Hourglass of Clotho**: hourglass wound with thread. *(placeholder: hourglass)*
- [x] **Golden Bough**: golden branch with leaves. *(placeholder: rose)*
- [x] **Styx Ferry**: small boat or oar on black water. *(placeholder: scythe)*

### Hazard tiles

- [x] **Soul Bomb**: cracked skull-urn with a lit fuse. *(placeholder: skull)*
- [x] **Plague**: plague-doctor mask or a sickly green raven. *(placeholder: raven)*
- [x] **Chains of Tartarus**: burning shackles. *(placeholder: chain)*
- [x] **Cursed Coin**: tarnished green obol. *(placeholder: obol)*
- [x] **Weeping Shade**: hooded weeping ghost. *(placeholder: tombstone)*
- [x] **Rot**: rotting, fungus-covered tile. *(placeholder: coffin)*

---

## 2. Upgrade icons: 20 new (must have)

There are 115 upgrades but only 25 distinct icons. The 8 tile-purchase upgrades (`tile_lantern`, etc.) will reuse the tile art above, so they need nothing extra.

- **Style:** match `assets/icons/extra/*` (about 264 px square, transparent background).
- **Hooking it up:** each entry's `icon` in `data/upgrades.json` (written as `extra/<name>`).

### Enchantments

- [x] **Gild**: gold leaf or gilding brush. `ench_gild`
- [x] **Haunt**: wisp circling a tile. `ench_haunt`
- [x] **Crack**: cracked glass tile. `ench_crack`
- [x] **Seal**: wax seal. `ench_seal`

### Curation

- [x] **Exile**: tile being cast out. `exile`
- [x] **Purify**: cleansing flame or censer. `purify`
- [x] **Transmute**: alchemical circle. `transmute`

### Structure

- [x] **Hall of Relics**: reliquary shelf. `arsenal`

### Counter-relics

- [x] **Demolition Rites**: counters Soul Bomb. `demolition_rites`
- [x] **Pestilence Choir**: counters Plague. `pestilence_choir`
- [x] **Unbound**: counters Chains. `unbound`
- [x] **Lamentations**: counters Weeping Shade. `lamentations`
- [x] **Warded Purse**: counters Cursed Coin. `warded_purse`
- [x] **Salted Earth**: counters Rot. `salted_earth`
- [x] **Connoisseur of Ruin**: general hazard bonus. `connoisseur_of_ruin`

### Cursed bargains (power with a hazard attached)

- [x] **Infernal Bargain**: `infernal_bargain`
- [x] **Plague Doctor's Gift**: `plague_doctors_gift`
- [x] **Chained Fortune**: `chained_fortune`
- [x] **Rotten Riches**: `rotten_riches`
- [x] **Mourner's Veil**: `mourners_veil`

### Later

- [x] Unique icons for the older 85 upgrades. Many share an icon five to eight times.

---

## 3. UI pieces (must have)

- [x] **Endless toggle**: setup screen, bottom right. Right now it is Godot's default switch. Needs off, on and hover states in the gothic skin, sized to fit beside a 14 px label. Slice it with `tools/slice_screens.gd` (setup sheet), or add it to `gothic-controls-sheet.png`.
- [x] **Special-slot pip** (optional): small gem or socket, filled and empty, for the load-out line in the Forge.

---

## 4. Scenery and backgrounds (should have)

The game currently has one background and view. Each background should be the same size and composition as `assets/source/background.png` (1672x941) so the machine, Hades and the three portals still sit in the same places. Keep the middle and lower centre quiet, because the machine covers them.

### Chronicle chapters (14)

- [x] The Great Deluge
- [x] The Fall of Troy
- [x] The Wrath of Thera
- [x] The Plague of Athens
- [x] The Burying of Pompeii
- [x] The Plague of Justinian
- [x] The Mongol Conquests
- [x] The Black Death
- [x] The Thirty Years' War
- [x] The Lisbon Earthquake
- [x] The Great Hunger
- [x] The Voice of Krakatoa
- [x] The Great War
- [x] The Influenza of 1918

### Modes

- [x] **The Abyss**: one or two backgrounds, darker as you go deeper (endless mode).
- [x] **Standard runs** (optional): a few variants to cycle by round.

---

## 5. Chapter cards (should have)

- [x] One illustration per Chronicle chapter (14), for the Chronicle list and the chapter briefing. Portrait or square, roughly the size of the machine art on the setup screen (about 200 px). Chapters are text only right now.

---

## 6. Enchantment overlays (optional)

These are currently drawn in code (`ReelView._draw_tile_state`). Painted overlays would look richer. Each would be a transparent PNG laid over a tile, same size as the tile.

- [x] **Gilded**: gold frame or gold-leaf edge.
- [x] **Haunted**: wisps around the tile (or a few animation frames).
- [x] **Cracked**: three stages (1, 2 and 3 cracks).
- [x] **Sealed**: wax seal in a corner.

---

## 7. Sound effects for the new mechanics (nice to have)

These currently reuse existing sounds. Put them in `assets/audio/sfx/` as `<name>_<n>.ogg` (several variants are picked at random). The importer is `tools/import_audio.py`.

- [ ] **Soul Bomb explosion**: `bomb`. *(uses the slam boom)*
- [ ] **Plague spreading**: `plague`. *(uses the Tartarus sound)*
- [ ] **Cracked tile shattering, glass**: `shatter`. *(uses the reel stop)*
- [ ] **Chains rattle**, when a hold is refused: `chains`. *(uses the UI click)*
- [ ] **Cursed coin dropping onto a wheel**: `cursed`. *(uses the laugh)*
- [ ] **Hourglass turning**: `hourglass`. *(uses the refund sound)*
- [ ] **Overtime sting**, when the target is reached: `overtime`.

---

## 8. Music (nice to have)

Music lives in `assets/audio/music/`. Playlists are matched by file-name prefix.

- [ ] **Abyss track**: deeper and more ominous. Prefix `abyss-song-`. Could be one per depth band.
- [ ] **Chapter themes** (optional): per era, prefix `chapter-<id>-song-`.

---

## 9. Small icons (nice to have)

- [x] **Round conditions (21)**: text only right now (`data/conditions.json`).
- [x] **Resonance families (5)**: laurel, mercy, ferry, fate, abyss (`data/resonance.json`).

---

## 10. Machine bases (21) and handles (10) (must have)

Chosen per tileset in the Tileset of Fates (Machine and Handle pages). They currently borrow upgrade icons.

### Machine bases

- **Card art:** one portrait per machine, matching the four existing Engine cards in `assets/ui/screens/setup/` (`judgment_engine.png` etc., about 194x203, transparent background). It is shown in the Tileset of Fates, on the setup screen and in the Codex. Hooking it up: the machine's `icon` in `data/machines.json` (`@setup/<id>` for setup-sheet art).
- **Cabinet skin (optional, later):** a full cabinet in the layout of `assets/source/slot-machine.png` (1254x1254: towers, window+pillar unit, crest, beam, arched base), so the machine on screen changes with the base. Without it every machine uses the current cabinet.

| Done | Machine | Id | Effect | Art idea | Unlock |
|---|---|---|---|---|---|
| [x] | Judgment Engine | `judgment` | Balanced and reliable. Every winning Elysium line saves +2 souls. | (exists) the classic gothic cabinet with skull crest | starter |
| [x] | Ferryman's Engine | `ferryman` | Spare Change: every visible Obol pays Soul Points. No Void. | (exists) Charon's boat-prow cabinet | Underworld |
| [x] | Mourning Engine | `mourning` | Two Tartarus per wheel, but every dead spin feeds Consolation. | (exists) weeping-willow cabinet | Underworld |
| [x] | Infernal Engine | `infernal` | Three Tartarus per wheel, with Hellfire Harvest and Cerberus' Watch: the damned become fuel. | (exists) brimstone cabinet of fire | Underworld |
| [x] | Oracle of Delphi | `oracle` | Foresight: +1 hold and +1 nudge every round, but one spin fewer. | marble temple cabinet with tripod, laurel smoke and a veiled seeress' eye | Chronicle: The Great Deluge |
| [x] | Loom of the Moirai | `loom` | A dead spin has a 35% chance to turn again, but a Void sits on every second wheel. | cabinet built as a great loom, three spindles, threads strung across the reels | Chronicle: The Black Death |
| [x] | Golden Fleece | `fleece` | Every visible Elysium glimmers for +2 souls, but the Fates dislike gold: wager odds -10%. | golden ram's fleece draped over the crest, gold-leaf trim | Chronicle: The Plague of Justinian |
| [x] | Chariot of Helios | `helios` | Starts with a second row, but every wheel carries two Tartarus. | sun-chariot cabinet: blazing sun disc crest, golden horses' heads on the towers | Chronicle: The Wrath of Thera |
| [x] | Lyre of Orpheus | `orpheus` | Asphodel sings: its lines save +4 souls and add +1 Mult. | lyre-shaped crest, strings over the window, asphodel flowers twined round | Chronicle: The Plague of Athens |
| [x] | Forge of Hephaestus | `hephaestus` | The Forge offers one more upgrade, and everything costs 10% less. | bronze forge cabinet: anvil base, bellows, glowing seams and rivets | Chronicle: The Burying of Pompeii |
| [x] | Aegis of Athena | `aegis` | Tartarus claims are halved, but wager odds -15%. | shield-faced cabinet with Medusa's head on the crest, owl motifs | Chronicle: The Fall of Troy |
| [x] | Trident of Poseidon | `poseidon` | Starts with four wheels, but two spins fewer each round. | sea-green cabinet: trident crest, coral and wave carvings, dripping water | Chronicle: The Fall of Troy |
| [x] | Gates of Elysium | `elysian_gates` | Elysium lines of 5 or more are worth x2. | white-gold gates cabinet, Elysian light pouring out of the window | Chronicle: The Voice of Krakatoa |
| [x] | Engine of Midas | `midas` | Every winning line pays 1 Soul Point, but a Void sits on every second wheel. | solid gold cabinet, coins spilling from the base, a gilded hand crest | Chronicle: The Great Hunger |
| [x] | Sandals of Hermes | `hermes` | +2 nudges every round, and a nudged result gains +1 Mult. | winged cabinet: winged sandals on the towers, caduceus crest | Chronicle: The Lisbon Earthquake |
| [x] | Wheel of Tyche | `tyche` | Wager odds +10%, and each Forge has a 25% chance of an extra offer. | wheel-of-fortune crest, cornucopia, dice and coins | Chronicle: The Thirty Years' War |
| [x] | Pandora's Box | `pandora` | Every score is worth x1.5, but every wheel carries a Void. | an ornate box half-open, shadows and wisps escaping the lid | Chronicle: The Burying of Pompeii |
| [x] | Engine of Nyx | `nyx` | Momentum of the night: each winning spin in a row adds +1 Mult. | night-black cabinet with stars and a crescent moon, deep violet glow | Chronicle: The Great War |
| [x] | Engine of Lethe | `lethe` | Forget your losses: the first lost wager each round is forgiven, and wager odds +5%. | pale river-stone cabinet, misty water flowing from the crest | Chronicle: The Influenza of 1918 |
| [x] | Asphodel Mill | `asphodel_mill` | Every visible tile saves +1 soul on a winning spin, but two Tartarus per wheel. | rustic grey mill cabinet with a water wheel and asphodel flowers | Chronicle: The Black Death |
| [x] | Titan's Engine | `titan` | Two extra spins each round, but one hold fewer. | huge rough stone cabinet held up by chained titan arms | Chronicle: The Mongol Conquests |

### Handles

- **Icon:** one per handle, about 256 px square, transparent, in the style of `assets/icons/upgrades/`. Saved as `assets/icons/handles/<id>.png`. Hooking it up: the handle's `icon` in `data/handles.json` (`handles/<id>`).
- **Pull animation (optional, later):** six frames per handle in the layout of `assets/source/lever/lever-pull-forward.png` (1536x1024 sheet, the lever swinging towards the viewer, registered on the same mounting plate). `tools/bake_lever.gd` bakes them; without them every handle uses the current lever.

| Done | Handle | Id | Effect when pulled | Art idea | Unlock |
|---|---|---|---|---|---|
| [x] | Bone Lever | `bone` | Every 5th pull of a round: +2 Mult. | the current in-game lever stays its pull animation; needs an icon: a lever of bone with a skull knob | starter |
| [x] | Charon's Oar | `oar` | Every pull pays 1 Soul Point. | Charon's oar as the lever, an obol set in the grip | Chronicle: The Great Deluge |
| [x] | Spindle of Clotho | `clotho` | The first pull of each round is worth x2. | a spindle with thread wound round, thread trailing from the knob | Chronicle: The Fall of Troy |
| [x] | Shears of Atropos | `atropos` | The last pull of each round is worth x2.5. | shears as the lever, the blades forming the knob | Chronicle: The Voice of Krakatoa |
| [x] | Cerberus' Leash | `cerberus_chain` | Every 3rd pull: Tartarus claims are halved. | a heavy black chain leash ending in a three-headed hound knob | Chronicle: The Plague of Athens |
| [x] | Serpent Coil | `serpent` | Even pulls: every visible tile saves +1 soul on a win. Odd pulls: +1 Mult. | a coiled snake forming the shaft, its head as the knob | Chronicle: The Burying of Pompeii |
| [x] | Hourglass Crank | `crank` | Every 6th pull of a round turns the hourglass: that spin is free. | a crank handle with a small hourglass as the knob | Chronicle: The Lisbon Earthquake |
| [x] | Gambler's Grip | `grip` | Wager odds +10% on every pull, but one hold fewer. | a leather-wrapped gambler's grip with a coin and dice charm | Chronicle: The Plague of Justinian |
| [x] | Weeping Lever | `weeping` | A pull after a dead spin: +3 Mult. | a willow-wood lever with a weeping mask knob, tear drops | Chronicle: The Black Death |
| [x] | Scepter of Hades | `scepter` | Every 4th pull: Elysium lines are worth x1.5. | Hades' bident sceptre, dark gold with a gem knob | Chronicle: The Influenza of 1918 |

Generated and connected 2026-12-11: 17 portraits and cabinet skins, 10 handle icons, and 9 registered pull animations (Bone retains the default). See `output/imagegen/machines-and-handles/README.md`.

## 11. The Abyss: relics, tiles, vows, cosmetics (should have)

Everything below works today with placeholder art: relics borrow existing upgrade icons, Abyss tiles borrow other icons, crowns are a coloured glow, and Treasury cards show a colour swatch. Replacing the art needs no code changes unless noted.

### Abyss relics (10)

- **Icon:** about 256 px square, transparent, in the style of `assets/icons/upgrades/`, with a darker deep-blue and violet palette and a small crack or curse mark so they read as "Abyss". Save as `assets/icons/upgrades/<id>.png`, then set the relic's `icon` in `data/upgrades.json` to `upgrades/<id>`.

| Done | Relic | Id | Effect / curse | Art idea |
|---|---|---|---|---|
| [x] | Crown of the Abyss | `abyss_crown` | x2 every spin / 2 Soul Bombs | a black crown floating over a bottomless pit |
| [x] | The Inverted Pit | `abyss_inversion` | Tartarus pays / +3 Tartarus | Tartarus' gate upside down, lava falling upward |
| [x] | Obsidian Heart | `abyss_heart` | +5 Mult / a Plague tile | a glassy black heart with a violet ember inside |
| [x] | Undertow of Styx | `abyss_undertow` | +2 spins / 2 Chains | a whirlpool of black water with chains in it |
| [x] | Maw of the Deep | `abyss_maw` | hazards add +1.5 Mult / 2 Shades | a toothed maw opening in the dark |
| [x] | Echo of the Deep | `abyss_echo` | every line pays twice / 2 Cursed Coins | concentric ripples echoing out of a void |
| [x] | Hunger of Kronos | `abyss_hunger` | +4 souls per line tile / a Soul Bomb | Kronos' gaping jaw or sickle, devouring light |
| [x] | Gaze of Nyx | `abyss_gaze` | +2 Mult per visible Void / +3 Voids | a starry night eye looking out of a void |
| [x] | Shards of Obsidian | `abyss_obsidian` | an Obsidian Wild on every wheel / Rot | a cluster of black volcanic glass shards |
| [x] | Void Crystals | `abyss_crystals` | Voids become Void Crystals / a Plague tile | violet crystals growing out of a dark void |

### Abyss tiles (3)

- **Reel icon:** same size, framing and style as `assets/icons/tiles/*.png` (the reel symbols). Save as `assets/icons/tiles/<id>.png`, then point the tile's `icon` in `data/tiles.json` at it.

| Done | Tile | Id | Rules | Art idea | Placeholder now |
|---|---|---|---|---|---|
| [x] | Obsidian Wild | `obsidian` | a Wild; its lines add +1 Mult per 5 depths | the Wild crown carved from black volcanic glass, violet edge light | `tiles/wild.png` (looks identical to Wild) |
| [x] | Eye of the Abyss | `abyss_eye` | +0.5 Mult per visible Tartarus, per Eye | a single deep-blue slit eye in a black ring | `extra/eclipse.png` |
| [x] | Void Crystal | `void_crystal` | +1 Mult per visible Void or Crystal, per Crystal | a violet crystal cluster set in a void swirl | `extra/soulgem.png` |

### Descent vows (6)

- **Icon (optional):** about 128 px square, a broken seal or wax oath in the vow's theme. Save as `assets/icons/vows/<id>.png`. **Hooking it up needs a small code change:** vow icons aren't drawn yet; the Descent modal is text only. The `icon` field in `data/abyss.json` is ready.

| Done | Vow | Id | Art idea |
|---|---|---|---|
| [x] | Vow of Haste | `vow_haste` | an hourglass with sand pouring out too fast |
| [x] | Vow of Silence | `vow_silence` | a coin with a sealed mouth across it |
| [x] | Vow of Stillness | `vow_stillness` | a chained hand |
| [x] | Vow of Hunger | `vow_hunger` | an empty bowl with a cracked rim |
| [x] | Vow of Ruin | `vow_ruin` | a lit soul bomb on a wax seal |
| [x] | Vow of Poverty | `vow_poverty` | an empty, upturned purse |

### Cosmetics (15)

- **Treasury card art (optional):** about 128 px square preview icons (the glow on a mini cabinet, handle, Hades silhouette, a hand, a crown). Save as `assets/icons/cosmetics/<id>.png`. **Needs a small code change:** the cards show a colour swatch today.
- **Crown variants (must have for crowns):** three crown overlays drawn over Hades' crown: the Obsidian Crown (`crown_obsidian`), the Bone Crown (`crown_bone`) and the Crown of Flame (`crown_flame`). Paint them to match `assets/scene/hades_head.png` at the same scale and placement, as transparent PNGs in `assets/scene/crowns/<id>.png`. **Needs a small code change:** today an equipped crown only adds a coloured glow around the existing crown (in `HadesRig._draw_fx`).
- Machine glows, handle glows, Hades' aura and hand fire colours need no art: they are shaders and effects tinted by the colour in `data/abyss.json`.

### Abyss presentation (later)

- A small Abyss Shard icon (about 64 px), for the Treasury header, the run end and the Descent. Today `extra/eclipse.png` stands in.


Generated and connected: [Abyss asset gallery](output/imagegen/abyss-assets/index.html) · [Files and rebuild instructions](output/imagegen/abyss-assets/README.md).

- [x] All 15 Treasury cosmetic previews.
- [x] Obsidian, Bone, and Flame crown overlays attached to the animated Hades head.
- [x] Abyss Shard icon for Treasury, Descent, and run end.

The placeholder descriptions above record the original request; the new images are now wired into the game. Audio and music in sections 7–8 remain open.

## 12. App icons for the stores (must have before release)

The icon is Hades' dark silhouette with glowing eyes and a gold-lit crown, built from the rig art by `tools/make_app_icon.sh` (re-run it to regenerate every size). Replace the files below only if you want a hand-made version. Keep the subject inside the middle ~80% (iOS rounds the corners, Android masks adaptive icons to a circle or squircle).

- [x] `assets/icon/app_icon_1024.png`: 1024x1024, opaque, no transparency (App Store and the project icon). Every other iOS size is generated from it.
- [x] `assets/icon/app_icon_192.png`: 192x192 (Android legacy launcher icon).
- [x] `assets/icon/adaptive_fg_432.png`: 432x432, transparent, subject in the middle 288x288 (Android adaptive icon foreground).
- [x] `assets/icon/adaptive_bg_432.png`: 432x432, opaque (Android adaptive icon background).
- [ ] Steam: 184x69 capsule, 460x215 header, 616x353 small capsule, 1920x620 library hero, 600x900 library capsule (store page, later).
