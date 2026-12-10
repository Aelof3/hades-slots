extends SceneTree
## Crops the three afterlife scenes from the concept mockup (gameplay_design_1.png)
## and paints out the static souls baked into them (they are animated in-game
## instead). Output: assets/scene/portal_{elysium,asphodel,tartarus}.png

const SRC := "res://gameplay_design_1.png"
const CROPS := {
	"elysium": Rect2i(1368, 276, 224, 162),
	"asphodel": Rect2i(1356, 520, 258, 128),
	"tartarus": Rect2i(1290, 706, 346, 168),
}
# Global-coordinate boxes containing painted souls to remove.
const SOUL_BOXES := {
	"elysium": [Rect2i(1356, 384, 84, 60)],
	"tartarus": [Rect2i(1372, 718, 124, 144)],
}

func _init() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	img.convert(Image.FORMAT_RGBA8)
	for dest: String in SOUL_BOXES:
		for box: Rect2i in SOUL_BOXES[dest]:
			_inpaint(img, box)
	for dest: String in CROPS:
		img.get_region(CROPS[dest]).save_png(ProjectSettings.globalize_path("res://assets/scene/portal_%s.png" % dest))
	print("portals baked")
	quit()

static func _is_soul(c: Color) -> bool:
	return c.b > 0.42 and c.g > c.r + 0.04 and c.b > c.r + 0.08

## Replaces soul-coloured pixels inside `box` by interpolating between the
## nearest clean pixels on the same row (then a vertical smoothing pass).
func _inpaint(img: Image, box: Rect2i) -> void:
	var mask := {}
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if _is_soul(img.get_pixel(x, y)):
				# grow the mask by 2px to also catch the glow fringe
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						mask[Vector2i(x + dx, y + dy)] = true
	for y in range(box.position.y - 2, box.end.y + 2):
		var x := box.position.x - 2
		while x < box.end.x + 2:
			if not mask.has(Vector2i(x, y)):
				x += 1
				continue
			var x0 := x - 1
			var x1 := x
			while mask.has(Vector2i(x1, y)):
				x1 += 1
			var c0 := img.get_pixel(maxi(0, x0), y)
			var c1 := img.get_pixel(mini(img.get_width() - 1, x1), y)
			for xi in range(x, x1):
				var f := float(xi - x0) / float(x1 - x0)
				img.set_pixel(xi, y, c0.lerp(c1, f))
			x = x1
	# vertical smoothing over the repaired pixels to hide row streaks
	for i in 2:
		for p: Vector2i in mask:
			if p.y <= 0 or p.y >= img.get_height() - 1:
				continue
			var a := img.get_pixel(p.x, p.y - 1)
			var b := img.get_pixel(p.x, p.y + 1)
			var c := img.get_pixel(p.x, p.y)
			img.set_pixel(p.x, p.y, (a + b + c * 2.0) / 4.0)
