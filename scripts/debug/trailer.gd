extends "res://scripts/debug/sizzle_reel.gd"
## The full trailer: every system of the game, cut to
## assets/audio/music/sizzle-reel-long-version-track-song-1_The_Great_Unwinding.mp3
## (179.9s, 100 BPM, beat 0.6s on a grid from 0.9s; quiet intro to 23.7s,
## drop at 23.7, full energy to 96.3, breakdown 96.3-120.3, second drop at
## 120.3 building to a peak ~160, final hits 170.27 / 171.44, fade to 180).
## Built on the sizzle reel's stage helpers, plus real screens dropped in
## (Play the Odds, the Underworld, Achievements, Threads of Fate) and live
## Chronicle cutscenes. Render with tools/make_trailer.sh.

const TRAILER_END := 179.9
var _insert: Control = null

## Beat n on the track's grid (beat 0 = 0.9s).
func B(n: float) -> float:
	return 0.9 + 0.6 * n

# ------------------------------------------------------------ inserts ---

## Drops a real screen into the shot (above the stage, under captions),
## with a slow push-in. Replaces the previous insert.
func _screen(script_path: String, args: Dictionary, push: float = 1.06, time: float = 3.0) -> Control:
	_clear_insert()
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)
	_root.move_child(holder, _overlay.get_index())
	var scr: Control = load(script_path).new()
	scr.set("main", main)
	holder.add_child(scr)
	scr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if scr.has_method("setup"):
		scr.call("setup", args)
	var back: Variant = scr.get("_back_btn")
	if back is Control:
		(back as Control).visible = false
	holder.pivot_offset = Vector2(640, 360)
	holder.create_tween().tween_property(holder, "scale", Vector2.ONE * push, time).set_trans(Tween.TRANS_SINE)
	_insert = holder
	return scr

## A Chronicle cutscene shot, live (its picture, effects and narration).
func _cutscene(chapter: String, shot: int) -> void:
	var cs := _screen("res://scripts/screens/cutscene.gd", {"chapter": chapter, "then": "chronicle"}, 1.0, 1.0)
	for k in ["_skip", "_hint"]:
		var n: Variant = cs.get(k)
		if n is Control:
			(n as Control).visible = false
	cs.set("_i", shot - 2)
	cs.call("_next")
	var tb: Variant = cs.get("_title_box")
	if tb is Control:
		(tb as Control).visible = false

func _clear_insert() -> void:
	if _insert != null and is_instance_valid(_insert):
		_insert.queue_free()
	_insert = null

## Swaps the cabinet art (one of the machines).
func _skin(id: String) -> void:
	var path := "res://assets/source/machines/%s.png" % id
	if ResourceLoader.exists(path):
		stage.machine.tex = UI.tex(path)
		stage.machine.queue_redraw()

## Swaps the lever art (one of the handles).
func _handle(id: String) -> void:
	var dir := "res://assets/scene/lever/%s/" % id
	if not FileAccess.file_exists(dir + "lever.json"):
		return
	var m := stage.machine
	var frames: Array[Texture2D] = []
	for i in 6:
		frames.append(UI.tex(dir + "lever_%d.png" % i))
	m.set("_lever", frames)
	var f := FileAccess.open(dir + "lever.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	m.set("_lever_box", Rect2(float(d["x"]), float(d["y"]), float(d["w"]), float(d["h"])))
	m.queue_redraw()

## A small chapter title at the top for the Chronicle montage.
func _era(title: String, era: String) -> void:
	_caption("%s  ·  %s" % [title.to_upper(), era], "whisper", 2.0, Color("#e8dcff"), 70)

## Captions never stack: a new one first clears any still showing near the
## same height (a quick fade), then appears.
func _caption(text: String, style: String, hold: float, color: Color = Color("#f1e6ff"), y: float = 560.0, size: int = 56) -> void:
	for c in _overlay.get_children():
		if c is Label and c.has_meta("cap_y") and absf(float(c.get_meta("cap_y")) - y) < 80.0 and not c.is_queued_for_deletion():
			var old := c as Label
			old.remove_meta("cap_y")
			var tw := old.create_tween()
			tw.tween_property(old, "modulate:a", 0.0, 0.1)
			tw.tween_callback(old.queue_free)
	super._caption(text, style, hold, color, y, size)
	var newest := _overlay.get_child(_overlay.get_child_count() - 1)
	if newest is Label:
		newest.set_meta("cap_y", y)
		# No soft glow: a translucent shadow is drawn per letter, so where
		# neighbours overlap it stacks into blotches. The opaque outline stays.
		newest.add_theme_constant_override("shadow_outline_size", 0)
		newest.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		if style != "whisper":
			UI.use_display(newest)   # carved letters for the big captions

## A big win's lines: a couple of straight rows plus every special pattern
## the machine can show (serpent, valley, crown, ...), each its own shade.
func _trace_mix(color: Color, stagger: float = 0.07) -> void:
	var n := stage.reels.size()
	var rows: int = stage.reels[0].rows
	var pats: Array = []
	pats.append_array(Grid.PATTERN_ORDER)
	var i := 0
	var shades := [color, color.lightened(0.35), Color("#c9a8ff"), Color("#7fe6ff"), color.darkened(0.15)]
	for l: Dictionary in Grid.lines(n, rows, pats):
		var id := String(l["id"])
		if id.begins_with("row") and not (id == "row0" or id == "row%d" % (rows - 1)):
			continue
		stage.lines.trace(l["cells"], shades[i % shades.size()], i * stagger, 0.32)
		i += 1
	for reel in stage.reels:
		var rr: Array = []
		for r in rows:
			rr.append(r)
		reel.mark_win(color, rr)

func _backdrop(key: String) -> void:
	stage.backdrop_pin = Scenery.DEFAULT if key == "" else Scenery.DIR % key
	stage.set_backdrop(stage.backdrop_pin, 0.0)

# ----------------------------------------------------------- timeline ---

func _build_timeline() -> void:
	if is_equal_approx(_end, END):
		_end = TRAILER_END
	# Everything unlocked, so every screen has something to show (in memory).
	Persist.profile = Persist.test_profile()
	for f: String in Persist.THREAD_FLAGS:
		Persist.profile[f] = true
	var M := func() -> Vector2: return stage.machine_center()
	var GOLD := UI.GOLD
	var VIO := Color("#b07cff")
	var CYAN := Color("#7fe6ff")
	var RED := UI.CRIMSON
	var PALE := Color("#d9c8ff")

	# ===== A. Cold open (0 - 23.7): a held breath, building. =====
	at(0.0, func() -> void:
		stage.tension(true)
		stage.hades.eye_power = 0.0
		_cut(_eyes(), 4.4, -3.0, 0.0))
	at(B(0), func() -> void:
		_fade_black(0.0, 3.5)
		stage.hades.eye_power = 2.6
		stage.pulse_eyes(1.6)
		_move(_eyes() + Vector2(0, 80), 2.0, 0.0, 0.0, 6.5))
	at(B(2), func() -> void: _caption("Since the first soul crossed the river,", "whisper", 2.6, PALE, 590))
	at(B(7), func() -> void: _caption("every one of them has been judged.", "whisper", 2.6, PALE, 590))
	# The three fates, slow, two bars apart.
	at(B(12), func() -> void:
		_cut(_portal("elysium") + Vector2(-30, 10), 2.4, 4.0, 0.03)
		_move(_portal("elysium"), 2.1, 1.0, 0.0, 2.2)
		stage.flow.send("elysium", 0, 1.4, 18)
		(stage.portals["elysium"] as Portal).flash()
		_caption("PARADISE", "slam", 1.8, GOLD, 600, 64))
	at(B(16), func() -> void:
		_cut(_portal("asphodel") + Vector2(-30, 0), 2.4, -4.0, -0.03)
		_move(_portal("asphodel"), 2.1, -1.0, 0.0, 2.2)
		stage.flow.send("asphodel", 0, 1.4, 14)
		(stage.portals["asphodel"] as Portal).flash()
		_caption("OBLIVION", "slam", 1.8, Color("#c9a8ff"), 600, 64))
	at(B(19), func() -> void:
		_cut(_portal("tartarus") + Vector2(-30, -10), 2.5, 5.0, 0.04)
		_move(_portal("tartarus"), 2.2, 2.0, 0.0, 2.0)
		stage.flow.send("tartarus", 0, 1.3, 18)
		stage.damnation(13)
		_caption("DAMNATION", "slam", 1.6, RED, 600, 64))
	at(B(23), func() -> void:
		stage.tension(false)
		stage.impact.captions.clear()
		_cut(_eyes() + Vector2(0, 260), 1.05, -6.0, 0.05)
		_move(_eyes() + Vector2(0, 160), 1.3, -2.0, 0.0, 3.0)
		stage.hades.round_won()
		stage.hand_fx.flare(-1, VIO, 1.6))
	at(B(23.5), func() -> void: _caption("One god. All of eternity.", "whisper", 2.0, PALE, 560))
	# Two lines that stand together until the fade (85 px apart, so neither clears the other).
	at(B(27), func() -> void: _caption("WHY JUDGE...", "slam", 2.6, Color("#f1e6ff"), 515, 52))
	at(B(29), func() -> void: _caption("WHEN YOU CAN TEST THE FATES?", "slam", 1.25, GOLD, 600, 58))
	at(B(31), func() -> void: _fade_black(1.0, 0.08))
	# 21.77 HIT: the machine, revealed.
	at(21.77, func() -> void:
		_fade_black(0.0, 0.08)
		stage.flash(Color.WHITE, 0.8)
		stage.hades.rest(0.4)
		_cut(M.call() + Vector2(0, -40), 0.95, 0.0, 0.0)
		_move(stage.lever_point() + Vector2(40, 40), 2.2, 4.0, 0.03, 1.8)
		_caption("SO HE BUILT A MACHINE.", "slam", 1.7, GOLD, 600, 58))

	# ===== B. The game (23.7 - 48): the core loop. =====
	at(23.7, func() -> void:
		stage.hades.engulf_in(VIO, CYAN, false)
		stage.flash(Color.WHITE, 0.85)
		stage.charge(1)
		stage.cam_kick(0.08, 5.0)
		stage.shake(10.0)
		stage.cast("beam", M.call(), GOLD, -1, 0.7)
		_spin_land(_grid(3, "elysium"), 1.6, true)
		_move(M.call(), 1.55, 2.0, 0.0, 0.9))
	at(B(41), func() -> void:
		_cut(M.call() + Vector2(0, 20), 1.45, 0.0, 0.0)
		_trace_rows(1, GOLD)
		stage.slam(2, _all_cells())
		stage.impact.number(120, "SOULS SAVED", M.call() - Vector2(0, 30), GOLD, true)
		stage.flow.send("elysium", 0, 1.0, 20)
		stage.hades.react({"ev": {"e_pct": 100}, "saved": 6})
		_caption("LINE THEM UP", "slam", 1.2, GOLD, 640, 52))
	at(B(44), func() -> void:
		stage.lines.clear()
		_cut(_portal("elysium") + Vector2(-140, 40), 1.7, -3.0, 0.0)
		_move(_portal("tartarus") + Vector2(-140, -30), 1.7, 3.0, 0.0, 1.6)
		for k in ["elysium", "asphodel"]:
			stage.flow.send(k, 0, 1.2, 24)
		_caption("SAVE THE WORTHY", "slam", 1.2, Color("#e8dcff"), 610, 50))
	# 28.47 HIT: Tartarus claims.
	at(28.47, func() -> void:
		_cut(M.call(), 1.3, -5.0, 0.04)
		for reel in stage.reels:
			reel.set_tiles(_strip_of("tartarus", reel.rows))
			reel.set_index(0)
		_trace_rows(1, RED)
		stage.damnation(40)
		stage.flow.send("tartarus", 0, 1.0, 26)
		stage.shake(12.0)
		stage.cam_kick(0.09, -5.0)
		_caption("OR LOSE THEM", "slam", 1.2, RED, 610, 56))
	# Hold, nudge, wager: one beat-pair each.
	at(B(46), func() -> void:
		stage.lines.clear()
		_set_wheels(5, 3)
		_cut(M.call(), 1.3, 0.0, 0.0)
		var r1: ReelView = stage.reels[1]
		r1.held = true
		stage.cast("bolt", _reel_c(1), CYAN, 0, 0.3)
		_caption("HOLD", "slam", 0.9, CYAN, 620, 60))
	at(B(48), func() -> void:
		var r3: ReelView = stage.reels[3]
		r3.spin_to(6, 0.3, 0)
		stage.cast("bolt", _reel_c(3), CYAN, 1, 0.3)
		_cut(_reel_c(3), 2.2, 3.0, 0.0)
		_caption("NUDGE", "slam", 0.9, CYAN, 620, 60))
	at(B(50), func() -> void:
		_cut(M.call(), 1.2, 0.0, 0.0)
		var dim := ColorRect.new()
		dim.color = Color(0.02, 0.0, 0.06, 0.7)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.name = "dim"
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(dim)
		_coin = SpinningCoin.new()
		_coin.face = UI.tile_tex("obol")
		_coin.radius = 120.0
		_coin.size = Vector2(420, 460)
		_coin.position = Vector2(640, 360) - _coin.size * 0.5
		_overlay.add_child(_coin)
		_coin.toss(true, 5, 2.6)
		_caption("WAGER WITH THE FATES", "slam", 1.6, GOLD, 110, 50))
	at(B(53), func() -> void: _caption("DOUBLE OR NOTHING", "slam", 1.0, Color("#ff8a7a"), 610, 52))
	# 35.87 HIT: the coin lands heads.
	at(35.87, func() -> void:
		if _coin:
			_coin.glow = 1.0
			stage.impact.ray_burst(Vector2(640, 360), GOLD, 1.6)
			stage.impact.shower(GOLD, 120)
		stage.flash(GOLD, 0.5)
		_caption("DOUBLED", "title", 0.7, GOLD, 610))
	# Boons: four cards, rising rarity, on the beat.
	at(36.91, func() -> void:
		if _coin:
			_coin.queue_free()
			_coin = null
		_caption("CHOOSE YOUR BOONS", "slam", 1.6, Color("#e8dcff"), 92, 44))
	var picks := _card_picks()
	_card(picks[0], Vector2(310, 390), -0.16, B(60))
	_card(picks[1], Vector2(520, 360), -0.06, B(60.5))
	_card(picks[2], Vector2(760, 360), 0.06, B(61))
	_card(picks[3], Vector2(970, 390), 0.16, B(61.5))
	# 39.10 HIT: the legendary.
	at(39.1, func() -> void:
		if _cards.size() >= 4:
			var leg := _cards[3] as Control
			for k in 3:
				var other := _cards[k] as Control
				other.create_tween().tween_property(other, "modulate:a", 0.15, 0.3)
			var tw := leg.create_tween().set_parallel(true)
			tw.tween_property(leg, "position", Vector2(640, 380) - leg.size * 0.5, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.tween_property(leg, "rotation", 0.0, 0.45)
			tw.tween_property(leg, "scale", Vector2.ONE * 1.5, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			stage.impact.ray_burst(Vector2(640, 380), GOLD, 1.6)
			stage.flash(GOLD, 0.4)
			_caption("LEGENDARY", "title", 0.8, GOLD, 640))
	# 40.64 / 41.27 HITS: the Forge.
	at(40.64, func() -> void:
		_clear_cards(0.2)
		_caption("FORGE YOUR MACHINE", "slam", 1.6, GOLD, 100, 46))
	var shop := _shop_picks()
	_card(shop[0], Vector2(420, 390), -0.05, 40.7)
	_card(shop[1], Vector2(640, 380), 0.0, 41.27)
	_card(shop[2], Vector2(860, 390), 0.05, B(68))
	# The machine grows on the beat (42.9 - 47.1).
	var grow := [[B(70), 6, 3], [B(71), 8, 3], [B(72), 10, 3], [B(73), 10, 4], [B(74), 10, 5]]
	for g: Array in grow:
		at(float(g[0]), func() -> void:
			if int(g[1]) == 6:
				_clear_cards(0.15)
				var d0 := _overlay.get_node_or_null("dim")
				if d0:
					d0.queue_free()
			stage.lines.clear()
			_set_wheels(int(g[1]), int(g[2]))
			stage.flash(VIO, 0.35)
			stage.impact.burst(M.call(), VIO, 1.6)
			stage.cam_kick(0.05, _rng.randf_range(-3.0, 3.0))
			_cut(M.call(), 1.12 - int(g[1]) * 0.012, _rng.randf_range(-3.0, 3.0), 0.0))
	at(B(70), func() -> void: _caption("MORE WHEELS", "slam", 1.0, Color("#e8dcff"), 650, 50))
	at(B(73), func() -> void: _caption("MORE ROWS", "slam", 1.0, Color("#e8dcff"), 650, 50))
	at(B(75), func() -> void:
		var pats: Array = []
		pats.append_array(Grid.PATTERN_ORDER)
		stage.lines.show_lines(Grid.lines(10, 5, pats), 1.6)
		_caption("MORE WAYS TO WIN", "slam", 1.0, GOLD, 650, 50)
		stage.tension(true)
		var g2: Array = []
		for c in 10:
			g2.append(["elysium", "elysium", "wild", "elysium", "elysium"])
		_spin_land(g2, 1.0, true))

	# ===== C. Depth (48 - 72): combos, resonance, spells, Play the Odds. =====
	# 48.71 HIT: the jackpot.
	at(48.71, func() -> void:
		stage.tension(false)
		_trace_mix(GOLD, 0.05)
		stage.slam(3, _all_cells())
		stage.flash(Color("#fff3c4"), 0.9)
		stage.impact.number(12450, "SOULS SAVED", M.call() - Vector2(0, 40), GOLD, true)
		stage.impact.shower(GOLD, 220)
		stage.cam_kick(0.12, -6.0)
		stage.hades.round_won())
	at(B(80), func() -> void:
		stage.lines.clear()
		stage.impact.captions.clear()
		_set_wheels(5, 3)
		var g4: Array = [["asphodel", "asphodel", "tartarus"], ["asphodel", "asphodel", "obol"], ["elysium", "wild", "elysium"],
			["tartarus", "elysium", "asphodel"], ["obol", "asphodel", "elysium"]]
		for c in stage.reels.size():
			stage.reels[c].set_tiles(_strip_from(g4[c]))
			stage.reels[c].set_index(0)
		var cells := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0)]
		stage.lines.trace(cells, Color("#c9a8ff"), 0.0, 0.3)
		var mid := (_reel_c(0) + _reel_c(1)) * 0.5
		_cut(mid, 2.0, 5.0, 0.03)
		stage.impact.caption("COMBO", mid - Vector2(0, 120), Color("#c9a8ff"), true)
		stage.flash(Color("#c9a8ff"), 0.4)
		_caption("FIND COMBOS", "slam", 1.2, Color("#c9a8ff"), 640, 50))
	# 52.51 HIT: a family awakens.
	at(52.51, func() -> void:
		stage.lines.clear()
		_cut(M.call(), 1.2, 0.0, 0.0)
		var dim := ColorRect.new()
		dim.color = Color(0.02, 0.0, 0.06, 0.6)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.name = "dim3"
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(dim)
		_caption("AWAKEN RESONANCES", "slam", 1.6, GOLD, 100, 46))
	_card("golden_laurels", Vector2(420, 390), -0.08, 52.6)
	_card("choir_of_heroes", Vector2(640, 380), 0.0, 53.65)
	_card("radiant_glimmer", Vector2(860, 390), 0.08, 54.73)
	at(B(90), func() -> void:
		stage.impact.ring_at(Vector2(640, 380), GOLD, 360)
		stage.impact.ray_burst(Vector2(640, 380), GOLD, 1.4)
		stage.flash(GOLD, 0.35)
		_caption("LAUREL: HYMN AWAKENS", "slam", 1.0, GOLD, 640, 42))
	# Spells: Hades works the machine.
	at(B(92), func() -> void:
		_clear_cards(0.2)
		var d3 := _overlay.get_node_or_null("dim3")
		if d3:
			d3.queue_free()
		_set_wheels(7, 3)
		stage.tension(true)
		_cut(M.call() + Vector2(0, -60), 0.95, -5.0, 0.0)
		_move(_eyes() + Vector2(0, 150), 1.45, 5.0, 0.0, 3.2)
		stage.hades.engulf_in(VIO, CYAN, true))
	_spell_storm([GOLD, VIO, CYAN, RED, GOLD, CYAN, VIO], 7, 0.6, B(92))
	at(B(93), func() -> void: _caption("WIELD THE POWERS OF THE UNDERWORLD", "slam", 1.6, Color("#e8dcff"), 610, 42))
	# 58.33 HIT
	at(58.33, func() -> void:
		stage.tension(false)
		stage.hades.engulf_in(VIO, CYAN, false)
		stage.flash(Color.WHITE, 0.9)
		_cut(M.call(), 1.2, 0.0, 0.0)
		for reel in stage.reels:
			reel.set_tiles(_strip_of("elysium", reel.rows))
			reel.set_index(0)
		_trace_mix(GOLD, 0.05)
		stage.slam(3, _all_cells())
		stage.impact.number(48000, "SOULS SAVED", M.call() - Vector2(0, 40), GOLD, true)
		stage.cam_kick(0.1, 4.0))
	# Play the Odds: the real screens.
	at(B(97), func() -> void:
		var t := _screen("res://scripts/screens/tileset_screen.gd", {"back": "menu", "page": "machine"}, 1.07, 2.6)
		_caption("PLAY THE ODDS", "slam", 1.4, GOLD, 640, 54))
	at(B(101), func() -> void:
		var t := _screen("res://scripts/screens/tileset_screen.gd", {"back": "menu", "page": "tiles"}, 1.06, 2.4)
		_caption("BUILD YOUR TILESET", "slam", 1.2, Color("#e8dcff"), 640, 50))
	# 64.55 HIT: the machines parade.
	at(64.55, func() -> void:
		_clear_insert()
		stage.lines.clear()
		stage.impact.captions.clear()
		_set_wheels(5, 3)
		stage.flash(VIO, 0.5)
		_cut(M.call(), 1.25, 0.0, 0.0)
		_caption("21 MACHINES", "slam", 1.0, GOLD, 640, 56))
	# The machines: a steady wide shot, a new cabinet every 0.75 s.
	var skins := ["poseidon", "hephaestus", "midas", "nyx"]
	for i in skins.size():
		at(64.55 + i * 0.75, func() -> void:
			_skin(String(skins[i]))
			stage.flash(VIO, 0.15))
	# The handles: close on the lever, the caption up front, a new handle on
	# each beat, pulled so the change reads.
	at(67.6, func() -> void:
		_cut(stage.lever_point() + Vector2(30, 60), 2.6, 3.0, 0.0)
		_move(stage.lever_point() + Vector2(30, 50), 2.8, 0.0, 0.0, 3.0)
		_caption("10 HANDLES", "slam", 2.6, Color("#e8dcff"), 620, 54))
	var handles := ["crank", "clotho", "atropos", "cerberus_chain", "grip"]
	for i in handles.size():
		at(67.6 + i * 0.6, func() -> void:
			_handle(String(handles[i]))
			stage.machine.pull()
			stage.flash(GOLD, 0.12))
	at(B(116.5), func() -> void:
		_screen("res://scripts/screens/underworld.gd", {"back": "menu"}, 1.06, 2.2)
		_caption("SPEND YOUR LEGACY IN THE UNDERWORLD", "slam", 1.3, GOLD, 640, 40))

	# ===== D. Progression (72 - 96): screens, halls, escalation. =====
	at(B(120.5), func() -> void:
		_screen("res://scripts/screens/achievements_screen.gd", {"back": "menu"}, 1.06, 2.0)
		_caption("EARN ACHIEVEMENTS", "slam", 1.1, Color("#e8dcff"), 640, 48))
	at(74.91, func() -> void:
		_screen("res://scripts/screens/saves_screen.gd", {"back": "menu"}, 1.05, 2.4)
		_caption("FOLLOW YOUR THREADS OF FATE", "slam", 1.4, Color("#bff6ff"), 640, 44))
	# Halls of judgment, a bar each: the run deepens.
	var halls := [["standard_meadows", 6, 3], ["standard_styx", 8, 4], ["standard_eclipse", 10, 5]]
	for i in halls.size():
		var h: Array = halls[i]
		at(B(126 + i * 4), func() -> void:
			_clear_insert()
			stage.lines.clear()
			stage.impact.captions.clear()
			_backdrop(String(h[0]))
			_skin(["tyche", "lethe", "aegis"][i])
			_set_wheels(int(h[1]), int(h[2]))
			_cut(M.call(), 1.15, (-3.0 if i % 2 == 0 else 3.0), 0.0)
			stage.flash(VIO, 0.3)
			var gx: Array = []
			for c in int(h[1]):
				gx.append(["elysium", "asphodel", "elysium", "wild", "elysium"])
			_spin_land(gx, 1.2, i == 2))
		at(B(128 + i * 4), func() -> void:
			_trace_mix(GOLD, 0.05)
			stage.slam(2 + (1 if i == 2 else 0), _all_cells())
			stage.impact.number([2400, 96000, 1250000][i], "SOULS SAVED", stage.machine_center() - Vector2(0, 40), GOLD, true)
			stage.cam_kick(0.08, 3.0))
	at(B(126), func() -> void: _caption("TEN ROUNDS OF JUDGMENT", "slam", 1.4, Color("#e8dcff"), 100, 46))
	at(B(134), func() -> void: _caption("EVERY ONE HARDER THAN THE LAST", "slam", 1.6, RED, 100, 42))
	at(B(147), func() -> void:
		stage.lines.clear()
		stage.tension(true)
		_backdrop("")
		_cut(_eyes() + Vector2(0, 120), 1.4, 0.0, 0.0)
		_move(_eyes() + Vector2(0, 40), 2.6, 0.0, 0.0, 4.0)
		stage.hades.eye_power = 3.0
		stage.pulse_eyes(2.0))
	at(B(148), func() -> void: _caption("But the dead remember", "whisper", 2.2, PALE, 590))
	at(B(152), func() -> void: _caption("how they died.", "whisper", 1.6, PALE, 590))
	at(95.6, func() -> void: _fade_black(1.0, 0.7))

	# ===== E. Breakdown (96.3 - 120.3): the Chronicle. =====
	var shots := [
		[96.36, "deluge", 2, "The Great Deluge", "Age of Myth"],
		[B(164), "troy", 1, "The Fall of Troy", "c. 1180 BCE"],
		[B(169), "thera", 3, "The Wrath of Thera", "c. 1600 BCE"],
		[B(174), "athens", 4, "The Plague of Athens", "430 BCE"],
		[109.31, "vesuvius", 2, "Vesuvius", "79 CE"],
		[B(185), "black_death", 1, "The Black Death", "1347"],
		[B(190), "krakatoa", 1, "The Voice of Krakatoa", "1883"],
		[B(194), "great_war", 4, "The Great War", "1914 - 1918"],
		[B(197), "influenza", 3, "The Influenza of 1918", "1918"],
	]
	for i in shots.size():
		var s: Array = shots[i]
		at(float(s[0]), func() -> void:
			if i == 0:
				_fade_black(0.0, 0.8)
				stage.tension(false)
			_cutscene(String(s[1]), int(s[2]))
			_era(String(s[3]), String(s[4])))
	at(B(161), func() -> void: _caption("THE CHRONICLE", "slam", 2.0, GOLD, 300, 60))
	at(B(166), func() -> void: _caption("Fourteen of history's darkest hours.", "whisper", 2.4, PALE, 330))
	at(B(178), func() -> void: _caption("From the Deluge to 1918.", "whisper", 2.4, PALE, 330))
	at(B(192), func() -> void: _caption("Judge them all.", "whisper", 2.0, PALE, 330))
	at(119.6, func() -> void: _fade_black(1.0, 0.5))

	# ===== F. The Abyss (120.3 - 168): the second drop to the peak. =====
	at(B(199), func() -> void:
		_clear_insert()
		_backdrop("abyss_02")
		_skin("nyx")
		_set_wheels(10, 5)
		_fade_black(0.0, 0.05)
		stage.flash(Color("#7a2bff"), 0.95)
		stage.hades.engulf_in(Color("#7a2bff"), RED, false)
		_cut(M.call(), 1.1, 0.0, 0.0)
		stage.shake(14.0)
		stage.cam_kick(0.12, -5.0)
		_caption("DIVE INTO THE ABYSS", "title", 1.6, Color("#c9a8ff"), 610))
	at(122.54, func() -> void:
		var dim := ColorRect.new()
		dim.color = Color(0.03, 0.0, 0.05, 0.7)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.name = "dim4"
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(dim)
		_caption("CLAIM CURSED RELICS", "slam", 1.6, RED, 100, 46))
	_card("abyss_crown", Vector2(420, 390), -0.08, 122.6)
	_card("abyss_heart", Vector2(640, 380), 0.0, B(203))
	_card("abyss_maw", Vector2(860, 390), 0.08, B(204))
	at(B(206), func() -> void:
		_clear_cards(0.2)
		var d4 := _overlay.get_node_or_null("dim4")
		if d4:
			d4.queue_free()
		_caption("SWEAR DESCENT VOWS", "slam", 1.4, Color("#ff8a7a"), 610, 50))
	for i in 3:
		at(B(208 + i), func() -> void:
			_caption(["VOW OF HASTE", "VOW OF RUIN", "VOW OF POVERTY"][i], "slam", 0.5, Color("#ffb3a8"), 200 + i * 60, 34)
			stage.cam_kick(0.04, 2.0))
	# 129.08 HIT: down through the depths.
	for i in 4:
		at(129.08 + i * 1.2, func() -> void:
			var g5: Array = []
			for c in 10:
				g5.append(["obsidian", "elysium", "obsidian", "elysium", "obsidian"] if i == 3 else ["elysium", "wild", "asphodel", "elysium", "elysium"])
			_spin_land(g5, 0.8, false)
			stage.flash(Color("#7a2bff"), 0.4)
			_caption("DEPTH %d" % [10, 20, 30, 40][i], "slam", 0.9, Color("#c9a8ff"), 120, 56)
			_cut(M.call(), 1.12 + i * 0.03, (-4.0 if i % 2 == 0 else 4.0), 0.0))
	at(B(221), func() -> void:
		_trace_mix(Color("#b07cff"), 0.04)
		stage.slam(3, _all_cells())
		stage.impact.number(666000, "SOULS SAVED", M.call() - Vector2(0, 40), Color("#c9a8ff"), true)
		_caption("OBSIDIAN WILDS", "slam", 1.2, Color("#c9a8ff"), 640, 48))
	# The Treasury: dress the god of the dead.
	at(B(225), func() -> void:
		stage.lines.clear()
		var u := _screen("res://scripts/screens/underworld.gd", {"back": "menu"}, 1.06, 2.4)
		u.call("_open", "abyss")
		_caption("EARN ABYSS SHARDS", "slam", 1.4, Color("#bff6ff"), 640, 48))
	var looks := [Color("#ffb347"), Color("#7fe6ff"), Color("#ff3b5c"), Color("#b07cff"), Color("#7dffb0")]
	for i in looks.size():
		at(B(229) + i * 0.6, func() -> void:
			if i == 0:
				_clear_insert()
				_cut(_eyes() + Vector2(0, 170), 1.6, 0.0, 0.0)
				_caption("CLAIM HIS CROWN", "slam", 1.6, GOLD, 610, 50)
			stage.hades.engulf_in(looks[i], looks[(i + 1) % looks.size()], false)
			stage.hand_fx.flare(-1, looks[i], 1.4)
			stage.flash(looks[i], 0.25))
	# The storm builds to the peak.
	at(B(235), func() -> void:
		stage.tension(true)
		_cut(M.call() + Vector2(0, -60), 0.95, -6.0, 0.0)
		_move(_eyes() + Vector2(0, 140), 1.5, 6.0, 0.0, 6.0)
		stage.hades.engulf_in(VIO, CYAN, false))
	_spell_storm([GOLD, VIO, CYAN, RED, GOLD, CYAN, VIO, RED, GOLD, CYAN], 14, 0.45, B(235))
	at(B(237), func() -> void: _caption("HOW DEEP", "slam", 1.0, Color("#e8dcff"), 610, 60))
	at(B(239), func() -> void: _caption("CAN YOU", "slam", 1.0, Color("#e8dcff"), 610, 60))
	at(B(241), func() -> void: _caption("GO?", "title", 0.8, GOLD, 610))
	# ~148.5 - 168: the peak. Jackpot after jackpot.
	at(B(245.5), func() -> void: stage.hades.engulf_in(VIO, CYAN, false))
	var peaks := [[B(246), "elysium", GOLD, 2500000], [B(250), "tartarus", RED, -666666], [B(254), "elysium", GOLD, 9999999],
		[B(258), "obsidian", Color("#c9a8ff"), 66600000], [B(262), "elysium", GOLD, 999999999]]
	for i in peaks.size():
		var p: Array = peaks[i]
		at(float(p[0]), func() -> void:
			stage.tension(false)
			stage.lines.clear()
			for reel in stage.reels:
				reel.set_tiles(_strip_of(String(p[1]), reel.rows))
				reel.set_index(0)
			var col: Color = p[2]
			_trace_mix(col, 0.035)
			if String(p[1]) == "tartarus":
				stage.damnation(666)
				stage.cast("fire", stage.machine_center(), RED, -1, 0.7)
				stage.shake(16.0)
			else:
				stage.slam(3, _all_cells())
				stage.impact.shower(col, 200 + i * 20)
				stage.cast("beam", stage.machine_center(), col, -1, 0.5)
			stage.impact.number(absi(int(p[3])), "SOULS CLAIMED" if int(p[3]) < 0 else "SOULS SAVED", stage.machine_center() - Vector2(0, 40), col, true)
			stage.flash(Color.WHITE if col == GOLD else col, 0.45)
			_cut(stage.machine_center(), 1.15 + i * 0.02, [-6.0, 6.0, -4.0, 4.0, 0.0][i], [0.05, -0.05, 0.03, -0.03, 0.0][i])
			stage.cam_kick(0.12, [6.0, -6.0, 4.0, -4.0, 0.0][i]))
	at(B(263), func() -> void:
		_cut(_portal("elysium") + Vector2(-160, 120), 1.4, -3.0, 0.0)
		_move(_eyes() + Vector2(0, 160), 1.3, 0.0, 0.0, 4.0)
		for k in ["elysium", "asphodel", "tartarus"]:
			stage.flow.send(k, 0, 1.6, 60)
		stage.hades.engulf_in(GOLD, CYAN, false))
	at(B(265), func() -> void: _caption("BECOME THE HOUSE", "slam", 2.0, Color("#bff6ff"), 610, 60))
	at(167.6, func() -> void: _fade_black(1.0, 0.5))

	# ===== G. The title (168 - 180). =====
	at(B(279), func() -> void:
		stage.hades.engulf_in(VIO, CYAN, false)
		_backdrop("")
		_skin("poseidon")
		_set_wheels(3, 1)
		_fade_black(0.0, 0.05)
		stage.flash(Color.WHITE, 0.95)
		_cut(Vector2(640, 360), 1.0, 0.0, 0.0)
		stage.tension(true)
		var shade := ColorRect.new()
		shade.color = Color(0.02, 0.0, 0.05, 0.72)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(shade)
		_logo = UI.title_logo(860)
		_logo.pivot_offset = _logo.custom_minimum_size * 0.5
		_logo.position = Vector2(640, 300) - _logo.custom_minimum_size * 0.5
		_logo.size = _logo.custom_minimum_size
		_logo.scale = Vector2.ONE * 3.0
		_logo.modulate = Color(4, 4, 4, 0)
		_overlay.add_child(_logo)
		var tw := _logo.create_tween().set_parallel(true)
		tw.tween_property(_logo, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(_logo, "modulate", Color.WHITE, 0.5)
		tw.chain().tween_property(_logo, "scale", Vector2.ONE * 1.06, 9.0).set_trans(Tween.TRANS_SINE)
		stage.impact.ring_at(Vector2(640, 300), GOLD, 420)
		stage.impact.ray_burst(Vector2(640, 300), Color("#c9a8ff"), 2.0)
		stage.impact.shower(GOLD, 160)
		stage.shake(12.0))
	at(171.44, func() -> void:
		stage.impact.ring_at(Vector2(640, 300), Color("#c9a8ff"), 520)
		stage.cam_kick(0.05, 2.0))
	at(172.3, func() -> void: _caption("Technically, he can't hit rock bottom. He lives below it.", "whisper", 3.2, PALE, 560))
	at(175.2, func() -> void: _caption("C O M I N G   S O O N", "slam", 2.6, GOLD, 640, 30))
	at(177.9, func() -> void: _fade_black(1.0, 1.9))
