extends SceneTree
## Splits assets/source/hades.png into rig parts for HadesRig:
##  hades_body.png  - figure with hands and crown removed
##  hades_hand_l/r  - each hand with a feathered sleeve cuff (pivots at the cuff)
##  hades_head.png  - crown and face, feathered into the hood
## Rects are in source pixels and mirrored in scripts/visual/hades_rig.gd.

const LH := Rect2i(0, 360, 320, 190)
const RH := Rect2i(1216, 360, 320, 190)
const LH_CUT := 236     # body pixels left of this x are removed (hand)
const RH_CUT := 1300    # body pixels right of this x are removed
const HEAD := Rect2i(630, 0, 280, 280)
const CROWN_CUT_Y := 150  # body pixels above this (within HEAD x) are removed

func _init() -> void:
	var src := Image.load_from_file(ProjectSettings.globalize_path("res://assets/source/hades.png"))
	src.convert(Image.FORMAT_RGBA8)
	var out := ProjectSettings.globalize_path("res://assets/scene/")
	# Hands: copy region, feather the sleeve end so it blends while rotating.
	var lh := src.get_region(LH)
	_feather_x(lh, LH_CUT - LH.position.x + 4, LH.size.x - 6, true)
	lh.save_png(out + "hades_hand_l.png")
	var rh := src.get_region(RH)
	_feather_x(rh, RH_CUT - RH.position.x - 4, 6, false)
	rh.save_png(out + "hades_hand_r.png")
	var head := src.get_region(HEAD)
	for y in head.get_height():
		for x in head.get_width():
			var c := head.get_pixel(x, y)
			var a := 1.0
			if y > 205:
				a *= clampf(1.0 - float(y - 205) / 70.0, 0.0, 1.0)
			if y > 140:
				var edge := minf(x, head.get_width() - 1 - x)
				a *= clampf(float(edge) / 40.0, 0.0, 1.0)
			c.a *= a
			head.set_pixel(x, y, c)
	head.save_png(out + "hades_head.png")
	# Body: erase the hands beyond the cuff and the crown above the hood.
	var body := src.duplicate() as Image
	for y in range(LH.position.y, LH.end.y):
		for x in range(0, LH_CUT):
			body.set_pixel(x, y, Color(0, 0, 0, 0))
		for x in range(RH_CUT, src.get_width()):
			body.set_pixel(x, y, Color(0, 0, 0, 0))
	for y in range(0, CROWN_CUT_Y):
		for x in range(HEAD.position.x, HEAD.end.x):
			body.set_pixel(x, y, Color(0, 0, 0, 0))
	body.save_png(out + "hades_body.png")
	print("hades rig baked")
	quit()

## Alpha ramp along x: full at `solid_to`, zero at `zero_at`.
func _feather_x(img: Image, solid_to: int, zero_at: int, left_hand: bool) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var f := 1.0
			if left_hand and x > solid_to:
				f = clampf(1.0 - float(x - solid_to) / float(zero_at - solid_to), 0.0, 1.0)
			elif not left_hand and x < solid_to:
				f = clampf(float(x - zero_at) / float(solid_to - zero_at), 0.0, 1.0)
			var c := img.get_pixel(x, y)
			c.a *= f
			img.set_pixel(x, y, c)
