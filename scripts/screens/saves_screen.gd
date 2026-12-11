extends GrimoireScreen
## Save slots: separate save files, each with its own progress, Legacy,
## unlocks, Chronicle, tilesets and run in progress (settings are shared).
## Load / start a slot, rename, copy into an empty slot, delete (with a
## confirmation; the slot in use cannot be deleted). See Persist.*_slot.

func setup(args: Dictionary) -> void:
	back_target = String(args.get("back", "menu"))
	card_w = 580.0
	build_grimoire("Save Slots", "Separate save files: each keeps its own progress, Legacy, unlocks, Chronicle and its own tilesets.", [], false)
	_open("slots")

func _fill_page(_id: String) -> void:
	_page_title.text = "SAVE SLOTS"
	var cur := Persist.current_slot()
	var head := UI.label("In use: %s" % Persist.profile.get("name", "Save %d" % cur), 17, UI.GOLD, true)
	_filters.add_child(head)
	_grid.columns = 1
	var focus: Control = null
	for n in range(1, Persist.SLOTS + 1):
		var info := Persist.slot_info(n)
		var acts := UI.hbox(6)
		var slot := n
		if info.is_empty():
			acts.add_child(_small("New game", func() -> void: _load(slot), 130))
			_card(UI.tex("res://assets/icons/extra/grimoire.png"), "Slot %d — empty" % n, Color("#9d90bd"), "", "Start fresh: no Legacy, no unlocks, a clean Chronicle.", false, "", true, acts)
			continue
		if n == cur:
			var on := UI.label("IN USE", 15, UI.GOLD, true)
			on.custom_minimum_size = Vector2(90, 34)
			on.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			acts.add_child(on)
		else:
			var lb := _small("Load", func() -> void: _load(slot), 90)
			acts.add_child(lb)
			if focus == null:
				focus = lb
		acts.add_child(_small("Rename", func() -> void: _rename(slot), 100))
		if Persist.first_empty_slot() > 0:
			acts.add_child(_small("Copy", func() -> void:
				var to := Persist.first_empty_slot()
				if Persist.copy_slot(slot, to):
					Sfx.play("commit")
					main.show_toast("Copied into slot %d." % to)
				_open("slots"), 80))
		if n != cur:
			acts.add_child(_small("Delete", func() -> void: _confirm_delete(slot), 90))
		var played := ""
		if int(info.get("played", 0)) > 0:
			played = Time.get_datetime_string_from_unix_time(int(info["played"])).replace("T", " ").left(16)
		var tags := "Slot %d%s" % [n, (" · last played " + played) if played != "" else ""]
		var desc := "Legacy %d · runs %d · wins %d · Chronicle %d / %d · achievements %d · tilesets %d%s" % [int(info.get("legacy", 0)), int(info.get("runs", 0)), int(info.get("wins", 0)),
			int(info.get("chapters", 0)), ContentDB.db().chapter_order.size(), int(info.get("achievements", 0)), int(info.get("tilesets", 1)),
			"\n[color=#8fe9ff]A run is in progress.[/color]" if bool(info.get("run", false)) else ""]
		if bool(info.get("damaged", false)):
			desc = "[color=#ff8a7a]This save could not be read.[/color]"
		_card(UI.tex("res://assets/icons/extra/soulgem.png"), String(info.get("name", "Save %d" % n)), UI.GOLD if n == cur else LIGHT, tags, desc, false, "", true, acts)
	if focus != null:
		focus.grab_focus.call_deferred()

func _small(text: String, cb: Callable, w: int) -> Button:
	var b := UI.button(text, cb, w)
	_plate_button(b, "setup/back_button", 14)
	b.custom_minimum_size = Vector2(w, 34)
	return b

func _load(n: int) -> void:
	Sfx.play("commit")
	Persist.switch_slot(n)
	main.show_toast("Now playing: %s" % Persist.profile.get("name", "Save %d" % n))
	main.show_screen("menu")

func _modal(title: String, body: Control, ok_text: String, ok: Callable) -> void:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(o)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.banner(title, 20))
	v.add_child(body)
	var h := UI.hbox(10)
	var cancel := UI.button("Cancel", func() -> void: o.queue_free(), 160)
	h.add_child(cancel)
	h.add_child(UI.button(ok_text, func() -> void:
		ok.call()
		o.queue_free()
		_open("slots"), 160))
	v.add_child(h)
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	cancel.grab_focus.call_deferred()

func _rename(n: int) -> void:
	var e := LineEdit.new()
	e.text = String(Persist.slot_info(n).get("name", "Save %d" % n))
	e.max_length = 24
	e.custom_minimum_size = Vector2(320, 36)
	e.add_theme_stylebox_override("normal", UI.sbox("setup/seed_field", Color.WHITE, Vector4(8, 0, 8, 0)))
	e.add_theme_stylebox_override("focus", UI.sbox("setup/seed_field", Color(1.2, 1.15, 1.3), Vector4(8, 0, 8, 0)))
	_modal("Rename the save", e, "Rename", func() -> void: Persist.rename_slot(n, e.text))
	e.grab_focus.call_deferred()

func _confirm_delete(n: int) -> void:
	var l := UI.label("\"%s\" and its run in progress will be gone for good." % Persist.slot_info(n).get("name", "Save %d" % n), 15)
	_modal("Delete this save?", l, "Delete", func() -> void:
		Persist.delete_slot(n)
		Sfx.play("tartarus"))
