# Machine and handle artwork — 2026-12-11

Generated with the built-in image generation tool. Full prompts and source provenance are in [manifest.json](manifest.json); untouched generations are in `originals/`.

- 17 transparent cabinet skins: `assets/source/machines/<machine-id>.png`, 1254×1254.
- 17 selection portraits: `assets/ui/screens/setup/<machine-id>_engine.png`, 194×203.
- 10 transparent handle icons: `assets/icons/handles/<handle-id>.png`, 256×256.
- 9 registered pull sheets: `assets/source/lever/<handle-id>-pull-forward.png`, 1536×1024, six 512×512 cells, left to right then top to bottom.
- 54 baked animation frames: `assets/scene/lever/<handle-id>/lever_0.png` through `lever_5.png`, with the original `lever.json` placement. Bone retains the existing animation.

Portraits and icons are connected through `data/machines.json` and `data/handles.json`. `MachineFrame` selects the cabinet and animation for the active run, falling back to the existing art when no variant exists. The four previously completed machines retain their current cabinet.

## Alignment

Rebuild with:

```sh
godot --headless --path . --log-file /tmp/hades-art.log --script tools/align_generated_skins.gd
```

The user authorized Godot post-processing. Each cabinet uses the original alpha channel exactly, retaining silhouette, window openings and pillar widths. The runtime's stretchable beam sample is horizontally uniform. Generated surface details can differ within the fixed mask.

Lever poses fit the corresponding default pose's bounds, use the original mounting-plate pixels, and bake through the original registration offsets and common frame bounds. This preserves runtime placement; the new handle silhouettes differ intentionally.

[Machine preview](machine-overview.png) · [Validation results](validation.json)

Audio and music remain unchecked: no audio-generation tool was available in this session.
