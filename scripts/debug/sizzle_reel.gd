extends Node
## The sizzle reel director: stages bespoke cinematic scenes with the game's
## own systems (Stage camera, Hades rig, reels, spells, cards, the coin, the
## logo) on an absolute timeline synced to
## assets/audio/music/sizzle-reel-track-song-1_Requiem_of_the_Iron_Choir.mp3
## (65.3s, ~120 BPM, drop at 12.05s, hits at 1.35/22.55/29.7/37.05/49.7,
## climax hits 53.85/55.8/57.2/57.35/57.85, silence from ~61s).
##
## Render frame-perfect with Movie Maker, then mux the track:
##   godot --path . --write-movie /abs/reel.avi --fixed-fps 60 --resolution 1920x1080 -- --smoke --sizzle
##   (see tools/make_sizzle.sh)
## Time is accumulated from Movie Maker's fixed step, so every cut lands on
## the music regardless of render speed. Render at 30fps or more: the
## camera's kick spring is unstable at very large steps.

var main: Node
var FPS := 60.0
const END := 65.28

var _root: Control
var stage: Stage
var _overlay: Control        # captions, cards, coin, logo (above the stage)
var _black: ColorRect
var _bars: Array[ColorRect] = []
var _events: Array = []      # [time, callable]
var _frame0 := -1
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _wheels_cache: Array = []
var _cards: Array = []
var _coin: SpinningCoin
var _logo: Control
var _end := END

func _ready() -> void:
	_rng.seed = 666
	# Movie Maker's --fixed-fps sets the timeline's frame rate.
	var args := OS.get_cmdline_args()
	for i in args.size():
		if args[i] == "--fixed-fps" and i + 1 < args.size():
			FPS = float(args[i + 1])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--reel-end="):
			_end = float(a.substr(11))
		elif a.begins_with("--end-text="):
			_end_text = a.substr(11)
	_start.call_deferred()

## The end card's last line, spaced out letter by letter (`--end-text=`,
## e.g. GAMEPLAY for a demo thumbnail).
var _end_text := "COMING SOON"

## "COMING SOON" -> "C O M I N G   S O O N".
func _spaced(t: String) -> String:
	var words: PackedStringArray = []
	for w in t.split(" ", false):
		var letters: PackedStringArray = []
		for i in w.length():
			letters.append(w[i])
		words.append(" ".join(letters))
	return "   ".join(words)

func _start() -> void:
	# The track is muxed afterwards. While Movie Maker records, audio goes only
	# into the file (never the speakers), so keep the sound effects at full
	# volume for the mix and mute the game's own music; otherwise stay silent.
	var recording := Engine.get_write_movie_path() != ""
	Persist.settings["master"] = 0.5 if recording else 0.0   # 0.5: headroom, never clips
	Persist.settings["music"] = 0.0
	Persist.settings["sfx"] = 1.0
	Persist.settings["reduced_motion"] = false
	Persist.settings["reduced_flashes"] = false
	Persist.settings["screen_shake"] = true
	Persist.settings["anim_speed"] = 1.0
	Prefs.apply_all()
	await get_tree().process_frame
	if main.current != null:
		main.current.queue_free()
		main.remove_child(main.current)
		main.current = null
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_child(_root)
	stage = Stage.new()
	_root.add_child(stage)
	stage.stream.intensity = 0.7
	stage.hades_parallax = false
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_overlay)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_black)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		if top:
			bar.offset_bottom = 0.0
		else:
			bar.anchor_top = 1.0
			bar.anchor_bottom = 1.0
			bar.offset_top = 0.0
		_root.add_child(bar)
		_bars.append(bar)
	_letterbox(52.0, 0.01)
	_set_wheels(3, 1)
	_build_timeline()
	if OS.get_cmdline_user_args().has("--reel-timing"):
		for k in range(1, 14):
			at(k * 5.0, func() -> void: print("TIMING t=%.3f frames=%d expect=%.0f" % [_t, Engine.get_process_frames() - _frame0, _t * 60.0]))
	_events.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://sizzle/skip_frames.txt"))
	_frame0 = Engine.get_process_frames()

func _process(d: float) -> void:
	if _frame0 < 0:
		return
	# A hidden window doesn't draw (macOS), so Movie Maker would write the last
	# drawn frame again: hold everything still and list those frames for the
	# encoder to drop, so the video never freezes and stays on the beat.
	if not DisplayServer.window_can_draw() or _fake_hidden():
		if not get_tree().paused:
			process_mode = Node.PROCESS_MODE_ALWAYS
			get_tree().paused = true
			print("render paused: the window is hidden (it resumes when visible)")
		_skip_frames.append(Engine.get_process_frames())
		return
	if get_tree().paused:
		get_tree().paused = false
		_flush_skips()
	# Movie Maker feeds an exact 1/fps step, so accumulated time stays locked
	# to the rendered frames (and the music).
	_t += d
	while not _events.is_empty() and float(_events[0][0]) <= _t:
		var ev: Array = _events.pop_front()
		(ev[1] as Callable).call()
	if _t >= _end:
		get_tree().quit()

var _skip_frames: Array = []

## Test hook: --fake-hide=A-B treats process frames A..B as hidden.
func _fake_hidden() -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--fake-hide="):
			var r := a.trim_prefix("--fake-hide=").split("-")
			var n := Engine.get_process_frames()
			return n >= int(r[0]) and n <= int(r[1])
	return false

## Frames written while the window couldn't draw, as movie frame indices
## (one per line) for tools/make_*.sh to drop.
func _flush_skips() -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path("res://sizzle/skip_frames.txt"), FileAccess.WRITE)
	if f == null:
		return
	for n: int in _skip_frames:
		f.store_line(str(n))
	f.close()

func at(t: float, f: Callable) -> void:
	_events.append([t, f])

# ------------------------------------------------------------- helpers ---

func _letterbox(h: float, time: float) -> void:
	for i in 2:
		var bar := _bars[i]
		var tw := create_tween()
		if i == 0:
			tw.tween_property(bar, "offset_bottom", h, time)
		else:
			tw.tween_property(bar, "offset_top", -h, time)

func _fade_black(to: float, time: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", to, maxf(0.01, time))

## Instant camera cut.
func _cut(focus: Vector2, zoom: float, tilt: float = 0.0, skew: float = 0.0) -> void:
	var c := {"focus": focus, "zoom": zoom, "tilt": tilt, "skew": skew}
	stage._cam = c.duplicate()
	stage._cam_target = c.duplicate()

func _move(focus: Vector2, zoom: float, tilt: float, skew: float, time: float) -> void:
	stage.cam_to(focus, zoom, tilt, skew, time)

func _eyes() -> Vector2:
	var h := stage.hades
	return h.get_transform() * ((HadesRig.EYES[0] + HadesRig.EYES[1]) * 0.5)

## A reel's centre in world (camera) coordinates.
func _reel_c(i: int) -> Vector2:
	var r: ReelView = stage.reels[i]
	return stage.reel_layer.position + r.position + r.size * 0.5

func _portal(k: String) -> Vector2:
	var p: Control = stage.portals[k]
	return p.position + p.size * 0.5

func _wheel(i: int) -> Array:
	var comps: Array = ContentDB.db().machines["judgment"]["wheels"]
	return RunFlow.build_wheel(comps[i % comps.size()], func() -> int: return _rng.randi())

func _set_wheels(n: int, rows: int) -> void:
	while _wheels_cache.size() < n:
		_wheels_cache.append(_wheel(_wheels_cache.size()))
	stage.set_wheels(_wheels_cache.slice(0, n), rows)
	for r in stage.reels:
		r.set_index(_rng.randi_range(0, 9))

## Spins every reel and lands `grid[c][r]` symbols (types) in the window.
func _spin_land(grid: Array, dur: float, tease_last: bool = false) -> void:
	for c in stage.reels.size():
		var reel := stage.reels[c]
		var col: Array = grid[c % grid.size()]
		var strip: Array = []
		for r in reel.rows:
			strip.append({"type": String(col[r % col.size()]), "uid": _rng.randi()})
		for k in 9:
			strip.append({"type": ["asphodel", "tartarus", "elysium", "obol", "wild"][_rng.randi() % 5], "uid": _rng.randi()})
		reel.set_tiles(strip)
		reel.set_index(5)
		reel.spin_drama(0, dur + c * 0.06, 3, c * 0.03, tease_last and c == stage.reels.size() - 1)

func _grid(n: int, fill: String) -> Array:
	var g: Array = []
	for c in n:
		g.append([fill])
	return g

func _trace_rows(rows: int, color: Color, stagger: float = 0.08) -> void:
	var n := stage.reels.size()
	for r in rows:
		var cells: Array = []
		for c in n:
			cells.append(Vector2i(c, r))
		stage.lines.trace(cells, color, r * stagger, 0.35)
	for reel in stage.reels:
		var rr: Array = []
		for r in rows:
			rr.append(r)
		reel.mark_win(color, rr)

func _all_cells() -> Array:
	var cells: Array = []
	for c in stage.reels.size():
		for r in stage.reels[0].rows:
			cells.append(Vector2i(c, r))
	return cells

## Captions: "whisper" (soft fade, drifting), "slam" (punches in from big),
## "title" (huge slam). Removed after `hold` seconds.
## Per-line treatments for the kinetic captions: ghost-fire (strength,
## colour), word stamps (`gaps`: seconds between words landing) and weight.
const CAPTION_FX := {
	# Lines land whole and clean (the scene supplies fire and light); only
	# the weight of the landing (thud, dust, jolt) differs.
	"DAMNATION": {"weight": 1.3},
	"WINS.": {"weight": 1.5},
	"GO?": {"weight": 1.5},
	"WHEN YOU CAN TEST THE FATES?": {"weight": 1.3},
	"SO HE BUILT A MACHINE.": {"weight": 1.3},
	"C O M I N G   S O O N": {"weight": 0.5},
}

## A kinetic caption that LANDS at time `t` (its swoop starts just before).
func _cap(t: float, text: String, style: String, hold: float, color: Color = Color("#f1e6ff"), y: float = 560.0, size: int = 56) -> void:
	at(t - KineticCaption.SWOOP, func() -> void: _caption(text, style, hold, color, y, size))

func _caption(text: String, style: String, hold: float, color: Color = Color("#f1e6ff"), y: float = 560.0, size: int = 56) -> void:
	# Never stack: a new caption clears any still showing at the same height.
	for c in _overlay.get_children():
		if c is KineticCaption and c.has_meta("cap_y") and absf(float(c.get_meta("cap_y")) - y) < 80.0:
			c.remove_meta("cap_y")
			(c as KineticCaption).dismiss()
		elif c is Label and c.has_meta("cap_y") and absf(float(c.get_meta("cap_y")) - y) < 80.0 and not c.is_queued_for_deletion():
			var old := c as Label
			old.remove_meta("cap_y")
			var otw := old.create_tween()
			otw.tween_property(old, "modulate:a", 0.0, 0.1)
			otw.tween_callback(old.queue_free)
	if style != "whisper":
		_kinetic(text, style, hold, color, y, size)
		return
	var l := Label.new()
	l.set_meta("cap_y", y)
	l.text = text
	l.add_theme_font_override("font", UI.title_font() if style != "whisper" else UI.body_italic())
	var fs: int = {"whisper": 40, "slam": size, "title": 92}.get(style, size)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 14 if style != "whisper" else 8)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.0, 0.06, 0.95))
	# No soft glow: a translucent shadow is drawn per letter, so where
	# neighbours overlap it stacks into blotches. The opaque outline stays.
	if style != "whisper":
		UI.use_display(l)   # carved letters for the big captions
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(1280, fs * 1.6)
	l.position = Vector2(0, y - fs * 0.8)
	l.pivot_offset = l.size * 0.5
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(l)
	var tw := create_tween()
	if style == "whisper":
		l.modulate.a = 0.0
		l.position.y += 14
		tw.set_parallel(true)
		tw.tween_property(l, "modulate:a", 1.0, 0.5)
		tw.tween_property(l, "position:y", l.position.y - 14, hold + 0.5)
		tw.chain().tween_interval(maxf(0.0, hold - 0.5))
		tw.chain().tween_property(l, "modulate:a", 0.0, 0.4)
	else:
		l.scale = Vector2.ONE * (2.6 if style == "title" else 1.9)
		l.modulate = Color(3, 3, 3, 0)
		tw.set_parallel(true)
		tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(l, "modulate", Color.WHITE, 0.22)
		tw.chain().tween_property(l, "scale", Vector2.ONE * 1.05, hold).set_trans(Tween.TRANS_SINE)
		tw.chain().tween_property(l, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(l.queue_free)

var _cap_seed := 0

func _kinetic(text: String, style: String, hold: float, color: Color, y: float, size: int) -> void:
	var fx: Dictionary = CAPTION_FX.get(text, {})
	var k := KineticCaption.new()
	k.stage = stage
	k.text = text
	k.color = color
	k.font_size = 92 if style == "title" else size
	var words := text.split(" ", false).size()
	k.gaps = fx.get("gaps", [])
	# Long enough to read: half a second plus 0.3 s a word, never under 1.2 s
	# (a newer caption at the same height still replaces it).
	k.hold = maxf(hold, maxf(1.2, 0.5 + 0.3 * words))
	k.weight = float(fx.get("weight", 1.4 if style == "title" else 1.0))
	k.fire = float(fx.get("fire", 0.0))
	k.fire_color = Color(String(fx.get("fire_color", "#b07cff")))
	_cap_seed += 1
	k.cap_seed = _cap_seed
	k.position = Vector2(640, y)
	k.set_meta("home", k.position)
	k.set_meta("cap_y", y)
	_overlay.add_child(k)

var _chapter_pic: TextureRect
## One flash of the Chronicle montage: a chapter's cutscene picture fills the
## frame (under the captions), replacing the previous one. No text of its own.
func _chapter_flash(chapter: String) -> void:
	if _chapter_pic and is_instance_valid(_chapter_pic):
		_chapter_pic.queue_free()
	var path := "res://assets/chronicle/cutscenes/%s/shot_1.webp" % chapter
	if not ResourceLoader.exists(path):
		return
	var r := TextureRect.new()
	r.texture = UI.tex(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.size = Vector2(1280, 720)
	r.pivot_offset = r.size * 0.5
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(r)
	_overlay.move_child(r, 0)
	r.scale = Vector2.ONE * 1.08
	r.create_tween().tween_property(r, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_SINE)
	_chapter_pic = r

var _chapter_label: Label
## One flash of the Chronicle montage: replaces the previous title.
func _chapter_card(title: String, era: String) -> void:
	if _chapter_label and is_instance_valid(_chapter_label):
		_chapter_label.queue_free()
	var l := Label.new()
	l.text = "%s\n%s" % [title.to_upper(), era]
	l.add_theme_font_override("font", UI.title_font())
	l.add_theme_font_size_override("font_size", 44)
	l.add_theme_color_override("font_color", Color("#f1e6ff"))
	l.add_theme_constant_override("outline_size", 12)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.0, 0.06, 0.95))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(1280, 140)
	l.position = Vector2(0, 300)
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2.ONE * 1.25
	_overlay.add_child(l)
	l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_chapter_label = l

func _spell_storm(colors: Array, count: int, spacing: float, t0: float) -> void:
	for i in count:
		var c: Color = colors[i % colors.size()]
		var kinds := ["beam", "bolt", "fire", "beam"]
		at(t0 + i * spacing, func() -> void:
			var target := stage.machine_center() + Vector2(_rng.randf_range(-140, 140), _rng.randf_range(-60, 60))
			stage.cast(kinds[i % kinds.size()], target, c, i % 2, 0.6))

func _card(id: String, pos: Vector2, rot: float, delay_t: float) -> void:
	at(delay_t, func() -> void:
		var def := ContentDB.db().upgrade(id)
		var card := BoonModal.make_card(def, "", "boon", 230, "", true)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(card)
		card.size = Vector2(230, 340)
		card.pivot_offset = card.size * 0.5
		card.position = pos - card.size * 0.5 + Vector2(0, 520)
		card.rotation = rot - 0.6
		card.scale = Vector2.ONE * 0.6
		var tw := card.create_tween().set_parallel(true)
		tw.tween_property(card, "position", pos - card.size * 0.5, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "rotation", rot, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "scale", Vector2.ONE, 0.42)
		stage.impact.burst(pos, UI.rarity_color(String(def["rarity"])), 1.2)
		_cards.append(card))

func _clear_cards(time: float) -> void:
	for c: Variant in _cards:
		if is_instance_valid(c):
			var card := c as Control
			var tw := card.create_tween().set_parallel(true)
			tw.tween_property(card, "modulate:a", 0.0, time)
			tw.tween_property(card, "scale", card.scale * 1.3, time)
			tw.chain().tween_callback(card.queue_free)
	_cards.clear()

# ------------------------------------------------------------- the reel ---

func _build_timeline() -> void:
	var M := func() -> Vector2: return stage.machine_center()
	var GOLD := UI.GOLD
	var VIO := Color("#b07cff")
	var CYAN := Color("#7fe6ff")
	var RED := UI.CRIMSON

	# 0.00 - 1.35: darkness. A held breath.
	at(0.0, func() -> void:
		stage.tension(true)
		stage.hades.eye_power = 0.0
		_cut(_eyes(), 4.6, -4.0, 0.0))
	# 1.35 HIT: the eyes ignite out of the black.
	at(1.35, func() -> void:
		_fade_black(0.0, 0.25)
		stage.flash(VIO, 0.5)
		stage.hades.eye_power = 3.0
		stage.pulse_eyes(2.5)
		_move(_eyes() + Vector2(0, 60), 1.7, 0.0, 0.0, 4.2))
	at(2.1, func() -> void: _caption("Every soul that has ever lived", "whisper", 1.6, Color("#d9c8ff"), 590))
	at(4.0, func() -> void: _caption("must be judged.", "whisper", 1.5, Color("#d9c8ff"), 590))
	# 5.9 - 9.9: the three fates, cut on the bar.
	_cap(5.95, "PARADISE", "slam", 1.05, GOLD, 600, 64)
	at(5.95, func() -> void:
		_cut(_portal("elysium") + Vector2(-30, 10), 2.5, 5.0, 0.04)
		_move(_portal("elysium"), 2.2, 2.0, 0.0, 1.3)
		stage.flow.send("elysium", 0, 0.9, 14)
		(stage.portals["elysium"] as Portal).flash())
	_cap(7.25, "OBLIVION", "slam", 1.05, Color("#c9a8ff"), 600, 64)
	at(7.25, func() -> void:
		_cut(_portal("asphodel") + Vector2(-30, 0), 2.5, -5.0, -0.04)
		_move(_portal("asphodel"), 2.2, -2.0, 0.0, 1.3)
		stage.flow.send("asphodel", 0, 0.9, 10)
		(stage.portals["asphodel"] as Portal).flash())
	_cap(8.55, "DAMNATION", "slam", 1.05, RED, 600, 64)
	at(8.55, func() -> void:
		_cut(_portal("tartarus") + Vector2(-30, -10), 2.6, 6.0, 0.05)
		_move(_portal("tartarus"), 2.3, 3.0, 0.0, 1.2)
		stage.flow.send("tartarus", 0, 0.9, 14)
		stage.damnation(13))
	# 9.9 - 11.6: Hades rises. Then the joke.
	at(9.85, func() -> void:
		stage.tension(false)
		stage.impact.captions.clear()
		_cut(_eyes() + Vector2(0, 260), 1.05, -7.0, 0.06)
		_move(_eyes() + Vector2(0, 160), 1.3, -2.0, 0.0, 1.8)
		stage.hades.round_won()
		stage.hand_fx.flare(-1, VIO, 1.6))
	# Two lines that stand together until the fade (85 px apart, so neither clears the other).
	_cap(10.05, "WHY JUDGE...", "slam", 1.45, Color("#f1e6ff"), 515, 52)
	_cap(10.55, "WHEN YOU CAN TEST THE FATES?", "slam", 0.95, GOLD, 600, 58)
	at(11.72, func() -> void: _fade_black(1.0, 0.06))

	# 12.05 DROP: the machine.
	_cap(12.05, "SO HE BUILT A MACHINE.", "slam", 1.6, GOLD, 600, 58)
	at(12.05, func() -> void:
		stage.hades.engulf_in(VIO, CYAN, false)
		stage.hades.rest(0.4)
		_fade_black(0.0, 0.05)
		stage.flash(Color.WHITE, 0.85)
		_cut(stage.lever_point() + Vector2(40, 40), 2.7, 6.0, 0.05)
		_move(stage.lever_point() + Vector2(60, 70), 2.3, 2.0, 0.0, 0.5)
		stage.charge(1)
		stage.cam_kick(0.08, 5.0)
		stage.shake(10.0))
	at(12.55, func() -> void:
		stage.cast("beam", M.call(), GOLD, -1, 0.7)
		_spin_land(_grid(3, "elysium"), 2.2, true))
	at(13.05, func() -> void: _move(M.call(), 1.55, 3.0, 0.0, 0.6))
	at(14.05, func() -> void:
		_cut(_reel_c(2) + Vector2(0, -10), 3.0, -4.0, 0.0)
		_move(_reel_c(2), 2.5, 0.0, 0.0, 1.0))
	at(15.05, func() -> void:
		_cut(M.call() + Vector2(0, 20), 1.45, 0.0, 0.0)
		_trace_rows(1, GOLD)
		stage.slam(3, _all_cells())
		stage.impact.number(250, "SOULS SAVED", M.call() - Vector2(0, 30), GOLD, true)
		stage.hades.react({"ev": {"e_pct": 100}, "saved": 6})
		stage.cam_kick(0.07, -3.0))
	# 16.05 - 20.05: the machine grows, on the beat.
	var grow := [[16.05, 5, 1], [16.55, 7, 1], [17.05, 10, 1], [18.05, 10, 2], [18.55, 10, 3], [19.05, 10, 4], [19.55, 10, 5]]
	for g: Array in grow:
		at(float(g[0]), func() -> void:
			stage.lines.clear()
			_set_wheels(int(g[1]), int(g[2]))
			stage.flash(VIO, 0.35)
			stage.impact.burst(M.call(), VIO, 1.6)
			stage.cam_kick(0.05, _rng.randf_range(-3.0, 3.0))
			_cut(M.call(), 1.12 - int(g[1]) * 0.012, _rng.randf_range(-3.0, 3.0), 0.0))
	_cap(16.05, "MORE WHEELS", "slam", 0.9, Color("#e8dcff"), 650, 50)
	_cap(18.05, "MORE ROWS", "slam", 0.9, Color("#e8dcff"), 650, 50)
	_cap(20.05, "MORE WAYS TO WIN", "slam", 0.9, GOLD, 650, 50)
	at(20.05, func() -> void:
		var pats: Array = []
		pats.append_array(Grid.PATTERN_ORDER)
		stage.lines.show_lines(Grid.lines(10, 5, pats), 2.2)
		_cut(M.call() + Vector2(-260, 0), 1.35, -5.0, 0.04)
		_move(M.call() + Vector2(260, 0), 1.35, 5.0, -0.04, 1.4))
	at(21.05, func() -> void:
		stage.tension(true)
		_move(M.call(), 1.22, 0.0, 0.0, 1.2)
		var g2: Array = []
		for c in 10:
			g2.append(["elysium", "elysium", "wild", "elysium", "elysium"])
		_spin_land(g2, 1.25, true))
	# 22.55 HIT: the jackpot.
	at(22.55, func() -> void:
		stage.tension(false)
		_trace_rows(5, GOLD, 0.05)
		var pats: Array = []
		pats.append_array(Grid.PATTERN_ORDER)
		var i := 0
		for l: Dictionary in Grid.lines(10, 5, pats):
			if String(l["id"]).begins_with("row"):
				continue
			stage.lines.trace(l["cells"], Color("#ffe9a3"), 0.3 + i * 0.06, 0.3)
			i += 1
		stage.slam(3, _all_cells())
		stage.flash(Color("#fff3c4"), 0.9)
		stage.impact.number(12450, "SOULS SAVED", M.call() - Vector2(0, 40), GOLD, true)
		stage.impact.shower(GOLD, 220)
		stage.cam_kick(0.12, -6.0)
		stage.shake(14.0)
		stage.hades.round_won()
		_cut(M.call(), 1.3, 0.0, 0.0))
	at(23.3, func() -> void: _move(M.call() - Vector2(0, 40), 0.95, -2.0, 0.0, 0.8))
	# 24.05 - 26.9: boons fanned out, the legendary flares and claims the screen.
	_cap(24.0, "CHOOSE YOUR BOONS", "slam", 1.3, Color("#e8dcff"), 92, 44)
	at(24.0, func() -> void:
		stage.lines.clear()
		stage.hades.engulf_in(VIO, CYAN, false)
		var dim := ColorRect.new()
		dim.color = Color(0.02, 0.0, 0.06, 0.0)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.name = "dim"
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(dim)
		dim.create_tween().tween_property(dim, "color:a", 0.6, 0.3))
	var picks := _card_picks()
	_card(picks[0], Vector2(310, 390), -0.16, 24.05)
	_card(picks[1], Vector2(520, 360), -0.06, 24.55)
	_card(picks[2], Vector2(760, 360), 0.06, 25.05)
	_card(picks[3], Vector2(970, 390), 0.16, 25.55)
	at(26.05, func() -> void:
		if _cards.size() >= 4:
			var leg := _cards[3] as Button
			leg.grab_focus()
			for k in 3:
				var other := _cards[k] as Control
				other.create_tween().tween_property(other, "modulate:a", 0.15, 0.3)
			var tw := leg.create_tween().set_parallel(true)
			tw.tween_property(leg, "position", Vector2(640, 380) - leg.size * 0.5, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.tween_property(leg, "rotation", 0.0, 0.45)
			tw.tween_property(leg, "scale", Vector2.ONE * 1.55, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			stage.impact.ray_burst(Vector2(640, 380), GOLD, 1.6)
			stage.flash(GOLD, 0.4)
			_caption("LEGENDARY", "title", 0.65, GOLD, 640))
	# 27.05 - 29.6: the wager, in slow motion.
	_cap(27.0, "DOUBLE", "slam", 1.0, GOLD, 120, 60)
	at(27.0, func() -> void:
		_clear_cards(0.25)
		var dim := _overlay.get_node_or_null("dim")
		if dim:
			dim.create_tween().tween_property(dim, "color:a", 0.75, 0.3)
		_coin = SpinningCoin.new()
		_coin.face = UI.tile_tex("obol")
		_coin.radius = 120.0
		_coin.size = Vector2(420, 460)
		_coin.position = Vector2(640, 360) - _coin.size * 0.5
		_overlay.add_child(_coin)
		_coin.toss(true, 4, 2.4))
	_cap(28.3, "OR NOTHING", "slam", 1.1, Color("#ff8a7a"), 610, 60)
	at(29.45, func() -> void:
		if _coin:
			_coin.glow = 1.0
			stage.impact.ray_burst(Vector2(640, 360), GOLD, 1.4))
	# 29.70 HIT: Tartarus answers.
	_cap(29.7, "THE FATES DENY YOU", "slam", 1.2, RED, 610, 56)
	at(29.7, func() -> void:
		if _coin:
			_coin.queue_free()
			_coin = null
		var dim := _overlay.get_node_or_null("dim")
		if dim:
			dim.queue_free()
		stage.flash(RED, 0.8)
		stage.shake(16.0)
		stage.hades.round_lost()
		_cut(_eyes() + Vector2(0, 120), 1.6, 9.0, 0.08)
		_move(_eyes() + Vector2(0, 80), 2.0, 3.0, 0.0, 1.2)
		stage.cast("fire", M.call(), RED, -1, 0.8))
	# 31.0 - 33.0: the dead flood in.
	_cap(31.0, "JUDGE THE DEAD", "slam", 1.6, Color("#e8dcff"), 610, 56)
	at(31.0, func() -> void:
		stage.hades.engulf_in(RED, RED, false)
		_cut(_portal("elysium") + Vector2(-120, 60), 1.6, -4.0, 0.0)
		_move(_portal("tartarus") + Vector2(-120, -40), 1.6, 4.0, 0.0, 2.0)
		for k in ["elysium", "asphodel", "tartarus"]:
			stage.flow.send(k, 0, 1.2, 40))
	# 33.05 - 37.0: the swell. A storm of spells, closing on Hades.
	at(33.05, func() -> void:
		stage.tension(true)
		_cut(M.call() + Vector2(0, -60), 0.95, -6.0, 0.0)
		_move(_eyes() + Vector2(0, 140), 1.5, 6.0, 0.0, 3.8)
		stage.hades.engulf_in(VIO, CYAN, true))
	_spell_storm([GOLD, VIO, CYAN, RED, GOLD, CYAN], 8, 0.48, 33.1)
	_cap(34.55, "HOW LOW", "slam", 0.8, Color("#e8dcff"), 610, 58)
	_cap(35.55, "CAN YOU", "slam", 0.8, Color("#e8dcff"), 610, 58)
	_cap(36.55, "GO?", "title", 0.45, GOLD, 610)
	# 37.05 HIT
	_cap(37.05, "GAMBLE WITH THE SOULS OF THE DEAD", "slam", 1.15, Color("#f1e6ff"), 620, 46)
	at(37.05, func() -> void:
		stage.tension(false)
		stage.hades.engulf_in(VIO, CYAN, false)
		stage.flash(Color.WHITE, 0.95)
		_cut(M.call(), 1.2, 0.0, 0.0)
		_set_wheels(10, 5)
		var g3: Array = []
		for c in 10:
			g3.append(["elysium"])
		for reel in stage.reels:
			reel.set_tiles(_strip_of("elysium", reel.rows))
			reel.set_index(0)
		_trace_rows(5, GOLD, 0.03)
		stage.slam(3, _all_cells())
		stage.cam_kick(0.1, 4.0))
	# 38.05 - 49.7: montage, cut on the beat.
	_cap(38.55, "FORGE YOUR MACHINE", "slam", 1.3, GOLD, 100, 46)
	at(38.55, func() -> void:
		stage.lines.clear()
		_set_wheels(5, 3)
		_cut(M.call(), 1.3, -3.0, 0.0)
		var dim := ColorRect.new()
		dim.color = Color(0.02, 0.0, 0.06, 0.55)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.name = "dim2"
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.add_child(dim))
	var shop := _shop_picks()
	_card(shop[0], Vector2(420, 390), -0.05, 38.6)
	_card(shop[1], Vector2(640, 380), 0.0, 38.85)
	_card(shop[2], Vector2(860, 390), 0.05, 39.1)
	at(40.05, func() -> void:
		_clear_cards(0.15)
		var dim := _overlay.get_node_or_null("dim2")
		if dim:
			dim.queue_free()
		# A 2x2 combo lights up.
		var g4: Array = [["asphodel", "asphodel", "tartarus"], ["asphodel", "asphodel", "obol"], ["elysium", "wild", "elysium"],
			["tartarus", "elysium", "asphodel"], ["obol", "asphodel", "elysium"]]
		for c in stage.reels.size():
			stage.reels[c].set_tiles(_strip_from(g4[c]))
			stage.reels[c].set_index(0)
		var cells := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0)]
		stage.lines.trace(cells, Color("#c9a8ff"), 0.0, 0.3)
		var mid := (_reel_c(0) + _reel_c(1)) * 0.5
		_cut(mid, 2.1, 5.0, 0.03)
		stage.impact.caption("COMBO: SANCTUM", mid - Vector2(0, 120), Color("#c9a8ff"), true)
		stage.flash(Color("#c9a8ff"), 0.4))
	_cap(41.05, "HOLD", "slam", 0.5, CYAN, 620, 60)
	at(41.05, func() -> void:
		stage.lines.clear()
		var r1: ReelView = stage.reels[2]
		r1.held = true
		_cut(_reel_c(2), 2.3, -4.0, 0.0))
	_cap(41.55, "NUDGE", "slam", 0.5, CYAN, 620, 60)
	at(41.55, func() -> void:
		var r2: ReelView = stage.reels[3]
		r2.spin_to(int(r2.offset) + 1, 0.35, 0)
		_cut(_reel_c(3), 2.3, 4.0, 0.0)
		stage.cast("bolt", _reel_c(3), CYAN, 1, 0.3))
	_cap(42.05, "WAGER", "slam", 0.45, GOLD, 620, 60)
	at(42.05, func() -> void:
		(stage.reels[2] as ReelView).held = false
		_coin = SpinningCoin.new()
		_coin.face = UI.tile_tex("obol")
		_coin.radius = 90.0
		_coin.size = Vector2(320, 340)
		_coin.position = Vector2(640, 330) - _coin.size * 0.5
		_overlay.add_child(_coin)
		_coin.toss(false, 2, 0.45)
		_cut(M.call(), 1.25, -3.0, 0.0))
	# 42.55 - 44.55: the Chronicle, history flashing past.
	_cap(42.6, "JUDGE HISTORY'S GREATEST CATASTROPHES", "slam", 1.8, GOLD, 600, 40)
	at(42.55, func() -> void:
		if _coin:
			_coin.queue_free()
			_coin = null
		stage.tension(true)
		_cut(_eyes() + Vector2(0, 200), 1.25, -3.0, 0.0)
		_move(_eyes() + Vector2(0, 120), 1.6, 3.0, 0.0, 2.0))
	var chapters: Array = ContentDB.db().chapter_order
	for i in mini(8, chapters.size()):
		@warning_ignore("integer_division")
		var cid := String(chapters[i * chapters.size() / 8])
		at(42.65 + i * 0.24, func() -> void:
			_chapter_flash(cid)
			stage.flash([RED, VIO, GOLD][i % 3], 0.25)
			stage.cam_kick(0.03, (-2.0 if i % 2 == 0 else 2.0)))
	# 44.55 - 46.05: the mega spin.
	at(44.55, func() -> void:
		if _chapter_pic and is_instance_valid(_chapter_pic):
			_chapter_pic.queue_free()
		stage.tension(false)
		_set_wheels(10, 5)
		_cut(M.call() + Vector2(0, 40), 1.6, -8.0, 0.06)
		_move(M.call(), 1.18, 0.0, 0.0, 1.0)
		var g5: Array = []
		for c in 10:
			g5.append(["elysium", "wild", "elysium", "elysium", "wild"])
		_spin_land(g5, 0.85, true)
		stage.cast("beam", M.call(), GOLD, -1, 0.6))
	at(45.55, func() -> void:
		_trace_rows(5, GOLD, 0.03)
		stage.slam(3, _all_cells())
		stage.impact.number(98000, "SOULS SAVED", M.call() - Vector2(0, 40), GOLD, true)
		stage.impact.shower(GOLD, 200)
		stage.cam_kick(0.12, 5.0))
	_cap(46.55, "BECOME THE HOUSE", "slam", 1.0, Color("#bff6ff"), 610, 58)
	at(46.55, func() -> void:
		stage.lines.clear()
		stage.hades.round_won()
		_cut(_eyes() + Vector2(0, 60), 2.4, 4.0, 0.0)
		_move(_eyes() + Vector2(0, 40), 2.8, 0.0, 0.0, 1.0))
	# 47.55 - 49.6: rapid cuts.
	var rapid := [[47.55, "elysium", GOLD], [47.95, "asphodel", Color("#c9a8ff")], [48.35, "tartarus", RED]]
	for rr: Array in rapid:
		at(float(rr[0]), func() -> void:
			stage.hades.engulf_in(VIO, CYAN, false)
			_cut(_portal(String(rr[1])), 2.4, _rng.randf_range(-6.0, 6.0), 0.0)
			(stage.portals[String(rr[1])] as Portal).flash()
			stage.flow.send(String(rr[1]), 0, 0.5, 12)
			stage.flash(rr[2] as Color, 0.4))
	at(48.75, func() -> void:
		stage.tension(true)
		_cut(M.call(), 1.05, 0.0, 0.0)
		_move(_eyes(), 1.4, 0.0, 0.0, 1.0)
		_caption("BUT REMEMBER...", "whisper", 0.7, Color("#d9c8ff"), 610))
	# 49.70 HIT: black.
	at(49.7, func() -> void: _fade_black(1.0, 0.04))
	# 50.35 - 53.85: the eyes, and the truth.
	at(50.35, func() -> void:
		_fade_black(0.0, 0.3)
		stage.hades.engulf_in(Color("#7a0c14"), RED, true)
		# Keep the blaze below a blow-out so the eyes burn through it.
		var cap := create_tween()
		cap.tween_interval(0.5)
		cap.tween_property(stage.hades, "engulf", 0.5, 0.6)
		_cut(_eyes() + Vector2(0, 30), 2.8, 3.0, 0.0)
		_move(_eyes() + Vector2(0, 50), 2.0, 0.0, 0.0, 3.4))
	_cap(51.05, "THE HOUSE", "slam", 0.8, Color("#ffb3a8"), 610, 60)
	_cap(52.05, "ALWAYS", "slam", 0.8, Color("#ffb3a8"), 610, 60)
	_cap(53.05, "WINS.", "title", 0.7, RED, 610)
	# Climax hits.
	at(53.85, func() -> void:
		stage.hades.engulf_in(RED, RED, false)
		stage.tension(false)
		stage.flash(RED, 0.9)
		_cut(M.call(), 1.15, -6.0, 0.05)
		for reel in stage.reels:
			reel.set_tiles(_strip_of("tartarus", reel.rows))
			reel.set_index(0)
		_trace_rows(5, RED, 0.02)
		stage.damnation(6660)
		stage.cast("fire", M.call(), RED, -1, 0.7)
		stage.shake(16.0)
		stage.cam_kick(0.1, -7.0))
	at(55.8, func() -> void:
		stage.lines.clear()
		stage.flash(Color("#fff3c4"), 0.95)
		_cut(M.call(), 1.25, 6.0, -0.05)
		for reel in stage.reels:
			reel.set_tiles(_strip_of("elysium", reel.rows))
			reel.set_index(0)
		_trace_rows(5, GOLD, 0.02)
		stage.slam(3, _all_cells())
		stage.impact.shower(GOLD, 240)
		stage.cam_kick(0.12, 6.0))
	at(57.2, func() -> void:
		stage.lines.clear()
		stage.hades.engulf_in(Color("#3aa0ff"), CYAN, true)
		stage.flash(CYAN, 0.8)
		_cut(_eyes() + Vector2(0, 80), 2.2, -5.0, 0.0)
		stage.cast("beam", M.call(), CYAN, -1, 0.5))
	at(57.35, func() -> void: stage.cam_kick(0.06, 4.0))
	# 57.85 HIT: the title.
	at(57.85, func() -> void:
		stage.hades.engulf_in(VIO, CYAN, false)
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
		tw.chain().tween_property(_logo, "scale", Vector2.ONE * 1.06, 6.0).set_trans(Tween.TRANS_SINE)
		stage.impact.ring_at(Vector2(640, 300), GOLD, 420)
		stage.impact.ray_burst(Vector2(640, 300), Color("#c9a8ff"), 2.0)
		stage.impact.shower(GOLD, 160)
		stage.shake(12.0))
	at(59.3, func() -> void: _caption("Technically, he can't hit rock bottom. He lives below it.", "whisper", 2.6, Color("#d9c8ff"), 560))
	_cap(61.0, _spaced(_end_text), "slam", 2.4, GOLD, 640, 30)
	at(63.2, func() -> void: _fade_black(1.0, 1.8))

func _strip_of(ty: String, rows: int) -> Array:
	var s: Array = []
	for r in rows + 9:
		s.append({"type": ty, "uid": _rng.randi()})
	return s

func _strip_from(col: Array) -> Array:
	var s: Array = []
	for ty: String in col:
		s.append({"type": ty, "uid": _rng.randi()})
	for k in 8:
		s.append({"type": "asphodel", "uid": _rng.randi()})
	return s

## Four boons of rising rarity (common, rare, epic, legendary).
func _card_picks() -> Array:
	var db := ContentDB.db()
	var out: Array = []
	for rar in ["common", "rare", "epic", "legendary"]:
		for id in db.upgrade_order:
			var u := db.upgrade(id)
			if String(u["rarity"]) == rar and String(u.get("scope", "")) != "shop" and not Effects.is_edit(u):
				out.append(id)
				break
	return out

func _shop_picks() -> Array:
	var db := ContentDB.db()
	var out: Array = []
	for want in ["structure", "edit", "relic"]:
		for id in db.upgrade_order:
			var u := db.upgrade(id)
			var slot := String(u.get("slot", ""))
			if slot == want and String(u["rarity"]) in ["epic", "legendary", "rare"] and not out.has(id):
				out.append(id)
				break
	while out.size() < 3:
		out.append(db.upgrade_order[out.size()])
	return out
