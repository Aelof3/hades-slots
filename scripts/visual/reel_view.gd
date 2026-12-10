class_name ReelView
extends Control
## Animated reel showing `rows` visible tiles (plus partial tiles above and
## below). `offset` is the strip index shown in the TOP row. It never chooses
## outcomes: spins only animate toward the stop selected by SpinResolver.

signal stopped
signal clicked(wheel: int)
signal inspect(wheel: int)

var wheel_index := 0
var rows := 1
var step_px := 60.0         # tile step (set by the stage layout)
var held := false
var hold_hint := false      # hold is available: show the hover affordance
var win_rows: Array = []    # rows highlighted by winning lines
var _hover := false
var tiles: Array = []
var offset := 0.0           # fractional tile index shown at the centre line
var highlight := Color(0, 0, 0, 0)
var override_text := ""
var _tween: Tween
var _last_tick := 0
var _velocity := 0.0
var _previous_offset := 0.0
var _landing := 0.0
var _tick_cooldown := 0.0
var _spinning := false
var _tease := 0.0           # 0..1 anticipation glow while the reel crawls to a stop
var _win := 0.0             # 0..1 winning-line glow (decays slowly)
var _win_color := Color(0, 0, 0, 0)
var _clock := 0.0

## Hold affordance / held state: a thin ghost-flame line burning inward from
## the window's edge (shaders/focus_aura.gdshader), replacing the old boxes.
var _flame: ColorRect
var _flame_mat: ShaderMaterial
var _flame_a := 0.0

func _ready() -> void:
	clip_contents = true
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = preload("res://shaders/focus_aura.gdshader")
	_flame_mat.set_shader_parameter("inward", true)
	_flame_mat.set_shader_parameter("margin", 0.0)
	_flame_mat.set_shader_parameter("corner", 3.0)
	_flame_mat.set_shader_parameter("reach", 11.0)
	_flame = ColorRect.new()
	_flame.material = _flame_mat
	_flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_flame)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_LEFT:
				clicked.emit(wheel_index)
			elif ev.button_index == MOUSE_BUTTON_RIGHT:
				inspect.emit(wheel_index))
	mouse_entered.connect(func() -> void: _hover = true)
	mouse_exited.connect(func() -> void: _hover = false)

func set_tiles(p_tiles: Array) -> void:
	tiles = p_tiles.duplicate(true)
	if tiles.is_empty():
		offset = 0.0
	else:
		offset = fposmod(offset, tiles.size())
	queue_redraw()

func set_index(idx: int) -> void:
	offset = float(idx)
	queue_redraw()

func step() -> float:
	return step_px

## y of the top visible row's centre.
func top_center() -> float:
	return (size.y - step_px * rows) * 0.5 + step_px * 0.5

func spin_to(idx: int, duration: float, loops: int) -> void:
	spin_drama(idx, duration, loops, 0.0, false)

## Dramatic spin: optional start delay, a short lever-pull wind-up, a fast
## cruise, then a long creeping deceleration that overshoots the stop, clunks
## into place (`stopped` fires on the clunk) and settles. `tease` makes the
## final approach crawl tile by tile under a pulsing glow.
func spin_drama(idx: int, duration: float, loops: int, delay: float, tease: bool) -> void:
	if _tween:
		_tween.kill()
	highlight = Color(0, 0, 0, 0)
	override_text = ""
	_win = 0.0
	win_rows = []
	var n := maxi(1, tiles.size())
	var start := fposmod(offset, n)
	offset = start
	_previous_offset = start
	_landing = 0.0
	var target := float(idx)
	if target <= start:
		target += n
	target += n * loops
	if duration <= 0.01:
		offset = float(idx)
		queue_redraw()
		stopped.emit()
		return
	var rm := bool(Prefs.s("reduced_motion"))
	var over := 0.0 if rm else 0.24
	var wind := 0.0 if rm else 0.32
	_tween = create_tween()
	if delay > 0.0:
		_tween.tween_interval(delay)
	_tween.tween_callback(func() -> void: _spinning = true)
	if wind > 0.0:
		_tween.tween_property(self, "offset", start - wind, minf(0.16, duration * 0.12)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var from := start - wind
	var dist := target + over - from
	var decel := 0.62 if tease else 0.42
	_tween.tween_method(func(p: float) -> void:
		offset = from + dist * _profile(p, 0.10, decel)
		if tease:
			_tease = clampf((p - (1.0 - decel)) / decel * 1.4, 0.0, 1.0), 0.0, 1.0, duration)
	_tween.tween_callback(func() -> void:
		_velocity = 0.0
		_landing = 1.0
		_tease = 0.0
		stopped.emit())
	if over > 0.0:
		_tween.tween_property(self, "offset", target - 0.07, 0.13).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tween.tween_property(self, "offset", target, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(func() -> void:
		_spinning = false
		offset = float(idx)
		queue_redraw())

## Normalised distance for a trapezoid speed profile: linear ramp-up over `a`,
## full speed, then a squared ramp-down over `d` (a long, slow creep at the end).
static func _profile(p: float, a: float, d: float) -> float:
	var area := a * 0.5 + (1.0 - a - d) + d / 3.0
	var x: float
	if p < a:
		x = 0.5 * p * p / a
	elif p < 1.0 - d:
		x = a * 0.5 + (p - a)
	else:
		var u := (p - (1.0 - d)) / d
		x = a * 0.5 + (1.0 - a - d) + d * (1.0 - pow(1.0 - u, 3.0)) / 3.0
	return x / area

func is_spinning() -> bool:
	return _spinning

## Winning-line glow that pulses and fades over a couple of seconds.
func mark_win(color: Color, p_rows: Array = []) -> void:
	_win = 1.0
	_win_color = color
	if not p_rows.is_empty():
		for r: Variant in p_rows:
			if not win_rows.has(int(r)):
				win_rows.append(int(r))
	queue_redraw()

func mark(color: Color, text: String = "") -> void:
	highlight = color
	override_text = text
	queue_redraw()

func _process(_d: float) -> void:
	_clock += _d
	var want := 1.0 if held else (0.55 if hold_hint and _hover else 0.0)
	_flame_a = move_toward(_flame_a, want, _d * 5.0)
	_flame.visible = _flame_a > 0.01
	if _flame.visible:
		var calm := bool(Prefs.s("reduced_flashes")) or bool(Prefs.s("reduced_motion"))
		_flame_mat.set_shader_parameter("rect_size", size)
		_flame_mat.set_shader_parameter("clock", _clock * (0.35 if calm else 1.0))
		_flame_mat.set_shader_parameter("strength", 0.8 * _flame_a)
		_flame_mat.set_shader_parameter("sparks", 0.6 * _flame_a)
	_win = maxf(0.4 if not win_rows.is_empty() else 0.0, _win - _d * 0.35)
	_tick_cooldown = maxf(0.0, _tick_cooldown - _d)
	_landing = maxf(0.0, _landing - _d / maxf(0.05, Prefs.anim_time(0.45)))
	queue_redraw()
	if _tween and _tween.is_running():
		var tick := int(floor(offset))
		_velocity = absf(offset - _previous_offset) / maxf(_d, 0.001)
		_previous_offset = offset
		if tick != _last_tick and _tick_cooldown <= 0.0:
			_last_tick = tick
			_tick_cooldown = 0.055
			# Ticks rise in pitch as a teased reel crawls towards its stop.
			Sfx.reel_tick(randf_range(0.9, 1.1) + _tease * 0.6)
		queue_redraw()

## Enchantments and tile state drawn over the tile art.
func _draw_tile_state(t: Dictionary, rect: Rect2) -> void:
	var ench := String(t.get("ench", ""))
	var c := rect.get_center()
	match ench:
		"gilded":
			draw_rect(rect.grow(-1), Color(UI.GOLD, 0.85), false, 2.0)
			SoulArt.glow(self, rect.position + Vector2(rect.size.x * 0.82, rect.size.y * 0.18), rect.size.x * 0.18, Color(1, 0.95, 0.7, 0.7))
		"haunted":
			for k in 3:
				var a := _clock * 1.5 + k * TAU / 3.0
				SoulArt.glow(self, c + Vector2(cos(a), sin(a)) * rect.size.x * 0.36, rect.size.x * 0.12, Color("#c9a8ff", 0.55))
		"cracked":
			var crack := Color(0.95, 0.9, 1.0, 0.75)
			var p0 := rect.position + rect.size * Vector2(0.2, 0.15)
			var p1 := rect.position + rect.size * Vector2(0.42, 0.45)
			var p2 := rect.position + rect.size * Vector2(0.36, 0.7)
			var p3 := rect.position + rect.size * Vector2(0.6, 0.88)
			draw_polyline(PackedVector2Array([p0, p1, p2, p3]), crack, 1.5)
			draw_line(p1, rect.position + rect.size * Vector2(0.7, 0.38), crack, 1.0)
			var left := int(ContentDB.db().rules.get("crack_limit", 3)) - int(t.get("cracks", 0))
			_badge(rect, str(left), Color("#e8dcff"))
		"sealed":
			var sc := rect.position + rect.size * Vector2(0.8, 0.8)
			draw_circle(sc, rect.size.x * 0.13, Color("#5a0d10"))
			draw_circle(sc, rect.size.x * 0.13, Color(UI.GOLD, 0.9), false, 1.5)
			draw_circle(sc, rect.size.x * 0.04, UI.GOLD)
	match String(t["type"]):
		"bomb":
			var fuse := int(t.get("fuse", 3))
			_badge(rect, str(fuse), Color("#ffb03a") if fuse > 1 else Color(1, 0.3, 0.2))
			if fuse <= 1:
				SoulArt.glow(self, c, rect.size.x * (0.5 + 0.12 * sin(_clock * 14.0)), Color(1, 0.4, 0.1, 0.45))
		"bough":
			var bonus := int(t.get("bonus", 0))
			if bonus > 0:
				_badge(rect, "+%d" % (bonus + 1), UI.GOLD)

func _badge(rect: Rect2, text: String, color: Color) -> void:
	var f := UI.number_font()
	var fs := int(clampf(rect.size.x * 0.3, 10, 18))
	var at := rect.position + Vector2(rect.size.x * 0.7, rect.size.y * 0.32)
	draw_circle(at - Vector2(-fs * 0.3, fs * 0.33), fs * 0.62, Color(0.05, 0.01, 0.09, 0.85))
	draw_string_outline(f, at - Vector2(0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.05, 0.01, 0.09))
	draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)

func _row_rect(r: int, center: float) -> Rect2:
	var st := step()
	return Rect2(Vector2(2, center + r * st - st * 0.5), Vector2(size.x - 4, st))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#08040f"))
	if tiles.is_empty():
		return
	var st := step()
	var n := tiles.size()
	var center := top_center()
	if not bool(Prefs.s("reduced_motion")):
		center += sin(_landing * PI * 3.0) * _landing * 4.0
	var labels := bool(Persist.settings.get("symbol_labels", true)) and st >= 44.0
	var base := int(floor(offset))
	for k in range(-2, rows + 2):
		var i := base + k
		var y := center + (float(i) - offset) * st
		var t: Dictionary = tiles[posmod(i, n)]
		var ty: String = t["type"]
		var tx := UI.tile_tex(ty)
		var sz := st * 0.86
		var rect := Rect2(Vector2((size.x - sz) * 0.5, y - sz * 0.5), Vector2(sz, sz))
		var tdef := ContentDB.db().tile(ty)
		var tint := UI.tile_tint(ty)
		if bool(tdef.get("hazard", false)):
			# Hazards sit on a sickly red underglow so they read at a glance.
			SoulArt.glow(self, rect.get_center(), sz * 0.62, Color(UI.CRIMSON, 0.28 + 0.1 * sin(_clock * 3.0 + i)))
		elif bool(tdef.get("special", false)):
			SoulArt.glow(self, rect.get_center(), sz * 0.6, Color(UI.tile_tint(ty) if tdef.has("tint") else ContentDB.db().tile_color(ty), 0.22))
		if tx:
			if _spinning and _velocity > 8.0 and not bool(Prefs.s("reduced_motion")):
				var trail := minf(16, _velocity * 0.15)
				draw_texture_rect(tx, Rect2(rect.position - Vector2(0, trail), rect.size), false, Color(0.65, 0.45, 1.0, 0.18))
			draw_texture_rect(tx, rect, false, tint)
		_draw_tile_state(t, rect)
		if bool(t.get("temp", false)):
			draw_rect(rect.grow(1), Color(UI.CYAN, 0.6), false, 1)
		if labels:
			var font := UI.body_font()
			var txt := String(ContentDB.db().tile(ty).get("short", ty.substr(0, 3).to_upper()))
			draw_string(font, Vector2(rect.position.x, rect.end.y - 1), txt, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10, Color(1, 1, 1, 0.75))
	# Shade the partial rows above and below the visible window.
	var top := center - st * 0.5
	var bottom := center + st * (rows - 0.5)
	draw_rect(Rect2(0, 0, size.x, top), Color(0.02, 0, 0.05, 0.62))
	draw_rect(Rect2(0, bottom, size.x, size.y - bottom), Color(0.02, 0, 0.05, 0.62))
	for r in rows + 1:
		var yy := top + r * st
		draw_line(Vector2(0, yy), Vector2(size.x, yy), Color(UI.CRIMSON, 0.42 if r == 0 or r == rows else 0.16), 1)
	if highlight.a > 0.0:
		draw_rect(Rect2(Vector2(2, top), Vector2(size.x - 4, st * rows)), highlight, false, 3)
	if override_text != "":
		draw_string(UI.title_font(), Vector2(0, top + 12), override_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, UI.GOLD)
	if _tease > 0.0:
		var pulse := 0.55 + 0.45 * sin(_clock * (9.0 + _tease * 10.0))
		var tc := Color(UI.GOLD, _tease * pulse * (0.3 if bool(Prefs.s("reduced_flashes")) else 0.85))
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), tc, false, 3)
		draw_rect(Rect2(Vector2(1, top), Vector2(size.x - 2, st * rows)), Color(UI.GOLD, tc.a * 0.14))
	if _win > 0.0:
		var wp := _win * (0.6 + 0.4 * sin(_clock * 12.0)) * (0.35 if bool(Prefs.s("reduced_flashes")) else 1.0)
		for r: Variant in win_rows:
			var rr := _row_rect(int(r), center)
			for g in 3:
				draw_rect(rr.grow(g * 2 - 2), Color(_win_color, wp * (0.7 - g * 0.18)), false, 2)
			draw_rect(rr, Color(_win_color, wp * 0.16))
	if _landing > 0.0:
		var alpha := _landing * (0.12 if bool(Prefs.s("reduced_flashes")) else 0.55)
		draw_rect(Rect2(1, top, size.x - 2, st * rows), Color(UI.VIOLET, alpha), false, 2)
	if held:
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color(UI.CYAN, 0.06))
		var f := UI.title_font()
		draw_rect(Rect2(0, size.y - 17, size.x, 17), Color(0.02, 0.1, 0.14, 0.85))
		draw_string(f, Vector2(0, size.y - 4), "HELD", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, UI.CYAN)
	elif hold_hint and _hover:
		draw_rect(Rect2(0, size.y - 17, size.x, 17), Color(0.02, 0.1, 0.14, 0.7))
		draw_string(UI.title_font(), Vector2(0, size.y - 4), "HOLD", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(UI.CYAN, 0.8))
