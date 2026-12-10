class_name Coach
extends Control
## The hands-on tutorial's guide: one short prompt at a time, a spotlight on
## the thing to use and a bobbing arrow pointing at it. It never blocks the
## mouse (clicks pass through to the real controls); the screen that owns it
## decides which action is allowed (see gameplay.gd / forge.gd `_coach_*`).
## Prompts with `button` show a Continue button instead of waiting for an action.

signal next_pressed

var _panel: PanelContainer
var _text: RichTextLabel
var _btn: Button
var _target: Callable
var _hole := Rect2()
var _clock := 0.0
var _shake := 0.0
var _visible_task := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 40
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UI.skin("modal_frame"))
	var v := UI.vbox(6)
	var head := UI.label("CHARON, YOUR FERRYMAN", 13, UI.GOLD, true)
	v.add_child(head)
	_text = UI.rich("", 16)
	_text.custom_minimum_size = Vector2(340, 0)
	v.add_child(_text)
	_btn = UI.button("Continue", func() -> void:
		Sfx.play("ui")
		next_pressed.emit(), 160)
	_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(_btn)
	_panel.add_child(v)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	hide_task()

## Shows a prompt. target: Callable -> Rect2 in global coordinates (or an
## invalid Callable for none). button: show Continue.
func show_task(text: String, target: Callable, button: bool) -> void:
	_visible_task = true
	_text.text = text
	_target = target
	_btn.visible = button
	_panel.visible = true
	_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_panel, "modulate:a", 1.0, 0.2)
	Sfx.play("card")
	_place.call_deferred()
	if button:
		_btn.grab_focus.call_deferred()

func hide_task() -> void:
	_visible_task = false
	_panel.visible = false
	_hole = Rect2()
	queue_redraw()

func is_showing() -> bool:
	return _visible_task

## A wrong action: the prompt shakes.
func nope() -> void:
	_shake = 1.0
	Sfx.play("ui", 0.7)

func _target_rect() -> Rect2:
	if _target.is_valid():
		var r: Rect2 = _target.call()
		if r.size != Vector2.ZERO:
			return Rect2(r.position - global_position, r.size).grow(6)
	return Rect2()

func _place() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	_hole = _target_rect()
	var ps := _panel.size
	var pos := Vector2((size.x - ps.x) * 0.5, size.y * 0.18)
	if _hole.size != Vector2.ZERO:
		if _hole.position.y - 70 - ps.y > 0:
			pos = Vector2(_hole.get_center().x - ps.x * 0.5, _hole.position.y - 64 - ps.y)
		else:
			pos = Vector2(_hole.get_center().x - ps.x * 0.5, _hole.end.y + 64)
	pos.x = clampf(pos.x, 12, size.x - ps.x - 12)
	pos.y = clampf(pos.y, 12, size.y - ps.y - 12)
	_panel.position = pos.floor()
	_panel.set_meta("home", _panel.position)

func _process(delta: float) -> void:
	_clock += delta
	if not _visible_task:
		return
	# Targets move with the camera: track them every frame.
	var r := _target_rect()
	if r != _hole:
		_hole = r
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 3.0)
		_panel.position = (_panel.get_meta("home", _panel.position) as Vector2) + Vector2(sin(_clock * 60.0) * 8.0 * _shake, 0)
	queue_redraw()

func _draw() -> void:
	if not _visible_task:
		return
	var r := _hole
	var dim := Color(0.02, 0.0, 0.06, 0.45)
	if r.size == Vector2.ZERO:
		return
	draw_rect(Rect2(0, 0, size.x, r.position.y), dim)
	draw_rect(Rect2(0, r.end.y, size.x, size.y - r.end.y), dim)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), dim)
	draw_rect(Rect2(r.end.x, r.position.y, size.x - r.end.x, r.size.y), dim)
	var pulse := 0.6 + 0.4 * sin(_clock * 5.0)
	for g in 3:
		draw_rect(r.grow(g * 3), Color(UI.GOLD, (0.95 - g * 0.3) * pulse), false, 2.0)
	# Bobbing arrow pointing at the target from the prompt's side.
	var above := _panel.position.y < r.position.y
	var bob := sin(_clock * 6.0) * 7.0
	var tip := Vector2(r.get_center().x, (r.position.y - 8 + bob) if above else (r.end.y + 8 - bob))
	var dir := 1.0 if above else -1.0
	var pts := PackedVector2Array([tip, tip + Vector2(-16, -26 * dir), tip + Vector2(-6, -26 * dir), tip + Vector2(-6, -48 * dir),
		tip + Vector2(6, -48 * dir), tip + Vector2(6, -26 * dir), tip + Vector2(16, -26 * dir)])
	SoulArt.glow(self, tip - Vector2(0, 24 * dir), 40, Color(UI.GOLD, 0.35))
	draw_colored_polygon(pts, UI.GOLD)
	pts.append(tip)
	draw_polyline(pts, Color(0.2, 0.1, 0.0, 0.9), 2.0, true)
