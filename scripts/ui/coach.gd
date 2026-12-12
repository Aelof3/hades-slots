class_name Coach
extends Control
## The hands-on tutorial's guide: one short prompt at a time, a spotlight on
## the thing to use and a bobbing arrow pointing at it. It never blocks the
## mouse (clicks pass through to the real controls); the screen that owns it
## decides which action is allowed (see gameplay.gd / forge.gd `_coach_*`).
## Prompts with `button` show a Continue button instead of waiting for an action.

signal next_pressed
signal skip_pressed

## Shows a "Skip tutorial" button beside Continue (optional tours).
var skippable := false:
	set(v):
		skippable = v
		if _skip != null:
			_skip.visible = v
var _skip: Button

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
	var row := UI.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	_skip = UI.button("Skip tutorial", func() -> void:
		Sfx.play("ui")
		skip_pressed.emit(), 160)
	_skip.visible = skippable
	row.add_child(_skip)
	row.add_child(_btn)
	v.add_child(row)
	_panel.add_child(v)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	hide_task()

## Shows a prompt. target: Callable -> Rect2 in global coordinates (or an
## invalid Callable for none). button: show Continue.
func show_task(text: String, target: Callable, button: bool) -> void:
	_visible_task = true
	_text.text = UI.tap(text)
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

var _arrow: Texture2D
const ARROW_H := 58.0
var _side := "above"   # where the prompt sits relative to the target

func _place() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	_hole = _target_rect()
	var ps := _panel.size
	var pos := Vector2((size.x - ps.x) * 0.5, size.y * 0.18)
	_side = "above"
	if _hole.size != Vector2.ZERO:
		# Above, below, then beside the target; a target too big for any of
		# those (the whole machine) gets the prompt over its lower part and the
		# arrow from above, so the prompt never hides the arrow.
		var cy := clampf(_hole.get_center().y - ps.y * 0.5, 12, size.y - ps.y - 12)
		if _hole.position.y - 70 - ps.y > 0:
			pos = Vector2(_hole.get_center().x - ps.x * 0.5, _hole.position.y - 64 - ps.y)
		elif _hole.end.y + 64 + ps.y < size.y - 6:
			pos = Vector2(_hole.get_center().x - ps.x * 0.5, _hole.end.y + 64)
			_side = "below"
		elif _hole.position.x - 70 - ps.x > 0:
			pos = Vector2(_hole.position.x - 64 - ps.x, cy)
			_side = "left"
		elif _hole.end.x + 70 + ps.x < size.x:
			pos = Vector2(_hole.end.x + 64, cy)
			_side = "right"
		else:
			pos = Vector2(_hole.get_center().x - ps.x * 0.5, size.y - ps.y - 12)
			_side = "inside"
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
	var bob := sin(_clock * 6.0) * 7.0
	# Unit vector the arrow points along (from the prompt's side to the target).
	var d := Vector2.DOWN
	var tip := Vector2(r.get_center().x, r.position.y - 8 + bob)
	match _side:
		"inside":
			# Points down into the top of the target, well clear of the prompt.
			tip = Vector2(r.get_center().x, r.position.y + 18 + bob)
		"below":
			d = Vector2.UP
			tip = Vector2(r.get_center().x, r.end.y + 8 - bob)
		"left":
			d = Vector2.RIGHT
			tip = Vector2(r.position.x - 8 + bob, _panel.position.y + _panel.size.y * 0.5)
		"right":
			d = Vector2.LEFT
			tip = Vector2(r.end.x + 8 - bob, _panel.position.y + _panel.size.y * 0.5)
	# The gothic arrow (tools/bake_control_icons.gd; drawn pointing up, tip at
	# the top centre) turned to point along d with its tip on the target.
	SoulArt.glow(self, tip - d * 28, 42, Color(UI.GOLD, 0.35))
	if _arrow == null:
		_arrow = UI.tex("res://assets/icons/controls/coach_arrow.png")
	if _arrow != null:
		var sz := Vector2(_arrow.get_size()) * (ARROW_H / float(_arrow.get_height()))
		draw_set_transform(tip, d.angle() + PI * 0.5, Vector2.ONE)
		draw_texture_rect(_arrow, Rect2(-sz.x * 0.5, 0, sz.x, sz.y), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
