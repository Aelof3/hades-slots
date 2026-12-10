extends SceneTree
## Cuts the generated art in output/imagegen/remaining-assets into the game's
## asset folders, using the measured rectangles in its asset-index.json and
## the game-id mapping in game-art-map.json:
##   tiles       -> assets/icons/tiles/<tile>.png
##   upgrades    -> assets/icons/upgrades/<upgrade>.png (tile purchases reuse the tile art)
##   resonances  -> assets/icons/families/<family>.png
##   conditions  -> assets/icons/conditions/<condition>.png
##   ui          -> assets/ui/endless/<name>.png
##   overlays    -> assets/ui/enchant/<name>.png (whole 512x512 cell, so overlays line up)
##   chapters    -> assets/chronicle/cards/<chapter>.png + assets/scene/backgrounds/<chapter>.png
##   other backgrounds -> assets/scene/backgrounds/<abyss_01|abyss_02|standard_*>.png
## Icons are trimmed to their content, padded square and scaled to ICON px.
##   godot --headless --path . -s tools/import_generated_assets.gd

const SRC := "res://output/imagegen/remaining-assets/"
const ICON := 256

var _sheets := {}   # sheet id -> {sprite id -> sprite dict}
var _images := {}   # sheet id -> Image

func _init() -> void:
	var index: Array = JSON.parse_string(FileAccess.get_file_as_string(SRC + "asset-index.json"))
	for sheet: Dictionary in index:
		var sprites := {}
		for sp: Dictionary in sheet.get("sprites", []):
			sprites[String(sp["id"])] = sp
		_sheets[String(sheet["id"])] = {"file": String(sheet["file"]), "sprites": sprites}
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SRC + "game-art-map.json"))
	var n := 0
	for tile: String in map["tiles"]:
		n += _icon(String(map["tiles"][tile]), "res://assets/icons/tiles/%s.png" % tile)
	for up: String in map["upgrades"]:
		var path := String(map["upgrades"][up])
		if path.contains("/tiles-new/"):
			continue   # tile purchases show the tile itself
		n += _icon(path, "res://assets/icons/upgrades/%s.png" % up)
	for fam: String in map["resonances"]:
		n += _icon(String(map["resonances"][fam]), "res://assets/icons/families/%s.png" % fam)
	for cid: String in map["conditions"]:
		n += _icon(String(map["conditions"][cid]), "res://assets/icons/conditions/%s.png" % cid)
	for ui: String in map["ui"]:
		# Trimmed and centred on one canvas per group so states swap in place.
		var canvas := Vector2i(312, 304) if ui.begins_with("special") else Vector2i(560, 304)
		n += _centered(String(map["ui"][ui]), "res://assets/ui/endless/%s.png" % ui, canvas, 0.25)
	for ov: String in map["overlays"]:
		# The same window of every 512 cell (the gilded frame's extent), so an
		# overlay drawn over a tile's rect lines up with the frame and seal.
		n += _overlay(String(map["overlays"][ov]), "res://assets/ui/enchant/%s.png" % ov)
	for ch: String in map["chapters"]:
		var c: Dictionary = map["chapters"][ch]
		n += _cell(String(c["card"]), "res://assets/chronicle/cards/%s.png" % ch, true, 1.0, 360)
		n += _copy(String(c["background"]), "res://assets/scene/backgrounds/%s.png" % ch)
	for extra in ["abyss_01", "abyss_02", "standard_styx", "standard_meadows", "standard_eclipse"]:
		n += _copy(SRC + "background-%s.png" % extra, "res://assets/scene/backgrounds/%s.png" % extra)
	print("imported %d assets" % n)
	quit()

## The sprite a map entry's .tres path names: atlas/<sheet>/<sprite>.tres.
func _sprite(tres: String) -> Array:
	var parts := tres.split("/")
	var sheet := parts[parts.size() - 2]
	var sid := parts[parts.size() - 1].get_basename()
	if not _sheets.has(sheet) or not (_sheets[sheet]["sprites"] as Dictionary).has(sid):
		push_error("missing sprite %s/%s" % [sheet, sid])
		return []
	if not _images.has(sheet):
		_images[sheet] = Image.load_from_file(ProjectSettings.globalize_path(SRC + String(_sheets[sheet]["file"])))
	return [_images[sheet], _sheets[sheet]["sprites"][sid]]

func _region(img: Image, r: Array) -> Image:
	return img.get_region(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))

## Content trimmed, centred on a transparent square, scaled to ICON.
func _icon(tres: String, out: String) -> int:
	var s := _sprite(tres)
	if s.is_empty():
		return 0
	var part := _region(s[0], s[1]["content_rect"])
	var side := maxi(part.get_width(), part.get_height()) + 8
	var sq := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	sq.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i((side - part.get_width()) / 2, (side - part.get_height()) / 2))
	if side > ICON:
		sq.resize(ICON, ICON, Image.INTERPOLATE_LANCZOS)
	return _save(sq, out)

## A whole cell (keeps shared alignment: switch states, overlay positions).
func _cell(tres: String, out: String, trim: bool, scale: float, max_w: int = 0) -> int:
	var s := _sprite(tres)
	if s.is_empty():
		return 0
	var part := _region(s[0], s[1]["content_rect" if trim else "atlas_region"])
	var w := int(part.get_width() * scale)
	if max_w > 0:
		w = mini(part.get_width(), max_w)
	var h := int(round(float(part.get_height()) * w / part.get_width()))
	if w != part.get_width():
		part.resize(w, h, Image.INTERPOLATE_LANCZOS)
	return _save(part, out)

func _centered(tres: String, out: String, canvas: Vector2i, scale: float) -> int:
	var s := _sprite(tres)
	if s.is_empty():
		return 0
	var part := _region(s[0], s[1]["content_rect"])
	var img := Image.create_empty(canvas.x, canvas.y, false, Image.FORMAT_RGBA8)
	img.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), (canvas - part.get_size()) / 2)
	img.resize(int(canvas.x * scale), int(canvas.y * scale), Image.INTERPOLATE_LANCZOS)
	return _save(img, out)

const OVERLAY_WINDOW := Rect2i(96, 64, 384, 384)

func _overlay(tres: String, out: String) -> int:
	var s := _sprite(tres)
	if s.is_empty():
		return 0
	var cell: Array = s[1]["atlas_region"]
	var r := Rect2i(OVERLAY_WINDOW.position + Vector2i(int(cell[0]), int(cell[1])), OVERLAY_WINDOW.size)
	var img: Image = (s[0] as Image).get_region(r)
	img.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	return _save(img, out)

func _copy(src: String, out: String) -> int:
	var img := Image.load_from_file(ProjectSettings.globalize_path(src))
	return _save(img, out) if img else 0

func _save(img: Image, out: String) -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	if img.save_png(ProjectSettings.globalize_path(out)) != OK:
		push_error("could not save " + out)
		return 0
	return 1
