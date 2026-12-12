class_name Inspector
extends Control
## Wheel inspection and payout reference: every tile on every wheel, the
## effective landing chance of each tile type this spin, the payout table,
## and every active effect with its exact text.

signal closed

func open(run: RunState, focus_wheel: int = -1) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.dim_overlay())
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(1060, 600)
	var wheels := run.current_wheels()
	tabs.add_child(_wheels_tab(run, wheels, focus_wheel))
	tabs.add_child(_payout_tab())
	tabs.add_child(_effects_tab(run))
	var v := UI.vbox(6)
	var head := UI.hbox(8)
	head.add_child(UI.banner("Wheels and Rules", 18))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(UI.icon_button("icon_close", func() -> void:
		closed.emit()
		queue_free(), "Close", 34))
	v.add_child(head)
	v.add_child(tabs)
	var close := UI.button("Close", func() -> void:
		closed.emit()
		queue_free(), 200)
	close.icon = UI.ui_tex("icon_close")
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(close)
	UI.center_in(self, v)
	close.grab_focus.call_deferred()

func _scroll(content: Control, p_name: String) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.name = p_name
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(content)
	return s

func _wheels_tab(run: RunState, wheels: Array, focus_wheel: int) -> Control:
	var v := UI.vbox(10)
	var db := ContentDB.db()
	var effs := Effects.active_effects(run)
	var src := "Round wheels (include this round's boons and conditions)" if run.round != null and run.phase != RunState.Phase.SHOP else "Run wheels (persistent)"
	if run.phase == RunState.Phase.SHOP:
		wheels = run.wheels
	var rows := SpinResolver.rows(run)
	v.add_child(UI.label("%s  -  %d wheels, %d row%s, %d payline%s" % [src, wheels.size(), rows, "" if rows == 1 else "s",
		Grid.lines(wheels.size(), rows, SpinResolver.patterns(run)).size(), "" if Grid.lines(wheels.size(), rows, SpinResolver.patterns(run)).size() == 1 else "s"], 15, UI.DIM))
	for i in wheels.size():
		var w: Array = wheels[i]
		var box := UI.vbox(4)
		var head := UI.label("Wheel %d  -  %d tiles%s" % [i + 1, w.size(), "   (selected)" if i == focus_wheel else ""], 18, UI.GOLD if i == focus_wheel else UI.TEXT, true)
		box.add_child(head)
		box.add_child(UI.wheel_strip(w, 30, 30))
		var comp := WheelOps.composition(w)
		var weights := {}
		var total := 0.0
		for t: Dictionary in w:
			var ty: String = t["type"]
			var m := 1.0
			for e: Dictionary in effs:
				if e["kind"] == "weight_mult" and String(e["params"]["type"]) == ty and Effects.applies_to_wheel(e, i):
					m *= float(e["params"]["mult"])
			var wt := float(db.tile(ty).get("weight", 1.0)) * m
			weights[ty] = float(weights.get(ty, 0.0)) + wt
			total += wt
		var parts: PackedStringArray = []
		for ty: String in db.tile_order:
			if comp.has(ty):
				parts.append("[color=%s]%s[/color] %d = %.0f%%" % [db.tile_color(ty).to_html(false), db.tile_name(ty), int(comp[ty]), 100.0 * float(weights[ty]) / maxf(total, 0.001)])
		box.add_child(UI.rich("Share of the middle row:  " + "   ".join(parts), 14))
		v.add_child(UI.skinned(box, "panel_square"))
	if run.round != null and run.phase != RunState.Phase.SHOP:
		var o := SpinResolver.estimate(run, 300)
		v.add_child(UI.rich("[b]Next spin (estimate, no holds)[/b]: a winning line %.0f%% of the time, average score %s." % [100.0 * float(o["hit"]), UI.big(int(o["mean"]))], 14))
	return _scroll(v, "Wheels")

func _payout_tab() -> Control:
	var v := UI.vbox(8)
	v.add_child(UI.label("The Payout Table", 22, UI.GOLD, true))
	for row: Array in Paytable.rows():
		var h := UI.hbox(12)
		var k := UI.label(String(row[0]), 15, UI.GOLD, true)
		k.custom_minimum_size.x = 180
		h.add_child(k)
		var d := UI.label(String(row[1]), 15)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 820
		h.add_child(d)
		v.add_child(h)
	return _scroll(v, "Payout")

func _effects_tab(run: RunState) -> Control:
	var v := UI.vbox(8)
	var db := ContentDB.db()
	if run.round != null:
		v.add_child(UI.label("Round conditions", 18, UI.CYAN, true))
		for c in run.round.conditions:
			v.add_child(UI.rich("[b]%s[/b] - %s" % [db.conditions[c]["name"], db.conditions[c]["desc"]], 14))
		v.add_child(UI.label("Round boons (expire at round end)", 18, UI.CYAN, true))
		if run.round.boons.is_empty():
			v.add_child(UI.label("None yet. A boon card is offered at every 20% of the soul target.", 14, UI.DIM))
		for b: Dictionary in run.round.boons:
			v.add_child(_effect_row(db.upgrade(String(b["id"])), b.get("targets", {}), "boon"))
	v.add_child(UI.label("Resonance (owned upgrades per family; tiers awaken at the counts shown)", 18, UI.CYAN, true))
	for line in Resonance.summary_lines(run):
		v.add_child(UI.rich(line, 14))
	var reach: PackedStringArray = []
	for d: Dictionary in Resonance.data().get("duets", []):
		if Resonance.duet_ready(run, d):
			continue
		var req: Array = d["requires"]
		for i in 2:
			if run.owns(String(req[i])):
				reach.append("[b]%s[/b] needs %s - %s" % [d["name"], db.upgrade(String(req[1 - i]))["name"], d["desc"]])
	if not reach.is_empty():
		v.add_child(UI.label("Duets within reach", 16, UI.GOLD, true))
		for line in reach:
			v.add_child(UI.rich(line, 13))
	v.add_child(UI.label("Run relics and mechanisms (persist all run)", 18, UI.CYAN, true))
	var any := false
	for u: Dictionary in run.upgrades:
		var def := db.upgrade(String(u["id"]))
		if Effects.is_edit(def):
			continue
		any = true
		v.add_child(_effect_row(def, u.get("targets", {}), "run"))
	if not any:
		v.add_child(UI.label("None. Buy relics in the Forge of Judgment between rounds.", 14, UI.DIM))
	v.add_child(UI.label("Reel edits bought this run", 18, UI.CYAN, true))
	var edits: PackedStringArray = []
	for u: Dictionary in run.upgrades:
		var def := db.upgrade(String(u["id"]))
		if Effects.is_edit(def):
			edits.append(String(def["name"]))
	v.add_child(UI.label(", ".join(edits) if not edits.is_empty() else "None.", 14, UI.DIM))
	var owned := SpinResolver.combos(run)
	if not owned.is_empty():
		v.add_child(UI.label("Combos", 18, UI.CYAN, true))
		for cid: String in owned:
			var cd: Dictionary = db.combos[cid]
			v.add_child(UI.rich("[b]%s[/b] level %d - %s" % [cd["name"], int(owned[cid]), cd["desc"]], 14))
	if run.round != null:
		v.add_child(UI.label("Holds left %d   Nudges left %d   Wager odds %d%% (x%d)" % [SpinResolver.holds_left(run), SpinResolver.nudges_left(run), SpinResolver.wager_odds(run), SpinResolver.wager_multiplier(run)], 14, UI.DIM))
	return _scroll(v, "Active effects")

func _effect_row(def: Dictionary, targets: Dictionary, _scope: String) -> Control:
	var h := UI.hbox(8)
	h.add_child(UI.icon_rect(UI.upgrade_tex(def), 32))
	var wt := ""
	var tw: Array = targets.get("wheels", [])
	if not tw.is_empty():
		var names: PackedStringArray = []
		for w: Variant in tw:
			names.append(str(int(w) + 1))
		wt = "  [wheel %s]" % ", ".join(names)
	var r := UI.rich("[color=%s][b]%s[/b][/color] (%s)%s - %s" % [UI.rarity_color(String(def["rarity"])).to_html(false), def["name"], String(def["rarity"]).capitalize(), wt, def["desc"]], 14)
	r.custom_minimum_size.x = 940
	h.add_child(r)
	return h

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("inspect"):
		get_viewport().set_input_as_handled()
		closed.emit()
		queue_free()
