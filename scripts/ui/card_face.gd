class_name CardFace
extends Control
## The face of a boon / Forge card of a family: one of 20 subtle background
## patterns (fixed per upgrade id) clipped inside a family border (Laurel,
## Mercy, Ferry, Fate, Abyss). Art baked by tools/bake_boon_cards.gd.
##
## The border is drawn at the card's width (k = card width / art width); its
## top and bottom bands (corners, emblems, medallions) keep their proportions
## and only the middle band (side rails) stretches to the card's height, so
## any card size keeps a crisp, undistorted frame.

const DIR := "res://assets/ui/boon_cards/"
const FAMILIES := ["laurel", "mercy", "ferry", "fate", "abyss"]
const PATTERNS := 20
# Fractions of the border art: bands kept whole, the pattern's inset inside
# the outer rails, and where content sits (inside the inner rails).
const TOP_BAND := 0.215      # of the art height
const BOTTOM_BAND := 0.215
const PATTERN_INSET := 0.085  # of the art width
const CONTENT_INSET := 0.13   # of the art width (left/right)

var family := ""
var pattern := 1
var _border: Texture2D
var _pattern: Texture2D

static func has_face(def: Dictionary) -> bool:
	return FAMILIES.has(String(def.get("family", "")))

## Pattern 1-20 for an upgrade id: stable, so a card always looks the same.
static func pattern_for(id: String) -> int:
	return int(abs(id.hash()) % PATTERNS) + 1

static func content_inset(width: float) -> float:
	return width * CONTENT_INSET

func setup(def: Dictionary) -> void:
	family = String(def.get("family", ""))
	pattern = pattern_for(String(def.get("id", "")))
	_border = UI.tex(DIR + "border_%s.png" % family)
	_pattern = UI.tex(DIR + "pattern_%02d.png" % pattern)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	show_behind_parent = true
	resized.connect(queue_redraw)

func _draw() -> void:
	if _border == null:
		return
	var bw := float(_border.get_width())
	var bh := float(_border.get_height())
	var k := size.x / bw
	# Pattern: covers the area inside the outer rails (cropped to keep its aspect).
	if _pattern != null:
		var inset := size.x * PATTERN_INSET
		var area := Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0)
		var ps := Vector2(_pattern.get_size())
		var scale := maxf(area.size.x / ps.x, area.size.y / ps.y)
		var src_size := area.size / scale
		var src := Rect2((ps - src_size) * 0.5, src_size)
		draw_texture_rect_region(_pattern, area, src)
	# Border: top band, stretched middle band, bottom band.
	var top := bh * TOP_BAND
	var bottom := bh * BOTTOM_BAND
	var top_h := top * k
	var bottom_h := bottom * k
	var mid_h := maxf(0.0, size.y - top_h - bottom_h)
	draw_texture_rect_region(_border, Rect2(0, 0, size.x, top_h), Rect2(0, 0, bw, top))
	draw_texture_rect_region(_border, Rect2(0, top_h, size.x, mid_h), Rect2(0, top, bw, bh - top - bottom))
	draw_texture_rect_region(_border, Rect2(0, top_h + mid_h, size.x, bottom_h), Rect2(0, bh - bottom, bw, bottom))
