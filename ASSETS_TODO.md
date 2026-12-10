# Assets to generate

A checklist of art and audio that is still missing or uses a placeholder. Tick items off as they land.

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

- [ ] **Charon's Lantern**: Charon's lantern with a green soul-flame. *(placeholder: lantern)*
- [ ] **Fury**: a winged Erinys or a whip, red. *(placeholder: bat)*
- [ ] **Mirror of Lethe**: silver hand-mirror with river-water glass. *(placeholder: urn)*
- [ ] **Pomegranate**: split pomegranate with glowing seeds. *(the current art could stay)*
- [ ] **Head of Cerberus**: one snarling hound head. *(placeholder: cerberus)*
- [ ] **Hourglass of Clotho**: hourglass wound with thread. *(placeholder: hourglass)*
- [ ] **Golden Bough**: golden branch with leaves. *(placeholder: rose)*
- [ ] **Styx Ferry**: small boat or oar on black water. *(placeholder: scythe)*

### Hazard tiles

- [ ] **Soul Bomb**: cracked skull-urn with a lit fuse. *(placeholder: skull)*
- [ ] **Plague**: plague-doctor mask or a sickly green raven. *(placeholder: raven)*
- [ ] **Chains of Tartarus**: burning shackles. *(placeholder: chain)*
- [ ] **Cursed Coin**: tarnished green obol. *(placeholder: obol)*
- [ ] **Weeping Shade**: hooded weeping ghost. *(placeholder: tombstone)*
- [ ] **Rot**: rotting, fungus-covered tile. *(placeholder: coffin)*

---

## 2. Upgrade icons: 20 new (must have)

There are 115 upgrades but only 25 distinct icons. The 8 tile-purchase upgrades (`tile_lantern`, etc.) will reuse the tile art above, so they need nothing extra.

- **Style:** match `assets/icons/extra/*` (about 264 px square, transparent background).
- **Hooking it up:** each entry's `icon` in `data/upgrades.json` (written as `extra/<name>`).

### Enchantments

- [ ] **Gild**: gold leaf or gilding brush. `ench_gild`
- [ ] **Haunt**: wisp circling a tile. `ench_haunt`
- [ ] **Crack**: cracked glass tile. `ench_crack`
- [ ] **Seal**: wax seal. `ench_seal`

### Curation

- [ ] **Exile**: tile being cast out. `exile`
- [ ] **Purify**: cleansing flame or censer. `purify`
- [ ] **Transmute**: alchemical circle. `transmute`

### Structure

- [ ] **Hall of Relics**: reliquary shelf. `arsenal`

### Counter-relics

- [ ] **Demolition Rites**: counters Soul Bomb. `demolition_rites`
- [ ] **Pestilence Choir**: counters Plague. `pestilence_choir`
- [ ] **Unbound**: counters Chains. `unbound`
- [ ] **Lamentations**: counters Weeping Shade. `lamentations`
- [ ] **Warded Purse**: counters Cursed Coin. `warded_purse`
- [ ] **Salted Earth**: counters Rot. `salted_earth`
- [ ] **Connoisseur of Ruin**: general hazard bonus. `connoisseur_of_ruin`

### Cursed bargains (power with a hazard attached)

- [ ] **Infernal Bargain**: `infernal_bargain`
- [ ] **Plague Doctor's Gift**: `plague_doctors_gift`
- [ ] **Chained Fortune**: `chained_fortune`
- [ ] **Rotten Riches**: `rotten_riches`
- [ ] **Mourner's Veil**: `mourners_veil`

### Later

- [ ] Unique icons for the older 85 upgrades. Many share an icon five to eight times.

---

## 3. UI pieces (must have)

- [ ] **Endless toggle**: setup screen, bottom right. Right now it is Godot's default switch. Needs off, on and hover states in the gothic skin, sized to fit beside a 14 px label. Slice it with `tools/slice_screens.gd` (setup sheet), or add it to `gothic-controls-sheet.png`.
- [ ] **Special-slot pip** (optional): small gem or socket, filled and empty, for the load-out line in the Forge.

---

## 4. Scenery and backgrounds (should have)

The game currently has one background and view. Each background should be the same size and composition as `assets/source/background.png` (1672x941) so the machine, Hades and the three portals still sit in the same places. Keep the middle and lower centre quiet, because the machine covers them.

### Chronicle chapters (14)

- [ ] The Great Deluge
- [ ] The Fall of Troy
- [ ] The Wrath of Thera
- [ ] The Plague of Athens
- [ ] The Burying of Pompeii
- [ ] The Plague of Justinian
- [ ] The Mongol Conquests
- [ ] The Black Death
- [ ] The Thirty Years' War
- [ ] The Lisbon Earthquake
- [ ] The Great Hunger
- [ ] The Voice of Krakatoa
- [ ] The Great War
- [ ] The Influenza of 1918

### Modes

- [ ] **The Abyss**: one or two backgrounds, darker as you go deeper (endless mode).
- [ ] **Standard runs** (optional): a few variants to cycle by round.

---

## 5. Chapter cards (should have)

- [ ] One illustration per Chronicle chapter (14), for the Chronicle list and the chapter briefing. Portrait or square, roughly the size of the machine art on the setup screen (about 200 px). Chapters are text only right now.

---

## 6. Enchantment overlays (optional)

These are currently drawn in code (`ReelView._draw_tile_state`). Painted overlays would look richer. Each would be a transparent PNG laid over a tile, same size as the tile.

- [ ] **Gilded**: gold frame or gold-leaf edge.
- [ ] **Haunted**: wisps around the tile (or a few animation frames).
- [ ] **Cracked**: three stages (1, 2 and 3 cracks).
- [ ] **Sealed**: wax seal in a corner.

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

- [ ] **Round conditions (21)**: text only right now (`data/conditions.json`).
- [ ] **Resonance families (5)**: laurel, mercy, ferry, fate, abyss (`data/resonance.json`).
