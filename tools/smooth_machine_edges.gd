extends SceneTree
## Smooths the stair-stepped silhouettes of the machine cabinet art. The
## paintings are smooth but their outlines are blocky (~8-10 px steps), which
## reads as pixelated once the cabinet is drawn at ~0.4x.
##
## For each cabinet (the default slot-machine-nolever.png and every skin in
## assets/source/machines/): the alpha mask is blurred at the block scale
## (downscale by BLOCK, Lanczos, then back up, cubic) and re-thresholded with
## a narrow anti-aliased band, so steps become smooth curves and diagonals.
## Pixels the new outline gains take the colour of their nearest painted
## neighbour; the interior is untouched. Originals are kept in
## assets/source/machines_raw/ (.gdignore) and are always the input, so the
## tool can be re-run safely (re-run it after tools/align_generated_skins.gd).
##   godot --headless --path . -s tools/smooth_machine_edges.gd

const BLOCK := 12
const EDGE_LO := 0.40
const EDGE_HI := 0.60
const RAW := "res://assets/source/machines_raw/"

func _init() -> void:
	var raw_dir := ProjectSettings.globalize_path(RAW)
	DirAccess.make_dir_recursive_absolute(raw_dir)
	if not FileAccess.file_exists(raw_dir + ".gdignore"):
		FileAccess.open(raw_dir + ".gdignore", FileAccess.WRITE).close()
	var jobs: Array = [["res://assets/source/slot-machine-nolever.png", "default.png"]]
	for f in DirAccess.open("res://assets/source/machines").get_files():
		if f.ends_with(".png"):
			jobs.append(["res://assets/source/machines/" + f, f])
	for j: Array in jobs:
		var dst := ProjectSettings.globalize_path(String(j[0]))
		var keep := raw_dir + String(j[1])
		if not FileAccess.file_exists(keep):
			DirAccess.copy_absolute(dst, keep)
		var img := Image.load_from_file(keep)
		img.convert(Image.FORMAT_RGBA8)
		_smooth(img).save_png(dst)
		print("smoothed ", String(j[1]))
	quit()

func _smooth(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	# Binary mask, then a blurred copy at the block scale.
	var mask := Image.create(w, h, false, Image.FORMAT_L8)
	for y in h:
		for x in w:
			mask.set_pixel(x, y, Color(1, 1, 1) if img.get_pixel(x, y).a > 0.5 else Color(0, 0, 0))
	var soft := mask.duplicate() as Image
	soft.resize(maxi(1, w / BLOCK), maxi(1, h / BLOCK), Image.INTERPOLATE_LANCZOS)
	soft.resize(w, h, Image.INTERPOLATE_CUBIC)
	var out := img.duplicate() as Image
	var grow: Array[Vector2i] = []
	for y in h:
		for x in w:
			var v := soft.get_pixel(x, y).r
			var a := clampf((v - EDGE_LO) / (EDGE_HI - EDGE_LO), 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			var c := img.get_pixel(x, y)
			if c.a <= 0.5 and a > 0.0:
				grow.append(Vector2i(x, y))
				out.set_pixel(x, y, Color(0, 0, 0, 0))
			# Inside: keep the painting's own alpha where it is already soft.
			out.set_pixel(x, y, Color(c.r, c.g, c.b, minf(a, c.a) if c.a > 0.5 else 0.0))
			if c.a <= 0.5 and a > 0.0:
				out.set_pixel(x, y, Color(0, 0, 0, a))   # colour filled below
	# Colour for gained pixels: spread from painted neighbours, ring by ring.
	var known := {}
	var pending := grow.duplicate()
	for pass_i in BLOCK * 2:
		if pending.is_empty():
			break
		var next: Array[Vector2i] = []
		var fills := {}
		for p: Vector2i in pending:
			var acc := Color(0, 0, 0, 0)
			var n := 0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q := p + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
					continue
				var src: Color
				if known.has(q):
					src = known[q]
				elif img.get_pixel(q.x, q.y).a > 0.5:
					src = img.get_pixel(q.x, q.y)
				else:
					continue
				acc += Color(src.r, src.g, src.b, 1.0)
				n += 1
			if n > 0:
				fills[p] = Color(acc.r / n, acc.g / n, acc.b / n, 1.0)
			else:
				next.append(p)
		for p: Vector2i in fills:
			known[p] = fills[p]
			var c2: Color = fills[p]
			out.set_pixel(p.x, p.y, Color(c2.r, c2.g, c2.b, out.get_pixel(p.x, p.y).a))
		pending = next
	return out
