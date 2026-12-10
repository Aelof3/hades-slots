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
