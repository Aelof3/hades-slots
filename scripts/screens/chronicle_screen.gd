extends ScreenBase
## Story mode: the Chronicle of catastrophes. Chapters unlock in order and
## escalate in volume and difficulty. Each chapter is a short run of waves
## with its own narration, conditions and starting kit.

var _list: VBoxContainer
var _detail: VBoxContainer
var _selected := ""
var _detail_scroll: ScrollContainer

func setup(args: Dictionary) -> void:
	fixed_body = true
	build("The Chronicle of the Dead", 1180, "Flood, war, famine and plague: judge history's dead, age by age. Each catastrophe is larger than the last.")
	var db := ContentDB.db()
	var cols := UI.hbox(14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = UI.vbox(4)
	_list.custom_minimum_size.x = 380
	if Touch.enabled:
		# Keep the chapter picker in reach when reading a long chapter.
		var nav := ScrollContainer.new()
		nav.custom_minimum_size.x = 402
		nav.follow_focus = true
		nav.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nav.add_child(_list)
		cols.add_child(nav)
	else:
		cols.add_child(_list)
	_detail = UI.vbox(6)
	_detail.custom_minimum_size.x = 720
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Touch.enabled:
		_detail_scroll = ScrollContainer.new()
		_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_detail_scroll.follow_focus = true
		var panel := UI.skinned(_detail, "panel_square")
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_detail_scroll.add_child(panel)
		cols.add_child(_detail_scroll)
	else:
		cols.add_child(UI.skinned(_detail, "panel_square"))
	body.add_child(cols)
	_selected = String(args.get("select", ""))
	if _selected == "" or not Chronicle.is_unlocked(Persist.profile, _selected):
		for id in db.chapter_order:
			if Chronicle.is_unlocked(Persist.profile, id):
				_selected = id
				if not Chronicle.is_cleared(Persist.profile, id):
					break
	_refresh()

func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var db := ContentDB.db()
	var prof := Persist.profile
	var n := 0
	for id in db.chapter_order:
		n += 1
		var c := db.chapter(id)
		var open := Chronicle.is_unlocked(prof, id)
		var done := Chronicle.is_cleared(prof, id)
		var b := Button.new()
		if Touch.enabled:
			b.custom_minimum_size.y = 64
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.toggle_mode = true
		b.button_pressed = id == _selected
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s. %s" % [UI.roman(n), c["title"]] if open else "%s. ? ? ?" % UI.roman(n)
		b.icon = UI.ui_tex("icon_check") if done else (UI.ui_tex("btn_play") if open else UI.ui_tex("btn_stop"))
		b.disabled = not open
		b.tooltip_text = "%s - %d souls" % [c["era"], Chronicle.total_souls(id)] if open else "Clear the previous chapter to reveal this one."
		b.pressed.connect(func() -> void:
			Sfx.play("ui")
			_selected = id
			_refresh())
		_list.add_child(b)
		if id == _selected:
			b.grab_focus.call_deferred()
	_show_detail()

func _show_detail() -> void:
	if _detail_scroll != null:
		_detail_scroll.scroll_vertical = 0
	for c in _detail.get_children():
		c.queue_free()
	if _selected == "":
		return
	var db := ContentDB.db()
	var c := db.chapter(_selected)
	var idx := db.chapter_order.find(_selected) + 1
	_detail.add_child(UI.banner("CHAPTER %s - %s" % [UI.roman(idx), String(c["title"]).to_upper()], 18))
	# The chapter's card beside its era and summary.
	var head := UI.hbox(14)
	if c.has("card") and ResourceLoader.exists(String(c["card"])):
		var art := TextureRect.new()
		art.texture = UI.tex(String(c["card"]))
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size = Vector2(150, 150)
		head.add_child(art)
	var hv := UI.vbox(4)
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_child(UI.label("%s  -  %s" % [c["era"], c["place"]], 15, UI.CYAN, true))
	var sm := UI.rich("[i]%s[/i]" % c["summary"], 15)
	sm.custom_minimum_size.x = 516
	hv.add_child(sm)
	head.add_child(hv)
	_detail.add_child(head)
	_detail.add_child(UI.divider())
	var waves := db.chapter_waves(_selected)
	var total := 0
	for i in waves.size():
		var w: Dictionary = waves[i]
		total += int(w["target"])
		var names: PackedStringArray = []
		for cid: Variant in w["conditions"]:
			names.append(String(db.conditions[cid]["name"]))
		var r := UI.rich("[b]Wave %s - %s[/b]: [color=#f4c95d]%s souls[/color] in [color=#7fe6ff]%d spins[/color]  [color=#9d90bd](%s)[/color]" % [
			str(i + 1), w["name"], UI.big(int(w["target"])), int(w["spins"]), ", ".join(names)], 14)
		r.custom_minimum_size.x = 680
		_detail.add_child(r)
	_detail.add_child(UI.label("Total souls to save: %s    Legacy on first clear: +%d" % [UI.big(total), int(c.get("legacy", 0))], 14, UI.TEXT))
	var gifts := Loadout.chapter_gifts(_selected)
	if gifts != "":
		var g := UI.rich("[color=#9d90bd]Clearing it unlocks in Play the Odds:[/color] [color=#8fe9ff]%s[/color]" % gifts, 14)
		g.fit_content = true
		g.custom_minimum_size.x = 516
		_detail.add_child(g)
	var kit: Dictionary = c.get("kit", {})
	var items: PackedStringArray = []
	var counts := {}
	for uid: Variant in (kit.get("upgrades", []) as Array) + (kit.get("edits", []) as Array):
		counts[uid] = int(counts.get(uid, 0)) + 1
	for uid: Variant in counts:
		var nm := String(db.upgrade(String(uid)).get("name", uid))
		items.append(nm if int(counts[uid]) == 1 else "%s x%d" % [nm, int(counts[uid])])
	var kit_text := "%d Soul Points" % int(kit.get("grace", 0))
	if not items.is_empty():
		kit_text += ", " + ", ".join(items)
	var kl := UI.label("The machine you inherit for this age: %s" % kit_text, 13, UI.DIM)
	kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kl.custom_minimum_size.x = 680
	_detail.add_child(kl)
	if Chronicle.is_cleared(Persist.profile, _selected):
		_detail.add_child(UI.label("Cleared. Best salvation: %d souls." % Chronicle.best(Persist.profile, _selected), 14, Color("#8be38b"), true))
	var h: BoxContainer = (UI.vbox(8) as BoxContainer) if Touch.enabled else (UI.hbox(10) as BoxContainer)
	var begin := UI.button("Begin this chapter" if not Chronicle.is_cleared(Persist.profile, _selected) else "Replay this chapter", _start.bind(false), 260)
	begin.icon = UI.ui_tex("btn_play")
	begin.add_theme_stylebox_override("normal", UI.skin("btn_danger"))
	begin.add_theme_stylebox_override("hover", UI.skin("btn_danger", UI.HOVER_MOD))
	h.add_child(begin)
	if CUTSCENE.has_cutscene(_selected):
		var cs := UI.button("Watch the opening", func() -> void: main.show_screen("cutscene", {"chapter": _selected, "then": "chronicle"}), 200)
		cs.tooltip_text = "Replay this chapter's opening cutscene."
		h.add_child(cs)
	if Chronicle.is_cleared(Persist.profile, _selected):
		var pr := UI.button("Practice", _start.bind(true), 160)
		pr.tooltip_text = "Practice runs award no Legacy or achievements."
		h.add_child(pr)
	_detail.add_child(h)

func _start(practice: bool) -> void:
	if Game.has_continue():
		_confirm_abandon(practice)
		return
	Game.new_story(_selected, -1, practice)
	_play_opening()

## Each chapter opens with its cutscene (screens/cutscene.gd), then the run.
func _play_opening() -> void:
	if CUTSCENE.has_cutscene(_selected):
		main.show_screen("cutscene", {"chapter": _selected, "then": "run"})
	else:
		main.go_to_run()

const CUTSCENE := preload("res://scripts/screens/cutscene.gd")

func _confirm_abandon(practice: bool) -> void:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(o)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.banner("Abandon the current run?", 20))
	v.add_child(UI.label("A run is in progress. Beginning this chapter ends it without Legacy.", 15))
	var h := UI.hbox(10)
	var keep := UI.button("Keep my run", func() -> void: o.queue_free(), 200)
	h.add_child(keep)
	h.add_child(UI.button("Abandon and begin", func() -> void:
		Game.continue_run()
		Game.abandon_run()
		Game.new_story(_selected, -1, practice)
		_play_opening(), 220))
	v.add_child(h)
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	keep.grab_focus.call_deferred()
