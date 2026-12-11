# Abyss artwork

38 transparent PNGs generated and connected from section 11 of ASSETS_TODO.md.

- 10 relic icons: `assets/icons/upgrades/abyss_*.png` (256×256).
- 3 reel symbols: `assets/icons/tiles/{obsidian,abyss_eye,void_crystal}.png` (384×384).
- 6 vow seals: `assets/icons/vows/vow_*.png` (128×128).
- 15 Treasury previews: `assets/icons/cosmetics/*.png` (128×128).
- 3 Hades crown overlays: `assets/scene/crowns/crown_*.png` (280×280, matching the head canvas).
- 1 currency icon: `assets/icons/currency/abyss_shard.png` (64×64).

[Full labeled gallery](index.html) · [Overview](overview.png) · [Crowns on Hades](crown-fit-preview.png) · [Export paths](exports.json) · [Prompts and provenance](manifest.json)

Generated using the built-in image_gen tool. Selected full-resolution originals are in `originals/`. Crown previews derive from the corresponding overlay artwork. Godot crops transparent margins, removes faint fringe, scales with nearest-neighbor filtering, adds consistent padding, and positions the crowns on the existing head canvas.

Rebuild exports:

```sh
godot --headless --path . --log-file /tmp/abyss-art.log --script tools/import_abyss_art.gd
```

Relics and tiles reference the new art through their data files. The Descent modal displays vow seals; Treasury cards display cosmetic previews. Shards appear in the Treasury, Descent and run-end screens. Equipped crowns are children of the animated head and follow its movement.

Audio and music remain outstanding; no audio generation tool was available.

Validation: all 38 exported textures load with alpha and the expected dimensions; all changed scripts instantiate; each of the three crown overlays attaches to the animated head. Godot import completed without script errors.
