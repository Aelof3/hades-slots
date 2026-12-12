class_name Stage
extends Control
## The composed scene on a fixed 1280x720 design canvas, centred in the
## viewport (wider/taller windows reveal more background, nothing clips).
## Layers: background, giant Hades, soul torrent, iron pipe and chutes, the
## reels behind the expandable cabinet (MachineFrame: 3-10 wheels, 1-5 rows),
## payline traces, three portals.

const DESIGN := Vector2(1280, 720)
const MACHINE_SCALE := 0.40
const MACHINE_POS := Vector2(389.2, 159.0)
## Where the cabinet may grow (between the left panels and the portals).
const MACHINE_AREA := Rect2(268, 96, 726, 560)
const HADES_POS := Vector2(179.0, 20.0)
const HADES_SCALE := 0.60

var canvas: Control
var bg: TextureRect
var hades: HadesRig
var stream: SoulStream
var iron: Ironworks
var machine: MachineFrame
var reel_layer: Control
var lines: LineOverlay
var reels: Array[ReelView] = []
var layout_key := ""
var portals: Dictionary = {}
var flow: SoulFlow
var _shake := 0.0
var impact: ImpactFX
var _impact_time := 0.0
var flash_rect: ColorRect
var spells: SpellFX
var hand_fx: HandFlames
var _tension_tween: Tween
var world: Node2D
# Camera: smoothed towards a target, plus a spring for impact kicks.
var _cam := {"focus": DESIGN * 0.5, "zoom": 1.0, "tilt": 0.0, "skew": 0.0}
var _cam_target := {"focus": DESIGN * 0.5, "zoom": 1.0, "tilt": 0.0, "skew": 0.0}
var _cam_rate := 6.0
var _kick := Vector2.ZERO        # x = zoom, y = tilt (degrees)
var _look := Vector2.ZERO        # mouse-look offset (design px), smoothed
var fore: ForegroundMotes
var _kick_vel := Vector2.ZERO
## Cinematics (the sizzle reel) can lock Hades in place so camera close-ups
## on his face land; in play he recedes with depth as the camera zooms.
var hades_parallax := true

var _backdrop := Scenery.DEFAULT

## Cross-fades to another background (no-op when it is already showing).
## Previews pin a backdrop so screen refreshes do not swap it back.
var backdrop_pin := ""

func set_backdrop(path: String, fade: float = 0.8) -> void:
	if backdrop_pin != "":
		path = backdrop_pin
	if path == _backdrop or not ResourceLoader.exists(path):
		return
	_backdrop = path
	_backdrop_fx(fade)
	if fade <= 0.0 or not is_inside_tree():
		bg.texture = UI.tex(path)
		return
	var tw := create_tween()
	tw.tween_property(bg, "self_modulate", Color(0, 0, 0), fade * 0.5)
	tw.tween_callback(func() -> void: bg.texture = UI.tex(path))
	tw.tween_property(bg, "self_modulate", Color.WHITE, fade * 0.5)

var _bg_fx: CutsceneFX = null

## Swaps the backdrop's animated atmosphere (Scenery.FX): a light CutsceneFX
## layer inside the background, so it shares its parallax and sits behind Hades.
func _backdrop_fx(fade: float) -> void:
	if _bg_fx != null and is_instance_valid(_bg_fx):
		_bg_fx.vanish(maxf(0.2, fade * 0.5))
	_bg_fx = null
	var kinds := Scenery.fx_for(_backdrop)
	if kinds.is_empty() or bg == null:
		return
	_bg_fx = CutsceneFX.new()
	_bg_fx.density = 0.45
	bg.add_child(_bg_fx)
	_bg_fx.setup(kinds, hash(_backdrop), null)
	_bg_fx.modulate.a = 0.0
	create_tween().tween_property(_bg_fx, "modulate:a", 0.6, maxf(0.3, fade))

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg = TextureRect.new()
	bg.texture = UI.tex(_backdrop)
	Touch.full_bleed(bg)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_backdrop_fx(0.0)
	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.size = DESIGN
	add_child(canvas)
	resized.connect(_recenter)
	_recenter()

	# The world: every scene layer lives in a Node2D the camera can zoom, tilt
	# and skew. The HUD (added by screens to `canvas`), the hand fire and the
	# flash stay in screen space above it.
	world = Node2D.new()
	canvas.add_child(world)

	hades = HadesRig.new()
	hades.position = HADES_POS
	hades.scale = Vector2(HADES_SCALE, HADES_SCALE)
	world.add_child(hades)

	iron = Ironworks.new()
	iron.size = DESIGN
	iron.mouth = Vector2(285, 400)
	iron.intake_end = MACHINE_POS + Vector2(170, 977) * MACHINE_SCALE
	iron.chute_start = MACHINE_POS + Vector2(1100, 977) * MACHINE_SCALE
	world.add_child(iron)
	# The torrent draws above the iron so souls visibly pour INTO the throat.
	stream = SoulStream.new()
	stream.size = DESIGN
	stream.mouth = iron.mouth
	stream.mouth_r = iron.mouth_r - 12
	world.add_child(stream)

	reel_layer = Control.new()
	reel_layer.size = DESIGN
	reel_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.add_child(reel_layer)
	machine = MachineFrame.new()
	world.add_child(machine)
	lines = LineOverlay.new()
	lines.size = DESIGN
	world.add_child(lines)
	layout(3, 1)

	var ys := [78, 274, 470] if Touch.enabled else [56, 252, 448]
	var dests := ["elysium", "asphodel", "tartarus"]
	for i in 3:
		var p := Portal.new()
		p.position = Vector2(1004, ys[i])
		p.size = Vector2(268, 190)
		world.add_child(p)
		p.setup(dests[i])
		portals[dests[i]] = p
		iron.chute_ends[i] = Vector2(1004, ys[i] + 120)
	flow = SoulFlow.new()
	flow.iron = iron
	flow.destinations = {"elysium": Vector2(1180, 160), "asphodel": Vector2(1205, 390), "tartarus": Vector2(1175, 617)}
	flow.size = DESIGN
	world.add_child(flow)
	# Glass bands, sheen and collars drawn over the souls inside the chutes.
	var front := Control.new()
	front.size = DESIGN
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.draw.connect(func() -> void: iron.draw_front(front))
	front.set_process(true)
	world.add_child(front)
	iron.draw.connect(front.queue_redraw)
	spells = SpellFX.new()
	spells.size = DESIGN
	world.add_child(spells)
	impact = ImpactFX.new()
	impact.size = DESIGN
	world.add_child(impact)
	spells.landed.connect(func(at: Vector2, c: Color) -> void: impact.burst(at, c, 0.7))
	fore = ForegroundMotes.new()
	fore.size = DESIGN
	canvas.add_child(fore)
	hand_fx = HandFlames.new()
	hand_fx.size = DESIGN
	hand_fx.rig = hades
	canvas.add_child(hand_fx)
	flash_rect = ColorRect.new()
	flash_rect.size = DESIGN
	flash_rect.color = Color(1, 1, 1, 0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(flash_rect)
	canvas.pivot_offset = DESIGN * 0.5
	flow.arrived.connect(func(route: String) -> void:
		if portals.has(route):
			(portals[route] as Portal).flash()
			(portals[route] as Portal).release()
			impact.burst((portals[route] as Portal).position + Vector2(125, 110), SoulFlow.COLORS.get(route, UI.VIOLET), 0.8))
	flow.soul_arrived.connect(func(route: String, value: int) -> void:
		if portals.has(route):
			(portals[route] as Portal).pulse = 0.45
			(portals[route] as Portal).feed(value))

func _recenter() -> void:
	if canvas == null:
		return
	canvas.position = ((size - DESIGN) * 0.5).floor()

## Wider than 16:9 windows have room beside the design canvas; callers can
## anchor UI to canvas coordinates via this helper.
func design_to_global(p: Vector2) -> Vector2:
	return canvas.position + p

## Builds the cabinet and reels for n wheels with r visible rows.
func layout(n: int, r: int) -> void:
	var key := "%d:%d" % [n, r]
	if key == layout_key:
		return
	layout_key = key
	machine.configure(n, r, MACHINE_AREA)
	var keep: Array[ReelView] = reels.duplicate()
	reels.clear()
	for i in n:
		var reel: ReelView
		if i < keep.size():
			reel = keep[i]
		else:
			reel = ReelView.new()
			reel.wheel_index = i
			reel_layer.add_child(reel)
		var w := machine.window_rect(i)
		reel.position = w.position
		reel.size = w.size
		reel.rows = r
		reel.step_px = machine.tile_step()
		reel.tooltip_text = UI.tap("Wheel %d - click to hold, right-click to inspect" % (i + 1))
		reel.queue_redraw()
		reels.append(reel)
	for i in range(n, keep.size()):
		keep[i].queue_free()
	lines.reels = Array(reels)
	iron.intake_end = machine.intake_point()
	iron.chute_start = machine.chute_point()
	iron.queue_redraw()

func set_wheels(wheels: Array, rows: int = -1) -> void:
	layout(wheels.size(), rows if rows > 0 else (reels[0].rows if not reels.is_empty() else 1))
	for i in mini(reels.size(), wheels.size()):
		reels[i].set_tiles(wheels[i])

## Hades casts a spell at a canvas point. hand: -1 both, 0 left, 1 right,
## 2 = whichever hand is nearer the target.
func cast(kind: String, target: Vector2, color: Color, hand: int = 2, duration: float = 0.45) -> void:
	if hand == 2:
		hand = 0 if target.x < DESIGN.x * 0.5 else 1
	hades.gesture(hand, color)
	hand_fx.flare(hand, color, 1.0, duration)
	Sfx.play("spell_" + kind, randf_range(0.93, 1.07))
	var hands: Array = [true, false] if hand < 0 else [hand == 0]
	for left: bool in hands:
		spells.cast(kind, hand_fx.crest(left), target, color, duration)

## Keeps the hand fire above HUD panels added after the stage was built.
func raise_hand_fx() -> void:
	canvas.move_child(hand_fx, canvas.get_child_count() - 1)

func lever_point() -> Vector2:
	return machine.knob_point()

func machine_center() -> Vector2:
	return machine.position + machine.size * Vector2(0.5, 0.62)

func pulse_eyes(strength: float = 1.0) -> void:
	hades.pulse(strength)

## Resting eye brightness (the menu shows a dimmer, dormant Hades).
func set_eye_glow(v: float) -> void:
	hades.base_eye = v
	hades.eye_power = v

func shake(amount: float) -> void:
	if bool(Persist.settings.get("screen_shake", true)) and not bool(Persist.settings.get("reduced_motion", false)):
		_shake = maxf(_shake, amount)

## The lever is pulled: eyes flare, the intake glows.
func charge(_spin_no: int) -> void:
	machine.pull()
	pulse_eyes(1.4)
	Sfx.play("charge")
	impact.burst(iron.mouth, UI.CYAN, 0.9)
	impact.arc(Vector2(365, 220), iron.intake_end, UI.VIOLET)

## A reel clunks into place: burst and shake in the colour of what landed.
func reel_impact(index: int, color: Color = UI.VIOLET, hot: bool = false) -> void:
	if index < 0 or index >= reels.size():
		return
	var r := reels[index]
	var point := r.position + r.size * 0.5
	var k := minf(index, 4)
	impact.burst(point, color, (0.75 + k * 0.15) * (1.5 if hot else 1.0))
	shake((1.4 + k * 0.5) * (1.4 if hot else 1.0))
	pulse_eyes(0.8 + k * 0.15)
	if hot:
		impact.ring_at(point, color, 70.0)

## Anticipation: the hall darkens, Hades leans in with blazing eyes while a
## riser builds. Turned off when the teased reel stops.
func tension(on: bool) -> void:
	if _tension_tween:
		_tension_tween.kill()
	_tension_tween = create_tween().set_parallel(true)
	var dark := Color(0.42, 0.38, 0.5) if on else Color.WHITE
	_tension_tween.tween_property(bg, "modulate", dark, 0.35 if on else 0.25)
	_tension_tween.tween_property(hades, "modulate", Color(0.6, 0.55, 0.7) if on else Color.WHITE, 0.35 if on else 0.25)
	for k: String in portals:
		_tension_tween.tween_property(portals[k], "modulate", dark if on else Color.WHITE, 0.35 if on else 0.25)
	if on:
		hades.eye_power = 2.2
		hades.pulse(1.6)
		Sfx.play("riser")
	else:
		hades.eye_power = hades.base_eye

## Full-canvas flash (additive-looking white/colour veil).
func flash(color: Color, strength: float) -> void:
	if bool(Prefs.s("reduced_flashes")):
		strength *= 0.25
	flash_rect.color = Color(color, clampf(strength, 0.0, 0.85))
	var t := create_tween()
	t.tween_property(flash_rect, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

## Zoom punch: a springy camera kick.
func punch(amount: float) -> void:
	cam_kick(amount)

# ---------------------------------------------------------------- camera ---

func _camera_on() -> bool:
	return not bool(Persist.settings.get("reduced_motion", false))

## Eases the camera to look at `focus` (design coords) with a zoom, a dutch
## tilt (degrees) and a skew, arriving in about `time` seconds.
func cam_to(focus: Vector2, zoom: float, tilt_deg: float = 0.0, skew: float = 0.0, time: float = 0.5) -> void:
	if not _camera_on():
		return
	_cam_target = {"focus": focus, "zoom": zoom, "tilt": tilt_deg, "skew": skew}
	_cam_rate = 3.0 / maxf(0.05, Prefs.anim_time(time))

func cam_reset(time: float = 0.45) -> void:
	_cam_target = {"focus": DESIGN * 0.5, "zoom": 1.0, "tilt": 0.0, "skew": 0.0}
	_cam_rate = 3.0 / maxf(0.05, Prefs.anim_time(time))
	if not _camera_on():
		_cam = _cam_target.duplicate()

## Impact kick: the view jolts in (zoom) and twists (tilt), then springs back.
func cam_kick(zoom: float, tilt_deg: float = 0.0) -> void:
	if not _camera_on():
		return
	_kick_vel += Vector2(zoom, tilt_deg) * 26.0

func cam_neutral() -> bool:
	return absf(float(_cam["zoom"]) - 1.0) < 0.004 and absf(float(_cam["tilt"])) < 0.05 and _kick.length() < 0.004

func _update_camera(delta: float) -> void:
	var f := 1.0 - exp(-_cam_rate * delta)
	_cam["focus"] = (_cam["focus"] as Vector2).lerp(_cam_target["focus"], f)
	for k in ["zoom", "tilt", "skew"]:
		_cam[k] = lerpf(float(_cam[k]), float(_cam_target[k]), f)
	# Spring for kicks (stiff, slightly underdamped).
	var acc := -_kick * 170.0 - _kick_vel * 13.0
	_kick_vel += acc * delta
	_kick += _kick_vel * delta
	# Idle breathing: a slow, tiny sway so the scene is never dead still.
	var breathe_z := 0.0
	var breathe_t := 0.0
	if _camera_on():
		breathe_z = 0.006 + 0.006 * sin(_impact_time * 0.37)
		breathe_t = 0.35 * sin(_impact_time * 0.23) + 0.15 * sin(_impact_time * 0.61)
	var z := float(_cam["zoom"]) + _kick.x + breathe_z
	var tilt := deg_to_rad(float(_cam["tilt"]) + _kick.y + breathe_t)
	var sk := float(_cam["skew"])
	var focus: Vector2 = _cam["focus"]
	var c := DESIGN * 0.5
	# Mouse-look: the view leans gently towards the pointer.
	if _camera_on():
		var m := canvas.get_local_mouse_position()
		var want := ((m - c) / c).clamp(Vector2(-1, -1), Vector2(1, 1)) * Vector2(16.0, 9.0)
		_look = _look.lerp(want, 1.0 - exp(-2.5 * delta))
	else:
		_look = Vector2.ZERO
	focus += _look
	# The focus drifts towards the screen centre as the zoom grows.
	var pull := clampf((z - 1.0) * 4.0, 0.0, 1.0)
	var on_screen := focus.lerp(c, pull)
	world.rotation = tilt
	world.scale = Vector2(z, z)
	world.skew = sk
	var basis := Transform2D(tilt, Vector2(z, z), sk, Vector2.ZERO)
	world.position = on_screen - basis * focus
	# Parallax layers: background and Hades sit deeper (move less), portals a
	# little nearer, foreground motes nearest (move more).
	var shift := on_screen - focus
	bg.pivot_offset = bg.size * 0.5
	bg.scale = Vector2.ONE * (1.08 + (z - 1.0) * 0.35)
	bg.rotation = tilt * 0.35
	bg.position = shift * 0.25 - _look * 0.6 - Touch.safe_rect.position
	var hz := 1.0 - (z - 1.0) * 0.45 if hades_parallax else 1.0
	hades.scale = Vector2.ONE * HADES_SCALE * hz
	var head := Vector2(768, 400) * HADES_SCALE
	hades.position = HADES_POS + head * (1.0 - hz) - ((shift + _look * z) * 0.18 / z if hades_parallax else Vector2.ZERO)
	for k2: String in portals:
		(portals[k2] as Portal).position.x = 1004 + _look.x * 0.25
	fore.zoom = z
	fore.shift = shift * 0.45 + _look * 1.4

## The salvation slam: the bigger the result, the harder it hits.
## tier 1 = a win, 2 = a big spin, 3 = a monster. winners: [[col, row], ...]
func slam(tier: int, winners: Array, sound: bool = true) -> void:
	var gold := UI.GOLD
	tier = clampi(tier, 1, 3)
	var c := machine_center()
	flash(Color("#fff3c4"), [0.0, 0.3, 0.5, 0.8][tier])
	punch([0.0, 0.02, 0.04, 0.07][tier])
	shake([0.0, 4.0, 8.0, 13.0][tier])
	if sound:
		Sfx.play("boom", [1.0, 1.15, 1.0, 0.85][tier])
		Sfx.play("salvation" if tier >= 2 else "elysium", 1.0)
	impact.ray_burst(c, gold, 0.6 + tier * 0.35)
	var seen := {}
	for wv: Variant in winners:
		var cell: Vector2i = wv
		if seen.has(cell):
			continue
		seen[cell] = true
		impact.burst(lines.cell_center(cell.x, cell.y), gold, 0.7 + tier * 0.3)
	if tier >= 2:
		impact.shower(gold, 50 + tier * 60)
	hades.pulse(2.0)

## Tartarus claims: a crimson crash.
func damnation(amount: int) -> void:
	flash(UI.CRIMSON, 0.35)
	shake(7.0)
	Sfx.play("tartarus")
	Sfx.play("fail", 0.8)
	impact.caption("TARTARUS CLAIMS %d" % amount, machine_center() - Vector2(0, 60), UI.CRIMSON, true)
	hades.pulse(1.6)

func effect_hit(text: String, color: Color, index: int) -> void:
	var point := Vector2(646, machine.position.y + machine.size.y - 40 - (index % 3) * 24)
	impact.caption(text if text.length() <= 52 else text.left(49) + "...", point, color)
	impact.burst(machine_center(), color, 0.6)
	Sfx.play("trigger", 1.0 + minf(index, 6) * 0.07)

func finale(won: bool) -> void:
	var color := UI.GOLD if won else UI.CRIMSON
	impact.sigil(Vector2(640, 360), color, 240)
	for i in 5:
		impact.burst(Vector2(360 + i * 140, 330), color, 2.0 if won else 0.8)
	impact.caption("THE GATES OPEN" if won else "JUDGMENT FALLS", Vector2(640, 310), color, true)
	shake(7.0 if won else 4.0)

func _process(delta: float) -> void:
	_impact_time += delta
	_update_camera(delta)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 14.0)
		canvas.position = ((size - DESIGN) * 0.5).floor() + Vector2(sin(_impact_time * 81.0), cos(_impact_time * 67.0)) * _shake
	elif canvas.position != ((size - DESIGN) * 0.5).floor():
		_recenter()
