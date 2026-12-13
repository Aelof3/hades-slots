extends Node
## Quick screenshots of the redesigned screens (menu, setup, gameplay):
##   godot --path . -- --smoke --screens --shots=/abs/dir
## Uses the smoke_* save files and 10% volume like the smoke tour.
var main: Node

func _ready() -> void:
	_run.call_deferred()

func _dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			return a.substr(8)
	return "/tmp"

func snap(p_name: String) -> void:
	await RenderingServer.frame_post_draw
	if _store != Vector2i.ZERO:
		# A window hanging off the screen may stop being presented: draw the frame here.
		await _store_window()
		RenderingServer.force_draw(false)
	if OS.get_cmdline_user_args().has("--overflow"):
		OverflowCheck.run(get_tree().root, p_name)
	var img := get_viewport().get_texture().get_image()
	if _store != Vector2i.ZERO:
		img.convert(Image.FORMAT_RGB8)   # App Store Connect rejects screenshots with alpha
	img.save_png(_dir() + "/" + p_name + ".png")

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

## `--store=WxH`: App Store screenshots at exactly that size (a borderless window at
## the screen's corner, which macOS doesn't shrink to fit the screen as it does a
## framed one). From clover-sim's flow test.
var _store := Vector2i.ZERO

func _store_window() -> void:
	var win := get_window()
	if win.size == _store and win.mode == Window.MODE_WINDOWED:
		return
	win.mode = Window.MODE_WINDOWED
	await wait(0.5)
	win.borderless = true
	win.position = Vector2i.ZERO
	win.size = _store
	await wait(1.0)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--store="):
			var wh := a.substr(8).split("x")
			_store = Vector2i(int(wh[0]), int(wh[1]))
			await _store_window()
	Persist.settings["master"] = 0.1
	Persist.profile["tutorial_done"] = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--text="):
			Persist.settings["text_scale"] = float(a.substr(7))
	Prefs.apply_all()
	await wait(2.6)
	await snap("splash")
	if OS.get_cmdline_user_args().has("--transition"):
		main.transition_to("menu")
		if OS.get_cmdline_user_args().has("--mash"):
			for k in 2:
				await wait(0.15)
				for pr in [true, false]:
					var key := InputEventKey.new()
					key.keycode = KEY_SPACE
					key.physical_keycode = KEY_SPACE
					key.pressed = pr
					Input.parse_input_event(key)
			await wait(2.0)
			print("MASHDBG screen after mashing Space: %s" % main.current_name)
			get_tree().quit()
			return
		for k in 4:
			await wait(0.27)
			await snap("transition_%d" % k)
		get_tree().quit()
		return
	main.show_screen("menu")
	await wait(1.5)
	await snap("menu")
	if OS.get_cmdline_user_args().has("--storeshots"):
		await _store_shots()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--scrollkeep"):
		# Selecting a machine far down the list must not jump the page.
		Persist.profile = Persist.test_profile()
		main.show_screen("tileset", {"back": "menu", "page": "machine"})
		await wait(1.0)
		var scr: Node = main.current
		for n in scr.get_children():
			if n is Control and n.has_meta("tour"):
				n.queue_free()
		scr.call("_open", "machine")
		await wait(0.5)
		var sc: ScrollContainer = scr.get("_scroll")
		sc.scroll_vertical = 900
		await wait(0.3)
		var before := sc.scroll_vertical
		var pick: Button = null
		for b: Node in scr.find_children("*", "Button", true, false):
			var bt := b as Button
			if bt.is_visible_in_tree() and not bt.disabled and sc.get_global_rect().encloses(bt.get_global_rect()) and String(bt.text).to_lower().begins_with("use"):
				pick = bt
				break
		var uses := scr.find_children("*", "Button", true, false).filter(func(x: Node) -> bool: return String((x as Button).text) == "Use")
		print("SCROLLKEEP uses=%d max=%d chapter=%s" % [uses.size(), sc.get_v_scroll_bar().max_value, scr.get("_chapter")])
		print("SCROLLKEEP pick=%s" % (pick.text if pick else "none"))
		if pick:
			pick.grab_focus()
			pick.pressed.emit()
		await wait(0.5)
		var sc2: ScrollContainer = main.current.get("_scroll")
		var f := get_viewport().gui_get_focus_owner()
		print("SCROLLKEEP before=%d after=%d focus=%s" % [before, sc2.scroll_vertical, (f as Button).text if f is Button else str(f)])
		await snap("scrollkeep")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--focustrap"):
		# Arrow keys inside a dialog must never walk out to the screen behind.
		main.current.call("_descent")
		await wait(0.5)
		var modal: Control = main.current.get("_confirm")
		var outside := 0
		var seen := {}
		for key in [KEY_LEFT, KEY_LEFT, KEY_LEFT, KEY_UP, KEY_UP, KEY_UP, KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_DOWN,
				KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_LEFT, KEY_UP, KEY_UP, KEY_LEFT, KEY_DOWN]:
			for pressed in [true, false]:
				var ev := InputEventKey.new()
				ev.keycode = key
				ev.physical_keycode = key
				ev.pressed = pressed
				Input.parse_input_event(ev)
				await get_tree().process_frame
			await wait(0.08)
			var f := get_viewport().gui_get_focus_owner()
			if f == null or not modal.is_ancestor_of(f):
				outside += 1
			else:
				seen[f.get_path()] = true
		print("FOCUSTRAP outside=%d distinct_inside=%d" % [outside, seen.size()])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--dialogs"):
		# Toasts and the confirmation / naming dialogs the smoke tour skips.
		main.show_toast("Laurel awakens: Hymn")
		main.show_toast("Saved to Thread II. Your Legacy, unlocks and Chronicle follow this thread from now on.")
		await wait(0.5)
		await snap("dlg_toast")
		await wait(3.5)
		for step: Array in [["menu", "_descent", []], ["saves", "_rename", [1]], ["saves", "_confirm_delete", [1]],
				["underworld", "_confirm_reset", []], ["tileset", "_confirm_delete", [0]], ["chronicle", "_confirm_abandon", [false]]]:
			main.show_screen(String(step[0]), {"back": "menu"})
			await wait(0.5)
			main.current.callv(String(step[1]), step[2])
			await wait(0.6)
			await snap("dlg_%s%s" % [step[0], step[1]])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--backdrops"):
		# Each backdrop behind Hades with its animated atmosphere.
		Game.new_run("judgment", "mortal", "none", 2024, true)
		main.go_to_run()
		await wait(1.4)
		Game.begin_round()
		main.current.call("_sync_phase")
		var st2: Stage = main.current.get("stage")
		for key: String in ["background", "standard_meadows", "standard_styx", "standard_eclipse", "abyss_02", "deluge", "troy", "vesuvius", "black_death", "great_war"]:
			st2.backdrop_pin = Scenery.DEFAULT if key == "background" else Scenery.DIR % key
			st2.set_backdrop(st2.backdrop_pin, 0.0)
			await wait(3.0)
			await snap("bd_" + key)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--touchtest"):
		# Long-press: a reel opens its inspector; a tooltip shows as a bubble.
		Game.new_run("judgment", "mortal", "none", 2024, true)
		main.go_to_run()
		await wait(1.4)
		Game.begin_round()
		main.current.call("_sync_phase")
		await wait(1.2)
		var stg: Stage = main.current.get("stage")
		var sc := get_viewport().get_final_transform().get_scale()
		var hold := func(at: Vector2) -> void:
			var mv := InputEventMouseMotion.new()
			mv.position = at * sc
			mv.global_position = at * sc
			get_viewport().push_input(mv)
			var dn := InputEventMouseButton.new()
			dn.button_index = MOUSE_BUTTON_LEFT
			dn.pressed = true
			dn.position = at * sc
			dn.global_position = at * sc
			get_viewport().push_input(dn)
		var lift := func(at: Vector2) -> void:
			var up := InputEventMouseButton.new()
			up.button_index = MOUSE_BUTTON_LEFT
			up.pressed = false
			up.position = at * sc
			up.global_position = at * sc
			get_viewport().push_input(up)
		var reel_at: Vector2 = stg.reels[1].get_global_rect().get_center()
		hold.call(reel_at)
		await wait(0.7)
		lift.call(reel_at)
		await wait(0.6)
		await snap("touch_inspect")
		print("TOUCHDBG overlay after reel long-press: ", main.current.get("_overlay"))
		for n in main.current.find_children("*", "Inspector", true, false):
			n.queue_free()
		await wait(0.4)
		var wat := Vector2(212, 628)   # the WAGER odds tile (has a tooltip)
		hold.call(wat)
		await wait(0.7)
		await snap("touch_tooltip")
		lift.call(wat)
		await wait(0.4)
		var flick := func(from: Vector2, to: Vector2) -> void:
			hold.call(from)
			await get_tree().process_frame
			var mv2 := InputEventMouseMotion.new()
			mv2.position = to * sc
			mv2.global_position = to * sc
			get_viewport().push_input(mv2)
			await get_tree().process_frame
			lift.call(to)
		# Swipe down on the machine's crest: the lever pulls.
		var spins0 := Game.run.round.spins_used
		var mc: Vector2 = stg.machine_center() + Vector2(0, -150)
		await flick.call(mc, mc + Vector2(0, 160))
		await wait(4.5)
		print("TOUCHDBG swipe-down spin: spins %d -> %d" % [spins0, Game.run.round.spins_used])
		# Swipe up on a wheel with a result pending: it nudges.
		var n0 := SpinResolver.nudges_left(Game.run)
		var r0: Vector2 = stg.reels[0].get_global_rect().get_center()
		await flick.call(r0 + Vector2(0, 40), r0 + Vector2(0, -60))
		await wait(1.5)
		print("TOUCHDBG swipe-up nudge: nudges %d -> %d" % [n0, SpinResolver.nudges_left(Game.run)])
		await snap("touch_after_gestures")
		# Tap assist: a tap 14 px below the Back plate still presses it.
		main.show_screen("codex")
		await wait(0.6)
		var bb: Button = main.current.get("_back_btn")
		var miss := Vector2(bb.get_global_rect().get_center().x, bb.get_global_rect().end.y + 14)
		hold.call(miss)
		await get_tree().process_frame
		lift.call(miss)
		await wait(0.5)
		print("TOUCHDBG tap just below Back: now on %s" % main.current_name)
		main.show_screen("codex")
		await wait(0.6)
		var bb2: Button = main.current.get("_back_btn")
		var hit := bb2.get_global_rect().get_center()
		hold.call(hit)
		await get_tree().process_frame
		lift.call(hit)
		await wait(0.5)
		print("TOUCHDBG tap ON Back: now on %s" % main.current_name)
		# Back closes a dialog first, then leaves the screen.
		main.show_screen("saves")
		await wait(0.6)
		main.current.call("_rename", 1)
		await wait(0.3)
		var back := InputEventAction.new()
		back.action = "pause"
		back.pressed = true
		Input.parse_input_event(back)
		await wait(0.3)
		print("TOUCHDBG back with a dialog open: still on %s" % main.current_name)
		Input.parse_input_event(back)
		await wait(0.5)
		print("TOUCHDBG back again: now on %s" % main.current_name)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--wheelprobe"):
		for scr: String in ["tileset", "codex"]:
			main.show_screen(scr, {"back": "menu"})
			await wait(0.8)
			var gp: Node = main.current
			gp.call("_open", "machine" if scr == "tileset" else "tiles")
			await wait(0.4)
			var sc: ScrollContainer = gp.get("_scroll")
			var at := sc.get_global_rect().get_center()
			var mv := InputEventMouseMotion.new()
			mv.position = at
			mv.global_position = at
			get_viewport().push_input(mv)
			await get_tree().process_frame
			@warning_ignore("incompatible_ternary")
			print("WHEELDBG %s hovered=%s path=%s" % [scr, get_viewport().gui_get_hovered_control(), get_viewport().gui_get_hovered_control().get_path() if get_viewport().gui_get_hovered_control() else ""])
			for k in 3:
				for pressed in [true, false]:
					var wb := InputEventMouseButton.new()
					wb.button_index = MOUSE_BUTTON_WHEEL_DOWN
					wb.pressed = pressed
					wb.position = at
					wb.global_position = at
					get_viewport().push_input(wb)
				await get_tree().process_frame
			await wait(0.3)
			print("WHEELDBG %s scroll_vertical=%d" % [scr, sc.scroll_vertical])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--scrollprobe"):
		for scr: String in ["tileset", "codex", "underworld", "achievements"]:
			main.show_screen(scr, {"back": "menu"})
			await wait(0.6)
			var gp: Node = main.current
			for ch: Array in gp.get("chapters"):
				gp.call("_open", String(ch[0]))
				await wait(0.4)
				var sc: ScrollContainer = gp.get("_scroll")
				var bar := sc.get_v_scroll_bar()
				var grid: Control = gp.get("_grid")
				print("SCROLLDBG %s/%s scroll=%s grid=%s parent_ok=%s max=%d page=%d visible=%s" % [scr, ch[0], sc.size, grid.size, grid.get_parent() == sc, bar.max_value, bar.page, bar.visible])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--musicprobe"):
		for ch: String in ContentDB.db().chapter_order:
			var t := Sfx.chapter_track(ch)
			print("MUSICDBG %s -> %s %s" % [ch, t if t != "" else "(gameplay songs)", Sfx.call("_list", t) if t != "" else ""])
		print("MUSICDBG abyss -> %s" % [Sfx.call("_list", "abyss-track-")])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--handfire"):
		# A hand tilted hard: its fire must still rise straight up.
		Game.new_run("judgment", "mortal", "none", 2024, true)
		main.go_to_run()
		await wait(1.4)
		Game.begin_round()
		main.current.call("_sync_phase")
		await wait(0.6)
		var st4: Stage = main.current.get("stage")
		var hud: Variant = main.current.get("hud")
		if hud is CanvasItem:
			(hud as CanvasItem).visible = false
		var rig := st4.hades
		var lh: Control = rig.get("_lh")
		st4.cam_to(lh.get_global_rect().get_center(), 2.2, 0.0, 0.0, 0.01)
		for k in 2:
			st4.hand_fx.flare(-1, Color("#7fe6ff"), 1.4, 5.0)
			rig.set("lift", 0.0 if k == 0 else 0.6)
			await wait(1.2)
			await snap("handfire_%d" % k)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--toll"):
		main.show_screen("cutscene", {"chapter": "troy", "then": "chronicle"})
		await wait(0.5)
		main.current.call("_to_toll")
		await wait(8.0)
		await snap("toll_embers")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--burnseq"):
		# Troy shot 1 settling, then a dense run of frames across 1 -> 2.
		main.show_screen("cutscene", {"chapter": "troy", "then": "chronicle"})
		await wait(4.0)
		await snap("seq_00")
		var cs3: Node = main.current
		cs3.call("_advance")
		await wait(0.1)
		cs3.call("_advance")
		for k in 12:
			await wait(0.2)
			await snap("seq_%02d" % (k + 1))
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--bolts"):
		# Every close-lightning shot, many strikes overlaid per capture.
		for pair: Array in [["deluge", 2], ["deluge", 3], ["thera", 3]]:
			main.show_screen("cutscene", {"chapter": String(pair[0]), "then": "chronicle"})
			await wait(0.3)
			var csb: Node = main.current
			csb.set("_i", int(pair[1]) - 2)
			csb.call("_next")
			await wait(2.5)
			var fxn: CutsceneFX = csb.get("_fx")
			for k in 3:
				fxn.call("_strike")
				await get_tree().process_frame
				await snap("bolt_%s_%d_%d" % [pair[0], pair[1], k])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--fxhandover"):
		# Deluge shot 2 (rain, lightning) burning into shot 3: the rain must
		# leave with its picture, not before it.
		main.show_screen("cutscene", {"chapter": "deluge", "then": "chronicle"})
		await wait(0.3)
		var cs2: Node = main.current
		cs2.set("_i", 0)
		cs2.call("_next")
		await wait(4.0)
		await snap("hand_0_before")
		cs2.call("_next")
		for k in 4:
			await wait(0.45)
			await snap("hand_%d" % (k + 1))
		await wait(2.0)
		cs2.call("_to_toll")
		await wait(6.0)
		await snap("hand_toll")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--cutscenefx"):
		# One shot per effect family, settled for a few seconds.
		var shots: Array = [["deluge", 2], ["deluge", 4], ["krakatoa", 2], ["athens", 3], ["black_death", 1], ["great_war", 5], ["influenza", 4], ["deluge", 5], ["mongols", 4]]
		for a2 in OS.get_cmdline_user_args():
			if a2.begins_with("--fxshots="):
				shots = []
				for one in a2.substr(10).split(","):
					var bits := one.split(":")
					shots.append([bits[0], int(bits[1])])
		for pair: Array in shots:
			main.show_screen("cutscene", {"chapter": String(pair[0]), "then": "chronicle"})
			await wait(0.3)
			var cs: Node = main.current
			cs.set("_i", int(pair[1]) - 2)
			cs.call("_next")
			await wait(5.0)
			await snap("fx_%s_%d" % [pair[0], pair[1]])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--cutscene"):
		# A chapter opening: first shot with its title, a caption typing,
		# a smoke dissolve mid-way, a later shot, and the toll counting up.
		main.show_screen("cutscene", {"chapter": "black_death", "then": "chronicle"})
		await wait(2.2)
		await snap("cut_1_title")
		await wait(2.0)
		await snap("cut_1_text")
		main.current.call("_advance")
		main.current.call("_advance")
		await wait(0.9)
		await snap("cut_2_dissolve")
		await wait(3.0)
		await snap("cut_2")
		main.current.call("_advance")
		main.current.call("_advance")
		await wait(4.0)
		await snap("cut_3")
		main.current.call("_to_toll")
		await wait(2.6)
		await snap("cut_toll_counting")
		await wait(2.5)
		await snap("cut_toll")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--abyss"):
		# Abyss cosmetics equipped, the Treasury, the Descent, a relic offer.
		var prof := Persist.profile
		var keep := prof.duplicate(true)
		prof["wins"] = maxi(1, int(prof.get("wins", 0)))
		prof["shards"] = 60
		prof["cosmetics"] = ["glow_machine_spectral", "glow_handle_ember", "glow_hades_crimson", "hand_soulfire", "crown_flame"]
		prof["cosmetics_on"] = {}
		for cid: String in prof["cosmetics"]:
			Abyss.equip(prof, cid)
		main.show_screen("menu")
		await wait(1.6)
		await snap("abyss_menu")
		main.current.call("_descent")
		await wait(0.6)
		await snap("abyss_descent")
		main.show_screen("underworld")
		await wait(0.4)
		main.current.call("_open", "abyss")
		await wait(0.6)
		await snap("abyss_treasury")
		Game.new_dive(1, ["vow_haste"])
		main.go_to_run()
		await wait(1.4)
		Game.begin_round()
		main.current.call("_sync_phase")
		await wait(1.4)
		await snap("abyss_game")
		Abyss.maybe_offer(Game.run, 15)
		RunFlow.open_shop(Game.run)
		main.show_screen("shop")
		await wait(1.0)
		await snap("abyss_relics")
		Persist.profile.clear()
		Persist.profile.merge(keep)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--tipjar"):
		# The drink button and the tip jar (Tips fakes a store under --tipjar).
		main.current.call("_open_tip_jar")
		await wait(0.8)
		await snap("tipjar")
		var jar: Node = main.current.get("_confirm")
		(jar.find_child("Drink_Redbull", true, false) as Button).pressed.emit()
		await wait(Tips.MOCK_DELAY + 0.4)
		await snap("tipjar_thanked")
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--dive"):
		# The Dive button (needs a standard win), with and without a run to continue.
		var wins := int(Persist.profile.get("wins", 0))
		Persist.profile["wins"] = maxi(1, wins)
		main.show_screen("menu")
		await wait(1.0)
		await snap("menu_dive")
		Game.new_dive()
		main.go_to_run()
		await wait(1.6)
		await snap("dive_briefing")
		Persist.profile["wins"] = wins
		get_tree().quit()
		return
	# Cursor manager: hover a menu button, then empty scene.
	var cm: Node = null
	for c in main.get_children():
		if c is CursorManager:
			cm = c
	var btn := get_viewport().gui_get_focus_owner() as Control
	if cm and btn:
		var sc := get_viewport().get_final_transform().get_scale()
		for at: Vector2 in [btn.get_global_rect().get_center(), Vector2(900, 60)]:
			var mm := InputEventMouseMotion.new()
			mm.position = at * sc
			mm.global_position = at * sc
			get_viewport().push_input(mm)
			await wait(0.3)
			print("CURSOR at %s: %s" % [at, cm.get("_arrow")])
	# Arrow-key navigation: report where each press lands.
	var seq := ["ui_down", "ui_right", "ui_down", "ui_left", "ui_down", "ui_right", "ui_down", "ui_right", "ui_down", "ui_up"]
	var trail: Array[String] = [str((get_viewport().gui_get_focus_owner() as Button).text)]
	for a: String in seq:
		var ev := InputEventAction.new()
		ev.action = a
		ev.pressed = true
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame
		var f := get_viewport().gui_get_focus_owner()
		trail.append("%s->%s" % [a.substr(3), (f as Button).text if f is Button else "?"])
	print("NAV ", " | ".join(trail))
	main.show_screen("underworld")
	await wait(0.6)
	await snap("underworld")
	main.current.call("_open", "engines")
	await wait(0.4)
	await snap("underworld_engines")
	main.current.call("_open", "history")
	await wait(0.4)
	await snap("underworld_history")
	main.show_screen("achievements")
	await wait(0.6)
	await snap("achievements")
	for ch in ["rules", "upgrades", "combos", "machines"]:
		main.show_screen("codex", {"back": "menu"})
		await wait(0.4)
		main.current.call("_open", ch)
		await wait(0.6)
		await snap("codex_" + ch)
	main.show_screen("setup")
	await wait(1.0)
	await snap("setup")
	for pg in ["tilesets", "machine", "handle", "tiles", "pool"]:
		main.show_screen("tileset", {"page": pg})
		await wait(0.6)
		await snap("tileset_" + pg)
		if pg == "tiles":
			# Hover the first icon of the overview: its remove badge shows.
			var cells: Array = main.current.get("_ov_cells")
			if not cells.is_empty():
				var c: Control = cells[0][0]
				var at := c.get_global_rect().get_center()
				var sc := get_viewport().get_final_transform().get_scale()
				Input.warp_mouse(at * sc)
				var mm := InputEventMouseMotion.new()
				mm.position = at * sc
				mm.global_position = at * sc
				get_viewport().push_input(mm)
				await wait(0.3)
				await snap("tileset_tiles_hover")
				main.current.call("_tile_modal", String((Loadout.selected(Persist.profile)["tiles"] as Dictionary).keys()[0]))
				await wait(0.4)
				await snap("tileset_tiles_modal")
	main.show_screen("saves")
	await wait(0.6)
	await snap("threads")
	for sc in ["settings", "credits", "chronicle"]:
		main.show_screen(sc, {"back": "menu"})
		await wait(0.6)
		await snap("screen_" + sc)
	if OS.get_cmdline_user_args().has("--pacts"):
		# Pact cards with real text (the smoke profile has none unlocked).
		var un: Array = Persist.profile.get("unlocked", [])
		var added := false
		if not un.has("pact_burden"):
			un.append("pact_burden")
			added = true
		main.show_screen("setup")
		await wait(1.0)
		await snap("setup_pacts")
		if added:
			un.erase("pact_burden")
	if OS.get_cmdline_user_args().has("--machines"):
		# Machine skins and handle levers in gameplay (built directly, so
		# locked bases can be shown), then pulled mid-animation.
		for pair: Array in [["oracle", "oar"], ["pandora", "serpent"], ["poseidon", "scepter"], ["midas", "crank"]]:
			Game.run = RunFlow.new_run(2024, String(pair[0]), "mortal", "none", [] as Array[String], true, {}, [], String(pair[1]))
			main.go_to_run()
			await wait(1.4)
			Game.begin_round()
			main.current.call("_sync_phase")
			await wait(1.2)
			await snap("machine_%s" % pair[0])
			var fr: MachineFrame = (main.current.get("stage") as Stage).machine
			fr.lever_t = 4.0
			await wait(0.05)
			await snap("lever_%s" % pair[1])
		get_tree().quit()
		return
	Game.new_run("judgment", "mortal", "none", 2024, true)
	main.go_to_run()
	await wait(1.6)
	await snap("briefing")
	Game.begin_round()
	main.current.call("_sync_phase")
	await wait(2.0)
	await snap("game")
	var g: Node = main.current
	if OS.get_cmdline_user_args().has("--coins"):
		# A won wager: small obols burst out from behind the big coin.
		var st0: Stage = g.get("stage")
		var coin := SpinningCoin.new()
		coin.face = UI.tile_tex("obol")
		coin.radius = 66.0
		coin.size = Vector2(240, 260)
		coin.position = st0.machine_center() - coin.size * 0.5 - Vector2(0, 30)
		st0.world.add_child(coin)
		coin.glow = 1.0
		var spray := CoinBurst.new()
		spray.position = coin.position + coin.size * 0.5
		st0.world.add_child(spray)
		st0.world.move_child(spray, coin.get_index())
		spray.burst(48, 1.25)
		for k in 3:
			await wait(0.18)
			await snap("coins_%d" % k)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--showcase"):
		# A picked card in the spotlight: rays centred on it, running off-screen.
		RunFlow.make_boon_offer(Game.run)
		if OS.get_cmdline_user_args().has("--structure"):
			Game.run.boon_offer = ["wider_window", "momentum", "infernal_pact"]
		# Own one copy of each offer: the cards show level 2 totals.
		for oid: Variant in Game.run.boon_offer:
			Game.run.upgrades.append({"id": String(oid), "targets": {}, "source": "forge"})
		var m := BoonModal.new()
		g.call("_set_overlay", m)
		m.open(Game.run)
		await wait(0.8)
		await snap("boon_levels")
		if OS.get_cmdline_user_args().has("--noaura"):
			for cd: Control in m.get("_cards"):
				for ch in cd.get_children():
					if ch is CardAura:
						(ch as CanvasItem).visible = false
			await wait(0.2)
			await snap("boon_noaura")
			m.queue_free()
			RunFlow.open_shop(Game.run)
			main.show_screen("shop")
			await wait(1.0)
			await snap("forge_aura")
			var cd0: Button = main.current.get("_cards")[0]
			print("CARDDBG rect ", cd0.get_global_rect(), " parent ", cd0.get_parent().get_class())
			for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed", "normal_mirrored", "hover_mirrored", "pressed_mirrored", "disabled_mirrored", "hover_pressed_mirrored"]:
				print("CARDDBG ", st, " ", cd0.get_theme_stylebox(st))
			for ch in cd0.get_children():
				@warning_ignore("incompatible_ternary")
				print("CARDDBG child ", ch.get_class(), " ", ch.get_script().resource_path if ch.get_script() else "", " ", (ch as Control).get_global_rect() if ch is Control else "")
			var par := cd0.get_parent() as Control
			while par != null:
				var sb: StyleBox = par.get_theme_stylebox("panel") if par is PanelContainer else null
				print("CARDDBG up ", par.get_class(), " ", par.get_global_rect(), " ", sb)
				par = par.get_parent() as Control
			for cd: Control in main.current.get("_cards"):
				for ch in cd.get_children():
					if ch is CardAura:
						(ch as CanvasItem).visible = false
			await wait(0.2)
			await snap("forge_noaura")
			for cd: Control in main.current.get("_cards"):
				for ch in cd.get_children():
					if ch is CardFace:
						(ch as CanvasItem).visible = false
			await wait(0.2)
			await snap("forge_noface")
			for cd: Control in main.current.get("_cards"):
				cd.self_modulate = Color(1, 1, 1, 0)
				for ch in cd.get_children():
					if ch is CanvasItem:
						(ch as CanvasItem).visible = false
			await wait(0.2)
			await snap("forge_nocard")
			get_tree().quit()
			return
		var cards: Array = m.get("_cards")
		UI.showcase_card(cards[cards.size() - 1], m, UI.rarity_color("rare"), cards)
		await wait(0.55)
		await snap("showcase_mid")
		await wait(0.4)
		await snap("showcase_hold")
		get_tree().quit()
		return
	# Tileset-building showcase: special tiles, hazards and enchantments in view.
	if OS.get_cmdline_user_args().has("--tiles"):
		var rs: RoundState = Game.run.round
		var show := [["lantern", "gilded"], ["bomb", "sealed"], ["elysium", "cracked"]]
		for c in 3:
			var w: Array = rs.wheels[c]
			var t: Dictionary = w[int(rs.stops[c]) % w.size()]
			t["type"] = show[c][0]
			if show[c][1] != "":
				t["ench"] = show[c][1]
			if t["type"] == "bomb":
				t["fuse"] = 1
		g.call("_resync_reels")
		await wait(0.6)
		await snap("tiles_reels")
		main.show_screen("codex", {"back": "menu"})
		await wait(0.4)
		main.current.call("_open", "tiles")
		await wait(0.5)
		await snap("codex_tiles")
		main.current._scroll.scroll_vertical = 700
		await wait(0.3)
		await snap("codex_tiles2")
		main.show_screen("chronicle", {"select": "black_death"})
		await wait(0.6)
		await snap("chronicle_card")
		# A later standard round: the hall has changed.
		Game.run.round.index = 8
		main.go_to_run()
		await wait(1.6)
		await snap("late_round")
		get_tree().quit()
		return
	var st: Stage = g.get("stage")
	st.cast("beam", st.machine_center(), UI.GOLD, 1, 1.4)
	await wait(0.55)
	await snap("spell_beam")
	await wait(1.05)
	await snap("spell_fade")
	await wait(1.4)
	st.cast("bolt", st.machine_center() + Vector2(-60, 40), UI.VIOLET, 0, 0.9)
	await wait(0.5)
	await snap("spell_bolt")
	await wait(1.0)
	g.call("_toggle_hold", 1)
	await wait(0.6)
	await snap("held")
	g.call("_toggle_hold", 1)
	await wait(0.3)
	if g.has_method("_on_spin_pressed"):
		g.call("_on_spin_pressed")
		await wait(0.24)
		await snap("lever_pulled")
		for k in 6:
			await wait(0.5)
			await snap("reveal_%d" % k)
		await wait(1.8)
		await snap("game_result")
		if int(Game.run.round.pending.get("score", 0)) > 0:
			g.call("_on_wager_pressed")
			for k in 4:
				await wait(0.22)
				await snap("wager_%d" % k)
	get_tree().quit()


## `--storeshots` (with `--store=WxH`): the App Store set. A late Chronicle chapter's
## big machine mid-reveal on a spin with several lines, boon cards, the Forge, a
## cutscene shot, the Chronicle and the Underworld (the menu is snapped before).
func _store_shots() -> void:
	main.show_screen("cutscene", {"chapter": "black_death", "then": "chronicle"})
	await wait(1.0)
	main.current.call("_advance")
	main.current.call("_advance")
	await wait(4.5)
	await snap("store_3_cutscene")
	main.show_screen("chronicle", {"select": "black_death"})
	await wait(1.0)
	await snap("store_5_chronicle")
	Game.new_story("influenza", 7)
	main.go_to_run()
	await wait(1.6)
	Game.begin_round()
	var g: Node = main.current
	g.call("_sync_phase")
	await wait(1.5)
	var best := -1
	for attempt in 14:
		g.call("_on_spin_pressed")
		var shots: Array[Image] = []
		for k in 8:
			await wait(0.45)
			await RenderingServer.frame_post_draw
			RenderingServer.force_draw(false)
			var shot := get_viewport().get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shots.append(shot)
		var ev: Dictionary = Game.run.round.pending.get("ev", {})
		var lines: int = (ev.get("lines", []) as Array).size()
		print("STORESHOT attempt %d lines %d" % [attempt, lines])
		if lines > best:
			best = lines
			for k in shots.size():
				shots[k].save_png(_dir() + "/store_2_reveal_%d.png" % k)
		await wait(2.5)
		if best >= 4 or Game.run.round.finished:
			break
	RunFlow.make_boon_offer(Game.run)
	var m := BoonModal.new()
	g.call("_set_overlay", m)
	m.open(Game.run)
	await wait(1.0)
	await snap("store_4_boons")
	m.queue_free()
	RunFlow.open_shop(Game.run)
	main.show_screen("shop")
	await wait(1.2)
	await snap("store_6_forge")
	main.show_screen("underworld")
	await wait(1.0)
	await snap("store_7_underworld")
	# The menu as a player sees it: no run to continue, an ordinary thread, and
	# (with --tipjar) the drink button iOS shows in Quit's place. The smoke run
	# save is put back afterwards.
	var run_bytes := FileAccess.get_file_as_bytes(Persist.RUN_PATH)
	Persist.clear_run()
	var keep := {"name": Persist.profile.get("name"), "legacy": Persist.profile.get("legacy")}
	Persist.profile["name"] = Persist.default_name(1)
	Persist.profile["legacy"] = 140
	main.show_screen("menu")
	await wait(1.5)
	await snap("store_1_menu")
	Persist.profile.merge(keep, true)
	if not run_bytes.is_empty():
		var f := FileAccess.open(Persist.RUN_PATH, FileAccess.WRITE)
		f.store_buffer(run_bytes)
		f.close()
