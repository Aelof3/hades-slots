extends Control
## A Chronicle chapter's opening cutscene (data/cutscenes.json, see
## CHRONICLE_CUTSCENES.md): five snapshots, each slowly pushing in and
## drifting (Ken Burns) while its line of narration types in along the
## bottom; the next snapshot burns in through drifting smoke with an ember
## edge (shaders/smoke_dissolve.gdshader) while the old line sinks away. It
## ends on the toll: the historical death toll, then the chapter's souls
## counting up fast. Click / Space / Enter advances (or finishes the typing),
## Esc or Skip jumps to the toll.
##
## Images: assets/chronicle/cutscenes/<chapter>/shot_<n>.png; until they
## exist, the chapter background stands in with a different crop, grade and
## camera move per shot.
## args: chapter (id), then ("run" = start the chapter's run afterwards,
## "chronicle" = back to the Chronicle).

var main: Node
var _chapter := ""
var _then := "run"
var _slides: Array = []
var _toll_text := ""
var _i := -1
var _stage: Control
var _caption: RichTextLabel
var _numeral: Label
var _band: Control
var _title_box: VBoxContainer
var _skip: Button
var _hint: Label
var _type_tw: Tween
var _wait_tw: Tween
var _in_toll := false
var _toll_box: Control
var _embers: Control
var _ember_t := 0.0
var _fx: CutsceneFX = null

const SHOT_TIME := 5.5        # seconds a line stays after it has typed in
const DISSOLVE := 1.9
const TYPE_RATE := 0.032      # seconds per character
# Placeholder grades: warm, cold, blood, ash, violet.
const GRADES := [Color(1.0, 0.97, 0.92), Color(1.08, 0.88, 0.72), Color(0.78, 0.86, 1.05), Color(1.05, 0.7, 0.68), Color(0.82, 0.76, 0.98)]
# Camera moves per shot: [start offset, end offset] as fractions of the frame.
const BLEED := 16.0   # px the shot overhangs the screen on each side (see _make_shot)
const MOVES := [[Vector2(-0.02, 0.01), Vector2(0.02, -0.01)], [Vector2(0.03, 0.0), Vector2(-0.02, 0.01)],
	[Vector2(0.0, 0.02), Vector2(0.0, -0.02)], [Vector2(-0.03, -0.01), Vector2(0.01, 0.02)], [Vector2(0.02, 0.02), Vector2(-0.01, -0.02)]]

static func has_cutscene(chapter_id: String) -> bool:
	return _data().has(chapter_id)

static func _data() -> Dictionary:
	var f := FileAccess.open("res://data/cutscenes.json", FileAccess.READ)
	return JSON.parse_string(f.get_as_text()) if f != null else {}

## The shot's file: .webp (as stored in the repo) or .png.
static func shot_path(chapter_id: String, n: int) -> String:
	var base := "res://assets/chronicle/cutscenes/%s/shot_%d" % [chapter_id, n]
	return base + ".webp" if ResourceLoader.exists(base + ".webp") else base + ".png"

func setup(args: Dictionary) -> void:
	_chapter = String(args.get("chapter", ""))
	_then = String(args.get("then", "run"))
	# The chapter's own music starts with its opening and carries on into
	# its run (the same playlist keeps playing across screens).
	var ct := Sfx.chapter_track(_chapter)
	if ct != "":
		Sfx.track(ct)
	var d: Dictionary = _data().get(_chapter, {})
	_slides = d.get("slides", [])
	_toll_text = String(d.get("toll", ""))
	# Only chapters the player has unlocked (the Chronicle only offers those;
	# this guards any other way in). The smoke tour previews any chapter.
	var locked := not Chronicle.is_unlocked(Persist.profile, _chapter) and not OS.get_cmdline_user_args().has("--smoke")
	if locked:
		_then = "chronicle"
	if _slides.is_empty() or locked:
		_finish()
		return
	_build()
	_next.call_deferred()

func _calm() -> bool:
	return bool(Persist.settings.get("reduced_motion", false))

func _build() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	Touch.full_bleed(black)
	add_child(black)
	_stage = Control.new()
	Touch.full_bleed(_stage)
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	# A vignette and the dark band the narration sits on.
	var vig := TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.15), Color(0, 0, 0, 0.75)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(1.15, 0.45)
	vig.texture = gt
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	Touch.full_bleed(vig)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)
	_band = Control.new()
	_band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)
	var band_bg := TextureRect.new()
	var bg := Gradient.new()
	bg.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	bg.colors = PackedColorArray([Color(0.02, 0.0, 0.05, 0.0), Color(0.02, 0.0, 0.05, 0.72), Color(0.01, 0.0, 0.03, 0.92)])
	var bgt := GradientTexture2D.new()
	bgt.gradient = bg
	bgt.fill_from = Vector2(0, 0)
	bgt.fill_to = Vector2(0, 1)
	band_bg.texture = bgt
	band_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band_bg.anchor_left = 0.0
	band_bg.anchor_right = 1.0
	band_bg.anchor_top = 0.66
	band_bg.anchor_bottom = 1.0
	band_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The band's shade runs to the real screen edge, under the home indicator
	# too: stopping at the safe area left a strip of bare picture at the
	# bottom of iPads where lightning flashes showed through.
	var band_bleed := Control.new()
	band_bleed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Touch.full_bleed(band_bleed)
	_band.add_child(band_bleed)
	band_bleed.add_child(band_bg)
	_numeral = UI.heading("", 18, Color("#c9a8ff"))
	_numeral.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_numeral.anchor_left = 0.0
	_numeral.anchor_right = 1.0
	_numeral.anchor_top = 0.77
	_numeral.anchor_bottom = 0.77
	_numeral.offset_top = -14
	_numeral.offset_bottom = 14
	_band.add_child(_numeral)
	var line := ColorRect.new()
	line.color = Color(UI.GOLD, 0.55)
	line.anchor_left = 0.42
	line.anchor_right = 0.58
	line.anchor_top = 0.8
	line.anchor_bottom = 0.8
	line.offset_bottom = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.add_child(line)
	# Title over the first shot.
	_title_box = UI.vbox(2)
	_title_box.position = Vector2(48, 40)
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ch := ContentDB.db().chapter(_chapter)
	var t := UI.heading(String(ch.get("title", "")).to_upper(), 34, UI.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title_box.add_child(t)
	_title_box.add_child(UI.label("%s  ·  %s" % [ch.get("era", ""), ch.get("place", "")], 17, Color("#d8cdee"), true))
	_title_box.modulate.a = 0.0
	add_child(_title_box)
	_skip = UI.button("Skip  ▸", _to_toll, 130)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.offset_left = -160
	_skip.offset_right = -30
	_skip.offset_top = 28
	_skip.offset_bottom = 64
	_skip.focus_mode = Control.FOCUS_NONE
	add_child(_skip)
	_hint = UI.label(UI.tap("Click to continue"), 13, Color(0.85, 0.8, 0.95, 0.55))
	_hint.anchor_left = 1.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = -220
	_hint.offset_right = -30
	_hint.offset_top = -34
	_hint.offset_bottom = -12
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_hint)
	_embers = Control.new()
	_embers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_embers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_embers.draw.connect(_draw_embers)
	add_child(_embers)

# -------------------------------------------------------------- shots ---

func _shot_texture(n: int) -> Array:
	## [texture, is_placeholder]
	var p := shot_path(_chapter, n)
	if ResourceLoader.exists(p):
		return [UI.tex(p), false]
	var bg := String(ContentDB.db().chapter(_chapter).get("background", ""))
	if bg != "" and ResourceLoader.exists(bg):
		return [UI.tex(bg), true]
	return [UI.tex("res://assets/source/background.png"), true]

var _burn_end := 0
var _queued := false
## Shots on screen, oldest first: {vp, view, holder, img, fx}. Each shot is
## rendered whole (picture, Ken Burns, particles, post-processing) into its
## own SubViewport; the transition is the next shot's finished image burning
## in over the previous one, so effects never bleed between shots and always
## leave with their picture.
var _shots: Array = []

func _next() -> void:
	if _in_toll:
		return
	_i += 1
	if _i >= _slides.size():
		_to_toll()
		return
	var n := _i + 1
	var got := _shot_texture(n)
	var shot := _make_shot(n, got)
	_shots.append(shot)
	_fx = shot["fx"]
	var view: TextureRect = shot["view"]
	var m := view.material as ShaderMaterial
	if _i > 0:
		var dur := DISSOLVE * (0.5 if _calm() else 1.0)
		_burn_end = Time.get_ticks_msec() + int(dur * 1000.0)
		Sfx.play("whoosh", randf_range(0.9, 1.05))
		var tw := view.create_tween()
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("progress", v), 0.0, 1.0, dur)
		tw.tween_callback(_drop_covered.bind(shot))
	else:
		m.set_shader_parameter("progress", 1.0)
		view.modulate.a = 0.0
		view.create_tween().tween_property(view, "modulate:a", 1.0, 1.2)
		var tt := _title_box.create_tween()
		tt.tween_interval(0.6)
		tt.tween_property(_title_box, "modulate:a", 1.0, 1.2)
	_set_caption(String(_slides[_i]["text"]), n)
	if _i == 1:
		_title_box.create_tween().tween_property(_title_box, "modulate:a", 0.0, 1.0)

## One shot rendered into its own SubViewport (at the screen's real pixel
## resolution), shown by a TextureRect carrying the burn-in dissolve.
func _make_shot(n: int, got: Array) -> Dictionary:
	var vs := get_viewport_rect().size
	var px := get_viewport().get_final_transform().get_scale()
	var vp := SubViewport.new()
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.size = Vector2i(maxi(1, int(vs.x * px.x)), maxi(1, int(vs.y * px.y)))
	vp.size_2d_override = Vector2i(int(vs.x), int(vs.y))
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_stage.add_child(vp)
	# holder: shaken by quakes; img: the Ken Burns move.
	# The holder overhangs the screen by BLEED on every side so quake / flash
	# jolts (up to ~7 px) never pull its edge, or the effects drawn to it, in.
	var holder := Control.new()
	holder.position = -Vector2.ONE * BLEED
	holder.size = vs + Vector2.ONE * BLEED * 2.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.add_child(holder)
	var img := TextureRect.new()
	img.texture = got[0]
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	img.flip_h = bool(got[1]) and n % 2 == 0
	img.size = vs
	img.pivot_offset = vs * 0.5
	var home := Vector2.ONE * BLEED   # the screen's corner inside the holder
	holder.add_child(img)
	# Ken Burns: a slow push-in and drift, different for every shot (stronger
	# on placeholders so the same background reads as five shots).
	var mv: Array = MOVES[_i % MOVES.size()]
	# Overscan: the drift moves the picture up to 3% of the screen and quakes
	# jolt it ~7 px more, so it starts zoomed 4% per side to keep its edges
	# off screen.
	var zoom0 := 1.08 if not bool(got[1]) else 1.12 + 0.05 * (_i % 3)
	img.scale = Vector2.ONE * zoom0
	img.position = home + (mv[0] as Vector2) * vs
	var life := DISSOLVE + String(_slides[_i]["text"]).length() * TYPE_RATE + SHOT_TIME + DISSOLVE * 2.0
	if not _calm():
		var kb := img.create_tween().set_parallel(true)
		kb.tween_property(img, "scale", Vector2.ONE * (zoom0 + 0.09), life).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		kb.tween_property(img, "position", home + (mv[1] as Vector2) * vs, life).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# The shot's atmosphere lives inside its own render.
	var fx := CutsceneFX.new()
	fx.ray_picture = img   # sunbeams follow the sun through crop and Ken Burns
	var slide: Dictionary = _slides[_i]
	if slide.has("focus"):
		# One point [u, v], or several [[u, v], ...] (each wave picks one).
		var fc: Array = slide["focus"]
		fx.focus_points = fc if fc[0] is Array else [fc]
	fx.fires = slide.get("fires", [])
	if slide.has("sun"):
		fx.sun_uv = Vector2(float(slide["sun"][0]), float(slide["sun"][1]))
		if (slide["sun"] as Array).size() > 2:
			fx.sun_strength = float(slide["sun"][2])
	fx.lamps = slide.get("lamps", [])
	holder.add_child(fx)
	# setup() anchors the layer to fill the holder (already screen-sized), so
	# it needs no size of its own afterwards (setting one only warns).
	fx.setup(_slides[_i].get("fx", []), hash(_chapter) + n, holder, got[0])
	var view := TextureRect.new()
	view.texture = vp.get_texture()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/smoke_dissolve.gdshader")
	m.set_shader_parameter("seed", float(n) * 13.7)
	if bool(got[1]):
		m.set_shader_parameter("tint", GRADES[_i % GRADES.size()])
		m.set_shader_parameter("contrast", 1.0 + 0.08 * (_i % 3))
	m.set_shader_parameter("progress", 0.0)
	view.material = m
	_stage.add_child(view)
	return {"vp": vp, "view": view, "holder": holder, "img": img, "fx": fx}

## A shot finished burning in: every shot under it is now hidden; free them.
func _drop_covered(shown: Dictionary) -> void:
	var at := _shots.find(shown)
	if at <= 0:
		return
	for k in at:
		var old: Dictionary = _shots[0]
		_shots.remove_at(0)
		for key in ["view", "vp"]:
			var nd: Node = old[key]
			if is_instance_valid(nd):
				nd.queue_free()

# -------------------------------------------------------------- text ---

func _set_caption(text: String, n: int) -> void:
	if _caption != null and is_instance_valid(_caption):
		# The outgoing line sinks and fades.
		var old := _caption
		var ot := old.create_tween().set_parallel(true)
		ot.tween_property(old, "position:y", old.position.y + 18.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		ot.tween_property(old, "modulate:a", 0.0, 0.4)
		ot.chain().tween_callback(old.queue_free)
	var vs := size if Touch.enabled else get_viewport_rect().size
	_caption = UI.rich("[center]%s[/center]" % text, 22)
	_caption.add_theme_color_override("default_color", Color("#f0e6ff"))
	_caption.add_theme_constant_override("outline_size", 6)
	_caption.add_theme_color_override("font_outline_color", Color(0.02, 0.0, 0.05, 0.9))
	_caption.size = Vector2(minf(vs.x * 0.7, 900.0), 0)
	_caption.position = Vector2((vs.x - _caption.size.x) * 0.5, vs.y * 0.82)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.visible_ratio = 1.0
	_caption.modulate.a = 0.0
	_band.add_child(_caption)
	_numeral.text = UI.roman(n)
	_numeral.modulate.a = 0.0
	_numeral.create_tween().tween_property(_numeral, "modulate:a", 1.0, 0.5)
	# The new line types on with a soft glow (it starts a beat after the old
	# one has begun to sink, while the snapshot is still burning in).
	if _type_tw:
		_type_tw.kill()
	if _wait_tw:
		_wait_tw.kill()
	_type_tw = _caption.create_tween()
	_type_tw.tween_interval(0.55)   # after the old line has gone
	# The whole line fades in at once (no letter-by-letter typing).
	_type_tw.tween_property(_caption, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_type_tw.tween_callback(_line_done)

func _line_done() -> void:
	if _wait_tw:
		_wait_tw.kill()
	_wait_tw = create_tween()
	_wait_tw.tween_interval(SHOT_TIME)
	_wait_tw.tween_callback(_next)

func _advance() -> void:
	if _in_toll:
		return
	if _type_tw and _type_tw.is_running():
		# Finish the line first.
		_type_tw.kill()
		_caption.visible_ratio = 1.0
		_caption.modulate.a = 1.0
		_line_done()
		return
	if _wait_tw:
		_wait_tw.kill()
	Sfx.play("ui", 0.9)
	# Mid-burn, the next shot waits for this one to finish burning in
	# (starting now would cut its transition short).
	var left := (_burn_end - Time.get_ticks_msec()) / 1000.0
	if left > 0.0:
		if not _queued:
			_queued = true
			get_tree().create_timer(left).timeout.connect(func() -> void:
				_queued = false
				if is_inside_tree() and not _in_toll:
					_next())
		return
	_next()

# -------------------------------------------------------------- the toll ---

func _to_toll() -> void:
	if _in_toll:
		return
	_in_toll = true
	if _fx != null and is_instance_valid(_fx):
		_fx.vanish(1.0)
	if _type_tw:
		_type_tw.kill()
	if _wait_tw:
		_wait_tw.kill()
	_skip.visible = false
	_hint.visible = false
	var fade := create_tween().set_parallel(true)
	fade.tween_property(_stage, "modulate", Color(0.22, 0.18, 0.26), 1.4)
	fade.tween_property(_band, "modulate:a", 0.0, 0.6)
	fade.tween_property(_title_box, "modulate:a", 0.0, 0.4)
	var total := Chronicle.total_souls(_chapter)
	var v := UI.vbox(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size = Vector2(820, 0)
	var head := UI.heading("THE TOLL", 46, Color("#ead8ff"))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var hist := UI.rich("[center][i]%s[/i][/center]" % _toll_text, 20)
	hist.custom_minimum_size = Vector2(820, 0)
	v.add_child(hist)
	v.add_child(UI.divider(420))
	var num := UI.number("0", 84, UI.GOLD, 5)
	num.add_theme_font_override("font", UI.number_font_light())
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(num)
	var sub := UI.heading("SOULS AWAIT YOUR JUDGMENT", 20, Color("#c9a8ff"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var go := UI.button("Begin the judgment" if _then == "run" else "Back to the Chronicle", _finish, 300)
	go.modulate.a = 0.0
	var gh := UI.hbox(0)
	gh.alignment = BoxContainer.ALIGNMENT_CENTER
	gh.add_child(go)
	v.add_child(gh)
	_toll_box = CenterContainer.new()
	_toll_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toll_box.add_child(v)
	_toll_box.modulate.a = 0.0
	add_child(_toll_box)
	move_child(_embers, get_child_count() - 1)
	var tw := create_tween()
	_toll_tw = tw
	tw.tween_interval(0.6)
	tw.tween_property(_toll_box, "modulate:a", 1.0, 0.9)
	tw.tween_interval(0.5)
	# The count: fast, then easing into the final number, ticking as it goes.
	var last := [0]
	tw.tween_method(func(x: float) -> void:
		var val := int(round(x))
		num.text = UI.big(val)
		@warning_ignore("integer_division")
		if val - int(last[0]) >= maxi(1, total / 40):
			last[0] = val
			Sfx.play("tick", 0.8 + 0.6 * float(val) / maxf(1.0, total)), 0.0, float(total), 2.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		Sfx.play("boom")
		num.pivot_offset = num.size * 0.5
		var pop := num.create_tween()
		pop.tween_property(num, "scale", Vector2.ONE * 1.12, 0.12)
		pop.tween_property(num, "scale", Vector2.ONE, 0.25))
	tw.tween_property(go, "modulate:a", 1.0, 0.5)
	tw.tween_callback(func() -> void: go.grab_focus())

func _finish() -> void:
	if _then == "run" and Game.run != null:
		main.go_to_run()
	else:
		main.show_screen("chronicle", {"select": _chapter})

# -------------------------------------------------------------- embers ---

func _process(delta: float) -> void:
	if _in_toll and _embers != null:
		_ember_t += delta
		_embers.queue_redraw()

static func _hash(n: int, salt: float) -> float:
	var v := sin(float(n) * 127.1 + salt * 311.7) * 43758.5453
	return v - floorf(v)

func _draw_embers() -> void:
	var vs := size if Touch.enabled else get_viewport_rect().size
	for k in 70:
		# Independent random speed, timing and size per ember, and a new
		# column every time it rises again (no shared sequence, no stripes).
		var h2 := _hash(k, 1.7)
		var cyc := _ember_t * (0.05 + 0.06 * h2) + _hash(k, 9.3)
		var life := fmod(cyc, 1.0)
		var x := _hash(k * 31 + int(floorf(cyc)), 4.1)
		var p := Vector2(x * vs.x + sin(_ember_t * (0.5 + 0.6 * _hash(k, 2.2)) + k) * 24.0, vs.y * (1.05 - life * 1.1))
		var a := sin(PI * life) * clampf(_ember_t * 0.6, 0.0, 1.0)
		SoulArt.glow(_embers, p, 6.0 + 6.0 * h2, Color(1.0, 0.55 + 0.3 * h2, 0.25, 0.5 * a))

# -------------------------------------------------------------- input ---

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _in_toll:
			_finish()
		else:
			_to_toll()
	elif not _in_toll and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_advance()

## Clicks and taps are caught before the GUI (the shot layers would
## otherwise swallow them, so a tap on a phone never advanced). Presses on
## the Skip button are left to it.
var _toll_tw: Tween

func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _in_toll:
		# A tap while the toll counts up lands straight on the final number.
		if _toll_tw != null and _toll_tw.is_valid() and _toll_tw.is_running():
			get_viewport().set_input_as_handled()
			_toll_tw.custom_step(30.0)
		return
	if _skip != null and _skip.visible and _skip.get_global_rect().has_point(mb.position):
		return
	get_viewport().set_input_as_handled()
	_advance()
