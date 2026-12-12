extends Control
## The Forge of Judgment: between-round shop for persistent run upgrades.
## Shows the next round first; purchases + targeting are atomic in RunFlow.

const P := RunState.Phase

var main: Node
var _offers_row: HBoxContainer
var _grace_lbl: Label
var _reroll_btn: Button
var _next_lbl: RichTextLabel
var _build_lbl: RichTextLabel
var _wheels_box: VBoxContainer
var _picker: TargetPicker = null
var _cards: Array = []   # offer card per index (for the purchase showcase)
var _guide: Control = null   # pulsing glow around Continue when nothing is left to buy
var _guide_on := false
var _build_panel: Control
var _cont_btn: Button

func setup(_args: Dictionary) -> void:
	if Game.run == null or Game.phase() != P.SHOP:
		main.go_to_run()
		return
	Sfx.track("upgrades")
	var bgr := TextureRect.new()
	bgr.texture = UI.tex("res://assets/source/background.png")
	Touch.full_bleed(bgr)
	bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bgr.modulate = Color(0.55, 0.45, 0.6)
	add_child(bgr)
	var forge_glow := ColorRect.new()
	forge_glow.color = Color(0.5, 0.12, 0.05, 0.18)
	Touch.full_bleed(forge_glow)
	forge_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(forge_glow)
	# Fixed layout that always fits 1280x720: header with the actions, the
	# next-round strip, the offers, then two fixed-height scrolling panels.
	var root := UI.vbox(6)
	root.custom_minimum_size = Vector2(1200, 0)
	var head := UI.hbox(16)
	head.add_child(UI.banner("THE FORGE" if Touch.enabled else "THE FORGE OF JUDGMENT", 24))
	_grace_lbl = UI.label("", 20, Color("#ffe08a"), true)
	head.add_child(_grace_lbl)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_reroll_btn = UI.button("Reroll", func() -> void:
		if Game.reroll_shop():
			Sfx.play("shuffle")
		_refresh(), 0)
	head.add_child(_reroll_btn)
	head.add_child(UI.button("Inspect", func() -> void:
		var ins := Inspector.new()
		add_child(ins)
		ins.open(Game.run), 110))
	# The run is saved after every Forge action; Continue on the main menu
	# brings the player straight back here.
	if not Game.run.is_tutorial():
		var menu_btn := UI.button("Menu", func() -> void: main.show_screen("menu"), 100)
		menu_btn.tooltip_text = "Save and return to the main menu. Continue there brings you back to the Forge."
		head.add_child(menu_btn)
	var cont := UI.button("Continue", func() -> void:
		if _tut_step() == tut_buy_step():
			if _coach != null:
				_coach.nope()
			return
		if _tut_step() == tut_buy_step() + 1:
			Game.run.charges["tut_step"] = tut_buy_step() + 2
		Game.leave_forge()
		main.show_screen("game"), 140)
	cont.tooltip_text = "Leave the Forge. Unspent Soul Points are kept for later."
	_cont_btn = cont
	head.add_child(cont)
	root.add_child(head)
	_next_lbl = UI.rich("", 13)
	root.add_child(UI.skinned(_next_lbl, "panel_square"))
	_offers_row = UI.hbox(12)
	_offers_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(_offers_row)
	var lower := UI.hbox(12)
	_wheels_box = UI.vbox(4)
	# The lower panels scroll, so they give up height to large text first.
	var low_h := clampf(150.0 - 110.0 * (UI.text_scale() - 1.0), 88.0, 150.0)
	lower.add_child(_scroll_panel(_wheels_box, Vector2(600, low_h)))
	_build_lbl = UI.rich("", 13)
	_build_lbl.custom_minimum_size = Vector2(560, 0)
	_build_panel = _scroll_panel(_build_lbl, Vector2(588, low_h))
	lower.add_child(_build_panel)
	root.add_child(lower)
	UI.center_in(self, root)
	_refresh()
	cont.grab_focus.call_deferred()
	Game.state_changed.connect(_refresh)
	_forge_tutorial.call_deferred()
	_abyss_relic_offer.call_deferred()

# The hands-on tutorial's Forge lessons (the two "forge" steps of gameplay LESSON).
var _coach: Coach = null

const GAMEPLAY := preload("res://scripts/screens/gameplay.gd")

## The lesson's Forge steps: the first "forge" entry (buy) and the next (go).
static func tut_buy_step() -> int:
	for i in GAMEPLAY.LESSON.size():
		if String(GAMEPLAY.LESSON[i]["do"]) == "forge":
			return i
	return -1

func _tut_step() -> int:
	return int(Game.run.charges.get("tut_step", 99)) if Game.run != null and Game.run.is_tutorial() else 99

func _forge_tutorial() -> void:
	if _tut_step() == tut_buy_step():
		# Charon spots his lord enough for the lesson's purchase.
		var need := RunFlow.price(Game.run, "wider_window")
		if Game.run.grace < need:
			Game.run.grace = need
			_refresh()
	_coach_show()

func _coach_show() -> void:
	var st := _tut_step()
	if st != tut_buy_step() and st != tut_buy_step() + 1:
		if _coach != null:
			_coach.hide_task()
		return
	if _coach == null:
		_coach = Coach.new()
		add_child(_coach)
	if st == tut_buy_step():
		var card: Control = null
		for col in _offers_row.get_children():
			card = col
			break
		_coach.show_task("Your forge, my lord. Between rounds you spend [color=#ffe08a]Soul Points[/color] on upgrades for the whole run. Buy [b]WIDER WINDOW[/b]: a second row, a second payline.",
			func() -> Rect2: return card.get_global_rect() if card != null and is_instance_valid(card) else Rect2(), false)
	else:
		_coach.show_task("The machine grows. [b]Continue[/b] to the next round.", func() -> Rect2: return _cont_btn.get_global_rect(), false)

## Nothing left to buy (all sold, or nothing affordable): Continue glows and
## takes focus so the player knows where to go.
func _update_guide(run: RunState, offers: Array) -> void:
	var any := false
	for o: Dictionary in offers:
		if not bool(o["sold"]) and int(o["cost"]) <= run.grace:
			any = true
	var on := not any and (_tut_step() < 0 or _tut_step() >= 99 or _tut_step() == tut_buy_step() + 1)
	if _guide == null:
		_guide = Control.new()
		_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_guide.z_index = 5
		add_child(_guide)
		_guide.draw.connect(func() -> void:
			if not _guide_on or _cont_btn == null:
				return
			var r := _cont_btn.get_global_rect()
			r.position -= _guide.get_global_rect().position
			var t := Time.get_ticks_msec() / 1000.0
			var pulse := 0.7 + 0.3 * sin(t * 4.5)
			SoulArt.glow(_guide, r.get_center(), r.size.x * 1.1, Color(UI.GOLD, 0.45 * pulse))
			for g in 4:
				_guide.draw_rect(r.grow(3 + g * 4), Color(UI.GOLD, (1.0 - g * 0.22) * pulse), false, 3.0)
			_guide.draw_string(UI.title_font(), Vector2(r.position.x - 40, r.end.y + 26), "Onward, my lord", HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 80, 14, Color(UI.GOLD, pulse)))
	if on and not _guide_on:
		_cont_btn.grab_focus.call_deferred()
		Sfx.play("ui", 1.2)
	_guide_on = on
	_guide.queue_redraw()

func _process(_delta: float) -> void:
	if _guide_on and _guide != null:
		_guide.queue_redraw()

## The offer cards all take the tallest card's height once they have fitted
## their text (each grows to fit on its own, which left the row ragged).
func _equalize_cards() -> void:
	for k in 6:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	var tallest := 0.0
	for c: Variant in _cards:
		if is_instance_valid(c):
			tallest = maxf(tallest, (c as Control).size.y)
	for c: Variant in _cards:
		if is_instance_valid(c):
			(c as Control).custom_minimum_size.y = tallest

func _scroll_panel(content: Control, sz: Vector2) -> PanelContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = sz - Vector2(24, 24)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	var p := UI.panel(sc, Color(UI.PANEL, 0.9))
	p.custom_minimum_size = sz
	return p

func _exit_tree() -> void:
	if Game.state_changed.is_connected(_refresh):
		Game.state_changed.disconnect(_refresh)

func _refresh() -> void:
	if not is_inside_tree() or Game.run == null or Game.phase() != P.SHOP:
		return
	var run := Game.run
	var db := ContentDB.db()
	_grace_lbl.text = "Soul Points %d" % run.grace
	_grace_lbl.tooltip_text = "This Forge shows %d offers (3 to 5). Raise it with Hephaestus' Anvil (+1 offer) and Fortune (each extra slot's chance to open). Fortune now: %d%%." % [int(run.shop.get("slots", 3)), RunFlow.fortune(run)]
	_grace_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	var nxt: Dictionary = run.plan[run.round_index]
	var cnames: PackedStringArray = []
	for cid: Variant in nxt["conditions"]:
		var cd: Dictionary = db.conditions[cid]
		cnames.append("[b]%s[/b] - %s" % [cd["name"], cd["desc"]])
	var gate := RunFlow.wheel_gate(run.wheels.size())
	var wheel_note := "" if run.wheels.size() >= Grid.MAX_WHEELS else ("   [color=#f4c95d]A new wheel can be forged now.[/color]" if RunFlow.upgrades_owned(run) >= gate else "   [color=#9d90bd]Wheel %d unlocks at %d upgrades owned (you have %d).[/color]" % [run.wheels.size() + 1, gate, RunFlow.upgrades_owned(run)])
	_next_lbl.text = "[color=#7fe6ff]Next: %s %s - %s[/color]   Save %s souls in %d spins.%s\n%s" % [
		"Wave" if run.is_story() else ("Depth" if run.is_dive() else "Round"), str(run.round_index + 1), run.round_title(run.round_index), UI.big(int(nxt["target"])), int(nxt["spins"]), wheel_note, "\n".join(cnames)]
	for c in _offers_row.get_children():
		c.queue_free()
	_cards.clear()
	var offers: Array = run.shop.get("offers", [])
	var card_w := clampi(int((1180 - 12 * (offers.size() - 1)) / maxf(1.0, offers.size())), 180, 354 if Touch.enabled else 220)
	for i in offers.size():
		var o: Dictionary = offers[i]
		var def := db.upgrade(String(o["id"]))
		var col := UI.vbox(4)
		var slot := UI.label(String(o["slot"]).to_upper(), 13, UI.CYAN, true)
		slot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.add_theme_font_size_override("font_size", UI.fs_cap(13))
		col.add_child(slot)
		var card := BoonModal.make_card(def, "", "shop", card_w, "", true, Effects.copies_after_pick(run, String(def["id"])))
		card.custom_minimum_size = Vector2(card_w, 300)
		card.disabled = bool(o["sold"])
		card.pressed.connect(_buy.bind(i))
		_cards.append(card)
		col.add_child(card)
		var price := UI.label("SOLD" if bool(o["sold"]) else "%d SP" % int(o["cost"]), 17, UI.DIM if bool(o["sold"]) else (Color("#ffe08a") if run.grace >= int(o["cost"]) else UI.CRIMSON), true)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		price.add_theme_font_size_override("font_size", UI.fs_cap(17))
		col.add_child(price)
		var hint := Resonance.card_hint(run, def)
		if Effects.needs_targets(def) and not bool(o["sold"]):
			hint = ("[color=#7fe6ff]Choose targets after buying[/color]\n" + hint).strip_edges()
		if hint != "" and not bool(o["sold"]):
			var hl := UI.rich("[center]%s[/center]" % hint, 12)
			for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
				hl.add_theme_font_size_override(k, UI.fs_cap(12))
			hl.custom_minimum_size.x = card_w
			col.add_child(hl)
		_offers_row.add_child(col)
	_update_guide(run, offers)
	_equalize_cards()
	var rl := RunFlow.reroll_limit(run) - int(run.shop.get("rerolls", 0))
	# Rerolls come from the Loaded Dice unlock in the Underworld.
	_reroll_btn.visible = RunFlow.reroll_limit(run) > 0
	_reroll_btn.text = "Reroll %d SP (%d left)" % [RunFlow.reroll_cost(run), rl]
	_reroll_btn.disabled = not RunFlow.can_reroll(run)
	for c in _wheels_box.get_children():
		c.queue_free()
	_wheels_box.add_child(UI.banner("Your machine: %d wheels, %d rows, %d paylines" % [run.wheels.size(), SpinResolver.rows(run), Grid.lines(run.wheels.size(), SpinResolver.rows(run), SpinResolver.patterns(run)).size()], 14, UI.TEXT))
	var grid := GridContainer.new()
	grid.columns = 1 if run.wheels.size() <= 5 else 2
	grid.add_theme_constant_override("h_separation", 10)
	var tsz := 22 if run.wheels.size() <= 5 else 14
	for wi in run.wheels.size():
		var h := UI.hbox(4)
		h.add_child(UI.label("W%d" % (wi + 1), 13, UI.GOLD, true))
		h.add_child(UI.wheel_strip(run.wheels[wi], tsz, 26 if run.wheels.size() <= 5 else 18))
		grid.add_child(h)
	_wheels_box.add_child(grid)
	var relics: PackedStringArray = []
	for u: Dictionary in run.upgrades:
		var d := db.upgrade(String(u["id"]))
		if not Effects.is_edit(d):
			relics.append("[color=%s]%s[/color]" % [UI.rarity_color(String(d["rarity"])).to_html(false), d["name"]])
	var res := Resonance.summary_lines(run, false)
	_build_lbl.text = "[b]Build[/b]\n%s\nRelics: %s\n%sSaved %s   Soul Points earned %d / spent %d%s" % [
		_loadout_line(run), ", ".join(relics) if not relics.is_empty() else "none", ("Resonance: " + "\n".join(res) + "\n") if not res.is_empty() else "", UI.big(run.score), run.grace_earned, run.grace_spent,
		"\n%d boon(s) deferred to next round" % run.pending_boons if run.pending_boons > 0 else ""]

## The machine's load-out: special tile kinds carried vs slots, hazards aboard.
func _loadout_line(run: RunState) -> String:
	Effects.active_effects(run)   # refresh the run's special-slot bonus
	var lim := Effects.limits()
	var specials := WheelOps.special_types(run.wheels)
	var names: PackedStringArray = []
	for ty in specials:
		names.append(ContentDB.db().tile_name(ty))
	var hazards := 0
	var tiles := 0
	for w: Array in run.wheels:
		hazards += WheelOps.hazard_count(w)
		tiles += w.size()
	var pips := ""
	for k in int(lim["special_slots"]):
		pips += "[img=16x16]res://assets/ui/endless/special_slot_%s.png[/img]" % ("filled" if k < specials.size() else "empty")
	return "Load-out: %s [color=#f4c95d]%d / %d special kinds[/color]%s   Tiles %d / %d   %s" % [pips, specials.size(), int(lim["special_slots"]),
		(" (" + ", ".join(names) + ")") if not names.is_empty() else "", tiles, int(lim["capacity"]) * run.wheels.size(),
		("[color=#ff8a7a]%d hazard%s aboard[/color]" % [hazards, "" if hazards == 1 else "s"]) if hazards > 0 else "no hazards"]

func _buy(i: int) -> void:
	var run := Game.run
	var o: Dictionary = run.shop["offers"][i]
	if _tut_step() == tut_buy_step() and String(o["id"]) != "wider_window" or _tut_step() == tut_buy_step() + 1:
		if _coach != null:
			_coach.nope()
		return
	if bool(o["sold"]):
		return
	if run.grace < int(o["cost"]):
		main.show_toast("Not enough Soul Points.")
		return
	var def := ContentDB.db().upgrade(String(o["id"]))
	if Effects.needs_targets(def):
		_picker = TargetPicker.new()
		add_child(_picker)
		_picker.open(def, run.wheels)
		_picker.done.connect(func(t: Dictionary) -> void:
			_picker = null
			_finish_buy(i, t))
		_picker.cancelled.connect(func() -> void: _picker = null)
	else:
		_finish_buy(i, {})

func _finish_buy(i: int, targets: Dictionary) -> void:
	var card: Control = _cards[i] if i < _cards.size() else null
	var def := ContentDB.db().upgrade(String(Game.run.shop["offers"][i]["id"]))
	var err := Game.purchase(i, targets)
	if err == "" and card != null and is_instance_valid(card):
		# Showcase a copy (the row is rebuilt by the purchase).
		UI.showcase_card(card, self, UI.rarity_color(String(def["rarity"])))
	if err != "":
		main.show_toast(err)
	else:
		Sfx.play("coin")
		Sfx.play("anvil", randf_range(0.95, 1.05))
		if _tut_step() == tut_buy_step():
			Game.run.charges["tut_step"] = tut_buy_step() + 1
			_coach_show.call_deferred()
	_refresh()

## Abyss relics (every 5 Abyss depths): pick one of the cursed relics, or
## refuse them all, before shopping. Abyss.choose via Game.choose_abyss_relic.
var _relic_layer: Control = null

func _abyss_relic_offer() -> void:
	var run := Game.run
	if run == null or Abyss.offer(run).is_empty():
		return
	_relic_layer = Control.new()
	_relic_layer.set_meta("no_back", true)
	_relic_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_relic_layer)
	_relic_layer.add_child(UI.dim_overlay())
	var v := UI.vbox(12)
	var title := UI.heading("THE ABYSS OFFERS A RELIC", 30, Color("#c9a8ff"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := UI.label("Depth %d is behind you. Take one cursed relic for the rest of the run, or refuse them all." % Abyss.depth(run, run.round_index - 1), 16, Color("#d8cdee"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var row := UI.hbox(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var first: Button = null
	var o := Abyss.offer(run)
	for i in o.size():
		var def := ContentDB.db().upgrade(String(o[i]))
		var card := BoonModal.make_card(def, "[ %d ]" % (i + 1), "shop", 280)
		var idx := i
		card.pressed.connect(func() -> void: _take_relic(idx))
		row.add_child(card)
		if first == null:
			first = card
	v.add_child(row)
	var refuse := UI.button("Refuse them all", func() -> void: _take_relic(-1), 240)
	var h := UI.hbox(0)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(refuse)
	v.add_child(h)
	UI.center_in(_relic_layer, v)
	if first != null:
		first.grab_focus.call_deferred()

func _take_relic(i: int) -> void:
	var err := Game.choose_abyss_relic(i)
	if err != "":
		main.show_toast(err)
	elif i >= 0:
		Sfx.play("abyss")
		main.show_toast("The Abyss marks you. Its curse lands on your wheels.")
	if _relic_layer != null:
		_relic_layer.queue_free()
		_relic_layer = null
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and _picker == null:
		get_viewport().set_input_as_handled()
		main.show_screen("settings", {"back": "shop"})
