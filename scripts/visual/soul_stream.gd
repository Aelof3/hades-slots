class_name SoulStream
extends Control
## The torrent of wispy souls funnelling INTO the intake pipe. Souls steer
## toward the pipe mouth, shrink with perspective and fade into the dark throat
## (this node draws above the iron flange). `intensity` follows waiting souls.

var intensity := 0.5
var mouth := Vector2(285, 400)
var mouth_r := 50.0
var color := Color("#9fe4ff")
var _souls: Array = []
var _t := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 7
	if (Persist.profile.get("unlocked", []) as Array).has("cosmetic_ember_trails"):
		color = Color("#ffb37a")
	for i in 14:
		_spawn(true)

func _spawn(anywhere: bool) -> void:
	var y := _rng.randf_range(mouth.y - 190, mouth.y + 150)
	var x := _rng.randf_range(-40, mouth.x - 90) if anywhere else _rng.randf_range(-90, -30)
	var speed := _rng.randf_range(70, 115)
	_souls.append({
		"p": Vector2(x, y), "v": Vector2(speed, _rng.randf_range(-15, 15)), "s": _rng.randf_range(7.5, 12.0),
		"ph": _rng.randf() * 10.0, "spd": speed, "age": 0.0 if not anywhere else 1.0,
	})

func _process(delta: float) -> void:
	var rm := bool(Persist.settings.get("reduced_motion", false))
	var slow := 0.45 if rm else 1.0
	_t += delta * slow
	var want := int(lerpf(4, 16, clampf(intensity, 0.0, 1.0)))
	if rm:
		want = mini(want, 7)
	while _souls.size() < want:
		_spawn(false)
	var keep: Array = []
	for s: Dictionary in _souls:
		var p: Vector2 = s["p"]
		var v: Vector2 = s["v"]
		var to_m := mouth - p
		var dist := to_m.length()
		# Steering pulls harder the closer the soul gets: a funnel into the pipe.
		var pull := clampf(1.0 - (p.x / maxf(1.0, mouth.x)), 0.0, 1.0)
		var desired := to_m.normalized() * float(s["spd"]) * (1.0 + (1.0 - pull) * 0.6)
		v = v.lerp(desired, clampf(delta * (1.2 + (1.0 - pull) * 3.0), 0.0, 1.0))
		v.y += sin(_t * 2.2 + float(s["ph"])) * 18.0 * delta
		p += v * delta * slow
		s["p"] = p
		s["v"] = v
		s["age"] = float(s["age"]) + delta
		if dist > 5.0:
			keep.append(s)
	_souls = keep
	queue_redraw()

func _draw() -> void:
	# A faint cold glow in the throat while souls are flowing in.
	SoulArt.glow(self, mouth, mouth_r * 1.05, Color(color, 0.10 + 0.12 * intensity))
	var batch: Array = []
	for s: Dictionary in _souls:
		var p: Vector2 = s["p"]
		var dist := p.distance_to(mouth)
		var depth := clampf(dist / mouth_r, 0.0, 1.0)     # 1 outside, ->0 deep in the throat
		var fade_in := clampf(float(s["age"]) * 1.5, 0.0, 1.0)
		var a := 0.9 * fade_in * (depth if dist < mouth_r else 1.0)
		var sz := float(s["s"]) * (0.35 + 0.65 * depth)
		var c := color.darkened(0.5 * (1.0 - depth))
		batch.append([p, s["v"], sz, c, _t + float(s["ph"]), a])
	SoulArt.draw_souls(self, batch)
