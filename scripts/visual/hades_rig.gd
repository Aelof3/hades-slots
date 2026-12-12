class_name HadesRig
extends Control
## Animated giant Hades built from rig parts baked by tools/bake_hades.gd.
## Works in source-pixel space (1536x1024) and is scaled by the Stage.
##
## Idle: breathing, robe and hair rippling (shader), hands drifting, eyes
##       pulsing and blinking, a slow aura.
## Reactions (react(result)): a distinct gesture per spin outcome:
##   full salvation (hands rise, gold blaze), Elysium pair (approving nod),
##   glimmer (curious tilt), Asphodel drift (indifferent shrug),
##   Tartarus lean / damnation (hands clench inward, crimson glare, lean in),
##   plus overlays for Wild assists (crown glint), refunds (palms sweep back
##   toward the intake) and rescues (palm light).
## Round win / round loss / run win: longer sequences that hold their pose
## until rest() is called at the next round.

const LH_RECT := Rect2(0, 360, 320, 190)
const RH_RECT := Rect2(1216, 360, 320, 190)
const HEAD_RECT := Rect2(630, 0, 280, 280)
const LH_PIVOT := Vector2(290, 478)
const RH_PIVOT := Vector2(1246, 478)
const LH_PALM := Vector2(110, 450)
const RH_PALM := Vector2(1426, 450)
const EYES := [Vector2(745, 181), Vector2(791, 181)]
const CROWN := Vector2(768, 70)

const GOLD := Color("#f4c95d")
const VIOLET := Color("#b79cf2")
const CRIMSON := Color("#ff3b2f")
const CYAN := Color("#7fe6ff")
const PALE := Color("#d9c8ff")

# Animated pose (tweened by reactions; idle motion is layered on top).
var lift := 0.0            # +raises both hands (radians at the cuff)
var spread := 0.0          # +moves hands outward, - inward (px)
var hand_drop := 0.0       # +moves hands down (px)
var head_off := Vector2.ZERO
var head_rot := 0.0
var body_off := Vector2.ZERO
var body_scale := 1.0
var tint := Color(0.92, 0.88, 1.0)
var eye_color := PALE
var eye_power := 0.5
var aura_color := VIOLET     # set to the resting aura (rest_aura) in _ready
var aura_power := 0.15
var crown_glint := 0.0
var palm_color := GOLD
var palm_power := 0.0
var shake := 0.0
var base_eye := 0.5        # resting eye strength (menu uses a dimmer value)
var mood := "idle"

var _t := 0.0
var _blink := 0.0
var _next_blink := 3.0
var _tween: Tween
var _body: TextureRect
var _lh: TextureRect
var _rh: TextureRect
var _head: TextureRect
var _fx: Control
var _aura: Control
var _parts: Array = []
var _wisps: Array = []      # ghostly aura tendrils rising behind the silhouette
var _wisp_clock := 0.0
var _kick := [0.0, 0.0]     # per-hand casting flick shown (left, right)
var _kick_goal := [0.0, 0.0]  # where each flick is heading (set by gesture, then fades)
var _hand_fire: Array = []  # ColorRects (left, right) running hand_aura.gdshader
var _body_fire: Array = []  # body + head fire for round won/lost (engulf)
var engulf := 0.0           # 0..1 strength of the full-body blaze
var engulf_color := Color("#3a7bff")
var engulf_eye := Color("#9fe8ff")
var _engulf_tween: Tween
const FIRE_PAD := Vector2(110, 300)   # flame room around/above each hand (rig px)
var _rng := RandomNumberGenerator.new()

const BODY_SHADER := """
shader_type canvas_item;
uniform float amp = 1.0;
// The modulate from vertex(): in fragment() COLOR may already include the
// texture on some GPUs (phones), which squared Hades dark.
varying vec4 v_mod;
void vertex() {
	v_mod = COLOR;
}
void fragment() {
	vec2 uv = UV;
	float robe = smoothstep(0.42, 1.0, uv.y);
	uv.x += sin(TIME * 1.3 + uv.y * 18.0) * 0.0022 * robe * amp;
	uv.y += sin(TIME * 1.05 + uv.x * 14.0) * 0.0012 * robe * amp;
	// Hair: flows outward with travelling waves, more towards the tips (further
	// from the head), so the painted hair ripples like it is underwater.
	float hair = (1.0 - smoothstep(0.14, 0.44, uv.y)) * smoothstep(0.02, 0.09, abs(uv.x - 0.5));
	float tip = clamp(length((uv - vec2(0.5, 0.17)) * vec2(1.0, 1.5)) * 3.2, 0.0, 1.0);
	float w1 = sin(TIME * 1.4 + uv.y * 26.0 - abs(uv.x - 0.5) * 40.0);
	float w2 = sin(TIME * 0.9 + uv.y * 11.0 + uv.x * 17.0);
	uv.x += (w1 * 0.0045 + w2 * 0.003) * hair * tip * amp;
	uv.y += sin(TIME * 1.1 + uv.x * 30.0) * 0.003 * hair * tip * amp;
	COLOR = texture(TEXTURE, uv) * v_mod;
}
"""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Drawn at ~0.6x: smooth, mipmapped sampling (mipmaps on in the parts'
	# .import files; art smoothed by tools/smooth_hades.sh) instead of the
	# project's nearest filter, which made him look pixelated.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	size = Vector2(1536, 1024)
	aura_color = rest_aura()
	if Abyss.slot_on(Persist.profile, "hades_glow"):
		aura_power = 0.55
	_rng.seed = 99
	_aura = Control.new()
	_aura.size = size
	_aura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aura.draw.connect(_draw_aura)
	add_child(_aura)
	_body = _part("res://assets/scene/hades_body.png", Rect2(Vector2.ZERO, size))
	_body.pivot_offset = Vector2(768, 1024)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BODY_SHADER
	mat.shader = sh
	_body.material = mat
	_lh = _part("res://assets/scene/hades_hand_l.png", LH_RECT)
	_lh.pivot_offset = LH_PIVOT - LH_RECT.position
	_rh = _part("res://assets/scene/hades_hand_r.png", RH_RECT)
	_rh.pivot_offset = RH_PIVOT - RH_RECT.position
	for hand_rect: TextureRect in [_lh, _rh]:
		var fire := ColorRect.new()
		fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var r := hand_rect.size
		fire.position = Vector2(-FIRE_PAD.x, -FIRE_PAD.y)
		fire.size = r + Vector2(FIRE_PAD.x * 2.0, FIRE_PAD.y + 50.0)
		var fm := ShaderMaterial.new()
		fm.shader = preload("res://shaders/hand_aura.gdshader")
		fm.set_shader_parameter("hand_tex", hand_rect.texture)
		fm.set_shader_parameter("inner_pos", Vector2(FIRE_PAD.x, FIRE_PAD.y) / fire.size)
		fm.set_shader_parameter("inner_size", r / fire.size)
		fire.material = fm
		hand_rect.add_child(fire)
		_hand_fire.append(fire)
	_build_hair_smoke()
	_head = _part("res://assets/scene/hades_head.png", HEAD_RECT)
	var crown_id := String((Persist.profile.get("cosmetics_on", {}) as Dictionary).get("crown", ""))
	var crown_path := "res://assets/scene/crowns/%s.png" % crown_id
	if crown_id != "" and ResourceLoader.exists(crown_path):
		var crown := TextureRect.new()
		crown.texture = UI.tex(crown_path)
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.size = HEAD_RECT.size
		crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_head.add_child(crown)

	# Full-body ghost-fire (hidden until engulf): fuelled by the body and head silhouettes.
	for spec: Array in [[_body, Vector2(160, 260), 0.16, 2.2], [_head, Vector2(120, 220), 0.32, 1.4]]:
		var part: TextureRect = spec[0]
		var pad: Vector2 = spec[1]
		var fire2 := ColorRect.new()
		fire2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fire2.position = -pad
		fire2.size = part.size + Vector2(pad.x * 2.0, pad.y + 40.0)
		var m2 := ShaderMaterial.new()
		m2.shader = preload("res://shaders/hand_aura.gdshader")
		m2.set_shader_parameter("hand_tex", part.texture)
		m2.set_shader_parameter("inner_pos", pad / fire2.size)
		m2.set_shader_parameter("inner_size", part.size / fire2.size)
		m2.set_shader_parameter("rise", float(spec[2]))
		m2.set_shader_parameter("halo_r", float(spec[3]))
		m2.set_shader_parameter("strength", 0.0)
		fire2.material = m2
		fire2.visible = false
		part.add_child(fire2)
		_body_fire.append(fire2)
	_head.pivot_offset = Vector2(138, 200)
	_fx = Control.new()
	_fx.size = size
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)

func _part(path: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UI.tex(path)
	t.position = r.position
	t.size = r.size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t

func _rm() -> bool:
	return bool(Persist.settings.get("reduced_motion", false))

func _flashes_ok() -> bool:
	return not bool(Persist.settings.get("reduced_flashes", false))

# ------------------------------------------------------------- update ---

func _process(delta: float) -> void:
	var rm := _rm()
	var sp := 0.4 if rm else 1.0
	_t += delta * sp
	(_body.material as ShaderMaterial).set_shader_parameter("amp", 0.35 if rm else 1.0)
	# Blink: eyes snap shut briefly every few seconds (not when dimmed by defeat).
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.14
		_next_blink = _rng.randf_range(3.5, 7.0)
	_blink = maxf(0.0, _blink - delta)
	shake = maxf(0.0, shake - delta * 2.5)
	crown_glint = maxf(0.0, crown_glint - delta * 0.9)
	var heavy := 0.55 if mood == "defeat" else 1.0
	var breathe := sin(_t * TAU / 4.6 * heavy)
	var jitter := Vector2.ZERO
	if shake > 0.0 and not rm:
		jitter = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * shake * 6.0
	# Body: breathing scale, slight sway.
	_body.scale = Vector2(1.0 + breathe * 0.003, 1.0 + breathe * 0.006) * body_scale
	_body.position = body_off + Vector2(sin(_t * 0.37) * 2.0, 0)
	_body.self_modulate = tint
	# Hands: drift out of phase; reactions drive lift/spread/drop.
	var lf := sin(_t * 0.9) * 0.025 + breathe * 0.01
	var rf := sin(_t * 0.9 + 1.7) * 0.025 + breathe * 0.01
	# The flick eases up to its goal (~0.1 s) instead of jumping there in one
	# frame, then follows the goal back down as it fades.
	var follow := 1.0 - exp(-delta * 22.0)
	for i in 2:
		_kick_goal[i] = maxf(0.0, float(_kick_goal[i]) - delta * 2.2)
		_kick[i] = lerpf(float(_kick[i]), float(_kick_goal[i]), follow)
	_lh.rotation = lift + lf + float(_kick[0]) * 0.22
	_rh.rotation = -lift - rf - float(_kick[1]) * 0.22
	_lh.position = LH_RECT.position + body_off + Vector2(-spread, hand_drop + breathe * 2.0) + jitter
	_rh.position = RH_RECT.position + body_off + Vector2(spread, hand_drop + breathe * 2.0) - jitter
	_lh.self_modulate = tint.lightened(0.05)
	_rh.self_modulate = tint.lightened(0.05)
	# Head: bob with breath, tilt.
	_head.position = HEAD_RECT.position + body_off + head_off + Vector2(sin(_t * 0.37) * 2.0, breathe * -1.5)
	_head.rotation = head_rot + sin(_t * 0.5) * 0.006
	_head.self_modulate = tint
	_update_particles(delta)
	_update_wisps(delta, sp)
	var hm := _hair_smoke.material as ShaderMaterial
	hm.set_shader_parameter("clock", _t)
	hm.set_shader_parameter("rim_color", aura_color.lerp(PALE, 0.3))
	for f: ColorRect in _body_fire:
		f.visible = engulf > 0.01
		if f.visible:
			var mm := f.material as ShaderMaterial
			mm.set_shader_parameter("strength", engulf * (1.0 if _flashes_ok() else 0.55))
			mm.set_shader_parameter("flame_color", engulf_color)
			mm.set_shader_parameter("core_color", engulf_color.lightened(0.6))
			mm.set_shader_parameter("clock", _t)
	_aura.queue_redraw()
	_fx.queue_redraw()

func _palm(left: bool) -> Vector2:
	var hand := _lh if left else _rh
	var rect := LH_RECT if left else RH_RECT
	var local := (LH_PALM if left else RH_PALM) - rect.position
	return hand.get_transform() * local

## A palm in the parent's (canvas) coordinates, for spells cast at the stage.
func palm_canvas(left: bool) -> Vector2:
	return get_transform() * _palm(left)

## A palm in global (viewport) coordinates.
func palm_global(left: bool) -> Vector2:
	return get_global_transform() * _palm(left)

## Engulfs Hades in ghost-fire (round won: blue; round lost: dark red) with
## blazing eyes. on = false lets it burn down.
func engulf_in(color: Color, eye: Color, on: bool = true) -> void:
	engulf_color = color
	engulf_eye = eye
	if _engulf_tween:
		_engulf_tween.kill()
	_engulf_tween = create_tween()
	_engulf_tween.tween_property(self, "engulf", 1.0 if on else 0.0, Prefs.anim_time(0.9 if on else 1.2)).set_trans(Tween.TRANS_SINE)

## Ghost-fire on a hand (0 left, 1 right): strength 0..1+, colour of the blaze.
func set_hand_fire(i: int, power: float, color: Color) -> void:
	if i >= _hand_fire.size():
		return
	var rect := _hand_fire[i] as ColorRect
	# Unlit hands skip the shader entirely (it samples ~34 times per pixel).
	rect.visible = power > 0.005
	if not rect.visible:
		return
	var m := rect.material as ShaderMaterial
	# Flames rise straight up on screen: screen-up in the rect's rotated space
	# (hand flicks, reactions and camera tilt all included).
	m.set_shader_parameter("up_px", Vector2(0, -1).rotated(-rect.get_global_transform().get_rotation()))
	m.set_shader_parameter("rect_size", rect.size)
	m.set_shader_parameter("strength", power * (0.6 if not _flashes_ok() else 1.0))
	m.set_shader_parameter("flame_color", color)
	m.set_shader_parameter("core_color", color.lightened(0.7))
	m.set_shader_parameter("clock", _t)

## A casting flick of one hand (or both) with a flash of colour in the palm.
func gesture(hand: int, color: Color, strength: float = 1.0) -> void:
	if hand <= 0:
		_kick_goal[0] = maxf(float(_kick_goal[0]), strength)
	if hand != 0:
		_kick_goal[1] = maxf(float(_kick_goal[1]), strength)
	palm_color = color
	palm_power = maxf(palm_power, 0.9 * strength * (1.0 if _flashes_ok() else 0.4))
	if _tween == null or not _tween.is_running():
		var tw := create_tween()
		tw.tween_property(self, "palm_power", 0.0, 0.9).set_delay(0.25)

## Ghostly aura: wisps spawn along an arc around the shoulders, crown and
## head, rise, curl and fade. Their colour follows the aura colour.
func _update_wisps(delta: float, sp: float) -> void:
	var rate := (12.0 if _rm() else 30.0) * (0.6 + aura_power)
	_wisp_clock += delta * rate
	while _wisp_clock >= 1.0 and _wisps.size() < 90:
		_wisp_clock -= 1.0
		var spot := _rng.randi_range(0, 9)
		var p: Vector2
		if spot < 7:
			# Shoulders and arms: an arc around the upper body.
			var ang := _rng.randf_range(PI * 1.08, PI * 1.92)
			p = Vector2(768, 560) + Vector2(cos(ang) * 600, sin(ang) * 330)
		else:
			# Around the head and crown.
			var ang2 := _rng.randf_range(PI * 1.1, PI * 1.9)
			p = Vector2(768, 190) + Vector2(cos(ang2) * 170, sin(ang2) * 170)
		_wisps.append({"p": p + body_off, "v": Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-70, -38)),
			"age": 0.0, "life": _rng.randf_range(1.8, 3.2), "w": _rng.randf_range(10, 22), "ph": _rng.randf() * TAU})
	var keep: Array = []
	for w: Dictionary in _wisps:
		w["age"] = float(w["age"]) + delta * sp
		w["p"] = (w["p"] as Vector2) + (w["v"] as Vector2) * delta * sp
		if float(w["age"]) < float(w["life"]):
			keep.append(w)
	_wisps = keep

func _eye_pos(i: int) -> Vector2:
	var local: Vector2 = EYES[i] - HEAD_RECT.position
	return _head.get_transform() * local

# -------------------------------------------------------------- drawing ---

func _draw_aura() -> void:
	var c := Vector2(768, 430) + body_off
	var breathe := 0.5 + 0.5 * sin(_t * TAU / 4.6)
	var a := aura_power * (0.75 + 0.25 * breathe)
	SoulArt.glow(_aura, c, 680, Color(aura_color, 0.32 * a))
	SoulArt.glow(_aura, c + Vector2(0, -150), 420, Color(aura_color, 0.38 * a))
	SoulArt.glow(_aura, Vector2(768, 170) + body_off + head_off, 230, Color(aura_color, 0.3 * a))
	# Wisps: a curling tongue of ghost-light, brightest at the base.
	var wc := aura_color.lerp(PALE, 0.45)
	var strength := clampf(0.45 + aura_power, 0.45, 1.6)
	for w: Dictionary in _wisps:
		var f := float(w["age"]) / float(w["life"])
		var env := sin(PI * f)
		var base: Vector2 = w["p"]
		var ph := float(w["ph"])
		for k in 6:
			var kk := float(k)
			var off := Vector2(sin(ph + _t * 2.2 + kk * 0.8) * (4.0 + kk * 4.0), -kk * 16.0)
			var r := float(w["w"]) * (1.0 - kk * 0.13)
			SoulArt.glow(_aura, base + off, r * 2.2, Color(wc, 0.17 * env * strength * (1.0 - kk * 0.12)))

## Ghost hair: black wisps billowing from the painted hair's edges
## (shaders/hair_smoke.gdshader), drawn behind the body so they follow its
## breathing and sway. Covers only the hair region of the body texture.
const HAIR_REGION := Rect2(330, 0, 876, 470)   # body-texture pixels
var _hair_smoke: ColorRect

func _build_hair_smoke() -> void:
	var tex_size := Vector2(1536, 1024)
	_hair_smoke = ColorRect.new()
	_hair_smoke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hair_smoke.show_behind_parent = true
	_hair_smoke.position = HAIR_REGION.position
	_hair_smoke.size = HAIR_REGION.size
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/hair_smoke.gdshader")
	m.set_shader_parameter("body_tex", _body.texture)
	m.set_shader_parameter("region", Vector4(HAIR_REGION.position.x / tex_size.x, HAIR_REGION.position.y / tex_size.y,
		HAIR_REGION.size.x / tex_size.x, HAIR_REGION.size.y / tex_size.y))
	_hair_smoke.material = m
	_body.add_child(_hair_smoke)

func _draw_fx() -> void:
	var gold := (Persist.profile.get("unlocked", []) as Array).has("cosmetic_gold_crown") and bool(Persist.settings.get("cosmetic_gold_crown", true))
	var ec := eye_color
	if gold and mood == "idle":
		ec = GOLD
	if engulf > 0.01:
		ec = ec.lerp(engulf_eye, engulf)
	var p := maxf(eye_power, 3.0 * engulf) * (0.0 if _blink > 0.0 and engulf < 0.5 else 1.0)
	p *= 0.85 + 0.15 * sin(_t * 2.3)
	if engulf > 0.01:
		# Eyes pierce the blaze: a dark socket carved into the fire, then a
		# white-hot core, a wide halo and horizontal flare streaks.
		var en := engulf
		for i2 in 2:
			var e2 := _eye_pos(i2)
			SoulArt.glow(_fx, e2, 70.0, Color(0.02, 0.0, 0.03, 0.75 * en))
			SoulArt.glow(_fx, e2, 34.0, Color(0.0, 0.0, 0.0, 0.85 * en))
		var flick := 0.85 + 0.15 * sin(_t * 17.0)
		for i3 in 2:
			var e3 := _eye_pos(i3)
			SoulArt.glow(_fx, e3, 120.0 * en, Color(engulf_eye, 0.35 * en * flick))
			SoulArt.glow(_fx, e3, 40.0 * en, Color(engulf_eye.lightened(0.3), 0.9 * en))
			_fx.draw_line(e3 - Vector2(90, 0) * en, e3 + Vector2(90, 0) * en, Color(engulf_eye.lightened(0.4), 0.55 * en * flick), 4.0, true)
			_fx.draw_line(e3 - Vector2(46, 0) * en, e3 + Vector2(46, 0) * en, Color(1, 1, 1, 0.8 * en), 2.0, true)
			_fx.draw_rect(Rect2(e3 - Vector2(9, 3.5), Vector2(18, 7)), Color(1, 1, 1, 0.95 * en))
	for i in 2:
		var e := _eye_pos(i)
		SoulArt.glow(_fx, e, 24.0 + 26.0 * p, Color(ec, clampf(0.28 * p, 0.0, 0.9)))
		SoulArt.glow(_fx, e, 9.0 + 4.0 * p, Color(ec.lightened(0.3), clampf(0.55 * p, 0.0, 1.0)))
		if p > 0.05:
			_fx.draw_rect(Rect2(e - Vector2(7, 2.5), Vector2(14, 5)), Color(ec.lightened(0.5), clampf(0.4 + 0.4 * p, 0, 1)))
	var crown_on := Abyss.slot_on(Persist.profile, "crown")
	if crown_glint > 0.0 or gold or crown_on:
		var cp: Vector2 = _head.get_transform() * (CROWN - HEAD_RECT.position)
		var g := crown_glint + (0.2 if gold else 0.0)
		var cc := GOLD if gold else Color("#c58cff")
		if crown_on:
			# Ambient light complements the equipped crown overlay.
			cc = Abyss.slot_color(Persist.profile, "crown", cc)
			g += 0.55 + 0.12 * sin(_t * 2.1)
			SoulArt.glow(_fx, cp + Vector2(0, -6), 34, Color(cc.lightened(0.25), 0.45))
		SoulArt.glow(_fx, cp, 60 + 60 * crown_glint, Color(cc, 0.35 * g))
	if palm_power > 0.01:
		for left in [true, false]:
			var pp := _palm(left)
			SoulArt.glow(_fx, pp, 70 + 30 * palm_power, Color(palm_color, 0.25 * palm_power))
			SoulArt.glow(_fx, pp, 26, Color(palm_color.lightened(0.4), 0.45 * palm_power))
	# A few wisps drift in front of the body: ghost-light wrapping the silhouette.
	var wc := aura_color.lerp(PALE, 0.55)
	for wi in range(0, _wisps.size(), 3):
		var w: Dictionary = _wisps[wi]
		var f := float(w["age"]) / float(w["life"])
		var env := sin(PI * f)
		for k in 4:
			var kk := float(k)
			var off := Vector2(sin(float(w["ph"]) + _t * 2.2 + kk * 0.8) * (4.0 + kk * 4.0), -kk * 16.0)
			SoulArt.glow(_fx, (w["p"] as Vector2) + off, float(w["w"]) * (1.4 - kk * 0.2), Color(wc, 0.09 * env * (1.0 - kk * 0.2)))
	for q: Dictionary in _parts:
		var life := float(q["life"])
		var a := clampf(life / float(q["max"]), 0.0, 1.0)
		SoulArt.glow(_fx, q["p"], float(q["s"]) * 3.0, Color(q["c"], 0.35 * a))
		_fx.draw_rect(Rect2(q["p"], Vector2(4, 4)), Color(q["c"], 0.9 * a))

func _emit(from: Vector2, n: int, c: Color, vel: Vector2, spread_v: float, life: float) -> void:
	if _rm():
		n = mini(n, 4)
	for i in n:
		_parts.append({"p": from + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-12, 12)),
			"v": vel + Vector2(_rng.randf_range(-spread_v, spread_v), _rng.randf_range(-spread_v, spread_v)),
			"c": c, "life": life * _rng.randf_range(0.6, 1.0), "max": life, "s": _rng.randf_range(3, 7)})

func _update_particles(delta: float) -> void:
	var keep: Array = []
	for q: Dictionary in _parts:
		q["life"] = float(q["life"]) - delta
		q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
		q["v"] = (q["v"] as Vector2) * (1.0 - delta * 0.6)
		if float(q["life"]) > 0.0:
			keep.append(q)
	_parts = keep

# ---------------------------------------------------------- animation ---

func _new_tween() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _tween

func _to(tw: Tween, props: Dictionary, dur: float, parallel_first: bool = false) -> void:
	var first := true
	for k: String in props:
		if first and not parallel_first:
			tw.tween_property(self, k, props[k], dur)
		else:
			tw.parallel().tween_property(self, k, props[k], dur)
		first = false

func _rest_props() -> Dictionary:
	return {"lift": 0.0, "spread": 0.0, "hand_drop": 0.0, "head_off": Vector2.ZERO, "head_rot": 0.0,
		"body_off": Vector2.ZERO, "body_scale": 1.0, "tint": Color(0.92, 0.88, 1.0), "eye_color": PALE,
		"eye_power": base_eye, "aura_color": rest_aura(), "aura_power": 0.15 if not Abyss.slot_on(Persist.profile, "hades_glow") else 0.55, "palm_power": 0.0}

## Resting aura: violet, or the Abyss cosmetic equipped for Hades' aura.
func rest_aura() -> Color:
	return Abyss.slot_color(Persist.profile, "hades_glow", VIOLET)

## Resting hand fire: the aura, or the Abyss hand fire cosmetic.
func rest_hand() -> Color:
	return Abyss.slot_color(Persist.profile, "hand_glow", aura_color)

## Return to idle (called at the start of each round and after reactions).
func rest(dur: float = 1.2) -> void:
	mood = "idle"
	if engulf > 0.0:
		engulf_in(engulf_color, engulf_eye, false)
	var tw := _new_tween()
	_to(tw, _rest_props(), Prefs.anim_time(dur))

func _settle(tw: Tween, hold: float, back: float) -> void:
	tw.tween_interval(Prefs.anim_time(hold))
	var props := _rest_props()
	var first := true
	for k: String in props:
		if first:
			tw.tween_property(self, k, props[k], Prefs.anim_time(back))
		else:
			tw.parallel().tween_property(self, k, props[k], Prefs.anim_time(back))
		first = false

func pulse(strength: float = 1.0) -> void:
	eye_power = maxf(eye_power, base_eye + strength * (1.0 if _flashes_ok() else 0.3))

## Reaction to a resolved spin.
func react(result: Dictionary) -> void:
	if mood == "victory" or mood == "defeat":
		return
	var ev: Dictionary = result.get("ev", {})
	var e_pct := int(ev.get("e_pct", 0))
	var e := int(ev.get("e", 0))
	var t := int(ev.get("t", 0))
	var saved := int(result.get("saved", 0))
	var big := saved >= 5
	var flash := 1.0 if _flashes_ok() else 0.4
	var T := func(s: float) -> float: return Prefs.anim_time(s)
	var tw := _new_tween()
	if e_pct >= 100:
		# Full salvation: hands rise in benediction, gold blaze, motes from the palms.
		mood = "salvation"
		_to(tw, {"lift": 0.18, "head_off": Vector2(0, 6)}, T.call(0.25))
		_to(tw, {"lift": 0.36 if big else 0.3, "spread": 18.0, "head_off": Vector2(0, -14), "body_scale": 1.015,
			"eye_color": GOLD, "eye_power": 1.8 * flash, "aura_color": GOLD, "aura_power": 1.0 * flash,
			"palm_color": GOLD, "palm_power": 1.0 * flash, "tint": Color(1.0, 0.95, 0.95)}, T.call(0.45))
		tw.tween_callback(func() -> void:
			_emit(_palm(true), 26 if big else 14, GOLD, Vector2(0, -90), 70, 1.8)
			_emit(_palm(false), 26 if big else 14, GOLD, Vector2(0, -90), 70, 1.8))
		_settle(tw, 1.0, 1.4)
	elif e >= 2:
		# Elysium pair: an approving nod and warm eyes.
		mood = "pair"
		_to(tw, {"head_off": Vector2(0, 10), "lift": 0.08, "eye_color": GOLD, "eye_power": 1.1 * flash,
			"aura_color": GOLD, "aura_power": 0.5 * flash, "palm_color": GOLD, "palm_power": 0.5 * flash}, T.call(0.3))
		_to(tw, {"head_off": Vector2(0, -6)}, T.call(0.3))
		tw.tween_callback(func() -> void: _emit(_palm(true), 6, GOLD, Vector2(0, -70), 50, 1.2))
		_settle(tw, 0.5, 1.0)
	elif e == 1:
		# Glimmer: a curious tilt of the head.
		mood = "glimmer"
		_to(tw, {"head_rot": 0.05, "head_off": Vector2(4, 2), "eye_color": GOLD.lerp(PALE, 0.5), "eye_power": 0.9 * flash,
			"lift": 0.04}, T.call(0.4))
		_settle(tw, 0.5, 0.9)
	elif t > int(ev.get("a", 0)) or String(ev.get("rest", "")) == "tartarus":
		# Damnation: hands clench inward, he leans in, crimson glare and embers.
		mood = "damnation"
		var full := t >= 3
		_to(tw, {"lift": 0.08, "spread": 14.0, "eye_power": 0.2}, T.call(0.18))
		_to(tw, {"lift": -0.2 if full else -0.12, "spread": -34.0 if full else -20.0, "hand_drop": 12.0,
			"head_off": Vector2(0, 14), "body_off": Vector2(0, 8), "eye_color": CRIMSON, "eye_power": 2.0 * flash,
			"aura_color": CRIMSON, "aura_power": (1.0 if full else 0.6) * flash, "palm_color": CRIMSON,
			"palm_power": 0.7 * flash, "tint": Color(1.0, 0.78, 0.8)}, T.call(0.3))
		tw.tween_callback(func() -> void:
			shake = 1.0 if full else 0.5
			_emit(_palm(true), 12, CRIMSON, Vector2(20, 60), 60, 1.4)
			_emit(_palm(false), 12, CRIMSON, Vector2(-20, 60), 60, 1.4))
		_settle(tw, 0.8, 1.3)
	else:
		# Asphodel drift: an indifferent shrug; hands lower and open.
		mood = "drift"
		_to(tw, {"lift": -0.09, "spread": 14.0, "hand_drop": 8.0, "head_rot": -0.035, "head_off": Vector2(-3, 4),
			"eye_color": VIOLET, "eye_power": 0.75, "aura_color": rest_aura(), "aura_power": 0.35}, T.call(0.55))
		tw.tween_callback(func() -> void: _emit(_palm(true), 6, VIOLET, Vector2(-10, 30), 30, 1.6))
		_settle(tw, 0.7, 1.2)
	# Overlays on top of the main gesture.
	if bool(ev.get("wild_used", false)):
		crown_glint = 1.0 * flash
	if int(result.get("refunded", 0)) > 0:
		palm_color = CYAN
		palm_power = maxf(palm_power, 0.8 * flash)
		_emit(_palm(true), 10, CYAN, Vector2(-120, 0), 40, 1.2)
	if int(result.get("rescued_t", 0)) + int(result.get("rescued_a", 0)) > 0:
		_emit(_palm(false), 10, Color("#8be38b"), Vector2(0, -60), 50, 1.4)
	if bool(result.get("forced", false)):
		eye_power = 2.2 * flash

## Round won: both hands rise in triumph, Elysian light blazes, then he
## lowers his hands slightly and the glow lingers.
func round_won() -> void:
	mood = "victory"
	var flash := 1.0 if _flashes_ok() else 0.4
	var tw := _new_tween()
	_to(tw, {"lift": 0.1, "head_off": Vector2(0, 8), "eye_power": 0.4}, Prefs.anim_time(0.35))
	_to(tw, {"lift": 0.5, "spread": 26.0, "head_off": Vector2(0, -20), "body_scale": 1.03, "body_off": Vector2(0, -6),
		"eye_color": GOLD, "eye_power": 2.2 * flash, "aura_color": GOLD, "aura_power": 1.4 * flash,
		"palm_color": GOLD, "palm_power": 1.2 * flash, "tint": Color(1.05, 1.0, 0.95)}, Prefs.anim_time(0.8))
	tw.tween_callback(func() -> void:
		for i in 3:
			_emit(_palm(true), 16, GOLD, Vector2(30, -120), 90, 2.4)
			_emit(_palm(false), 16, GOLD, Vector2(-30, -120), 90, 2.4))
	tw.tween_interval(Prefs.anim_time(1.2))
	_to(tw, {"lift": 0.16, "spread": 8.0, "head_off": Vector2(0, -6), "body_scale": 1.01, "body_off": Vector2.ZERO,
		"eye_power": 1.1, "aura_power": 0.6, "palm_power": 0.35}, Prefs.anim_time(1.4))

## Run won: the round-win blaze, then the hands slowly close inward.
func run_won() -> void:
	round_won()
	_tween.tween_interval(Prefs.anim_time(0.4))
	_to(_tween, {"spread": -30.0, "lift": 0.05, "palm_power": 1.0, "aura_power": 1.0}, Prefs.anim_time(1.6))
	_tween.tween_callback(func() -> void:
		_emit(Vector2(768, 300), 40, GOLD, Vector2(0, -60), 160, 3.0))

## Round lost: a crimson flare, then the eyes dim, hands fall limp, the head
## bows and the figure sinks into shadow. Held until rest().
func round_lost() -> void:
	mood = "defeat"
	var flash := 1.0 if _flashes_ok() else 0.4
	var tw := _new_tween()
	_to(tw, {"eye_color": CRIMSON, "eye_power": 2.0 * flash, "aura_color": CRIMSON, "aura_power": 0.9 * flash,
		"lift": 0.06, "head_off": Vector2(0, -6)}, Prefs.anim_time(0.3))
	tw.tween_callback(func() -> void: shake = 0.6)
	tw.tween_interval(Prefs.anim_time(0.35))
	_to(tw, {"lift": -0.34, "hand_drop": 34.0, "spread": -10.0, "head_off": Vector2(0, 26), "head_rot": 0.02,
		"body_off": Vector2(0, 16), "body_scale": 0.985, "eye_power": 0.12, "aura_power": 0.25,
		"tint": Color(0.55, 0.5, 0.65), "palm_power": 0.0}, Prefs.anim_time(2.2))
	tw.tween_callback(func() -> void:
		_emit(_eye_pos(0), 6, CRIMSON, Vector2(0, 40), 20, 2.0)
		_emit(_eye_pos(1), 6, CRIMSON, Vector2(0, 40), 20, 2.0))
