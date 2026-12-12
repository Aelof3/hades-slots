extends SceneTree
## Bakes the boon/Forge card art at card size (the sources are 1122x1402):
##  assets/ui/boon_borders/<family>-thick.png -> assets/ui/boon_cards/border_<family>.png
##  assets/ui/boon_patterns/NN-*.png          -> assets/ui/boon_cards/pattern_NN.png
## Lanczos-downscaled to WIDTH so the frames stay crisp when CardFace draws
## them (linear filtering) on 200-300 px cards.
##   godot --headless --path . -s tools/bake_boon_cards.gd

const WIDTH := 360
const OUT := "res://assets/ui/boon_cards/"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for fam in ["laurel", "mercy", "ferry", "fate", "abyss"]:
		_bake("res://assets/ui/boon_borders/%s-thick.png" % fam, OUT + "border_%s.png" % fam, true)
	var dir := DirAccess.open("res://assets/ui/boon_patterns")
	var files: Array = []
	for f in dir.get_files():
		if f.ends_with(".png"):
			files.append(f)
	files.sort()
	for f: String in files:
		_bake("res://assets/ui/boon_patterns/" + f, OUT + "pattern_%s.png" % f.left(2))
	print("baked %d card textures" % (5 + files.size()))
	quit()

func _bake(src: String, dst: String, border: bool = false) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(src))
	img.convert(Image.FORMAT_RGBA8)
	if border:
		# The generator left a faint dark shadow around each frame (it showed
		# as a translucent black box around the cards): drop pixels that are
		# both faint and dark. The rails' own edges (bright or opaque) stay.
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0 and c.a < 0.7 and c.get_luminance() < 0.3:
					img.set_pixel(x, y, Color(0, 0, 0, 0))
	var h := int(round(float(img.get_height()) * WIDTH / img.get_width()))
	img.resize(WIDTH, h, Image.INTERPOLATE_LANCZOS)
	img.save_png(ProjectSettings.globalize_path(dst))
