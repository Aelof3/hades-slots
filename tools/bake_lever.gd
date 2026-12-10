extends SceneTree
## Bakes the animated lever:
##  1. assets/source/slot-machine-nolever.png: the cabinet with its painted
##     lever erased (MachineFrame draws the animated one instead).
##  2. assets/scene/lever/lever_<n>.png: the 6 frames of
##     assets/source/lever/lever-pull-forward.png (swings toward the viewer) (512px cells, 3x2), glow haze
##     removed, cropped to their common box and scaled so frame 0 lines up
##     with the painted lever. lever.json holds where the box sits in cabinet
##     source pixels ({x, y, w, h}).
## Run: godot --headless --path . -s tools/bake_lever.gd

const LEVER_SRC := Rect2i(84, 440, 122, 376)   # painted lever in slot-machine.png
const CELL := 512
const BAKE := 0.4                              # MachineFrame's max source->design scale

func _init() -> void:
	var cab := Image.load_from_file(ProjectSettings.globalize_path("res://assets/source/slot-machine.png"))
	cab.convert(Image.FORMAT_RGBA8)
	for y in range(LEVER_SRC.position.y, LEVER_SRC.end.y):
		for x in range(0, LEVER_SRC.end.x):
			cab.set_pixel(x, y, Color(0, 0, 0, 0))
	cab.save_png(ProjectSettings.globalize_path("res://assets/source/slot-machine-nolever.png"))
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://assets/source/lever/lever-pull-forward.png"))
	sheet.convert(Image.FORMAT_RGBA8)
	# Each cell's lever sits at a slightly different spot, so register every
	# frame on its mounting plate (the rightmost ~30px of opaque pixels).
	var cells: Array[Image] = []
	var anchors: Array[Vector2i] = []
	for i in 6:
		var cell := sheet.get_region(Rect2i((i % 3) * CELL, (i / 3) * CELL, CELL, CELL))
		for y in CELL:
			for x in CELL:
				if cell.get_pixel(x, y).a < 0.45:
					cell.set_pixel(x, y, Color(0, 0, 0, 0))
		var used := cell.get_used_rect()
		var plate := Rect2i()
		var first := true
		for y in range(used.position.y, used.end.y):
			for x in range(used.end.x - 30, used.end.x):
				if cell.get_pixel(x, y).a > 0.5:
					plate = Rect2i(x, y, 1, 1) if first else plate.expand(Vector2i(x, y))
					first = false
		anchors.append(Vector2i(plate.end.x, plate.get_center().y))
		cells.append(cell)
	# Common canvas: every frame placed so its anchor lands at the same point.
	var union := Rect2i()
	for i in 6:
		var u := cells[i].get_used_rect()
		var shifted := Rect2i(u.position - anchors[i] + anchors[0], u.size)
		union = shifted if i == 0 else union.merge(shifted)
	var frames: Array[Image] = []
	for i in 6:
		var img := Image.create(union.size.x, union.size.y, false, Image.FORMAT_RGBA8)
		var u := cells[i].get_used_rect()
		img.blit_rect(cells[i], u, u.position - anchors[i] + anchors[0] - union.position)
		frames.append(img)
	# Frame 0 matches the painted lever's height and top-left.
	var f0 := cells[0].get_used_rect()
	var k := float(LEVER_SRC.size.y - 4) / float(f0.size.y)
	var origin := Vector2(LEVER_SRC.position.x + 2, LEVER_SRC.position.y + 25) - Vector2(f0.position) * k
	var out := ProjectSettings.globalize_path("res://assets/scene/lever/")
	DirAccess.make_dir_recursive_absolute(out)
	for i in 6:
		var img := frames[i]
		img.resize(maxi(1, int(union.size.x * k * BAKE)), maxi(1, int(union.size.y * k * BAKE)), Image.INTERPOLATE_LANCZOS)
		img.save_png(out + "lever_%d.png" % i)
	var box := {"x": origin.x + union.position.x * k, "y": origin.y + union.position.y * k, "w": union.size.x * k, "h": union.size.y * k}
	var f := FileAccess.open(out + "lever.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(box))
	f.close()
	print("baked lever ", box)
	quit()
