extends Control
## Root: swaps full-screen screens and shows global toasts/achievements.

const SCREENS := {
	"splash": "res://scripts/screens/splash_screen.gd",
	"menu": "res://scripts/screens/main_menu.gd",
	"setup": "res://scripts/screens/run_setup.gd",
	"game": "res://scripts/screens/gameplay.gd",
	"shop": "res://scripts/screens/forge.gd",
	"run_end": "res://scripts/screens/run_end.gd",
	"underworld": "res://scripts/screens/underworld.gd",
	"achievements": "res://scripts/screens/achievements_screen.gd",
	"codex": "res://scripts/screens/codex.gd",
	"settings": "res://scripts/screens/settings_screen.gd",
	"credits": "res://scripts/screens/credits.gd",
	"chronicle": "res://scripts/screens/chronicle_screen.gd",
	"tileset": "res://scripts/screens/tileset_screen.gd",
	"saves": "res://scripts/screens/saves_screen.gd",
	"cutscene": "res://scripts/screens/cutscene.gd",
}

var current: Control = null
var current_name := ""
var _toast_box: VBoxContainer
const TOAST_W := 560.0
var _ach_queue: Array = []
var _ach_busy := false

func _ready() -> void:
	if Touch.enabled:
		Touch.configure_canvas(self)
		get_window().size_changed.connect(Touch.configure_canvas.bind(self), CONNECT_DEFERRED)
	theme = UI.theme()
	get_viewport().gui_focus_changed.connect(_trap_focus)
	_toast_box = VBoxContainer.new()
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.offset_left = -310
	_toast_box.offset_right = 310
	_toast_box.offset_top = 60
	_toast_box.custom_minimum_size = Vector2(620, 0)
	_toast_box.add_theme_constant_override("separation", 6)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_box)
	add_child(FocusAura.new())
	add_child(CursorManager.new())
	Game.toast.connect(show_toast)
	Game.achievements_unlocked.connect(_on_achievements)
	Prefs.changed.connect(_on_prefs_changed)
	for w in Persist.load_warnings:
		show_toast(w)
	var args := OS.get_cmdline_user_args()
	if args.has("--smoke"):
		var drv := "res://scripts/debug/smoke_driver.gd"
		if args.has("--fx-preview"):
			drv = "res://scripts/debug/fx_preview.gd"
		elif args.has("--sizzle"):
			drv = "res://scripts/debug/sizzle_reel.gd"
		elif args.has("--trailer"):
			drv = "res://scripts/debug/trailer.gd"
		elif args.has("--perf"):
			drv = "res://scripts/debug/perf_probe.gd"
		elif args.has("--wager-probe"):
			drv = "res://scripts/debug/wager_probe.gd"
		elif args.has("--screens"):
			drv = "res://scripts/debug/screen_preview.gd"
		var d: Node = load(drv).new()
		d.set("main", self)
		add_child(d)
	show_screen("splash")

func _on_prefs_changed() -> void:
	UI.rebuild_theme()
	theme = UI.theme()

func show_screen(p_name: String, args: Dictionary = {}) -> void:
	if current != null:
		current.queue_free()
		remove_child(current)
	var script: GDScript = load(SCREENS[p_name])
	current = script.new()
	current_name = p_name
	current.set("main", self)
	add_child(current)
	move_child(current, 0)
	current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if current.has_method("setup"):
		current.call("setup", args)
	ControlFeedback.reveal(current)

## Like show_screen, but the old screen burns away through drifting smoke
## (the cutscene dissolve, with a ghostly violet edge) revealing the new one.
## Reduced motion: a plain cross-fade.
## True while a screen transition plays: all input waits (a second key
## press must not land on the new screen's focused button mid-burn).
var _transitioning := false

func _input(event: InputEvent) -> void:
	if _transitioning and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch \
			or event is InputEventJoypadButton or event is InputEventAction):
		get_viewport().set_input_as_handled()
		return
	_modal_arrows(event)

## Arrow keys / d-pad inside an open dialog move between ITS controls only
## (Godot's own search picks the nearest control on the whole screen, often a
## button behind the dim). Text fields and sliders keep left / right.
func _modal_arrows(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var dir := Vector2.ZERO
	for pair: Array in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
		if event.is_action_pressed(String(pair[0]), true):
			dir = pair[1]
	if dir == Vector2.ZERO:
		return
	var modal := _top_modal(self)
	if modal == null:
		return
	var f := get_viewport().gui_get_focus_owner()
	if f != null and dir.y == 0.0 and (f is LineEdit or f is TextEdit or f is Range):
		return
	if f == null or not modal.is_ancestor_of(f):
		f = null
	var dest: Control = _nearest_inside(modal, f, dir) if f != null else _first_focusable(modal)
	if dest != null:
		dest.grab_focus()
	get_viewport().set_input_as_handled()

func transition_to(p_name: String, args: Dictionary = {}, dur: float = 1.1) -> void:
	if DisplayServer.get_name() == "headless":
		show_screen(p_name, args)
		return
	_transitioning = true
	await RenderingServer.frame_post_draw
	var snap := ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	show_screen(p_name, args)
	var veil := TextureRect.new()
	veil.texture = snap
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.add_child(veil)
	add_child(layer)
	var tw := create_tween()
	if bool(Persist.settings.get("reduced_motion", false)):
		tw.tween_property(veil, "modulate:a", 0.0, dur * 0.5)
	else:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/smoke_dissolve.gdshader")
		m.set_shader_parameter("edge_color", Color(0.72, 0.5, 1.0))
		m.set_shader_parameter("seed", randf() * 50.0)
		m.set_shader_parameter("progress", 1.0)
		veil.material = m
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("progress", v), 1.0, 0.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		layer.queue_free()
		_transitioning = false)

## Routes to the right screen for the current run phase.
func go_to_run() -> void:
	if Game.run == null:
		show_screen("menu")
		return
	match Game.phase():
		RunState.Phase.SHOP:
			show_screen("shop")
		RunState.Phase.RUN_DEFEAT, RunState.Phase.RUN_VICTORY:
			show_screen("run_end")
		_:
			show_screen("game")

func show_toast(text: String) -> void:
	# Sized to its text (wrapping past TOAST_W), padded inside its frame and
	# centred, so short toasts stay compact and long ones never leave the screen.
	var l := UI.label(text, 15, UI.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var w := l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	l.custom_minimum_size.x = minf(ceilf(w) + 2.0, TOAST_W)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 18)
	for side in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 10)
	pad.add_child(l)
	var p := UI.skinned(pad, "panel_square")
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_child(p)
	var tw := create_tween()
	tw.tween_interval(2.8)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func _on_achievements(ids: Array) -> void:
	_ach_queue.append_array(ids)
	if not _ach_busy:
		_next_achievement()

## Achievement showpiece: a banner slides down from the top, its icon spins
## up inside a gold burst, then the name, a line of flavour and the reward.
## Several unlocks play one after another.
func _next_achievement() -> void:
	if _ach_queue.is_empty():
		_ach_busy = false
		return
	_ach_busy = true
	var id := String(_ach_queue.pop_front())
	var def: Dictionary = ContentDB.db().achievements.get(id, {})
	var card := AchievementToast.new()
	add_child(card)
	card.setup(def)
	Sfx.play("jackpot", 1.15)
	await card.finished
	_next_achievement()

# ------------------------------------------------------------ focus trap ---
## While a dialog is open (any node holding a UI.dim_overlay), keyboard and
## gamepad focus stays inside it: arrow keys search the whole screen for the
## nearest control, which used to walk out onto the buttons behind the dim.
var _modal_focus: Control = null

func _trap_focus(c: Control) -> void:
	var modal := _top_modal(self)
	if modal == null:
		return
	if modal.is_ancestor_of(c):
		_modal_focus = c
		return
	var from: Control = _modal_focus if is_instance_valid(_modal_focus) and modal.is_ancestor_of(_modal_focus) else null
	var dest: Control = null
	if from != null and c != null:
		# Keep the move's direction, but pick the nearest control INSIDE the
		# dialog that way (Godot's search had found one behind it).
		dest = _nearest_inside(modal, from, c.get_global_rect().get_center() - from.get_global_rect().get_center())
	if dest == null:
		dest = from if from != null else _first_focusable(modal)
	if dest != null and dest != c:
		dest.grab_focus.call_deferred()

## The dialog drawn on top: the last visible node (in tree order) that holds
## a dim overlay.
func _top_modal(n: Node) -> Control:
	var found: Control = null
	for ch in n.get_children():
		if not (ch is CanvasItem) or not (ch as CanvasItem).visible or ch.is_queued_for_deletion():
			continue
		if ch.has_meta("modal_dim") and n is Control:
			found = n as Control
		var deeper := _top_modal(ch)
		if deeper != null:
			found = deeper
	return found

func _nearest_inside(modal: Control, from: Control, dir: Vector2) -> Control:
	if dir.length() < 1.0:
		return null
	var axis := Vector2(signf(dir.x), 0) if absf(dir.x) > absf(dir.y) else Vector2(0, signf(dir.y))
	var o := from.get_global_rect().get_center()
	var best: Control = null
	var best_score := INF
	for ctl: Control in _focusables(modal, []):
		if ctl == from:
			continue
		var d := ctl.get_global_rect().get_center() - o
		var along := d.dot(axis)
		if along <= 4.0:
			continue
		var across := absf(d.dot(Vector2(axis.y, axis.x)))
		if across > along:
			continue   # outside a 45-degree cone of the pressed direction
		var score := along + across * 2.0
		if score < best_score:
			best_score = score
			best = ctl
	return best

func _focusables(n: Node, out: Array) -> Array:
	for ch in n.get_children():
		if ch is Control and (ch as Control).focus_mode == Control.FOCUS_ALL and (ch as Control).is_visible_in_tree() \
				and not (ch is BaseButton and (ch as BaseButton).disabled):
			out.append(ch)
		_focusables(ch, out)
	return out

func _first_focusable(n: Node) -> Control:
	for ch in n.get_children():
		if ch is Control and (ch as Control).focus_mode != Control.FOCUS_NONE and (ch as Control).is_visible_in_tree() \
				and not (ch is BaseButton and (ch as BaseButton).disabled):
			return ch as Control
		var deeper := _first_focusable(ch)
		if deeper != null:
			return deeper
	return null

