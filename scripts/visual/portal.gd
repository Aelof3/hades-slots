class_name Portal
extends Control
## One destination gate. The painted afterlife (cropped from the concept art,
## assets/scene/portal_*.png) is clipped into a pointed gothic arch inside a
## stone frame, then brought to life with a per-destination effects layer:
##  Elysium  - god-rays from the temple, rising golden motes, drifting blossom,
##             shimmering waterfall; arriving souls ascend toward the temple.
##  Asphodel - rolling mist banks, twinkling lilies, pale wandering wisps;
##             arriving souls drift and dissolve into the mist.
##  Tartarus - pulsing lava glow, rising embers and smoke; arriving souls
##             plunge into the chasm.
## The destination icon in the header keeps destinations distinct by shape.

var dest := "elysium"
var count := 0
var target := 0
var pulse := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _tex: Texture2D
var _banner: StyleBoxTexture
var _plaque: StyleBoxTexture
var _count_label: Label
var _name_label: Label
var _arch := PackedVector2Array()
var _uvs := PackedVector2Array()
var _scene := Rect2()
var _origin := Vector2.ZERO
var _scale := 1.0
var _fx: Array = []        # ambient particles
var _arrivals: Array = []  # souls that just came through the chute

const FOCUS := {"elysium": Vector2(0.55, 0.3), "asphodel": Vector2(0.5, 0.55), "tartarus": Vector2(0.5, 0.6)}
const ACCENT := {"elysium": Color("#f4c95d"), "asphodel": Color("#c9a8ff"), "tartarus": Color("#ff5a3c")}
const STONE := Color("#3b2a5c")
const STONE_HI := Color("#7d5fb4")
const STONE_LO := Color("#140b24")

var _frame_layer: Control
var _frame_pulse := -1.0

func setup(p_dest: String) -> void:
	dest = p_dest
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = false
	tooltip_text = {
		"elysium": "Elysium: the only destination that counts toward the salvation target.",
		"asphodel": "Asphodel Meadows: neutral. Some effects can lift souls from here.",
		"tartarus": "Tartarus: the abyss. Redirect effects can intercept souls bound here.",
	}[dest]
	_rng.seed = dest.hash()
	_tex = UI.tex("res://assets/scene/portal_%s.png" % dest)
	_banner = UI.sbox("hud/%s_nameplate" % dest)
	_plaque = UI.skin("field")
	# The stone frame and nameplate are static: drawn on their own layer
	# (above the scene, under the labels) and redrawn only while pulsing.
	_frame_layer = Control.new()
	_frame_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_layer.draw.connect(func() -> void:
		var fl := pulse if not bool(Persist.settings.get("reduced_flashes", false)) else pulse * 0.3
		_draw_frame(_frame_layer, ACCENT[dest], fl)
		_frame_layer.draw_style_box(_banner, Rect2(Vector2(2, 0), Vector2(size.x - 4, 36))))
	add_child(_frame_layer)
	# The nameplate carries the destination emblems at both ends.
	_name_label = UI.label(dest.to_upper(), 15, UI.DEST_COLORS[dest], true)
	# The nameplate has a fixed height: the name grows only a little.
	_name_label.add_theme_font_size_override("font_size", UI.fs_cap(15, 1.15))
	_name_label.clip_text = true
	_name_label.add_theme_color_override("font_outline_color", Color("#0a0614"))
	_name_label.add_theme_constant_override("outline_size", 5)
	add_child(_name_label)
	_count_label = UI.number("0", 16, Color.WHITE, 6)
	_count_label.add_theme_font_size_override("font_size", UI.fs_cap(16, 1.15))
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_count_label.add_theme_constant_override("outline_size", 6)
	add_child(_count_label)
	resized.connect(_layout)
	_layout()
	var n: int = {"elysium": 34, "asphodel": 30, "tartarus": 40}[dest]
	for i in n:
		_fx.append(_new_fx(true))

func _layout() -> void:
	_scene = Rect2(Vector2(16, 40), size - Vector2(32, 44))
	# Name and count between the nameplate's end emblems.
	var inner := size.x * 0.17
	_count_label.position = Vector2(size.x - inner - 96, 7)
	_count_label.size = Vector2(96, 24)
	_name_label.position = Vector2(inner, 7)
	_name_label.size = Vector2(size.x - inner * 2 - 66, 24)
	if caption == "-":
		_name_label.size.x = size.x - inner * 2
	UI.fit_width(_name_label, _name_label.size.x)
	_arch = _arch_points(_scene)
	if _frame_layer != null:
		_frame_layer.queue_redraw()
	if _tex == null:
		return
	var ts := Vector2(_tex.get_size())
	_scale = maxf(_scene.size.x / ts.x, _scene.size.y / ts.y)
	_origin = (ts - _scene.size / _scale) * (FOCUS[dest] as Vector2)
	_rebuild_uvs(Vector2.ZERO)

func _rebuild_uvs(drift: Vector2) -> void:
	var ts := Vector2(_tex.get_size())
	var vis := _scene.size / _scale
	var o := (_origin + drift).clamp(Vector2.ZERO, ts - vis)
	_uvs.resize(_arch.size())
	for i in _arch.size():
		_uvs[i] = (o + (_arch[i] - _scene.position) / _scale) / ts

## Texture-space (0..1) point -> local screen point, ignoring drift.
func _tp(uv: Vector2) -> Vector2:
	return _scene.position + (uv * Vector2(_tex.get_size()) - _origin) * _scale

## While held (souls in flight), the counter shows `shown`, which ticks up as
## each soul lands (feed) and snaps to the true count on release.
var shown := 0
var _held := false

func set_count(c: int, tgt: int = 0) -> void:
	count = c
	target = tgt
	if not _held:
		shown = c
	_show_count()

## Reuses the gate as a framed card (the Threads of Fate screen): its own
## title and right-hand text on the nameplate instead of the soul count.
var caption := ""

## right = "" shows only the title, centred across the nameplate.
func set_title(title: String, right: String = "") -> void:
	_name_label.text = title.to_upper()
	caption = right if right != "" else "-"
	tooltip_text = ""
	_count_label.visible = right != ""
	if right == "":
		_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layout()
	_show_count()

func _show_count() -> void:
	if caption != "":
		_count_label.text = caption
		return
	_count_label.text = "%d / %d" % [shown, target] if dest == "elysium" and target > 0 else str(shown)

func hold() -> void:
	_held = true

func feed(value: int) -> void:
	if not _held:
		return
	shown = mini(shown + value, count) if count >= shown else count
	_show_count()

func release() -> void:
	_held = false
	shown = count
	_show_count()

func flash() -> void:
	pulse = 1.0

## One soul arrives through the chute and continues into the scene.
func receive() -> void:
	if _arrivals.size() > 24:
		return
	var start := Vector2(_scene.position.x + 2, size.y * 0.63 + _rng.randf_range(-10, 10))
	_arrivals.append({"p": start, "v": Vector2(_rng.randf_range(40, 70), 0), "age": 0.0, "ph": _rng.randf() * 6.0,
		"life": _rng.randf_range(2.2, 3.4)})
	pulse = maxf(pulse, 0.45)

func _new_fx(anywhere: bool) -> Dictionary:
	var r := _scene
	var p := Vector2(_rng.randf_range(r.position.x, r.end.x), _rng.randf_range(r.position.y, r.end.y))
	var kind := ""
	match dest:
		"elysium":
			kind = "petal" if _rng.randf() < 0.3 else "mote"
			if not anywhere:
				p.y = r.end.y + 4 if kind == "mote" else r.position.y + r.size.y * 0.3
				if kind == "petal":
					p.x = r.position.x - 4
		"asphodel":
			var roll := _rng.randf()
			kind = "mist" if roll < 0.25 else ("lily" if roll < 0.75 else "wisp")
			if kind == "lily":
				p.y = _rng.randf_range(r.position.y + r.size.y * 0.72, r.end.y - 4)
			if kind == "mist":
				p.y = _rng.randf_range(r.position.y + r.size.y * 0.45, r.end.y - 10)
				if not anywhere:
					p.x = r.position.x - 60
		"tartarus":
			kind = "smoke" if _rng.randf() < 0.22 else "ember"
			if not anywhere:
				p.y = r.end.y + 2 if kind == "ember" else r.position.y + r.size.y * 0.55
	return {"k": kind, "p": p, "ph": _rng.randf() * TAU, "s": _rng.randf_range(0.6, 1.4), "age": 0.0 if not anywhere else _rng.randf() * 3.0}

func _process(delta: float) -> void:
	var rm := bool(Persist.settings.get("reduced_motion", false))
	var sp := 0.35 if rm else 1.0
	_t += delta * sp
	pulse = maxf(0.0, pulse - delta * 0.9)
	if _tex != null and not rm:
		_rebuild_uvs(Vector2(sin(_t * 0.11) * 3.0, cos(_t * 0.08) * 2.0))
	var r := _scene
	for i in _fx.size():
		var f: Dictionary = _fx[i]
		var p: Vector2 = f["p"]
		var s := float(f["s"])
		f["age"] = float(f["age"]) + delta * sp
		match String(f["k"]):
			"mote": p += Vector2(sin(_t * 1.3 + float(f["ph"])) * 6.0, -14.0 * s) * delta * sp
			"petal": p += Vector2(22.0 * s, 9.0 + sin(_t * 2.0 + float(f["ph"])) * 10.0) * delta * sp
			"mist": p.x += 9.0 * s * delta * sp
			"wisp": p += Vector2(sin(_t * 0.9 + float(f["ph"])) * 14.0, cos(_t * 0.7 + float(f["ph"])) * 6.0) * delta * sp
			"ember": p += Vector2(sin(_t * 3.0 + float(f["ph"])) * 10.0, -30.0 * s) * delta * sp
			"smoke": p += Vector2(4.0, -8.0 * s) * delta * sp
		f["p"] = p
		f["in"] = _inside(p)
		var out := p.y < r.position.y - 6 or p.x > r.end.x + 70 or p.y > r.end.y + 8
		if String(f["k"]) == "lily" or String(f["k"]) == "wisp":
			out = false
		if out:
			_fx[i] = _new_fx(false)
	var keep: Array = []
	for a: Dictionary in _arrivals:
		a["age"] = float(a["age"]) + delta
		var v: Vector2 = a["v"]
		match dest:
			"elysium":
				var goal := _tp(Vector2(0.67, 0.38))
				v = v.lerp((goal - (a["p"] as Vector2)).normalized() * 55.0, delta * 1.6)
			"asphodel":
				v = v.lerp(Vector2(26.0, sin(_t + float(a["ph"])) * 10.0), delta * 1.2)
			"tartarus":
				v = v.lerp(Vector2(18.0, 120.0), delta * 1.4)
		a["v"] = v
		a["p"] = (a["p"] as Vector2) + v * delta
		a["in"] = _inside(a["p"])
		if float(a["age"]) < float(a["life"]):
			keep.append(a)
	_arrivals = keep
	if pulse != _frame_pulse:
		_frame_pulse = pulse
		_frame_layer.queue_redraw()
	queue_redraw()

func _arch_points(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var spring := r.position.y + r.size.y * 0.34
	pts.append(Vector2(r.position.x, r.end.y))
	pts.append(Vector2(r.position.x, spring))
	var n := 14
	for i in range(1, n + 1):
		var f := float(i) / n
		pts.append(Vector2(r.position.x + f * r.size.x * 0.5, spring - (spring - r.position.y) * pow(sin(f * PI * 0.5), 0.65)))
	for i in range(n - 1, 0, -1):
		var f := float(i) / n
		pts.append(Vector2(r.end.x - f * r.size.x * 0.5, spring - (spring - r.position.y) * pow(sin(f * PI * 0.5), 0.65)))
	pts.append(Vector2(r.end.x, spring))
	pts.append(Vector2(r.end.x, r.end.y))
	return pts

func _inside(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, _arch)

func _draw() -> void:
	var flashes := not bool(Persist.settings.get("reduced_flashes", false))
	var pl := pulse if flashes else pulse * 0.3
	var accent: Color = ACCENT[dest]
	# Back glow behind the whole gate.
	SoulArt.glow(self, _scene.get_center(), _scene.size.x * 0.75, Color(accent, 0.10 + 0.25 * pl))
	# The painted afterlife inside the arch.
	if _tex != null:
		draw_colored_polygon(_arch, Color(1, 1, 1), _uvs, _tex)
	else:
		draw_colored_polygon(_arch, accent.darkened(0.6))
	match dest:
		"elysium": _draw_elysium(pl)
		"asphodel": _draw_asphodel(pl)
		"tartarus":
			_draw_tartarus(pl)
			_draw_embers()
	for a: Dictionary in _arrivals:
		var age := float(a["age"])
		var life := float(a["life"])
		var alpha := clampf(age * 4.0, 0.0, 1.0) * clampf((life - age) / 0.8, 0.0, 1.0)
		var c: Color = {"elysium": Color("#fff4cc"), "asphodel": Color("#e6dcff"), "tartarus": Color("#ff9a80").lerp(Color("#ff3a20"), clampf(age / life, 0, 1))}[dest]
		var sz := 5.0 * (1.0 - 0.45 * age / life) if dest != "tartarus" else 5.0
		if a.get("in", false):
			SoulArt.draw_soul(self, a["p"], a["v"], sz, c, _t * 1.3 + float(a["ph"]), alpha)
	if pl > 0.0:
		draw_colored_polygon(_arch, Color(accent, pl * 0.22))
	# The frame and header banner live on _frame_layer.

func _draw_elysium(pl: float) -> void:
	# God-rays fanning down from the temple.
	var sun := _tp(Vector2(0.66, 0.2))
	for i in 7:
		var ang := deg_to_rad(35.0 + i * 18.0) + sin(_t * 0.25 + i) * 0.06
		var spread := 0.07 + 0.02 * sin(_t * 0.7 + i * 1.7)
		var length := _scene.size.y * (0.75 + 0.15 * sin(_t * 0.4 + i))
		var a := 0.09 + 0.05 * sin(_t * 0.9 + i * 2.3) + 0.15 * pl
		var p1 := sun + Vector2.from_angle(ang - spread) * length
		var p2 := sun + Vector2.from_angle(ang + spread) * length
		draw_polygon(PackedVector2Array([sun, p1, p2]), PackedColorArray([Color(1, 0.95, 0.75, a), Color(1, 0.92, 0.7, 0), Color(1, 0.92, 0.7, 0)]))
	SoulArt.glow(self, sun, 26 + 6 * sin(_t * 1.1), Color(1, 0.95, 0.7, 0.35 + 0.3 * pl))
	# Waterfall shimmer: bright dashes sliding down the falls.
	for k in 9:
		var fx := 0.615 + 0.05 * float(k % 3) / 2.0
		var fy := fmod(_t * 0.35 + k * 0.13, 1.0)
		var p := _tp(Vector2(fx, 0.62 + fy * 0.34))
		if _inside(p):
			draw_line(p, p + Vector2(0, 5), Color(0.85, 0.97, 1.0, 0.55 * (1.0 - fy)), 2)
	# Glows first, then hard specks and petals, so each pass batches.
	for f: Dictionary in _fx:
		var p: Vector2 = f["p"]
		if f["k"] == "mote" and bool(f.get("in", false)):
			var tw := 0.5 + 0.5 * sin(_t * 3.0 + float(f["ph"]))
			SoulArt.glow(self, p, 4.0 * float(f["s"]) + 2.0, Color(1, 0.86, 0.45, 0.35 + 0.4 * tw))
	for f: Dictionary in _fx:
		var p: Vector2 = f["p"]
		if not bool(f.get("in", false)):
			continue
		var tw := 0.5 + 0.5 * sin(_t * 3.0 + float(f["ph"]))
		if f["k"] == "mote":
			draw_rect(Rect2(p - Vector2(0.5, 0.5), Vector2(1.5, 1.5)), Color(1, 0.97, 0.8, 0.8 * tw))
		else:
			var rot := _t * 2.0 + float(f["ph"])
			var d := Vector2.from_angle(rot) * 2.6 * float(f["s"])
			var n := d.orthogonal() * 0.55
			draw_colored_polygon(PackedVector2Array([p + d, p + n, p - d, p - n]), Color("#f6a7e0", 0.85))

func _draw_asphodel(pl: float) -> void:
	for f: Dictionary in _fx:
		var p: Vector2 = f["p"]
		match String(f["k"]):
			"mist":
				var w := 90.0 * float(f["s"])
				var r := Rect2(p - Vector2(w, 12), Vector2(w * 2, 24))
				draw_texture_rect(SoulArt.glow_tex(), r, false, Color(0.82, 0.74, 1.0, 0.16 + 0.06 * sin(_t + float(f["ph"]))))
			"lily":
				if bool(f.get("in", false)):
					var tw := pow(0.5 + 0.5 * sin(_t * 1.7 + float(f["ph"]) * 3.0), 3.0)
					SoulArt.glow(self, p, 4.0 + 5.0 * tw, Color(1.0, 0.8, 1.0, 0.18 + 0.5 * tw + 0.3 * pl))
			"wisp":
				if bool(f.get("in", false)):
					SoulArt.glow(self, p, 5.0, Color(0.85, 0.85, 1.0, 0.35 + 0.2 * sin(_t * 2 + float(f["ph"]))))
	for f: Dictionary in _fx:
		if String(f["k"]) == "wisp" and bool(f.get("in", false)):
			draw_rect(Rect2(f["p"], Vector2(1.5, 1.5)), Color(1, 1, 1, 0.7))
	# Low ground fog hugging the meadow.
	var fog := Rect2(Vector2(_scene.position.x, _scene.end.y - 26), Vector2(_scene.size.x, 26))
	draw_texture_rect(SoulArt.glow_tex(), fog.grow_individual(30, 6, 30, 10), false, Color(0.75, 0.65, 1.0, 0.22 + 0.25 * pl))

func _draw_tartarus(pl: float) -> void:
	var base := Vector2(_scene.get_center().x, _scene.end.y - 6)
	var throb := 0.5 + 0.5 * sin(_t * 2.2) * sin(_t * 0.9 + 1.0)
	SoulArt.glow(self, base, _scene.size.x * 0.55, Color(1.0, 0.35, 0.1, 0.22 + 0.18 * throb + 0.3 * pl))
	SoulArt.glow(self, base + Vector2(0, -10), 38, Color(1.0, 0.75, 0.3, 0.25 + 0.2 * throb))
	for f: Dictionary in _fx:
		var p: Vector2 = f["p"]
		if not bool(f.get("in", false)):
			continue
		if f["k"] == "ember":
			var life := clampf((p.y - _scene.position.y) / _scene.size.y, 0.0, 1.0)
			var tw := 0.6 + 0.4 * sin(_t * 9.0 + float(f["ph"]))
			var c := Color(1.0, 0.55 + 0.35 * life, 0.2, (0.3 + 0.6 * life) * tw)
			SoulArt.glow(self, p, 3.5 * float(f["s"]) + 1.5, Color(c, c.a * 0.5))
		else:
			draw_texture_rect(SoulArt.glow_tex(), Rect2(p - Vector2(16, 12) * float(f["s"]), Vector2(32, 24) * float(f["s"])), false, Color(0.08, 0.02, 0.04, 0.35))

func _draw_embers() -> void:
	for f: Dictionary in _fx:
		var p: Vector2 = f["p"]
		if f["k"] == "ember" and bool(f.get("in", false)):
			var life := clampf((p.y - _scene.position.y) / _scene.size.y, 0.0, 1.0)
			var tw := 0.6 + 0.4 * sin(_t * 9.0 + float(f["ph"]))
			draw_rect(Rect2(p, Vector2(1.5, 1.5)), Color(1.0, 0.55 + 0.35 * life, 0.2, (0.3 + 0.6 * life) * tw))

func _draw_frame(ci: CanvasItem, accent: Color, pl: float) -> void:
	var closed := _arch.duplicate()
	closed.append(_arch[0])
	# Thick stone arch band.
	ci.draw_polyline(closed, STONE_LO, 11)
	ci.draw_polyline(closed, STONE, 8)
	ci.draw_polyline(closed, STONE_HI, 2)
	var inner := PackedVector2Array()
	var c := _scene.get_center()
	for p in _arch:
		inner.append(p + (c - p).normalized() * 4.0)
	ci.draw_polyline(inner, Color(accent, 0.35 + 0.5 * pl), 1.5)
	# Pillars with capitals, plinths and spires.
	for x in [_scene.position.x - 12, _scene.end.x + 1]:
		var top := _scene.position.y + _scene.size.y * 0.3
		ci.draw_rect(Rect2(x, top, 11, size.y - top), STONE_LO)
		ci.draw_rect(Rect2(x + 1, top + 2, 9, size.y - top - 2), STONE)
		ci.draw_rect(Rect2(x + 2, top + 4, 2, size.y - top - 6), STONE_HI)
		ci.draw_rect(Rect2(x - 2, top - 4, 15, 6), STONE_HI.darkened(0.2))
		ci.draw_rect(Rect2(x - 2, size.y - 8, 15, 8), STONE_LO)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 1, top - 4), Vector2(x + 5.5, top - 26), Vector2(x + 12, top - 4)]), STONE)
		ci.draw_line(Vector2(x + 5.5, top - 26), Vector2(x + 5.5, top - 4), STONE_HI, 1)
		SoulArt.glow(ci, Vector2(x + 5.5, top - 26), 5 + 4 * pl, Color(accent, 0.5))
	# Keystone gem at the apex.
	var apex := Vector2(_scene.get_center().x, _scene.position.y)
	var g := 6.0
	ci.draw_colored_polygon(PackedVector2Array([apex + Vector2(0, -g - 2), apex + Vector2(g + 2, 0), apex + Vector2(0, g + 2), apex + Vector2(-g - 2, 0)]), STONE_LO)
	ci.draw_colored_polygon(PackedVector2Array([apex + Vector2(0, -g), apex + Vector2(g, 0), apex + Vector2(0, g), apex + Vector2(-g, 0)]), accent.darkened(0.2))
	ci.draw_colored_polygon(PackedVector2Array([apex + Vector2(0, -g), apex + Vector2(g * 0.5, -g * 0.1), apex + Vector2(-g * 0.4, -g * 0.1)]), accent.lightened(0.4))
	SoulArt.glow(ci, apex, 12 + 10 * pl, Color(accent, 0.35 + 0.4 * pl))
	# Threshold step.
	ci.draw_rect(Rect2(_scene.position.x - 14, size.y - 6, _scene.size.x + 28, 6), STONE_LO)
	ci.draw_rect(Rect2(_scene.position.x - 12, size.y - 5, _scene.size.x + 24, 2), STONE_HI.darkened(0.3))
