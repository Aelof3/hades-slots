extends GrimoireScreen
## Threads of Fate (save slots): separate save files, each with its own progress, Legacy,
## unlocks, Chronicle, tilesets and run in progress (settings are shared).
## Load / start a slot, rename, copy into an empty slot, delete (with a
## confirmation; the slot in use cannot be deleted). See Persist.*_slot.

func setup(args: Dictionary) -> void:
	back_target = String(args.get("back", "menu"))
	card_w = 580.0
	build_grimoire("Threads of Fate", "Each thread is a separate save file with its own progress, Legacy, unlocks, Chronicle and tilesets.", [], false)
	_open("slots")

func _fill_page(_id: String) -> void:
	_page_title.text = "THREADS OF FATE"
	var cur := Persist.current_slot()
	if Touch.enabled:
		_thread_width = floorf((design_w() - 144.0) / 3.0)
	var head := UI.label("Following: %s" % Persist.profile.get("name", Persist.default_name(cur)), 17, UI.GOLD, true)
	UI.fit_width(head, 750.0 if Touch.enabled else 230.0)
	# Never wider than its slot (long thread names shrink into it).
	head.clip_text = true
	head.custom_minimum_size.x = 750.0 if Touch.enabled else 230.0
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.fit_width(_page_title, 340.0)
	_filters.add_child(head)
	_grid.columns = 3 if Touch.enabled else Persist.SLOTS
	_grid.add_theme_constant_override("h_separation", 10)
	var focus: Control = null
	for n in range(1, Persist.SLOTS + 1):
		var b := _thread_card(n, cur)
		if focus == null and b != null:
			focus = b
	if focus != null:
		focus.grab_focus.call_deferred()

var _thread_width := 228.0

## One thread as a gate like the Elysium / Asphodel / Tartarus portals: the
## nameplate carries its name, the painted arch its overall progress (the
## thread in use opens on Elysium, others on Asphodel, an unspun one is a
## faded Asphodel, a damaged save Tartarus), a plaque below lists progress
## and time played, then the actions. Returns the button to focus first.
func _thread_card(n: int, cur: int) -> Button:
	var info := Persist.slot_info(n)
	var empty := info.is_empty()
	var damaged := bool(info.get("damaged", false))
	var slot := n
	var col := UI.vbox(6)
	col.custom_minimum_size = Vector2(_thread_width, 0)
	var gate := Portal.new()
	gate.setup("tartarus" if damaged else ("elysium" if n == cur else "asphodel"))
	gate.custom_minimum_size = Vector2(_thread_width, 206)
	gate.set_title(String(info.get("name", Persist.default_name(n))) if not empty else Persist.default_name(n))
	if empty:
		gate.modulate = Color(0.62, 0.6, 0.72)
	if n != cur and not damaged:
		gate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		gate.mouse_entered.connect(func() -> void: gate.pulse = 0.6)
		gate.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				# A cancelled scroll sends a release outside the original control.
				if e.pressed == Touch.enabled or not Rect2(Vector2.ZERO, gate.size).has_point(e.position):
					return
				_load(slot))
	col.add_child(gate)
	# Progress inside the arch.
	var inside := UI.vbox(0)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.position = Vector2(28, 122)
	inside.size = Vector2(_thread_width - 56, 76)
	inside.alignment = BoxContainer.ALIGNMENT_END
	gate.add_child(inside)
	if empty:
		inside.add_child(_center(UI.heading("UNSPUN", 20, Color("#e6dcff"))))
	elif damaged:
		inside.add_child(_center(UI.heading("FRAYED", 20, Color("#ff8a7a"))))
	else:
		var pct := int(info.get("progress", 0))
		var big := UI.number("%d%%" % pct, 30, Color.WHITE, 7)
		big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inside.add_child(big)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 100
		bar.value = pct
		bar.custom_minimum_size = Vector2(0, 12)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_child(bar)
	# The plaque.
	var plaque := PanelContainer.new()
	plaque.add_theme_stylebox_override("panel", UI.sbox("setup/briefing_panel", Color(0.9, 0.85, 1.0), Vector4(12, 12, 12, 10)))
	plaque.custom_minimum_size = Vector2(_thread_width, 128)
	var t := ""
	if empty:
		t = "[color=#9d90bd]A new save: no Legacy, no unlocks, a clean Chronicle.[/color]"
	elif damaged:
		t = "[color=#ff8a7a]This save could not be read.[/color]"
	else:
		var played := ""
		if int(info.get("played", 0)) > 0:
			played = Time.get_datetime_string_from_unix_time(int(info["played"])).left(10)
		@warning_ignore("static_called_on_instance")
		var played_for: String = Persist.playtime_text(float(info.get("playtime", 0.0)))
		var lines: Array[String] = [
			"[color=#9d90bd]Time played[/color]  [b]%s[/b]" % played_for,
			"[color=#9d90bd]Chronicle[/color]  [b]%d / %d[/b]" % [int(info.get("chapters", 0)), ContentDB.db().chapter_order.size()],
			"[color=#9d90bd]Achievements[/color]  [b]%d / %d[/b]" % [int(info.get("achievements", 0)), ContentDB.db().achievement_order.size()],
			"[color=#9d90bd]Runs won[/color]  [b]%d / %d[/b]" % [int(info.get("wins", 0)), int(info.get("runs", 0))],
			"[color=#9d90bd]Legacy[/color]  [b]%d[/b]   [color=#9d90bd]Tilesets[/color]  [b]%d[/b]" % [int(info.get("legacy", 0)), int(info.get("tilesets", 1))],
		]
		if played != "":
			lines.append("[color=#9d90bd]Last played %s[/color]" % played)
		if bool(info.get("run", false)):
			lines.append("[color=#8fe9ff]A run is in progress.[/color]")
		t = "\n".join(lines)
	var rt := UI.rich(t, 14)
	rt.fit_content = true
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		rt.add_theme_font_size_override(k, UI.fs_cap(14, 1.3))
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plaque.add_child(rt)
	col.add_child(plaque)
	# Actions.
	var acts := GridContainer.new()
	acts.columns = 2
	acts.add_theme_constant_override("h_separation", 6)
	acts.add_theme_constant_override("v_separation", 6)
	var first: Button = null
	var bw := int((_thread_width - 6) / 2)
	if empty:
		acts.columns = 1
		first = _small("Spin thread", func() -> void: _load(slot), int(_thread_width))
		acts.add_child(first)
	else:
		if n != cur and not damaged:
			first = _small("Follow", func() -> void: _load(slot), bw)
			acts.add_child(first)
		if not damaged:
			acts.add_child(_small("Rename", func() -> void: _rename(slot), bw))
		if Persist.first_empty_slot() > 0 and not damaged:
			acts.add_child(_small("Copy", func() -> void:
				var to := Persist.first_empty_slot()
				if Persist.copy_slot(slot, to):
					Sfx.play("commit")
					main.show_toast("Copied into %s." % Persist.default_name(to))
				_reopen(), bw))
	col.add_child(acts)
	if not empty:
		# Sever: clears this save (the one in use too; see Persist.sever_slot).
		var sev := _small("Sever thread", func() -> void: _confirm_delete(slot), int(_thread_width))
		sev.add_theme_color_override("font_color", Color("#ff8a7a"))
		col.add_child(sev)
	_grid.add_child(col)
	return first

func _center(c: Control) -> Control:
	if c is Label:
		(c as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return c

func _small(text: String, cb: Callable, w: int) -> Button:
	var b := UI.button(text, cb, w)
	_plate_button(b, "setup/back_button", 14)
	# Five cards share the width: the buttons must not widen them.
	UI.fit_width(b, float(w) - 16.0)
	b.custom_minimum_size = Vector2(w, 58 if Touch.enabled else 34)
	return b

func _load(n: int) -> void:
	Sfx.play("commit")
	Persist.switch_slot(n)
	main.show_toast("Now following: %s" % Persist.profile.get("name", Persist.default_name(n)))
	main.show_screen("menu")

func _modal(title: String, p_body: Control, ok_text: String, ok: Callable) -> void:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(o)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.banner(title, 20))
	v.add_child(p_body)
	var h := UI.hbox(10)
	var cancel := UI.button("Cancel", func() -> void: o.queue_free(), 160)
	h.add_child(cancel)
	h.add_child(UI.button(ok_text, func() -> void:
		ok.call()
		o.queue_free()
		_reopen(), 160))
	v.add_child(h)
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	cancel.grab_focus.call_deferred()

func _rename(n: int) -> void:
	var e := LineEdit.new()
	e.text = String(Persist.slot_info(n).get("name", Persist.default_name(n)))
	e.max_length = 24
	e.custom_minimum_size = Vector2(420, 60) if Touch.enabled else Vector2(320, 36)
	e.add_theme_stylebox_override("normal", UI.sbox("setup/seed_field", Color.WHITE, Vector4(8, 0, 8, 0)))
	e.add_theme_stylebox_override("focus", UI.sbox("setup/seed_field", Color(1.2, 1.15, 1.3), Vector4(8, 0, 8, 0)))
	_modal("Rename the thread", e, "Rename", func() -> void: Persist.rename_slot(n, e.text))
	e.grab_focus.call_deferred()

func _confirm_delete(n: int) -> void:
	var nm := String(Persist.slot_info(n).get("name", Persist.default_name(n)))
	var more := ""
	if n == Persist.current_slot():
		more = "\nYou are following this thread: you will follow the next one left, or a fresh Thread I."
	var l := UI.label("Atropos will sever \"%s\": its progress, Legacy, tilesets and run in progress will be gone for good.%s" % [nm, more], 15)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(460, 0)
	_modal("Sever this thread?", l, "Sever", func() -> void:
		var was_current := n == Persist.current_slot()
		Persist.sever_slot(n)
		Sfx.play("tartarus")
		if was_current:
			main.show_toast("Thread severed. Now following: %s" % Persist.profile.get("name", Persist.default_name(Persist.current_slot()))))
