extends SceneTree
## Measures sprite regions in the generated sheets by alpha projection and writes
## tightly cropped icons so neighbouring symbols can never bleed into each other.

func _init() -> void:
	var base := ProjectSettings.globalize_path("res://")
	_split_sheet(base + "assets/source/slot-tiles.png", base + "assets/icons/tiles/",
		["elysium", "asphodel", "tartarus", "wild", "void", "obol"])
	_split_sheet(base + "assets/source/slot-tiles-extra-20.png", base + "assets/icons/extra/",
		["skull", "hourglass", "scythe", "bident", "raven", "serpent", "cerberus", "pomegranate", "key", "chain",
		"lantern", "chalice", "urn", "tombstone", "coffin", "bat", "rose", "grimoire", "soulgem", "eclipse"])
	for f in ["hades.png", "slot-machine.png", "background.png"]:
		var img := Image.load_from_file(base + "assets/source/" + f)
		print(f, " size=", img.get_size(), " format=", img.get_format(), " corner_alpha=", img.get_pixel(5, 5).a, " center=", img.get_pixel(img.get_width() / 2, img.get_height() / 2))
	_machine_windows(base + "assets/source/slot-machine.png")
	quit()

func _runs(proj: Array, thresh: int, min_gap: int) -> Array:
	var runs: Array = []
	var start := -1
	var gap := 0
	for i in proj.size():
		if proj[i] > thresh:
			if start < 0:
				start = i
			gap = 0
		elif start >= 0:
			gap += 1
			if gap >= min_gap:
				runs.append(Vector2i(start, i - gap))
				start = -1
				gap = 0
	if start >= 0:
		runs.append(Vector2i(start, proj.size() - 1))
	return runs

func _split_sheet(path: String, out_dir: String, names: Array) -> void:
	var img := Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var rows: Array = []
	rows.resize(h)
	rows.fill(0)
	for y in h:
		var c := 0
		for x in w:
			if img.get_pixel(x, y).a > 0.25:
				c += 1
		rows[y] = c
	var row_runs := _runs(rows, 2, 12)
	print(path.get_file(), " rows: ", row_runs)
	var idx := 0
	for rr in row_runs:
		var cols: Array = []
		cols.resize(w)
		cols.fill(0)
		for x in w:
			var c := 0
			for y in range(rr.x, rr.y + 1):
				if img.get_pixel(x, y).a > 0.25:
					c += 1
			cols[x] = c
		var col_runs := _runs(cols, 1, 4)
		print("  cols: ", col_runs)
		for cr in col_runs:
			# tighten vertical bounds inside this column band
			var top: int = rr.y
			var bottom: int = rr.x
			for y in range(rr.x, rr.y + 1):
				for x in range(cr.x, cr.y + 1):
					if img.get_pixel(x, y).a > 0.25:
						top = mini(top, y)
						bottom = maxi(bottom, y)
						break
			var rect := Rect2i(cr.x, top, cr.y - cr.x + 1, bottom - top + 1)
			var side := maxi(rect.size.x, rect.size.y) + 8
			var square := Image.create(side, side, false, Image.FORMAT_RGBA8)
			square.fill(Color(0, 0, 0, 0))
			var region := img.get_region(rect)
			square.blit_rect(region, Rect2i(Vector2i.ZERO, rect.size), Vector2i((side - rect.size.x) / 2, (side - rect.size.y) / 2))
			var name: String = names[idx] if idx < names.size() else "extra_%d" % idx
			square.save_png(out_dir + name + ".png")
			print("    ", name, " rect=", rect, " -> ", side, "px")
			idx += 1

func _machine_windows(path: String) -> void:
	var img := Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	var y := 700
	var s := ""
	var prev := -1
	for x in img.get_width():
		var a := 1 if img.get_pixel(x, y).a > 0.5 else 0
		if a != prev:
			s += " %d:%d" % [x, a]
			prev = a
	print("machine row y=700 alpha transitions:", s)
	var x2 := 620
	s = ""
	prev = -1
	for yy in img.get_height():
		var a := 1 if img.get_pixel(x2, yy).a > 0.5 else 0
		if a != prev:
			s += " %d:%d" % [yy, a]
			prev = a
	print("machine col x=620 alpha transitions:", s)
