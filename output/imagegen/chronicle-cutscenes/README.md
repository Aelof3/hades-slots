# Chronicle cutscene artwork

70 generated images, five per chapter, installed under `assets/chronicle/cutscenes/<chapter>/shot_<n>.png`. Exported at exactly 1920×1080 as opaque RGB PNG using Godot. Original generation paths and prompts are preserved in `manifest.json`.

Open `index.html` to review each chapter with its existing narration. No narration or gameplay data was changed. The existing cutscene loader resolves these filenames automatically after Godot imports the assets.

Two generation requests were adjusted to neutral imagery: the Mongol camp establishing shot depicts mounted travellers and yurts; the Black Death procession depicts fully clothed pilgrims praying without bodily punishment. Deluge shots 2 and 3 were regenerated to remove later-era architecture.
