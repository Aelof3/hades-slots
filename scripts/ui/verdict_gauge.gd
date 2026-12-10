class_name VerdictGauge
extends Control
## One half of the Verdict (Souls or Mult): a gothic lancet-arch reliquary
## with ghost-fire burning inside it. The fire grows with the value (`level`,
## 0..1) and flares whenever the value changes (`kindle`). The number sits in
## `value` (a Label the gameplay screen writes to and pops).

var color := Color.WHITE
var caption := ""
var icon: Texture2D
var level := 0.0          # 0..1, how big the value is
var value: Label
var frame: Texture2D      # sheet arch (hud/souls_counter, hud/multiplier_counter)

var _heat := 0.0
var _clock := 0.0
var _shown_level := 0.0

func setup(p_caption: String, p_color: Color, p_icon: Texture2D, p_frame: Texture2D = null) -> VerdictGauge:
	caption = p_caption
	color = p_color
	icon = p_icon
	frame = p_frame
	custom_minimum_size = Vector2(100, 121) if frame != null else Vector2(104, 92)
	mouse_filter = Control.MOUSE_FILTER_PASS
	value = UI.number("0", 30 if frame != null else 26, Color.WHITE, 7)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.add_theme_constant_override("outline_size", 7)
	value.add_theme_color_override("font_outline_color", Color(0.03, 0.0, 0.06, 0.95))
	value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	value.offset_top = 50 if frame != null else 26
	value.offset_bottom = -26 if frame != null else -20
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(value)
	return self

## A flare of fire (the value just changed).
func kindle(amount: float = 1.0) -> void:
	_heat = minf(1.6, _heat + amount)

func _process(delta: float) -> void:
	var calm := bool(Persist.settings.get("reduced_motion", false))
	_clock += delta * (0.4 if calm else 1.0)
	_heat = maxf(0.0, _heat - delta * 1.4)
	_shown_level = lerpf(_shown_level, level, minf(1.0, delta * 4.0))
	queue_redraw()

## The arch outline: straight sides, pointed (lancet) top, flat base.
func _shape(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var spring := r.position.y + r.size.x * 0.42   # where the arch starts
	pts.append(Vector2(r.position.x, r.end.y))
	pts.append(Vector2(r.position.x, spring))
	var apex := Vector2(r.get_center().x, r.position.y)
	var n := 10
	for i in range(1, n):
		var t := float(i) / n
		var a := Vector2(r.position.x, spring)
		var ctrl := Vector2(r.position.x, r.position.y + r.size.x * 0.08)
		pts.append(a.lerp(ctrl, t).lerp(ctrl.lerp(apex, t), t))
	pts.append(apex)
	for i in range(1, n):
		var t := float(i) / n
		var ctrl := Vector2(r.end.x, r.position.y + r.size.x * 0.08)
		var b := Vector2(r.end.x, spring)
		pts.append(apex.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t))
	pts.append(Vector2(r.end.x, spring))
	pts.append(Vector2(r.end.x, r.end.y))
	return pts

func _draw() -> void:
	if frame != null:
		_draw_framed()
		return
	var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	var lv := clampf(_shown_level, 0.0, 1.0)
	var heat := _heat
	var outer := _shape(r)
	# Outer aura (brighter when hot).
	SoulArt.glow(self, r.get_center(), r.size.x * (0.75 + 0.25 * heat), Color(color, 0.12 + 0.18 * heat + 0.12 * lv))
	# Body: a dark well tinted with the colour.
	var fill := PackedColorArray()
	for p in outer:
		var f := (p.y - r.position.y) / r.size.y
		fill.append(Color(color.darkened(0.82).lerp(color.darkened(0.6), f), 0.96))
	draw_polygon(outer, fill)
	# Ghost-fire tongues rising from the base, inside the arch.
	var tongues := 7
	var base_y := r.end.y - 2.0
	var max_h := r.size.y * (0.28 + 0.5 * lv + 0.3 * heat)
	for k in tongues:
		var f := (float(k) + 0.5) / tongues
		var x := r.position.x + 6.0 + f * (r.size.x - 12.0)
		var edge := sin(PI * f)
		var flick := 0.65 + 0.35 * sin(_clock * (5.0 + k * 0.7) + k * 1.9)
		var h := max_h * (0.45 + 0.55 * edge) * flick
		var w := (r.size.x / tongues) * (0.9 + 0.3 * lv)
		var sway := sin(_clock * 3.0 + k) * 3.0
		var tip := Vector2(x + sway, base_y - h)
		var poly := PackedVector2Array([Vector2(x - w * 0.6, base_y), Vector2(x - w * 0.45, base_y - h * 0.45),
			tip, Vector2(x + w * 0.45, base_y - h * 0.45), Vector2(x + w * 0.6, base_y)])
		var cols := PackedColorArray([Color(color, 0.5), Color(color.lightened(0.2), 0.32), Color(color.lightened(0.5), 0.0),
			Color(color.lightened(0.2), 0.32), Color(color, 0.5)])
		draw_polygon(poly, cols)
	# Embers drifting upwards.
	for k in 6 + int(lv * 8.0):
		var h1 := fmod(float(k) * 0.618 + 0.13, 1.0)
		var life := fmod(_clock * (0.35 + h1 * 0.4) + h1, 1.0)
		var p := Vector2(r.position.x + 8.0 + h1 * (r.size.x - 16.0) + sin(_clock * 2.0 + k) * 4.0, base_y - life * r.size.y * 0.8)
		var a := sin(PI * life) * (0.4 + 0.5 * lv + 0.4 * heat)
		draw_circle(p, 1.3, Color(color.lightened(0.6), minf(1.0, a)))
	# Rims: an inner hairline and a bright outer line.
	var closed := outer.duplicate()
	closed.append(outer[0])
	draw_polyline(closed, Color(color.lightened(0.15 + 0.3 * heat), 0.95), 2.0, true)
	var inner := _shape(r.grow(-4))
	inner.append(inner[0])
	draw_polyline(inner, Color(color, 0.3), 1.0, true)
	# Icon in the arch peak, caption plaque at the base.
	if icon != null:
		var isz := 20.0
		var ip := Vector2(r.get_center().x - isz * 0.5, r.position.y + 9)
		SoulArt.glow(self, ip + Vector2(isz, isz) * 0.5, 16.0, Color(color, 0.35 + 0.3 * heat))
		draw_texture_rect(icon, Rect2(ip, Vector2(isz, isz)), false)
	var font := get_theme_default_font()
	var fs := 11
	var tw := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var cy := r.end.y - 6.0
	draw_rect(Rect2(r.get_center().x - tw * 0.5 - 7, cy - 11, tw + 14, 14), Color(0.03, 0.0, 0.06, 0.75))
	draw_string(font, Vector2(r.get_center().x - tw * 0.5, cy), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color.lightened(0.35))

## The sheet's arch frame, with ghost-fire burning in its window and the
## caption on its base plaque.
func _draw_framed() -> void:
	var lv := clampf(_shown_level, 0.0, 1.0)
	var heat := _heat
	SoulArt.glow(self, size * 0.5, size.x * (0.6 + 0.2 * heat), Color(color, 0.1 + 0.18 * heat + 0.12 * lv))
	draw_texture_rect(frame, Rect2(Vector2.ZERO, size), false)
	# The window inside the arch (fractions of the frame).
	var win := Rect2(size.x * 0.2, size.y * 0.3, size.x * 0.6, size.y * 0.47)
	var base_y := win.end.y
	var tongues := 6
	var max_h := win.size.y * (0.25 + 0.5 * lv + 0.35 * heat)
	for k in tongues:
		var f := (float(k) + 0.5) / tongues
		var x := win.position.x + f * win.size.x
		var edge := sin(PI * f)
		var flick := 0.65 + 0.35 * sin(_clock * (5.0 + k * 0.7) + k * 1.9)
		var h := minf(max_h * (0.45 + 0.55 * edge) * flick, win.size.y * 1.05)
		var w := (win.size.x / tongues) * (1.0 + 0.3 * lv)
		var tip := Vector2(x + sin(_clock * 3.0 + k) * 2.5, base_y - h)
		var poly := PackedVector2Array([Vector2(x - w * 0.6, base_y), Vector2(x - w * 0.45, base_y - h * 0.45),
			tip, Vector2(x + w * 0.45, base_y - h * 0.45), Vector2(x + w * 0.6, base_y)])
		var cols := PackedColorArray([Color(color, 0.45), Color(color.lightened(0.2), 0.3), Color(color.lightened(0.5), 0.0),
			Color(color.lightened(0.2), 0.3), Color(color, 0.45)])
		draw_polygon(poly, cols)
	for k in 5 + int(lv * 7.0):
		var h1 := fmod(float(k) * 0.618 + 0.13, 1.0)
		var life := fmod(_clock * (0.35 + h1 * 0.4) + h1, 1.0)
		var p := Vector2(win.position.x + 4.0 + h1 * (win.size.x - 8.0) + sin(_clock * 2.0 + k) * 3.0, base_y - life * win.size.y)
		draw_circle(p, 1.2, Color(color.lightened(0.6), minf(1.0, sin(PI * life) * (0.4 + 0.5 * lv + 0.4 * heat))))
	var font := UI.title_font()
	var fs := 12
	var cy := size.y * 0.885
	draw_string_outline(font, Vector2(0, cy + 1), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 4, Color(0.03, 0.0, 0.06, 0.9))
	draw_string(font, Vector2(0, cy + 1), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color("#e8dcff"))
