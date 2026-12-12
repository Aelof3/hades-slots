class_name KineticCaption
extends Node2D
## A trailer caption that lives in the scene instead of on the glass, kept
## deliberately restrained (clean letterforms, no extrusion, spin or glints):
## the line rushes in from slightly larger (a synthesised whoosh), lands on its
## beat with a thud, a faint brightness pop, a small camera jolt and a low
## puff of dust rolling out from its base, then burns away through smoke.
## Optional ghost-fire (shaders/hand_aura.gdshader, the letters as fuel) is
## for a few key lines only. The line shares a little of the camera's motion
## (parallax) and sits on a soft dark scrim so the scene never competes.

const SWOOP := 0.24          # seconds from appearing to landing
const PARALLAX := 0.3        # how much of the camera move the caption shares

var stage: Stage
var text := ""
var color := Color.WHITE
var font_size := 56
var hold := 1.4              # seconds on screen after the last word lands
var gaps: Array = []         # seconds after landing word 0 for each later word (empty: all at once)
var fire := 0.0              # ghost-fire strength (0 = none)
var fire_color := Color("#b07cff")
var weight := 1.0            # thud size, jolt and burst
var quiet := false           # no sound (for a line under another)
var seed := 0

var _words: Array = []       # {sprite, mat, vp, fire, landed}
var _cam0 := {}
var _scrim: Sprite2D
var _t := 0.0
var _land_times: Array = []
var _end := 0.0
var _leaving := false
var _base_scale := 1.0

func _ready() -> void:
	_build()

func _word_texture(word: String) -> SubViewport:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var face := _label(word, color)
	# Measure with the font itself (a Label outside the tree has no size yet).
	var f := UI.display_font()
	var sz := Vector2(f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, f.get_height(font_size))
	var pad := Vector2(24, 20)
	vp.size = Vector2i(int(sz.x + pad.x * 2.0), int(sz.y + pad.y * 2.0))
	face.position = pad
	vp.add_child(face)
	add_child(vp)
	return vp

func _label(word: String, c: Color) -> Label:
	var l := Label.new()
	l.text = word
	UI.use_display(l)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", c)
	return l

func _build() -> void:
	var words := text.split(" ", false)
	var vps: Array = []
	var total := 0.0
	var space := font_size * 0.32
	for w in words:
		var vp := _word_texture(w)
		vps.append(vp)
		total += vp.size.x - 48 + space
	total -= space
	# Scrim: a soft dark ellipse behind the whole line.
	_scrim = Sprite2D.new()
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.0, 0.04, 0.72))
	grad.set_color(1, Color(0.02, 0.0, 0.04, 0.0))
	grad.add_point(0.55, Color(0.02, 0.0, 0.04, 0.5))
	g.gradient = grad
	g.width = 128
	g.height = 128
	_scrim.texture = g
	_scrim.scale = Vector2((total + font_size * 4.0) / 128.0, font_size * 3.6 / 128.0)
	_scrim.modulate.a = 0.0
	add_child(_scrim)
	var x := -total * 0.5
	var t_land := SWOOP
	for i in vps.size():
		var vp: SubViewport = vps[i]
		var w_px := float(vp.size.x - 48)
		var center := Vector2(x + w_px * 0.5, 0)
		x += w_px + space
		if i > 0:
			t_land += float(gaps[i - 1]) if i - 1 < gaps.size() else 0.0
		_land_times.append(t_land)
		var spr := Sprite2D.new()
		spr.texture = vp.get_texture()
		spr.position = center
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/caption_fx.gdshader")
		mat.set_shader_parameter("reveal", 0.0)
		mat.set_shader_parameter("seed", float(seed % 97) + i * 1.7)
		mat.set_shader_parameter("edge_color", Color(color.lightened(0.3), 1.0) if fire <= 0.0 else fire_color.lightened(0.4))
		spr.material = mat
		spr.modulate.a = 0.0
		var fr: ColorRect = null
		if fire > 0.0:
			fr = ColorRect.new()
			var pad := Vector2(60, 140)
			fr.size = Vector2(vp.size) + Vector2(pad.x * 2.0, pad.y + 40)
			fr.position = center - Vector2(vp.size) * 0.5 - Vector2(pad.x, pad.y)
			var fm := ShaderMaterial.new()
			fm.shader = preload("res://shaders/hand_aura.gdshader")
			fm.set_shader_parameter("hand_tex", vp.get_texture())
			fm.set_shader_parameter("inner_pos", pad / fr.size)
			fm.set_shader_parameter("inner_size", Vector2(vp.size) / fr.size)
			fm.set_shader_parameter("rect_size", fr.size)
			fm.set_shader_parameter("flame_color", fire_color)
			fm.set_shader_parameter("core_color", fire_color.lightened(0.6))
			fm.set_shader_parameter("rise", 0.3)
			fm.set_shader_parameter("halo_r", 0.6)
			fm.set_shader_parameter("strength", 0.0)
			fr.material = fm
			fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(fr)
		add_child(spr)
		_words.append({"sprite": spr, "mat": mat, "fire": fr, "landed": false, "home": center})
		# The swoop starts now for word 0 and SWOOP before each later word lands.
		if not quiet:
			_schedule_swoop(i, t_land - SWOOP)
	_end = float(_land_times[-1]) + hold

func _schedule_swoop(i: int, at_t: float) -> void:
	var tw := create_tween()
	tw.tween_interval(maxf(0.0, at_t))
	tw.tween_callback(func() -> void:
		CaptionSfx.play(self, CaptionSfx.swoop(SWOOP + 0.04, weight, seed * 31 + i), -7.0 + 2.0 * weight))

func _process(delta: float) -> void:
	_t += delta
	# Camera parallax: share a fraction of the camera's move, tilt and zoom.
	# Parallax starts once the first word lands (shots often cut right on it).
	if stage and _cam0.is_empty() and _t >= float(_land_times[0]):
		_cam0 = (stage.get("_cam") as Dictionary).duplicate()
	if stage and not _cam0.is_empty():
		var cam: Dictionary = stage.get("_cam")
		var zoom: float = cam["zoom"]
		var z0: float = _cam0["zoom"]
		var shift: Vector2 = ((cam["focus"] as Vector2) - (_cam0["focus"] as Vector2)) * zoom
		position = get_meta("home", position) - (shift * PARALLAX).limit_length(70.0)
		rotation = deg_to_rad(float(cam["tilt"])) * PARALLAX
		_base_scale = clampf(pow(zoom / z0, PARALLAX), 0.85, 1.2)
	# Slow push toward the viewer over the caption's life.
	var drift := 1.0 + 0.05 * clampf(_t / maxf(0.1, _end), 0.0, 1.0)
	scale = Vector2.ONE * _base_scale * drift
	_scrim.modulate.a = clampf(_t / 0.25, 0.0, 1.0) * (1.0 if not _leaving else clampf(1.0 - (_t - _end) / 0.5, 0.0, 1.0))
	for i in _words.size():
		var w: Dictionary = _words[i]
		var spr: Sprite2D = w["sprite"]
		var mat: ShaderMaterial = w["mat"]
		var land: float = _land_times[i]
		var since := _t - (land - SWOOP)
		if since < 0.0:
			continue
		var home: Vector2 = w["home"]
		if _t < land:
			# Swoop: from huge and behind the camera, accelerating in.
			var k := since / SWOOP
			var e := k * k * k
			spr.modulate.a = clampf(k * 2.5, 0.0, 1.0)
			spr.scale = Vector2.ONE * lerpf(1.35, 1.0, 1.0 - pow(1.0 - k, 3.0))
			spr.position = home
			mat.set_shader_parameter("reveal", 1.0)
			continue
		if not w["landed"]:
			w["landed"] = true
			_land(i)
		var after := _t - land
		spr.scale = Vector2.ONE
		spr.position = home
		spr.modulate.a = 1.0
		mat.set_shader_parameter("flash", 0.25 * exp(-after * 10.0))
		if not _leaving:
			mat.set_shader_parameter("reveal", 1.0)
		var fr: ColorRect = w["fire"]
		if fr:
			var fm := fr.material as ShaderMaterial
			# A lick of flame that flares on the landing and burns out with the letters.
			var left := 1.0 if not _leaving else clampf(1.0 - (_t - _end) / 0.45, 0.0, 1.0)
			fm.set_shader_parameter("strength", fire * 0.32 * minf(1.0, after * 4.0) * left * (1.0 + 0.8 * exp(-after * 4.0)))
			fm.set_shader_parameter("clock", _t)
	if _t >= _end and not _leaving:
		_leaving = true
		_leave()

func _land(i: int) -> void:
	var w: Dictionary = _words[i]
	var spr: Sprite2D = w["sprite"]
	if not quiet:
		CaptionSfx.play(self, CaptionSfx.thud(weight, seed * 17 + i), -4.0 + 3.0 * weight)
		if weight >= 1.2 and i == _words.size() - 1:
			Sfx.play("boom", randf_range(0.85, 0.95))
	if stage:
		stage.cam_kick(0.015 * weight, (1.0 if i % 2 == 0 else -1.0) * 0.8 * weight)
	var half := Vector2(spr.texture.get_size()) * 0.5
	_dust(spr.position + Vector2(0, half.y * 0.55), half.x * 0.8)
	_grit(spr.position + Vector2(0, half.y * 0.4), half.x * 0.7)

static var _puff: Texture2D

## The landing's dust cloud: soft puffs that roll outward along the base of
## the letters, swell as they slow, and settle.
func _dust(at: Vector2, half_w: float) -> void:
	if _puff == null:
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(0.5, 0.0)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.add_point(0.45, Color(1, 1, 1, 0.55))
		gr.set_color(gr.get_point_count() - 1, Color(1, 1, 1, 0))
		g.gradient = gr
		g.width = 64
		g.height = 64
		_puff = g
	# Dust takes a little of the caption's colour over a smoky violet-grey.
	var dust := Color("#8d82a0").lerp(color, 0.25)
	for side in [-1.0, 1.0]:
		var p := CPUParticles2D.new()
		p.texture = _puff
		p.position = at
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		p.emission_rect_extents = Vector2(half_w, 6.0)
		p.amount = 6 + int(6 * weight)
		p.one_shot = true
		p.explosiveness = 0.9
		p.lifetime = 1.3 + 0.4 * weight
		p.direction = Vector2(side, -0.25)
		p.spread = 22.0
		p.initial_velocity_min = 90.0 * weight
		p.initial_velocity_max = 260.0 * weight
		p.damping_min = 160.0
		p.damping_max = 260.0
		p.gravity = Vector2(0, -14)
		p.angle_min = 0.0
		p.angle_max = 360.0
		p.scale_amount_min = 0.5 * (font_size / 56.0)
		p.scale_amount_max = 1.1 * (font_size / 56.0)
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.5))
		grow.add_point(Vector2(1, 1.8))
		p.scale_amount_curve = grow
		var ramp := Gradient.new()
		ramp.set_color(0, Color(dust.lightened(0.15), 0.0))
		ramp.add_point(0.1, Color(dust.lightened(0.1), 0.28))
		ramp.set_color(ramp.get_point_count() - 1, Color(dust, 0.0))
		p.color_ramp = ramp
		add_child(p)
		move_child(p, 1)   # behind the words, over the scrim
		p.emitting = true
		get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)

## Bits of grit knocked loose by the impact: kicked up, then falling.
func _grit(at: Vector2, half_w: float) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(half_w, 4.0)
	p.amount = 4 + int(6 * weight)
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.8
	p.direction = Vector2(0, -1)
	p.spread = 65.0
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 230.0 * weight
	p.gravity = Vector2(0, 520)
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.lerp(Color("#c8b8d8"), 0.5), 0.9))
	ramp.set_color(1, Color(color.darkened(0.4), 0.0))
	p.color_ramp = ramp
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)

## Embers thrown out from the word as it burns away.
func _burst(at: Vector2, extent: Vector2, amount: int, c: Color, rising := false) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = extent * Vector2(0.9, 0.5)
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95 if not rising else 0.4
	p.lifetime = 0.9 if not rising else 1.4
	p.direction = Vector2(0, -1)
	p.spread = 70.0 if not rising else 25.0
	p.initial_velocity_min = 60.0 if not rising else 20.0
	p.initial_velocity_max = 220.0 * weight if not rising else 70.0
	p.gravity = Vector2(0, 160) if not rising else Vector2(0, -60)
	p.damping_min = 40.0
	p.damping_max = 90.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(c.lightened(0.5), 1.0))
	ramp.set_color(1, Color(c, 0.0))
	p.color_ramp = ramp
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)

func _leave() -> void:
	for i in _words.size():
		var w: Dictionary = _words[i]
		var mat: ShaderMaterial = w["mat"]
		var spr: Sprite2D = w["sprite"]
		var tw := create_tween()
		tw.tween_interval(i * 0.05)
		tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("reveal", v), 1.0, 0.0, 0.4)
	var done := create_tween()
	done.tween_interval(0.5 + _words.size() * 0.05 + 0.6)
	done.tween_callback(queue_free)

## Fades out early (a newer caption took this spot).
func dismiss() -> void:
	if not _leaving:
		_end = _t
