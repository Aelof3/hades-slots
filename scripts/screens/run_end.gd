extends Control
## Run defeat and final victory summaries.

var main: Node

func setup(_args: Dictionary) -> void:
	var run := Game.run
	if run == null:
		main.show_screen("menu")
		return
	var db := ContentDB.db()
	var won := run.status == "victory"
	var bgr := TextureRect.new()
	bgr.texture = UI.tex("res://assets/source/background.png")
	bgr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bgr.modulate = Color(1.0, 0.95, 0.8) if won else Color(0.55, 0.35, 0.45)
	add_child(bgr)
	var v := UI.vbox(8)
	v.custom_minimum_size = Vector2(900, 0)
	var story := run.is_story()
	var ch := db.chapter(run.chapter) if story else {}
	if story:
		v.add_child(UI.banner(("CHAPTER CLEARED: " if won else "THE CHAPTER IS LOST: ") + String(ch["title"]).to_upper(), 24, UI.GOLD if won else UI.CRIMSON))
		v.add_child(UI.label("%s  -  %s" % [ch["era"], ch["place"]], 14, UI.CYAN, true))
		if won:
			var ep := UI.rich("[i]%s[/i]" % ch["epilogue"], 15)
			ep.custom_minimum_size.x = 860
			v.add_child(ep)
	else:
		var head := "THE UNDERWORLD IS JUDGED" if won else "THE QUOTA WAS NOT MET"
		if run.is_dive():
			head = "THE ABYSS CLAIMS YOU AT DEPTH %d" % (int(run.round_index) + 1)
		v.add_child(UI.banner(head, 28, UI.GOLD if won else UI.CRIMSON))
	v.add_child(UI.divider())
	var last: Dictionary = run.history.back() if not run.history.is_empty() else {}
	var cleared := 0
	for h: Dictionary in run.history:
		if h["outcome"] == "victory":
			cleared += 1
	var lines: PackedStringArray = []
	if won:
		lines.append("Total souls saved: [color=#f4c95d][b]%s[/b][/color]" % UI.big(run.score))
	else:
		lines.append("Saved: [b]%s[/b] / %s required      %s reached: %s" % [UI.big(int(last.get("souls", 0))), UI.big(int(last.get("target", 0))), "Wave" if story else ("Depth" if run.is_dive() else "Round"), str(int(last.get("round", 0)) + 1)])
		if run.is_dive():
			var best := int(Persist.profile.get("abyss_best", 0))
			var reached := int(run.charges.get("start_depth", 1)) - 1 + cleared
			lines.append("Deepest depth cleared: [color=#c9a8ff][b]%d[/b][/color]      Best: %d%s" % [reached, best, "  [color=#8fe9a0]New best![/color]" if reached >= best and reached > 0 else ""])
			var sh := int(run.charges.get("shards_awarded", 0))
			lines.append("[img=24x24]res://assets/icons/currency/abyss_shard.png[/img] Abyss Shards earned: [color=#c9a8ff][b]%d[/b][/color]%s      Spend them in the Underworld's Abyss Treasury." % [sh, ("  (vows x%.2f)" % Abyss.shards_mult(run.vows)) if not run.vows.is_empty() else ""])
		lines.append("Total run salvation: [color=#f4c95d]%s[/color] souls" % UI.big(run.score))
		lines.append("Final round: %d lines won, %s claimed by Tartarus, wagers won %d / lost %d" % [int(last.get("lines", 0)), UI.big(int(last.get("claimed", 0))), int(last.get("wagers_won", 0)), int(last.get("wagers_lost", 0))])
	lines.append("%s cleared: %d      Biggest spin: %s souls" % ["Waves" if story else "Rounds", cleared, UI.big(run.best_spin)])
	lines.append("Machine grown to %d wheels, %d rows      Soul Points earned %d, spent %d" % [run.wheels.size(), SpinResolver.rows(run), run.grace_earned, run.grace_spent])
	lines.append("Machine: %s   Difficulty: %s   Pact: %s   Seed: %d" % [db.machines[run.machine]["name"], db.difficulties[run.difficulty]["name"], db.pacts[run.pact]["name"], run.seed_value])
	var info: Dictionary = Game.run_end_info
	if run.practice:
		lines.append("[color=#7fe6ff]Practice run: no Legacy, achievements or records.[/color]")
	else:
		lines.append("Legacy earned: [color=#7fe6ff][b]+%d[/b][/color]   (total %d)" % [int(info.get("legacy", run.legacy_awarded)), int(Persist.profile.get("legacy", 0))])
	var unl: Array = info.get("new_unlocks", [])
	if not unl.is_empty():
		var names: PackedStringArray = []
		for u: Variant in unl:
			names.append(String(db.unlocks.get(u, {}).get("name", u)) if db.unlocks.has(u) else String(u).capitalize().replace("_", " "))
		lines.append("[color=#f4c95d]Unlocked: %s[/color]" % ", ".join(names))
	v.add_child(UI.rich("\n".join(lines), 16))
	v.add_child(UI.label("Build summary", 18, UI.TEXT, true))
	v.add_child(UI.rich(_build_summary(run), 13))
	var top: Array = run.effect_totals.keys()
	top.sort_custom(func(a: Variant, b: Variant) -> bool: return int(run.effect_totals[a]) > int(run.effect_totals[b]))
	if not top.is_empty():
		v.add_child(UI.label("Most influential effects: %s" % ", ".join(PackedStringArray(top.slice(0, 4))), 14, UI.DIM))
	var h := UI.hbox(10)
	var again: Button
	if story:
		var nxt := Chronicle.next_chapter(run.chapter)
		if won and nxt != "":
			again = UI.button("Next chapter", func() -> void: main.show_screen("chronicle", {"select": nxt}), 200)
		else:
			again = UI.button("Retry chapter" if not won else "The Chronicle", func() -> void:
				if won:
					main.show_screen("chronicle", {"select": run.chapter})
				else:
					Game.new_story(run.chapter)
					main.go_to_run(), 200)
		if won and nxt == "":
			var fin := UI.label("The Chronicle is complete. Every age has been judged.", 15, UI.GOLD, true)
			v.add_child(fin)
	else:
		again = UI.button("Begin a new run", func() -> void: main.show_screen("setup"), 220)
	again.icon = UI.ui_tex("btn_play")
	if won and not story and not run.is_tutorial() and Game.phase() == RunState.Phase.RUN_VICTORY:
		# The Abyss: keep the machine and descend into endless rounds.
		var down := UI.button("Descend into the Abyss", func() -> void:
			if Game.descend():
				main.go_to_run(), 260)
		down.tooltip_text = "Keep your machine and keep judging: endless rounds, ever higher targets, harsher conditions."
		down.add_theme_color_override("font_color", Color("#ff9a8a"))
		h.add_child(down)
	h.add_child(again)
	if story:
		h.add_child(UI.button("Chronicle", func() -> void: main.show_screen("chronicle", {"select": run.chapter}), 150))
	h.add_child(UI.button("The Underworld", func() -> void: main.show_screen("underworld"), 200))
	h.add_child(UI.button("Main menu", func() -> void: main.show_screen("menu"), 160))
	h.add_child(UI.button("Copy build", func() -> void:
		DisplayServer.clipboard_set(_build_plain(run))
		main.show_toast("Build summary copied."), 140))
	if not won:
		var pr := UI.button("Practice same seed", func() -> void:
			Game.practice_retry()
			main.go_to_run(), 220)
		pr.icon = UI.ui_tex("btn_restart")
		h.add_child(pr)
	v.add_child(h)
	UI.center_in(self, UI.panel(v, Color(UI.PANEL, 0.94), UI.GOLD.darkened(0.3) if won else UI.CRIMSON.darkened(0.3)))
	again.grab_focus.call_deferred()

func _build_summary(run: RunState) -> String:
	var db := ContentDB.db()
	var out: PackedStringArray = []
	for wi in run.wheels.size():
		out.append("Wheel %d: %s" % [wi + 1, UI.composition_text(run.wheels[wi])])
	var ups: PackedStringArray = []
	for u: Dictionary in run.upgrades:
		var d := db.upgrade(String(u["id"]))
		ups.append("[color=%s]%s[/color]" % [UI.rarity_color(String(d["rarity"])).to_html(false), d["name"]])
	out.append("Upgrades: %s" % (", ".join(ups) if not ups.is_empty() else "none"))
	return "\n".join(out)

func _build_plain(run: RunState) -> String:
	var db := ContentDB.db()
	var s := UI.GAME_NAME + " - %s, %s, seed %d, score %d\n" % [db.machines[run.machine]["name"], run.status, run.seed_value, run.score]
	for wi in run.wheels.size():
		s += "Wheel %d: %s\n" % [wi + 1, UI.composition_text(run.wheels[wi])]
	var ups: PackedStringArray = []
	for u: Dictionary in run.upgrades:
		ups.append(String(db.upgrade(String(u["id"]))["name"]))
	s += "Upgrades: %s\n" % ", ".join(ups)
	return s

## Back (Esc, Android Back): to the main menu.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		main.show_screen("menu")
