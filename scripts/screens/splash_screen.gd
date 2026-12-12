extends Control
## The stonework backdrop rises out of darkness and the title logo and
## tagline fade in. Any input skips. The first launch
## then shows a compact setup panel (volume, text size, motion, flashes).

var main: Node
var _t := 0.0
var _dark: ColorRect
var _title: Control
var _sub: Label
var _hint: Label
var _played := false
var _done := false
var _focused_for := 0.0   # how long the window has had focus
var _setup_open := false

func setup(_args: Dictionary) -> void:
	# The same stonework backdrop as the other screens, rising out of darkness.
	var bgr := TextureRect.new()
	bgr.texture = UI.tex("res://assets/source/background.png")
	bgr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bgr.modulate = Color(0.55, 0.5, 0.72)
	add_child(bgr)
	_dark = ColorRect.new()
	_dark.color = Color("#030108")
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := UI.vbox(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	_title = CenterContainer.new()
	_title.add_child(UI.title_logo(760))
	_title.modulate.a = 0.0
	v.add_child(_title)
	_sub = UI.label("Technically, he can't hit rock bottom. He lives below it.", 22, Color("#cbbde6"))
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.modulate.a = 0.0
	v.add_child(_sub)
	_hint = UI.label("Tap to begin" if Touch.enabled else "Press any key", 17, Color("#cbbde6"))
	add_child(_hint)
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = -100
	_hint.offset_right = 100
	_hint.offset_top = -60
	_hint.offset_bottom = -30
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Sfx.track("menu")

func _process(delta: float) -> void:
	if _setup_open:
		return
	_t += delta
	_focused_for = _focused_for + delta if get_window().has_focus() else 0.0
	_dark.modulate.a = 1.0 - clampf(_t / 1.6, 0.0, 1.0) * 0.85
	if _t >= 1.0 and not _played:
		_played = true
		Sfx.play("tartarus", 0.7)
	_title.modulate.a = clampf((_t - 1.0) * 1.6, 0.0, 1.0)
	_sub.modulate.a = clampf((_t - 1.6) * 2.0, 0.0, 1.0)
	_hint.modulate.a = 0.5 + 0.5 * sin(_t * 3.0)
	# No auto-advance: the splash waits for the player (handy for recording).

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and OS.has_feature("android"):
		# Back at the very first screen leaves the app.
		get_tree().quit()
		return
	if _setup_open:
		return
	# Only a press made while the game window is focused moves on (clicking
	# into an unfocused window just focuses it).
	_try_begin(event)

## Taps and clicks are caught before the GUI (the backdrop controls would
## otherwise swallow them and nothing would ever reach _unhandled_input).
func _input(event: InputEvent) -> void:
	if _setup_open or _done:
		return
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		_try_begin(event)

func _try_begin(event: InputEvent) -> void:
	# Only a press made while the game window is focused moves on (clicking
	# into an unfocused window just focuses it). Phones have no such thing.
	if not Touch.enabled and (not get_window().has_focus() or _focused_for < 0.25):
		return
	var any := event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch
	if any and event.is_pressed() and not event.is_echo() and _t > 0.2:
		get_viewport().set_input_as_handled()
		_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	if not bool(Persist.settings.get("first_launch_done", false)):
		_first_launch()
	else:
		main.transition_to("menu")

func _first_launch() -> void:
	_setup_open = true
	add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.custom_minimum_size = Vector2(460, 0)
	v.add_child(UI.banner("Before the judgment begins", 20))
	v.add_child(_slider_row("Master volume", "master", 0.0, 1.0, 0.05))
	if UI.TEXT_SCALE_ENABLED:
		v.add_child(_slider_row("Text size", "text_scale", 0.85, 1.5, 0.05))
	v.add_child(_check_row("Reduced motion", "reduced_motion"))
	v.add_child(_check_row("Reduced flashing", "reduced_flashes"))
	var b := UI.button("Enter the Underworld", func() -> void:
		Prefs.set_value("first_launch_done", true)
		main.transition_to("menu"), 260)
	v.add_child(b)
	UI.center_in(self, UI.skinned(v, "modal_frame"))
	b.grab_focus.call_deferred()

func _slider_row(text: String, key: String, lo: float, hi: float, stepv: float) -> Control:
	var h := UI.hbox(10)
	var l := UI.label(text, 15)
	l.custom_minimum_size.x = 170
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = stepv
	s.value = float(Prefs.s(key))
	s.custom_minimum_size = Vector2(240, 24)
	s.value_changed.connect(func(val: float) -> void: Prefs.set_value(key, val))
	h.add_child(s)
	return h

func _check_row(text: String, key: String) -> Control:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = bool(Prefs.s(key))
	c.toggled.connect(func(on: bool) -> void: Prefs.set_value(key, on))
	return c
