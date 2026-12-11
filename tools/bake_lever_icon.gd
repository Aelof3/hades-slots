extends SceneTree
## Bakes assets/icons/extra/lever.png, the generic "handle" icon (tileset
## sidebar, achievements), from the default lever sprite: cropped to its
## opaque bounds and centred on a transparent square.
##   godot --headless --path . -s tools/bake_lever_icon.gd

func _init() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/scene/lever/lever_0.png"))
	img.convert(Image.FORMAT_RGBA8)
	var cut := img.get_region(img.get_used_rect())
	var side := maxi(cut.get_width(), cut.get_height()) + 4
	var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
	sq.fill(Color(0, 0, 0, 0))
	sq.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), Vector2i((side - cut.get_width()) / 2, (side - cut.get_height()) / 2))
	sq.save_png(ProjectSettings.globalize_path("res://assets/icons/extra/lever.png"))
	print("lever icon %dx%d" % [side, side])
	quit()
