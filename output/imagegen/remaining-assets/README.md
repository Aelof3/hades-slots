# Remaining image assets

Generated on 2026-12-10 with the built-in `image_gen` tool for **Gambling Below Rock Bottom: Testing the Fates**.

Open [index.html](index.html) for the visual catalog. It displays transparency over a checkerboard and links each sprite to its Godot resource.

[game-art-map.json](game-art-map.json) maps the existing game IDs to the new resources, including all 115 upgrades, all 21 conditions, and all 14 chapter background/card pairs. It is a handoff mapping, not an active runtime configuration.

## Contents

| Category | Assets | Files |
| --- | ---: | --- |
| New slot tiles | 14 | `tiles-new.png` |
| New upgrade icons | 20 | `upgrades-new-20.png` |
| Older upgrade icons | 85 | `upgrades-legacy-1.png` through `upgrades-legacy-5-and-resonances.png` |
| Resonance families | 5 | Second row of `upgrades-legacy-5-and-resonances.png` |
| Round conditions | 21 | `conditions-21.png` |
| Endless switch states and slot pips | 6 | `ui-endless-and-pips.png` |
| Tile enchantment overlays | 6 | `enchantment-overlays.png` |
| Chronicle chapter illustrations | 14 | `chapter-cards-1.png`, `chapter-cards-2.png` |
| Chronicle backgrounds | 14 | Named `background-<chapter>.png` |
| Abyss backgrounds | 2 | `background-abyss_01.png`, `background-abyss_02.png` |
| Standard-run backgrounds | 3 | `background-standard_styx.png`, `background-standard_meadows.png`, `background-standard_eclipse.png` |

**Total: 190 visual assets in 31 PNG files, with 171 individual AtlasTexture resources.** The eight tile-purchase upgrades and two related boons reuse the new tile art.

## Using the artwork

- All 19 backgrounds are exactly **1672 × 941**, matching the existing background. They preserve a quiet central gameplay area and foreground stone stage.
- Sheets have alpha transparency. Sprite order is left to right, then top to bottom. Generated layouts are not perfectly uniform grids; use the measured rectangles in [asset-index.json](asset-index.json), rather than dividing every sheet into equal cells.
- `atlas/<sheet>/<id>.tres` provides individually named Godot `AtlasTexture` resources without changing any generated pixels. Icons have square padding. Overlays retain their common 512 × 512 coordinate space, including the seal's corner placement. Switches and pips retain consistent cell alignment.
- Open the project in Godot to import the new PNGs, then assign the `.tres` textures wherever needed. Use nearest-neighbour texture filtering for the pixel-art style.
- The existing gameplay scenes and JSON icon paths have **not** been switched to this new artwork. The checklist marks image generation complete, not runtime integration. The current icon loader may need to accept `.tres` paths, or these measured regions can be exported as individual PNGs using the project's slicing workflow.

## Validation and provenance

[inspection.json](inspection.json) records sizes, transparent-pixel fractions, slice regions, and content bounds. Godot decoded all 31 files successfully. Every measured vertical sprite boundary has zero pixels above the inspection alpha threshold; the sheets were also visually reviewed for content and order.

[manifest.json](manifest.json) preserves the generation prompts, selected source paths, and revision notes. Historical scenes are stylized underworld interpretations, composed to fit this game's existing environment.

`inspect_assets.gd` reads pixels and writes inspection metadata. `package_assets.py` writes the catalog, index, and atlas resources. Neither modifies PNG pixels.

Audio and music checklist items remain outstanding; this delivery covers images only.
