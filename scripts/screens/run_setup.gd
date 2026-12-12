extends Control
## "Prepare the Judgment" (prepare-the-judgment-design-1.png): choose machine,
## difficulty and (once unlocked) a starting pact; the first round's target,
## spins, condition and objective are previewed before confirming.
## Built on the setup sheet pieces (assets/ui/screens/setup/*).

var main: Node
var machine := "judgment"
var difficulty := "mortal"
var pact := "none"
var seed_value := 0
var _seed_edit: LineEdit
var _machine_box: VBoxContainer
var _diff_box: VBoxContainer
var _pact_box: VBoxContainer
var _brief_title: Label
var _brief_souls: Label
var _brief_spins: Label
var _brief_cond: RichTextLabel
var _brief_obj: RichTextLabel
var _begin: Button
var _endless: Button

const MACHINE_ART := {"judgment": "setup/judgment_engine", "ferryman": "setup/ferryman", "mourning": "setup/mourning", "infernal": "setup/infernal"}
const DIFF_ART := {"mortal": "setup/laurel", "judge": "setup/crown", "fated": "setup/eclipse"}
const LIGHT := Color("#e8dcff")

func setup(_args: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	seed_value = rng.randi() % 1000000000
	var bgr := TextureRect.new()
	bgr.texture = UI.tex("res://assets/source/background.png")
	Touch.full_bleed(bgr)
	bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bgr.modulate = Color(0.55, 0.5, 0.72)
	add_child(bgr)
	# Everything lives on a 1280x720 canvas centred in the window.
	var canvas := Control.new()
	canvas.size = Vector2(1280, 720)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var sizer := Control.new()
	sizer.custom_minimum_size = Vector2(1280, 720)
	sizer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(sizer)
	canvas.position = Vector2.ZERO
	sizer.add_child(canvas)

	# Title banner + subtitle.
	var title := UI.heading("Prepare the Judgment", 34)
	title.add_theme_font_size_override("font_size", UI.fs_cap(34, 1.1))
	var banner := _plate("setup/title_banner", title, Vector4(30, -2, 30, 0))
	banner.position = Vector2(340, 6)
	banner.size = Vector2(600, 58)
	canvas.add_child(banner)
	var sub := UI.label("Choose your tileset. Test your fate.", 19, Color("#d8cdee"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(340, 72)
	sub.size = Vector2(600, 28)
	canvas.add_child(sub)
	for side in [-1, 1]:
		var line := ColorRect.new()
		line.color = Color(UI.VIOLET, 0.6)
		line.size = Vector2(120, 2)
		line.position = Vector2(640 + side * 250 - (120 if side < 0 else 0), 86)
		canvas.add_child(line)

	_machine_box = UI.vbox(6)
	_diff_box = UI.vbox(8)
	_pact_box = UI.vbox(6)
	_section(canvas, "Tileset", _machine_box, Rect2(66, 118, 424, 348))
	_section(canvas, "Difficulty", _diff_box, Rect2(504, 118, 356, 348))
	_section(canvas, "Starting Pact", _pact_box, Rect2(874, 118, 342, 348))

	# Briefing: round I target, spins, condition and objective.
	var brief := Panel.new()
	brief.add_theme_stylebox_override("panel", UI.sbox("setup/briefing_panel"))
	brief.position = Vector2(66, 486)
	brief.size = Vector2(730, 184)
	canvas.add_child(brief)
	_brief_title = UI.heading("", 22, UI.GOLD)
	_brief_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_brief_title.position = Vector2(30, 14)
	_brief_title.size = Vector2(680, 30)
	brief.add_child(_brief_title)
	var gold_rule := ColorRect.new()
	gold_rule.color = Color(UI.GOLD, 0.45)
	gold_rule.position = Vector2(30, 46)
	gold_rule.size = Vector2(560, 1)
	brief.add_child(gold_rule)
	var soul_ic := UI.icon_rect(UI.tex("res://assets/icons/extra/soulgem.png"), 40)
	soul_ic.position = Vector2(40, 58)
	brief.add_child(soul_ic)
	_brief_souls = _stat_label()
	_brief_souls.position = Vector2(92, 60)
	brief.add_child(_brief_souls)
	var sep := ColorRect.new()
	_brief_sep = sep
	sep.color = Color(UI.VIOLET, 0.5)
	sep.position = Vector2(352, 58)
	sep.size = Vector2(2, 40)
	brief.add_child(sep)
	var spin_ic := UI.icon_rect(UI.stex("hud/controls_tray"), 60)
	spin_ic.position = Vector2(378, 54)
	_brief_spin_ic = spin_ic
	brief.add_child(spin_ic)
	_brief_spins = _stat_label()
	_brief_spins.position = Vector2(452, 60)
	brief.add_child(_brief_spins)
	var rule2 := ColorRect.new()
	rule2.color = Color(UI.VIOLET, 0.35)
	rule2.position = Vector2(30, 110)
	rule2.size = Vector2(660, 1)
	brief.add_child(rule2)
	_brief_cond = UI.rich("", 18)
	_brief_cond.position = Vector2(42, 116)
	_brief_cond.size = Vector2(660, 26)
	brief.add_child(_brief_cond)
	_brief_obj = UI.rich("", 17)
	_brief_obj.position = Vector2(42, 144)
	_brief_obj.size = Vector2(660, 26)
	brief.add_child(_brief_obj)

	# Seed, begin, back.
	var seed_lbl := UI.heading("Seed", 19, LIGHT)
	seed_lbl.position = Vector2(820, 488)
	seed_lbl.size = Vector2(70, 34)
	canvas.add_child(seed_lbl)
	_seed_edit = LineEdit.new()
	_seed_edit.text = str(seed_value)
	_seed_edit.add_theme_stylebox_override("normal", UI.sbox("setup/seed_field", Color.WHITE, Vector4(8, 0, 8, 0)))
	_seed_edit.add_theme_stylebox_override("focus", UI.sbox("setup/seed_field", Color(1.25, 1.2, 1.35), Vector4(8, 0, 8, 0)))
	_seed_edit.add_theme_font_override("font", UI.number_font())
	_seed_edit.add_theme_font_size_override("font_size", UI.fs(19))
	_seed_edit.add_theme_color_override("font_color", LIGHT)
	_seed_edit.position = Vector2(898, 488)
	_seed_edit.size = Vector2(250, 48 if Touch.enabled else 34)
	_seed_edit.text_changed.connect(func(t: String) -> void:
		if t.is_valid_int():
			seed_value = absi(t.to_int())
			_refresh())
	canvas.add_child(_seed_edit)
	var dice := Button.new()
	dice.tooltip_text = "Roll a new seed."
	dice.add_theme_stylebox_override("normal", UI.sbox("setup/back_button"))
	dice.add_theme_stylebox_override("hover", UI.sbox("setup/back_button", UI.HOVER_MOD))
	dice.add_theme_stylebox_override("pressed", UI.sbox("setup/back_button", UI.PRESS_MOD))
	dice.position = Vector2(1156, 486)
	dice.size = Vector2(52, 48 if Touch.enabled else 38)
	var dice_ic := UI.icon_rect(UI.stex("setup/dice"), 26)
	dice_ic.position = Vector2(13, 6)
	dice_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice.add_child(dice_ic)
	ControlFeedback.attach(dice)
	dice.pressed.connect(func() -> void:
		Sfx.play("flip")
		seed_value = randi() % 1000000000
		_seed_edit.text = str(seed_value)
		_refresh())
	canvas.add_child(dice)
	_begin = UI.button("✦  BEGIN THE JUDGMENT  ✦", _start)
	_begin.add_theme_stylebox_override("normal", UI.sbox("setup/start_button"))
	_begin.add_theme_stylebox_override("hover", UI.sbox("setup/start_button", UI.HOVER_MOD))
	_begin.add_theme_stylebox_override("focus", UI.sbox("setup/start_button", UI.HOVER_MOD))
	_begin.add_theme_stylebox_override("pressed", UI.sbox("setup/start_button", UI.PRESS_MOD))
	_begin.add_theme_stylebox_override("hover_pressed", UI.sbox("setup/start_button", UI.PRESS_MOD))
	_text_style(_begin, 24, Color("#ffe9b0"))
	UI.fit_width(_begin, 404.0 - 64.0)
	_begin.position = Vector2(812, 536)
	_begin.size = Vector2(404, 62)
	canvas.add_child(_begin)
	var back := UI.button("BACK", func() -> void: main.show_screen("menu"))
	back.add_theme_stylebox_override("normal", UI.sbox("setup/back_button"))
	back.add_theme_stylebox_override("hover", UI.sbox("setup/back_button", UI.HOVER_MOD))
	back.add_theme_stylebox_override("focus", UI.sbox("setup/back_button", UI.HOVER_MOD))
	back.add_theme_stylebox_override("pressed", UI.sbox("setup/back_button", UI.PRESS_MOD))
	back.add_theme_stylebox_override("hover_pressed", UI.sbox("setup/back_button", UI.PRESS_MOD))
	_text_style(back, 19, LIGHT)
	back.position = Vector2(818, 602 if Touch.enabled else 612)
	back.size = Vector2(392, 40)
	canvas.add_child(back)
	_endless = _switch("Endless: keep descending after round %d" % ContentDB.db().round_count())
	_endless.tooltip_text = "The Abyss: when the last round is won the run carries on, round after round, with ever higher targets and harsher conditions."
	_endless.position = Vector2(822, 664)
	canvas.add_child(_endless)
	_refresh()
	_begin.grab_focus.call_deferred()

func _stat_label() -> Label:
	var l := UI.label("", 26, LIGHT, true)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.09, 0.95))
	l.size = Vector2(250, 36)
	return l

func _text_style(b: Button, p_size: int, color: Color) -> void:
	b.add_theme_font_override("font", UI.title_font())
	b.add_theme_font_size_override("font_size", UI.fs(p_size))
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", UI.GOLD)
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.09, 0.95))

## A sheet piece holding a centred child.
func _plate(piece: String, child: Control, pad: Vector4 = Vector4.ZERO) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.sbox(piece, Color.WHITE, pad))
	p.add_child(child)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

## A framed section with its heading plaque straddling the top edge.
func _section(canvas: Control, title: String, box: VBoxContainer, r: Rect2) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.sbox("setup/briefing_panel", Color.WHITE, Vector4(10, 26, 10, 8)))
	panel.position = r.position
	panel.size = r.size
	panel.custom_minimum_size = r.size
	if Touch.enabled:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(box)
		panel.add_child(scroll)
	else:
		panel.add_child(box)
	canvas.add_child(panel)
	var head := _plate("setup/section_heading", UI.heading(title, 18, LIGHT), Vector4(18, -4, 18, -4))
	canvas.add_child(head)
	head.size = Vector2(220, 34)
	head.position = Vector2(r.position.x + (r.size.x - 220) * 0.5, r.position.y - 16)

## One choice: a framed button (gold when selected, greyed with a padlock
## when locked). big: the selected machine's tall card with its art.
var _brief_sep: ColorRect
var _brief_spin_ic: Control

## Keeps the spins figure clear of the souls figure (large text widens it).
func _place_brief_spins() -> void:
	# Large text: the two figures share the panel's width.
	UI.fit_width(_brief_souls, 270.0)
	UI.fit_width(_brief_spins, 170.0)
	UI.fit_rich_height(_brief_cond, 28.0)
	UI.fit_rich_height(_brief_obj, 28.0)
	var x := maxf(352.0, _brief_souls.position.x + _brief_souls.get_combined_minimum_size().x + 18.0)
	_brief_sep.position.x = x
	_brief_spin_ic.position.x = x + 26.0
	_brief_spins.position.x = x + 100.0

func _fit_later(h: Control, v: Control, nm: Label, d: Label) -> void:
	# After layout has given the labels their real width.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(h) and is_instance_valid(v):
		_fit_choice(h, v, nm, d)

## Shrinks a choice card's text until it fits the card (large text sizes).
func _fit_choice(h: Control, v: Control, nm: Label, d: Label) -> void:
	var n_size := nm.get_theme_font_size("font_size")
	var d_size := d.get_theme_font_size("font_size") if d != null else 0
	var guard := 0
	# The card itself (the row is anchored inside it and grows with its text).
	var room := (h.get_parent() as Control).size.y - h.offset_top + h.offset_bottom
	while v.get_combined_minimum_size().y > room and guard < 16:
		guard += 1
		if d != null and d_size > 11:
			d_size -= 1
			d.add_theme_font_size_override("font_size", d_size)
		elif n_size > 13:
			n_size -= 1
			nm.add_theme_font_size_override("font_size", n_size)
		else:
			break
		if guard % 2 == 0 and n_size > 14:
			n_size -= 1
			nm.add_theme_font_size_override("font_size", n_size)

func _choice(box: VBoxContainer, id: String, title: String, desc: String, art: String, unlocked: bool, selected: bool, cb: Callable, lock_hint: String, tall: float) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = selected
	b.disabled = not unlocked
	b.focus_mode = Control.FOCUS_ALL
	var piece := "setup/choice_selected" if selected else ("setup/choice_normal" if unlocked else "setup/choice_disabled")
	for st in ["normal", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, UI.sbox(piece))
	b.add_theme_stylebox_override("hover", UI.sbox(piece, UI.HOVER_MOD))
	b.add_theme_stylebox_override("focus", UI.sbox(piece, UI.HOVER_MOD))
	b.custom_minimum_size = Vector2(0, tall)
	b.tooltip_text = desc if unlocked else "%s\nUnlock in the Underworld: %s" % [desc, lock_hint]
	b.pressed.connect(func() -> void:
		Sfx.play("ui")
		cb.call(id))
	ControlFeedback.attach(b)
	var h := UI.hbox(12)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14
	h.offset_right = -14
	var pad := 6 if tall >= 90 or tall < 50 else 3
	h.offset_top = pad
	h.offset_bottom = -pad
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if art != "":
		var t: Texture2D = UI.stex(art.substr(1)) if art.begins_with("@") else (UI.tile_tex(art.substr(6)) if art.begins_with("tiles/") else (UI.tex("res://assets/icons/%s.png" % art) if art.contains("/") and not art.begins_with("setup/") else UI.stex(art)))
		var ic := UI.icon_rect(t, int(minf(tall - 12, 150 if tall > 100 else 64)))
		ic.modulate = Color.WHITE if unlocked else Color(0.6, 0.55, 0.7)
		h.add_child(ic)
		if tall <= 100 and tall > 50:
			var bar := ColorRect.new()
			bar.color = Color(UI.VIOLET, 0.45)
			bar.custom_minimum_size = Vector2(2, tall - 24)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(bar)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var nm := UI.heading(title, (19 if tall >= 90 else 17) if tall > 50 else 17, (UI.GOLD if selected else LIGHT) if unlocked else Color("#9d90bd"))
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if tall > 50 else HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(nm)
	var d: Label = null
	if tall > 50:
		d = UI.label(desc, 14 if tall >= 90 else 13, Color("#d8cdee") if unlocked else Color("#8d82a8"))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)
	h.add_child(v)
	if Touch.enabled:
		var grow := func() -> void:
			b.custom_minimum_size.y = maxf(maxf(tall, 64), v.get_combined_minimum_size().y + 16)
		v.minimum_size_changed.connect(grow)
		grow.call_deferred()
	else:
		_fit_later(h, v, nm, d)
	if not unlocked:
		var lock := UI.icon_rect(UI.stex("setup/padlock"), 22)
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(lock)
	for c in h.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	box.add_child(b)
	return b

func _refresh() -> void:
	var db := ContentDB.db()
	for c in _machine_box.get_children() + _diff_box.get_children() + _pact_box.get_children():
		c.queue_free()
	# Tilesets (built in Play the Odds): the selected one shows its Engine
	# art and make-up; the others are one click away.
	var tilesets := Loadout.tilesets(Persist.profile)
	var sel_i := clampi(int(Persist.profile.get("tileset", 0)), 0, tilesets.size() - 1)
	machine = String(tilesets[sel_i]["engine"])
	var shown := 0
	for i in tilesets.size():
		var dk: Dictionary = tilesets[i]
		var sel: bool = i == sel_i
		if not sel and shown >= 3:
			continue
		var probs := Loadout.problems(Persist.profile, dk, Persist.unlocked())
		var m: Dictionary = db.machines[dk["engine"]]
		var hd: Dictionary = db.handles.get(Loadout.handle_of(dk), {})
		var desc := "%s · %s\n%s" % [m["name"], hd.get("name", "-"), (String(m["desc"]) + "\n" + String(hd.get("desc", ""))) if probs.is_empty() else "Not playable: %s The Judgment preset is used." % probs[0]]
		_choice(_machine_box, str(i), String(dk["name"]), desc, String(m.get("icon", "@setup/judgment_engine")) if sel else "", true, sel,
			func(x: String) -> void:
				Persist.profile["tileset"] = int(x)
				Persist.save_profile()
				_refresh(), _unlock_name(String(m["unlock"])), 150.0 if sel else 42.0)
		if not sel:
			shown += 1
	var edit := UI.button("Build tilesets…", func() -> void: main.show_screen("tileset", {"back": "setup", "page": "tiles"}))
	edit.add_theme_stylebox_override("normal", UI.sbox("setup/back_button"))
	edit.add_theme_stylebox_override("hover", UI.sbox("setup/back_button", UI.HOVER_MOD))
	edit.add_theme_stylebox_override("focus", UI.sbox("setup/back_button", UI.HOVER_MOD))
	edit.add_theme_stylebox_override("pressed", UI.sbox("setup/back_button", UI.PRESS_MOD))
	_text_style(edit, 16, LIGHT)
	edit.custom_minimum_size = Vector2(0, 36)
	_machine_box.add_child(edit)
	for id in db.difficulty_order:
		var d: Dictionary = db.difficulties[id]
		_choice(_diff_box, id, String(d["name"]), String(d["desc"]), String(DIFF_ART.get(id, "")), Persist.is_unlocked(String(d["unlock"])), id == difficulty,
			func(x: String) -> void:
				difficulty = x
				_refresh(), _unlock_name(String(d["unlock"])), 100.0)
	var any_pact := false
	for id in db.pact_order:
		if id != "none" and Persist.is_unlocked(String(db.pacts[id]["unlock"])):
			any_pact = true
	if not any_pact:
		pact = "none"
		var art := UI.icon_rect(UI.stex("setup/sealed_pact"), 170)
		art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_pact_box.add_child(art)
		var none := UI.heading("No Pacts Unlocked", 21, LIGHT)
		UI.fit_width(none, 330.0)
		_pact_box.add_child(none)
		var t := UI.label("Unlock pacts in the Underworld with Legacy.", 17, Color("#d8cdee"))
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_pact_box.add_child(t)
	else:
		for id in db.pact_order:
			var p: Dictionary = db.pacts[id]
			var pb := _choice(_pact_box, id, String(p["name"]), String(p.get("short", p["desc"])), "", Persist.is_unlocked(String(p["unlock"])), id == pact,
				func(x: String) -> void:
					pact = x
					_refresh(), _unlock_name(String(p["unlock"])), 74.0)
			# The card shows the short form; the tooltip carries the full terms.
			pb.tooltip_text = String(p["desc"]) if not pb.disabled else "%s\nUnlock in the Underworld: %s" % [p["desc"], _unlock_name(String(p["unlock"]))]
	var dsel := Loadout.selected(Persist.profile)
	var ptiles: Dictionary = dsel["tiles"] if Loadout.problems(Persist.profile, dsel, Persist.unlocked()).is_empty() else {}
	var preview := RunFlow.new_run(seed_value, machine, difficulty, pact, Persist.unlocked(), false, ptiles)
	var rs := preview.round
	var cond: Dictionary = db.conditions[rs.conditions[0]]
	_brief_title.text = "ROUND 1 — %s" % db.round_name(0).to_upper()
	_brief_souls.text = "%d SOULS TO SAVE" % rs.target
	_place_brief_spins.call_deferred()
	_brief_spins.text = "%d SPINS" % rs.spins_total
	_brief_cond.text = "[b]%s[/b] [color=#c8bde6]— %s[/color]" % [cond["name"], cond["desc"]]
	_brief_obj.text = "[i][color=#c8bde6]Optional objective: %s[/color][/i]" % rs.objective.get("desc", "-")

## "Elysium 36, Asphodel 18, ..." for a tileset's tiles.
func _tileset_line(tiles: Dictionary) -> String:
	var bits: PackedStringArray = []
	for t: String in tiles:
		if int(tiles[t]) > 0:
			bits.append("%s %d" % [ContentDB.db().tiles[t]["name"], int(tiles[t])])
	return ", ".join(bits)

func _unlock_name(id: String) -> String:
	var u: Dictionary = ContentDB.db().unlocks.get(id, {})
	if u.is_empty():
		return "earned through achievements" if id != "" else ""
	return "%s (%d Legacy)" % [u["name"], int(u["cost"])]

## A gothic on/off switch with a label: the painted switch swaps between its
## off / on / hover states; focus shows the usual flame aura.
func _switch(text: String) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(390, 40)
	b.size = b.custom_minimum_size
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	var h := UI.hbox(10)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sw := TextureRect.new()
	sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sw.custom_minimum_size = Vector2(70, 38)
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sw)
	var l := UI.label(text, 14, Color("#d8cdee"))
	UI.fit_width(l, 390.0 - 80.0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	b.add_child(h)
	var paint := func() -> void:
		var hot := b.is_hovered() or b.has_focus()
		sw.texture = UI.tex("res://assets/ui/endless/endless_%s%s.png" % ["hover_" if hot else "", "on" if b.button_pressed else "off"])
		l.add_theme_color_override("font_color", UI.GOLD if b.button_pressed else Color("#d8cdee"))
	b.toggled.connect(func(_on: bool) -> void:
		Sfx.play("commit", 0.9)
		paint.call())
	b.mouse_entered.connect(paint)
	b.mouse_exited.connect(paint)
	b.focus_entered.connect(paint)
	b.focus_exited.connect(paint)
	paint.call()
	return b

func _start() -> void:
	Game.new_run(machine, difficulty, pact, seed_value, false, _endless != null and _endless.button_pressed)
	main.go_to_run()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		main.show_screen("menu")
