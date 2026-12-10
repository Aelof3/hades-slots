extends SceneTree
## Slices assets/source/screens/cursor-sheet.png (4x2 grid: normal, hover,
## pressed, text caret / pointing hand, grab, targeting, unavailable) into
## assets/ui/cursors/<name>.png scaled to cursor size, and writes each
## hotspot to cursors.json. Run: godot --headless --path . -s tools/slice_cursors.gd

const NAMES := ["normal", "hover", "pressed", "caret", "point", "grab", "target", "unavailable"]
const HEIGHT := {"normal": 40, "hover": 40, "pressed": 40, "caret": 34, "point": 44, "grab": 42, "target": 40, "unavailable": 34}
## How to find the hotspot: "tip" = top-left-most opaque pixel (arrows),
## "top" = topmost opaque pixel (pointing finger), "center".
const HOT := {"normal": "tip", "hover": "tip", "pressed": "tip", "caret": "center", "point": "top", "grab": "center", "target": "center", "unavailable": "center"}

func _init() -> void:
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://assets/source/screens/cursor-sheet.png"))
	sheet.convert(Image.FORMAT_RGBA8)
	var out := ProjectSettings.globalize_path("res://assets/ui/cursors/")
	DirAccess.make_dir_recursive_absolute(out)
	var cw := sheet.get_width() / 4
	var ch := sheet.get_height() / 2
	var hot := {}
	for i in NAMES.size():
		var name: String = NAMES[i]
		var cell := sheet.get_region(Rect2i((i % 4) * cw, (i / 4) * ch, cw, ch))
		# Drop faint haze so the crop is tight.
		for y in ch:
			for x in cw:
				if cell.get_pixel(x, y).a < 0.3:
					cell.set_pixel(x, y, Color(0, 0, 0, 0))
		var used := cell.get_used_rect()
		var img := cell.get_region(used)
		var h: int = HEIGHT[name]
		var k := float(h) / img.get_height()
		img.resize(maxi(1, int(round(img.get_width() * k))), h, Image.INTERPOLATE_LANCZOS)
		img.save_png(out + name + ".png")
		hot[name] = _hotspot(img, String(HOT[name]))
	var f := FileAccess.open(out + "cursors.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(hot))
	f.close()
	print("sliced cursors ", hot)
	quit()

func _hotspot(img: Image, mode: String) -> Array:
	var w := img.get_width()
	var h := img.get_height()
	match mode:
		"center":
			return [w / 2, h / 2]
		"top":
			for y in h:
				for x in w:
					if img.get_pixel(x, y).a > 0.5:
						return [x + 1, y + 1]
		_:
			var best := Vector2i(0, 0)
			var score := 1 << 30
			for y in h:
				for x in w:
					if img.get_pixel(x, y).a > 0.5 and x + y < score:
						score = x + y
						best = Vector2i(x, y)
			return [best.x + 1, best.y + 1]
	return [0, 0]
