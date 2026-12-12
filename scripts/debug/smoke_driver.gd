extends Node
## Automated UI tour, enabled only with:  godot --path . -- --smoke [--shots=DIR] [--size=WxH]
## Visits every screen, plays real spins through the gameplay screen, picks
## boons, buys in the Forge, and saves screenshots. Exits non-zero on failure.

var main: Node
var shots_dir := ""
var errors: Array[String] = []
var _shot := 0
var _drama_done := false
var _drama_t0 := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
		if a.begins_with("--size="):
			var p := a.substr(7).split("x")
			get_window().size = Vector2i(int(p[0]), int(p[1]))
	if shots_dir != "":
		DirAccess.make_dir_recursive_absolute(shots_dir)
	Persist.settings["first_launch_done"] = true
	Persist.settings["confirm_large"] = false
	Persist.settings["anim_speed"] = 3.0
	# Keep audio quiet during automated test runs (10% master volume).
	Persist.settings["master"] = 0.1
	# The hands-on tutorial is exercised separately in _tutorial_tour.
	Persist.settings["tutorial_done"] = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--text="):
			Persist.settings["text_scale"] = float(a.substr(7))
	Prefs.apply_all()
	_tour.call_deferred()

func _wait(frames: int = 10) -> void:
	for i in frames:
		await get_tree().process_frame

func _snap(name: String) -> void:
	await _wait(6)
	if OS.get_cmdline_user_args().has("--overflow"):
		OverflowCheck.run(get_tree().root, name)
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	var img := get_viewport().get_texture().get_image()
	_shot += 1
	img.save_png("%s/%02d_%s.png" % [shots_dir, _shot, name])

## Waits until `sec` seconds after the drama spin started.
func _until_time(sec: float) -> void:
	while (Time.get_ticks_msec() - _drama_t0) / 1000.0 < sec:
		await get_tree().process_frame

func _screen(name: String, args: Dictionary = {}) -> void:
	main.show_screen(name, args)
	await _wait(8)
	if main.current_name != name:
		errors.append("expected screen %s, got %s" % [name, main.current_name])

func _tour() -> void:
	await _wait(5)
	for n in ["stop", "slam", "charge", "coin", "jackpot", "laugh", "flip", "combo"]:
		if not Sfx.recorded_names().has(n):
			errors.append("recorded sound missing: " + n)
	await _screen("splash")
	await _wait(90)
	await _snap("splash")
	# Achievement showpiece (fired directly, two queued).
	main.call("_on_achievements", ["first_light", "victor"])
	await _wait(50)
	await _snap("achievement_toast")
	for s in ["menu", "underworld", "achievements", "codex", "settings", "credits", "setup"]:
		await _screen(s)
		await _snap(s)
	# Start a real run through Game, then drive the gameplay screen.
	Game.new_run("judgment", "mortal", "none", 2024, false)
	main.go_to_run()
	await _wait(10)
	await _snap("briefing")
	var g: Node = main.current
	Game.begin_round()
	g.call("_sync_phase")
	await _wait(5)
	await _snap("ready")
	if not (Sfx._music.stream is AudioStreamMP3) or Sfx.song_title() == "":
		errors.append("gameplay soundtrack not playing")
	# Exercise every Hades reaction and capture it mid-gesture.
	var rig: HadesRig = (g.get("stage") as Stage).hades
	var fake := {
		"salvation": {"ev": {"e_pct": 100, "e": 3, "t": 0, "a": 0, "rest": "asphodel", "wild_used": true, "symbols": ["elysium", "wild", "elysium"], "label": "Full Salvation"}, "saved": 6, "effects_triggered": []},
		"pair": {"ev": {"e_pct": 50, "e": 2, "t": 0, "a": 1, "rest": "asphodel", "symbols": ["elysium", "elysium", "asphodel"], "label": "Elysium Pair"}, "saved": 2, "effects_triggered": ["a", "b", "c", "d", "e"]},
		"glimmer": {"ev": {"e_pct": 25, "e": 1, "t": 1, "a": 1, "rest": "asphodel", "symbols": ["tartarus", "elysium", "asphodel"], "label": "Glimmer of Elysium"}, "saved": 1, "effects_triggered": ["a", "b"]},
		"drift": {"ev": {"e_pct": 0, "e": 0, "t": 0, "a": 3, "rest": "asphodel", "symbols": ["asphodel", "asphodel", "none"], "label": "Asphodel Drift"}, "saved": 0, "refunded": 2, "effects_triggered": []},
		"damnation": {"ev": {"e_pct": 0, "e": 0, "t": 3, "a": 0, "rest": "tartarus", "symbols": ["tartarus", "tartarus", "tartarus"], "label": "Damnation"}, "saved": 0, "effects_triggered": []},
	}
	for k: String in fake:
		rig.react(fake[k])
		await _wait(28)
		await _snap("hades_" + k)
		if rig.mood != k:
			errors.append("hades mood %s != %s" % [rig.mood, k])
		rig.rest(0.05)
		await _wait(20)
	var spins := 0
	var shop_visits := 0
	var boons := 0
	while spins < 120 and Game.run != null:
		var ph := Game.phase()
		if ph == RunState.Phase.READY and not Game.presenting:
			g = main.current
			if main.current_name != "game":
				main.go_to_run()
				await _wait(5)
				continue
			if g.get("_overlay") != null:
				g.call("_sync_phase")
				await _wait(3)
				if Game.phase() == RunState.Phase.BRIEFING:
					Game.begin_round()
					g.call("_sync_phase")
				continue
			if Game.run.round.pending.is_empty() and spins % 3 == 1 and SpinResolver.holds_left(Game.run) > 0:
				g.call("_toggle_hold", 0)
				await _wait(3)
				if spins == 1:
					await _snap("hold")
			g.call("_on_spin_pressed")
			spins += 1
			await _wait(4)
			if spins == 1:
				await _snap("spinning")
			var guard := 0
			while (Game.presenting or g.get("_busy")) and guard < 900:
				await _wait(1)
				guard += 1
			if spins == 1:
				await _snap("after_spin")
			# Exercise nudge and wager on the pending result.
			if Game.phase() == RunState.Phase.READY and not Game.run.round.pending.is_empty():
				if spins == 2 and SpinResolver.nudges_left(Game.run) > 0:
					await _snap("nudge_arrows")
					g.call("_on_nudge", 1, 1)
					await _wait(4)
					var gn := 0
					while g.get("_busy") and gn < 600:
						await _wait(1)
						gn += 1
					await _snap("after_nudge")
				if spins == 3 and int(Game.run.round.pending["score"]) > 0:
					g.call("_on_wager_pressed")
					await _wait(12)
					await _snap("wager_flip")
					var gw := 0
					while g.get("_busy") and gw < 600:
						await _wait(1)
						gw += 1
					await _snap("after_wager")
		elif ph == RunState.Phase.BOON_SELECTION:
			await _wait(5)
			if boons == 0:
				await _snap("boon_modal")
			g = main.current
			var ov: Variant = g.get("_overlay")
			if ov is BoonModal:
				var m := ov as BoonModal
				var def := ContentDB.db().upgrade(String(Game.run.boon_offer[0]))
				m.chosen.emit(0, Effects.auto_targets(def, Game.run.round.wheels, Game.run.meta_rng))
				boons += 1
				if boons == 1 and Effects.needs_targets(def):
					pass
			else:
				g.call("_sync_phase")
			await _wait(5)
		elif ph == RunState.Phase.BRIEFING:
			g = main.current
			await _snap("briefing_r%d" % (Game.run.round_index + 1))
			Game.begin_round()
			g.call("_sync_phase")
			await _wait(5)
		elif ph == RunState.Phase.ROUND_COMPLETE:
			await _wait(30)
			await _snap("hades_round_win")
			await _wait(80)
			await _snap("round_victory_%d" % Game.run.round_index)
			if Sfx.current_track() != "round_won":
				errors.append("round win music not playing (%s)" % Sfx.current_track())
			Game.enter_forge()
			main.show_screen("shop")
			await _wait(10)
			await _snap("forge")
			await get_tree().create_timer(0.6).timeout
			var sounding: Array = []
			if Sfx._reel.playing:
				sounding.append("reel loop")
			for pl: AudioStreamPlayer in Sfx._players:
				if pl.playing and pl.stream != null:
					sounding.append(pl.stream.resource_path.get_file())
			print("SMOKE forge sounds: ", sounding)
			if Sfx._reel.playing:
				errors.append("reel loop still playing in the Forge")
			if Sfx.current_track() != "upgrades" or not (Sfx._music.stream is AudioStreamMP3):
				errors.append("forge music not playing")
			# Spend down: with nothing affordable, Continue must glow and take focus.
			var keep_grace := Game.run.grace
			Game.run.grace = 0
			main.current.call("_refresh")
			await _wait(6)
			await _snap("forge_nothing_left")
			if not bool(main.current.get("_guide_on")):
				errors.append("Continue not highlighted when nothing is affordable")
			Game.run.grace = keep_grace
			main.current.call("_refresh")
			# Stress the layout with a long build: nothing may leave the window.
			for k in 14:
				Game.run.upgrades.append({"id": ["golden_laurels", "paradise_found", "wider_window", "momentum", "line_valley", "fields_without_end", "combo_host"][k % 7], "targets": {}, "source": "smoke"})
			main.show_screen("shop")
			await _wait(10)
			await _snap("forge_long_build")
			var vp := get_viewport().get_visible_rect().size
			for c in main.current.find_children("*", "Control", true, false):
				var ctl := c as Control
				if ctl.is_visible_in_tree() and (ctl is Button or ctl is PanelContainer) and ctl.get_global_rect().end.y > vp.y + 1.0:
					errors.append("forge content clipped: %s (%s, parent %s) rect %s" % [ctl.name, ctl.get_class(), ctl.get_parent().get_class(), ctl.get_global_rect()])
					break
			for c2 in main.current.find_children("*", "VBoxContainer", true, false):
				var vb := c2 as VBoxContainer
				var card := vb.get_parent() as Button
				if card != null and vb.is_visible_in_tree():
					var need := vb.get_combined_minimum_size().y + vb.offset_top - vb.offset_bottom
					if need > card.size.y + 1.0:
						errors.append("forge card text overflows (%.0f > %.0f)" % [need, card.size.y])
						break
			for k in 14:
				Game.run.upgrades.pop_back()
			main.show_screen("shop")
			await _wait(6)
			# buy the first affordable offer, with targets
			var offers: Array = Game.run.shop["offers"]
			for i in offers.size():
				var o: Dictionary = offers[i]
				if int(o["cost"]) <= Game.run.grace:
					var def := ContentDB.db().upgrade(String(o["id"]))
					var err := Game.purchase(i, Effects.auto_targets(def, Game.run.wheels, Game.run.meta_rng))
					if err != "":
						errors.append("purchase failed: %s" % err)
					break
			await _wait(5)
			# exercise the target picker UI once
			var shop: Node = main.current
			if shop_visits == 0:
				var tp := TargetPicker.new()
				shop.add_child(tp)
				tp.open(ContentDB.db().upgrade("laurel_seeds"), Game.run.wheels)
				await _snap("target_picker")
				tp.queue_free()
				var ins := Inspector.new()
				shop.add_child(ins)
				ins.open(Game.run)
				await _snap("inspector")
				ins.queue_free()
			shop_visits += 1
			Game.leave_forge()
			main.show_screen("game")
			await _wait(8)
			g = main.current
			if shop_visits >= 2:
				break
		elif ph == RunState.Phase.RUN_DEFEAT or ph == RunState.Phase.RUN_VICTORY:
			await _wait(60)
			await _snap("hades_round_loss")
			await _wait(80)
			await _snap("run_over")
			main.show_screen("run_end")
			await _wait(10)
			await _snap("run_end")
			break
		else:
			await _wait(2)
	print("SMOKE: spins=%d boons=%d shops=%d phase=%s" % [spins, boons, shop_visits, Game.phase_name()])
	# Pause + inspector on gameplay
	if Game.run != null and Game.run.status == "active":
		main.go_to_run()
		await _wait(10)
		g = main.current
		if main.current_name == "game":
			g.call("_open_inspector", 0)
			await _snap("inspect_game")
			for c in g.get_children():
				if c is Inspector:
					c.queue_free()
			await _wait(3)
			g.call("_open_pause")
			await _snap("pause")
	await _tutorial_tour()
	await _big_machine_tour()
	await _story_tour()
	# Save/continue round-trip through the real persistence layer.
	if Game.run != null and Game.run.status == "active":
		var before := var_to_str(Game.run.to_dict())
		Persist.save_run(Game.run)
		if not Game.continue_run():
			errors.append("continue_run failed")
		elif var_to_str(Game.run.to_dict()) != before:
			errors.append("continue_run changed state")
		Game.abandon_run()
	await _slots_tour()
	if errors.is_empty():
		print("SMOKE OK")
		get_tree().quit(0)
	else:
		for e in errors:
			print("SMOKE ERROR: ", e)
		get_tree().quit(1)

## Save slots: a fresh slot has its own profile and tilesets, rename / copy /
## delete work, and switching back restores the first slot untouched.
func _slots_tour() -> void:
	var home := Persist.current_slot()
	var legacy := int(Persist.profile.get("legacy", 0))
	for n in range(2, Persist.SLOTS + 1):
		if n != home and Persist.slot_exists(n):
			Persist.delete_slot(n)
	await _screen("saves")
	await _snap("saves")
	Persist.switch_slot(2)
	if Persist.current_slot() != 2 or int(Persist.profile.get("legacy", 0)) != 0 or Persist.has_run():
		errors.append("a new save slot is not fresh")
	Loadout.tilesets(Persist.profile).append(Loadout.preset("judgment"))
	Persist.save_profile()
	if Loadout.tilesets(Persist.profile).size() != 2:
		errors.append("a slot cannot hold several tilesets")
	Persist.rename_slot(2, "Second Soul")
	if not Persist.copy_slot(2, 3) or String(Persist.slot_info(3).get("name", "")) != "Second Soul (copy)" or int(Persist.slot_info(3).get("tilesets", 0)) != 2:
		errors.append("copying a save slot failed")
	await _screen("saves")
	await _snap("saves_three")
	Persist.switch_slot(home)
	if int(Persist.profile.get("legacy", 0)) != legacy:
		errors.append("switching back did not restore the first slot")
	if not Persist.delete_slot(3) or not Persist.delete_slot(2) or Persist.slot_exists(2):
		errors.append("deleting save slots failed")
	# Severing the thread in use follows another one, or a fresh Thread I.
	Persist.switch_slot(4)
	Persist.profile["legacy"] = 7
	Persist.save_profile()
	Persist.sever_slot(4)
	if Persist.slot_exists(4) or Persist.current_slot() == 4:
		errors.append("severing the thread in use did not move to another thread")
	Persist.switch_slot(home)
	if Persist.delete_slot(home):
		errors.append("the slot in use was deleted")

## Plays the hands-on tutorial by doing exactly what the coach asks.
func _tutorial_tour() -> void:
	if Game.run != null and Game.run.status == "active":
		Game.abandon_run()
	Game.new_tutorial()
	main.go_to_run()
	await _wait(8)
	var shot_steps := {}
	var guard := 0
	var blocked_checked := false
	while guard < 900 and Game.run != null and Game.run.is_tutorial():
		guard += 1
		await _wait(2)
		var step := int(Game.run.charges.get("tut_step", 0))
		if step >= preload("res://scripts/screens/gameplay.gd").LESSON.size():
			break
		var g: Node = main.current
		if main.current_name == "shop":
			await _wait(6)
			if not shot_steps.has(step):
				shot_steps[step] = true
				await _snap("lesson_%02d_forge" % step)
			var fb := preload("res://scripts/screens/forge.gd").tut_buy_step()
			if step == fb:
				var offers: Array = Game.run.shop["offers"]
				for i in offers.size():
					if offers[i]["id"] == "wider_window":
						g.call("_buy", i)
			elif step == fb + 1:
				(g.get("_cont_btn") as Button).pressed.emit()
				await _wait(10)
			continue
		if main.current_name != "game":
			continue
		var ph := Game.phase()
		if ph == RunState.Phase.BRIEFING:
			Game.begin_round()
			g.call("_sync_phase")
			continue
		if ph == RunState.Phase.ROUND_COMPLETE:
			await _wait(120)
			Game.enter_forge()
			main.show_screen("shop")
			await _wait(10)
			continue
		if g.get("_busy") or Game.presenting:
			continue
		var want: String = g.call("_coach_expect")
		var coach: Coach = g.get("_coach")
		if want != "boon" and (coach == null or not coach.is_showing()):
			continue
		if not shot_steps.has(step):
			shot_steps[step] = true
			await _wait(8)
			await _snap("lesson_%02d" % step)
		if want == "spin" and not blocked_checked:
			blocked_checked = true
			g.call("_toggle_hold", 1)
			if Game.run.round.held.size() > 0 or (g.get("held") as Array).size() > 0 or int(Game.run.charges.get("tut_step", 0)) != step:
				errors.append("tutorial allowed an action it did not ask for")
		match want:
			"next": coach.next_pressed.emit()
			"spin": g.call("_on_spin_pressed")
			"collect": g.call("_on_collect_pressed")
			"wager": g.call("_on_wager_pressed")
			"hold:0": g.call("_toggle_hold", 0)
			"nudge:2:1": g.call("_on_nudge", 2, 1)
			"boon":
				var ov: Variant = g.get("_overlay")
				if ov is BoonModal:
					(ov as BoonModal).chosen.emit(0, {})
	if Game.run == null or int(Game.run.charges.get("tut_step", 0)) < preload("res://scripts/screens/gameplay.gd").LESSON.size():
		errors.append("tutorial stalled at step %s" % (Game.run.charges.get("tut_step", "?") if Game.run else "no run"))
	if not bool(Persist.settings.get("tutorial_done", false)):
		errors.append("tutorial completion not recorded")
	await _wait(10)
	await _snap("lesson_done")
	# The lesson hands over to Play the Odds tour: do what it asks.
	if main.current_name != "tileset":
		errors.append("the tutorial did not open Play the Odds (on %s)" % main.current_name)
	else:
		var ds: Node = main.current
		var tileset_before := var_to_str(Loadout.selected(Persist.profile))
		var tour: Array = ds.get("TOUR")
		var g2 := 0
		while int(ds.get("_tour_i")) >= 0 and g2 < 60:
			g2 += 1
			await _wait(6)
			var i := int(ds.get("_tour_i"))
			if i < 0:
				break
			await _snap("tileset_tour_%02d" % i)
			var want := String(tour[i]["do"])
			if want == "next":
				(ds.get("_coach") as Coach).next_pressed.emit()
			elif want.begins_with("open:"):
				((ds.get("_index_btns") as Dictionary)[want.substr(5)] as Button).pressed.emit()
			else:
				var box := ((ds.get("_counts") as Dictionary)[want.split(":")[1]] as Control).get_parent()
				(box.get_child(0 if want.begins_with("minus") else box.get_child_count() - 1) as Button).pressed.emit()
		if int(ds.get("_tour_i")) >= 0 or not bool(Persist.settings.get("tileset_tour_done", false)):
			errors.append("Play the Odds tour stalled at step %s" % ds.get("_tour_i"))
		var after := Loadout.selected(Persist.profile)
		if Loadout.count(after["tiles"]) != Loadout.size():
			errors.append("the tileset tour left the tileset at %d tiles" % Loadout.count(after["tiles"]))
		# Put the smoke profile's tileset back as it was.
		Loadout.tilesets(Persist.profile)[clampi(int(Persist.profile.get("tileset", 0)), 0, Loadout.tilesets(Persist.profile).size() - 1)] = str_to_var(tileset_before)
	Game.abandon_run()
	Persist.settings["tutorial_done"] = true

## A grown machine: the cabinet must stretch to 6 and 10 wheels with extra
## rows and paylines, and a spin must trace lines across all of it.
func _big_machine_tour() -> void:
	if Game.run != null and Game.run.status == "active":
		Game.abandon_run()
	for shape: Array in [[6, 3, ["serpent", "descent"]], [10, 5, ["serpent", "descent", "ascent", "valley", "crown"]]]:
		Game.new_run("judgment", "mortal", "none", 777, true)
		var run := Game.run
		var db := ContentDB.db()
		while run.wheels.size() < int(shape[0]):
			Effects.apply_edit(db.upgrade("new_wheel"), {}, run.wheels, run.uid_source())
		for i in int(shape[1]) - 1:
			run.upgrades.append({"id": "wider_window", "targets": {}, "source": "forge"})
		for l: String in shape[2]:
			run.upgrades.append({"id": "line_" + l, "targets": {}, "source": "forge"})
		for w: Array in run.wheels:
			WheelOps.replace_tiles(w, "tartarus", "elysium", 1)
			WheelOps.replace_tiles(w, "void", "elysium", 1)
		RunFlow.start_round(run, 0)
		main.go_to_run()
		await _wait(8)
		Game.begin_round()
		var g: Node = main.current
		g.call("_sync_phase")
		await _wait(6)
		await _snap("machine_%dx%d" % [shape[0], shape[1]])
		g.call("_on_spin_pressed")
		var guard := 0
		while (Game.presenting or g.get("_busy")) and guard < 900:
			await _wait(1)
			guard += 1
		await _snap("machine_%dx%d_result" % [shape[0], shape[1]])
		if (g.get("stage") as Stage).reels.size() != int(shape[0]):
			errors.append("stage shows %d reels, expected %d" % [(g.get("stage") as Stage).reels.size(), int(shape[0])])
		Game.abandon_run()

## Story mode: Chronicle screen, then play the first chapter to its epilogue.
## The wheels are rigged to all-Elysium so the tour finishes quickly.
func _story_tour() -> void:
	if Game.run != null and Game.run.status == "active":
		Game.abandon_run()
	await _screen("chronicle")
	await _snap("chronicle")
	# A chapter's opening cutscene: shots, captions, skip to the toll, back.
	main.show_screen("cutscene", {"chapter": "troy", "then": "chronicle"})
	await _wait(30)
	await _snap("cutscene_shot1")
	for k in 3:
		main.current.call("_advance")
		main.current.call("_advance")
		await _wait(20)
	await _snap("cutscene_shot")
	main.current.call("_to_toll")
	await _wait(240)
	await _snap("cutscene_toll")
	if not bool(main.current.get("_in_toll")):
		errors.append("the cutscene did not reach its toll")
	main.current.call("_finish")
	await _wait(10)
	if main.current_name != "chronicle":
		errors.append("the cutscene did not return to the Chronicle (on %s)" % main.current_name)
	Game.new_story("deluge")
	var elysium_wheel := func() -> Array:
		var w: Array = []
		for i in 8:
			w.append(WheelOps.make_tile(Game.run.new_uid(), "elysium"))
		return w
	Game.run.wheels = [elysium_wheel.call(), elysium_wheel.call(), elysium_wheel.call()]
	Game.run.round.wheels = WheelOps.copy_wheels(Game.run.wheels)
	main.go_to_run()
	await _wait(10)
	await _snap("story_briefing")
	var guard := 0
	while Game.run != null and Game.run.status == "active" and guard < 80:
		guard += 1
		var g: Node = main.current
		match Game.phase():
			RunState.Phase.BRIEFING:
				if Game.run.round_index > 0 and guard < 40:
					await _snap("story_briefing_w%d" % (Game.run.round_index + 1))
				Game.run.round.wheels = WheelOps.copy_wheels(Game.run.wheels)
				Game.begin_round()
				g.call("_sync_phase")
				await _wait(4)
			RunState.Phase.READY:
				if Game.presenting or g.get("_busy"):
					await _wait(3)
					continue
				if g.get("_overlay") != null and bool(Game.run.round.counters.get("overtime", false)):
					# Target reached with spins to spare: the keep-or-close choice.
					await _snap("story_overtime_choice")
					g.call("_clear_overlay")
					Game.close_round()
					g.call("_sync_phase")
					await _wait(4)
					continue
				var drama := not _drama_done and Game.run.round.pending.is_empty()
				if drama:
					# Capture the staggered stop, the teased third reel and the slam at real speed.
					_drama_done = true
					Persist.settings["anim_speed"] = 1.0
					_drama_t0 = Time.get_ticks_msec()
				g.call("_on_spin_pressed")
				if drama:
					var st: Stage = g.get("stage")
					for at: Array in [[0.45, "drama_spinning"], [1.9, "drama_reel2_landed"], [2.9, "drama_tease"]]:
						await _until_time(float(at[0]))
						await _snap(String(at[1]))
					var w := 0
					while st.reels[2].is_spinning() and w < 600:
						await _wait(1)
						w += 1
					await get_tree().create_timer(0.3).timeout
					await _snap("drama_slam")
					await get_tree().create_timer(0.5).timeout
					await _snap("drama_after")
					Persist.settings["anim_speed"] = 3.0
				await _wait(3)
				var gg := 0
				while (Game.presenting or g.get("_busy")) and gg < 900:
					await _wait(1)
					gg += 1
			RunState.Phase.BOON_SELECTION:
				var ov: Variant = g.get("_overlay")
				if ov is BoonModal:
					var def := ContentDB.db().upgrade(String(Game.run.boon_offer[0]))
					(ov as BoonModal).chosen.emit(0, Effects.auto_targets(def, Game.run.round.wheels, Game.run.meta_rng))
				else:
					g.call("_sync_phase")
				await _wait(4)
			RunState.Phase.ROUND_COMPLETE:
				await _wait(90)
				if Game.run.round_index == 1:
					await _snap("story_wave_judged")
				Game.enter_forge()
				Game.leave_forge()
				main.show_screen("game")
				await _wait(8)
			_:
				await _wait(3)
	if Game.run == null or Game.run.status != "victory":
		errors.append("story chapter did not reach victory (%s)" % (Game.phase_name() if Game.run else "no run"))
		return
	await _wait(120)
	main.show_screen("run_end")
	await _wait(10)
	await _snap("story_epilogue")
	if not Chronicle.is_unlocked(Persist.profile, "troy"):
		errors.append("clearing the Deluge did not unlock Troy")
	await _screen("chronicle")
	await _snap("chronicle_after")
