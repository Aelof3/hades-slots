extends SceneTree
## Bakes the generated control icons in assets/icons/controls/ (1254 px pixel
## art): crops each to its opaque bounds (dropping the generator's faint halo)
## and downsizes it.
##  gothic-up-arrow.png        -> coach_arrow.png  (Coach, rotated toward the target)
##  gothic-lock.png            -> pool_out.png     (upgrade left out of the pool)
##  gothic-unlock-open35.png   -> pool_in.png      (upgrade in the pool)
##   godot --headless --path . -s tools/bake_control_icons.gd

const DIR := "res://assets/icons/controls/"
const JOBS := [["gothic-up-arrow.png", "coach_arrow.png", 96], ["gothic-lock.png", "pool_out.png", 72], ["gothic-unlock-open35.png", "pool_in.png", 72]]

func _init() -> void:
	for j: Array in JOBS:
		_bake(DIR + String(j[0]), DIR + String(j[1]), int(j[2]))
	quit()

func _bake(src: String, dst: String, height: int) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(src))
	img.convert(Image.FORMAT_RGBA8)
	# Opaque bounds (the generator leaves a faint halo, so threshold alpha).
	var lo := Vector2i(img.get_width(), img.get_height())
	var hi := Vector2i(-1, -1)
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	var r := Rect2i(lo, hi - lo + Vector2i.ONE)
	var cut := img.get_region(r)
	# Drop the halo outside the arrow.
	for y in cut.get_height():
		for x in cut.get_width():
			var c := cut.get_pixel(x, y)
			if c.a <= 0.5:
				cut.set_pixel(x, y, Color(0, 0, 0, 0))
			elif c.a < 1.0:
				c.a = 1.0
				cut.set_pixel(x, y, c)
	var w := int(round(float(r.size.x) * height / r.size.y))
	cut.resize(w, height, Image.INTERPOLATE_LANCZOS)
	cut.save_png(ProjectSettings.globalize_path(dst))
	print("%s %s -> %dx%d" % [dst.get_file(), r, w, height])
