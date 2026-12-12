extends ScreenBase
## Audio, display, accessibility, gameplay presentation and key remapping.
## None of these change game logic; animation speed only affects presentation.

var _waiting_action := ""
var _bind_buttons: Dictionary = {}

func setup(args: Dictionary) -> void:
	back_target = String(args.get("back", "menu"))
	build("Settings", 900, "Sound, display, controls and accessibility, shared by every Thread of Fate.")
	_h("Audio")
	_slider("Master volume", "master", 0.0, 1.0, 0.05, "btn_sound", "btn_mute")
	_slider("Music volume", "music", 0.0, 1.0, 0.05, "btn_music", "btn_music_off")
	_slider("Effects volume", "sfx", 0.0, 1.0, 0.05, "btn_headphones", "btn_mute")
	var rs_row := UI.hbox(10)
	var rl := UI.label("Reel sound", 15)
	rl.custom_minimum_size.x = 220
	rs_row.add_child(rl)
	var opt := OptionButton.new()
	var keys: Array = Sfx.REEL_PRESETS.keys()
	for i in keys.size():
		opt.add_item(String(Sfx.REEL_PRESETS[keys[i]]), i)
		if keys[i] == Sfx.reel_preset():
			opt.select(i)
	opt.custom_minimum_size = Vector2(280, 60) if Touch.enabled else Vector2(220, 0)
	opt.item_selected.connect(func(i: int) -> void:
		Prefs.set_value("reel_sound", String(keys[i]))
		_preview_reel())
	rs_row.add_child(opt)
	rs_row.add_child(UI.button("Preview", _preview_reel, 120))
	body.add_child(rs_row)
	if not OS.has_feature("mobile"):
		_h("Display")
		_fullscreen_row()
	if UI.TEXT_SCALE_ENABLED:
		_slider("Text size", "text_scale", 0.85, 1.5, 0.05)
	_h("Accessibility")
	_check("Reduced motion", "reduced_motion")
	_check("Reduced flashing", "reduced_flashes")
	_check("Screen shake", "screen_shake")
	_check("Text labels on symbols", "symbol_labels")
	_h("Gameplay presentation")
	_slider("Animation speed", "anim_speed", 0.5, 3.0, 0.25)
	_check("Quick resolution (near-instant spins)", "quick_resolve")
	_check("Confirm large commitments", "confirm_large")
	_check("Show odds while committing", "show_odds")
	body.add_child(UI.label("Replay the hands-on tutorial any time with How to Play on the main menu.", 13, UI.DIM))
	if Persist.is_unlocked("cosmetic_gold_crown"):
		_check("Gilded Crown cosmetic", "cosmetic_gold_crown")
	# Key bindings need a keyboard (not on phones and tablets).
	if not OS.has_feature("mobile"):
		_controls()
	# Everything back to how the game ships (last, on every platform).
	_h("Defaults")
	var rd := UI.button("Reset to defaults", _confirm_defaults, 240)
	rd.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body.add_child(rd)

func _controls() -> void:
	_h("Controls")
	body.add_child(UI.label("Select an action, then press the new key. Escape cancels.", 13, UI.DIM))
	for action: String in Prefs.ACTION_ORDER:
		var h := UI.hbox(10)
		var l := UI.label(String(Prefs.ACTIONS[action]["label"]), 15)
		l.custom_minimum_size.x = 220
		h.add_child(l)
		var b := UI.button(Prefs.key_label(action), func() -> void: _begin_rebind(action), 160)
		_bind_buttons[action] = b
		h.add_child(b)
		body.add_child(h)
	body.add_child(UI.button("Reset controls", func() -> void:
		Prefs.reset_bindings()
		_relabel(), 200))

## Settings that are progress or bookkeeping, not preferences: kept.
const KEEP := ["slot", "first_launch_done", "tutorial_done", "test_slot_made"]

func _confirm_defaults() -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	layer.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.label("Reset every setting?", 22, UI.GOLD, true))
	var t := UI.label("Sound, display, accessibility, presentation and controls go back to their defaults. Your Threads of Fate are not touched.", 15)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 460
	v.add_child(t)
	var h := UI.hbox(10)
	var keep := UI.button("Keep them", func() -> void: layer.queue_free(), 180)
	h.add_child(keep)
	h.add_child(UI.button("Reset", func() -> void:
		var kept := {}
		for k: String in KEEP:
			if Persist.settings.has(k):
				kept[k] = Persist.settings[k]
		Persist.settings = Persist.DEFAULT_SETTINGS.duplicate(true)
		if OS.has_feature("mobile"):
			Persist.settings["text_scale"] = 1.4
		for k: String in kept:
			Persist.settings[k] = kept[k]
		Persist.save_settings()
		Prefs.apply_all()
		Sfx.play("ui")
		main.show_screen("settings", {"back": back_target})
		main.show_toast("Settings restored to their defaults."), 180))
	v.add_child(h)
	UI.center_in(layer, UI.skinned(v, "modal_frame"))
	keep.grab_focus.call_deferred()

## Plays the chosen reel sound like a short spin: whir, ticks, then a clunk.
func _preview_reel() -> void:
	Sfx.reel_start()
	for i in 14:
		Sfx.reel_tick(0.9 + i * 0.02)
		await get_tree().create_timer(0.06 + i * 0.012).timeout
		if not is_inside_tree():
			Sfx.reel_stop()
			return
	Sfx.reel_stop()
	Sfx.play("stop")

func _h(t: String) -> void:
	body.add_child(UI.label(t, 20, UI.GOLD, true))
	body.add_child(UI.divider())

func _slider(text: String, key: String, lo: float, hi: float, st: float, icon_on: String = "", icon_off: String = "") -> void:
	var h := UI.hbox(10)
	var s := HSlider.new()
	if icon_on != "":
		# Speaker/music icon: click to mute, click again to restore the previous level.
		var muted := float(Prefs.s(key)) <= 0.001
		var ib := UI.icon_button(icon_off if muted else icon_on, func() -> void: pass, "Mute / unmute", 58 if Touch.enabled else 32)
		ib.pressed.connect(func() -> void:
			var cur := float(Prefs.s(key))
			if cur > 0.001:
				set_meta("restore_" + key, cur)
				Prefs.set_value(key, 0.0)
			else:
				Prefs.set_value(key, float(get_meta("restore_" + key, 0.8)))
			s.set_value_no_signal(float(Prefs.s(key)))
			ib.icon = UI.ui_tex(icon_off if float(Prefs.s(key)) <= 0.001 else icon_on))
		h.add_child(ib)
	else:
		var pad := Control.new()
		pad.custom_minimum_size.x = 58 if Touch.enabled else 32
		h.add_child(pad)
	var l := UI.label(text, 15)
	l.custom_minimum_size.x = 285 if Touch.enabled else 190
	h.add_child(l)
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = float(Prefs.s(key))
	s.custom_minimum_size = Vector2(520, 64) if Touch.enabled else Vector2(300, 24)
	var val := UI.label("%.2f" % s.value, 14, UI.DIM)
	s.value_changed.connect(func(v: float) -> void:
		val.text = "%.2f" % v)
	s.drag_ended.connect(func(_c: bool) -> void: Prefs.set_value(key, s.value))
	s.focus_exited.connect(func() -> void:
		if not is_equal_approx(float(Prefs.s(key)), s.value):
			Prefs.set_value(key, s.value))
	h.add_child(s)
	h.add_child(val)
	body.add_child(h)

func _check(text: String, key: String) -> void:
	var c := CheckButton.new()
	c.text = text
	if Touch.enabled:
		c.custom_minimum_size.y = 62
	c.button_pressed = bool(Prefs.s(key))
	c.toggled.connect(func(on: bool) -> void: Prefs.set_value(key, on))
	body.add_child(c)

func _begin_rebind(action: String) -> void:
	_waiting_action = action
	(_bind_buttons[action] as Button).text = "Press a key..."

func _relabel() -> void:
	for a: String in _bind_buttons:
		(_bind_buttons[a] as Button).text = Prefs.key_label(a)

func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not (event is InputEventKey) or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	var k := (event as InputEventKey).physical_keycode
	if k != KEY_ESCAPE:
		Prefs.rebind(_waiting_action, k)
	_waiting_action = ""
	_relabel()

func _unhandled_input(event: InputEvent) -> void:
	if _waiting_action != "":
		return
	super._unhandled_input(event)

func _fullscreen_row() -> void:
	var fs_row := UI.hbox(8)
	fs_row.add_child(UI.icon_button("btn_fullscreen", func() -> void:
		Prefs.set_value("fullscreen", not bool(Prefs.s("fullscreen")))
		main.show_screen("settings", {"back": back_target}), "Toggle fullscreen", 32))
	var fs_check := CheckButton.new()
	fs_check.text = "Fullscreen"
	fs_check.button_pressed = bool(Prefs.s("fullscreen"))
	fs_check.toggled.connect(func(on: bool) -> void: Prefs.set_value("fullscreen", on))
	fs_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fs_row.add_child(fs_check)
	body.add_child(fs_row)
