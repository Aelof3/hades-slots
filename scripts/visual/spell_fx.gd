class_name SpellFX
extends Control
## Spells cast from Hades' hands, drawn above the machine. Each spell starts
## at a palm (canvas coordinates supplied by Stage) and travels to a target:
##   bolt   - a quick wisp of aura smoke (spin, nudge)
##   orb    - a glowing orb on a curved arc with a mote trail (hold, collect)
##   spiral - motes corkscrewing up out of the palm (wager, boons)
##   beam   - a great stream of aura smoke (big wins, won wagers)
##   fire   - a stream of hellfire smoke and embers (Tartarus claims, lost wagers)
## Everything is bounded and expires on its own; reduced motion/flashes calm it.

signal landed(at: Vector2, color: Color)

const MAX_MOTES := 320
const LINGER := 0.7          # seconds a spell takes to loosen and fade out

var spells: Array = []
var motes: Array = []
var _rng := RandomNumberGenerator.new()
var _clock := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()

func _calm() -> bool:
	return bool(Persist.settings.get("reduced_flashes", false)) or bool(Persist.settings.get("reduced_motion", false))

func cast(kind: String, from: Vector2, to: Vector2, color: Color, duration: float = 0.5) -> void:
	var s := {"kind": kind, "from": from, "to": to, "c": color, "t": 0.0, "dur": maxf(0.08, duration), "landed": false,
		"bend": Vector2(_rng.randf_range(-90, 90), _rng.randf_range(-140, -60)), "seed": _rng.randi()}
	# Cubic Bezier S-curve: the spell lifts off the hand and crests over a
	# hump (c1: up and toward the target), drops steeply, then flattens out
	# and glides into the target horizontally (c2: level with the target,
	# back towards the hand).
	var span := from.distance_to(to)
	var toward := signf(to.x - from.x) if absf(to.x - from.x) > 1.0 else 1.0
	s["c1"] = from + Vector2(toward * span * _rng.randf_range(0.2, 0.35), -span * _rng.randf_range(0.5, 0.75))
	s["c2"] = to - Vector2(toward * span * _rng.randf_range(0.45, 0.6), _rng.randf_range(-10.0, 10.0))
	spells.append(s)

func _mote(p: Vector2, v: Vector2, c: Color, life: float, p_size: float, g: float = 0.0, fume: bool = false) -> void:
	if motes.size() >= MAX_MOTES:
		return
	motes.append({"p": p, "v": v, "c": c, "life": life, "max": life, "s": p_size, "g": g, "fume": fume})

## Breaks a finished spell into soft smoke puffs along its path: bigger and
## denser near the hand, drifting up and apart, fading over a second or so.
func _dissipate(s: Dictionary) -> void:
	var path := _curve(s, 24)
	var c: Color = s["c"]
	var n := 22 if not _calm() else 10
	for i in n:
		var f := float(i) / (n - 1)
		var p := path[int(f * (path.size() - 1))] + Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-8, 8))
		var v := Vector2(_rng.randf_range(-26, 26), _rng.randf_range(-46, -12))
		_mote(p, v, c, _rng.randf_range(0.9, 1.6), lerpf(16.0, 6.0, f) * _rng.randf_range(0.8, 1.3), -8.0, true)

## The spell's Bezier path, `n` segments, optionally only the first `reach`.
func _curve(s: Dictionary, n: int = 32, reach: float = 1.0) -> PackedVector2Array:
	var a: Vector2 = s["from"]
	var b: Vector2 = s["to"]
	var c1: Vector2 = s.get("c1", a)
	var c2: Vector2 = s.get("c2", b)
	var pts := PackedVector2Array()
	for i in n + 1:
		pts.append(a.bezier_interpolate(c1, c2, b, float(i) / n * reach))
	return pts

func _arc_point(s: Dictionary, f: float) -> Vector2:
	var a: Vector2 = s["from"]
	var b: Vector2 = s["to"]
	var mid := a.lerp(b, 0.5) + (s["bend"] as Vector2)
	return a.lerp(mid, f).lerp(mid.lerp(b, f), f)

func _process(delta: float) -> void:
	_clock += delta
	var keep: Array = []
	for s: Dictionary in spells:
		s["t"] = float(s["t"]) + delta
		var f := clampf(float(s["t"]) / float(s["dur"]), 0.0, 1.0)
		var c: Color = s["c"]
		match String(s["kind"]):
			"orb":
				var p := _arc_point(s, f)
				for i in 2:
					_mote(p, Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-30, 30)), c, 0.5, _rng.randf_range(2, 4))
			"spiral":
				var base: Vector2 = s["from"]
				for i in 3:
					var ang := float(s["t"]) * 9.0 + i * TAU / 3.0
					var r := 18.0 + 40.0 * f
					_mote(base + Vector2(cos(ang), sin(ang) * 0.5) * r + Vector2(0, -90.0 * f), Vector2(0, -60), c, 0.7, _rng.randf_range(2, 5))
			"fire":
				if f < 0.85:
					var a: Vector2 = s["from"]
					var b: Vector2 = s["to"]
					for i in 2:
						var dir := (b - a).normalized().rotated(_rng.randf_range(-0.6, 0.6))
						_mote(a + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20)), dir * _rng.randf_range(40, 90) + Vector2(0, -30), c.lerp(Color("#ffb03a"), _rng.randf()), 0.8, _rng.randf_range(2, 4), -20.0)
		if f >= 1.0 and not bool(s["landed"]):
			s["landed"] = true
			landed.emit(s["to"], c)
		# When it has run its course the spell breaks into drifting fumes along
		# its whole length (instead of vanishing) and lingers while it fades.
		if f >= 1.0 and not bool(s.get("dissipated", false)) and String(s["kind"]) in ["bolt", "beam", "fire"]:
			s["dissipated"] = true
			_dissipate(s)
		if float(s["t"]) < float(s["dur"]) + LINGER:
			keep.append(s)
	spells = keep
	var mk: Array = []
	for m: Dictionary in motes:
		m["life"] = float(m["life"]) - delta
		m["v"] = (m["v"] as Vector2) * (1.0 - delta * 1.5) + Vector2(0, float(m["g"])) * delta
		m["p"] = (m["p"] as Vector2) + (m["v"] as Vector2) * delta
		if float(m["life"]) > 0.0:
			mk.append(m)
	motes = mk
	if not spells.is_empty() or not motes.is_empty():
		queue_redraw()
	elif get_meta("dirty", false):
		set_meta("dirty", false)
		queue_redraw()


func _aura_bloom(at: Vector2, c: Color, al: float, toward: Vector2 = Vector2.ZERO) -> void:
	SoulArt.glow(self, at, 90.0, Color(c, 0.2 * al))
	var dir := (toward - at).normalized() if toward != Vector2.ZERO else Vector2.UP
	# Mystic fumes: puffs spiral in around the hand and are drawn off along
	# the spell's direction, as if being pulled into the tentacle.
	for k in 9:
		var ph := fmod(_clock * 0.55 + float(k) / 9.0, 1.0)
		var ang := TAU * k / 9.0 + _clock * 1.6
		var r := lerpf(58.0, 10.0, ph)
		var q := at + Vector2(cos(ang), sin(ang) * 0.75) * r + dir * ph * 46.0 + Vector2(0, -10.0 * sin(ph * PI))
		SoulArt.glow(self, q, lerpf(30.0, 18.0, ph), Color(c, 0.17 * al * sin(ph * PI)))
	SoulArt.glow(self, at, 30.0, Color(c.lightened(0.4), 0.3 * al))


func _draw() -> void:
	set_meta("dirty", true)
	var calm := _calm()
	for s: Dictionary in spells:
		var t := float(s["t"])
		var dur := float(s["dur"])
		var f := clampf(t / dur, 0.0, 1.0)
		var fade := 1.0 - clampf((t - dur) / LINGER, 0.0, 1.0)
		var loose := 1.0 + (1.0 - fade) * 1.4   # the smoke loosens as it fades
		var c: Color = s["c"]
		var a: Vector2 = s["from"]
		var b: Vector2 = s["to"]
		match String(s["kind"]):
			"bolt":
				# A quick wisp of aura smoke slithering out to the machine.
				var al := fade * (0.6 if calm else 1.0)
				var path := _curve(s, 36, minf(1.0, f * 1.5))
				WispDraw.smoke_stream(self, path, _clock, c, {"amp": 11.0 * loose, "alpha": al, "seed": int(s["seed"]), "ribbons": 2, "speed": 1.4})
				_aura_bloom(a, c, al, b)
			"orb":
				var p := _arc_point(s, f)
				if f < 1.0:
					SoulArt.glow(self, p, 34, Color(c, 0.5))
					SoulArt.glow(self, p, 12, Color(c.lightened(0.5), 0.95))
				else:
					SoulArt.glow(self, b, 70 * fade + 10, Color(c, 0.5 * fade))
			"beam":
				# A great stream of aura smoke winding to its target.
				var env := (sin(PI * minf(1.0, t / maxf(0.05, dur))) * 0.7 + 0.3) * fade
				var reach := minf(1.0, t / maxf(0.05, dur * 0.4))
				if env > 0.02:
					var al2 := env * (0.6 if calm else 1.0)
					WispDraw.smoke_stream(self, _curve(s, 44, maxf(0.05, reach)), _clock, c, {"amp": 18.0 * loose, "alpha": al2, "seed": int(s["seed"]), "ribbons": 3})
					_aura_bloom(a, c, al2 * (0.7 + 0.5 * env), b)
					if reach >= 1.0:
						SoulArt.glow(self, b, 70 + 30 * env, Color(c, 0.35 * al2))
			"fire":
				var envf := (sin(PI * minf(1.0, t / maxf(0.05, dur))) * 0.7 + 0.3) * fade
				if envf > 0.02:
					WispDraw.smoke_stream(self, _curve(s, 36), _clock * 1.3, c, {"amp": 15.0 * loose, "alpha": envf * (0.6 if calm else 1.0), "seed": int(s["seed"]), "ribbons": 3, "speed": 1.2})
				_aura_bloom(a, c, fade, b)
			"spiral":
				SoulArt.glow(self, a, 46 * (1.0 - f * 0.5) * fade + 8, Color(c, 0.4 * fade))
	# Glows first (one batch), then the hard sparks of ordinary motes.
	for m: Dictionary in motes:
		var al := clampf(float(m["life"]) / float(m["max"]), 0.0, 1.0)
		var c2: Color = m["c"]
		if bool(m.get("fume", false)):
			# Dissipating smoke: swells as it thins out.
			var grow := 1.0 + (1.0 - al) * 1.6
			SoulArt.glow(self, m["p"], float(m["s"]) * 2.4 * grow, Color(c2, 0.2 * al * al))
		else:
			SoulArt.glow(self, m["p"], float(m["s"]) * 3.2, Color(c2, 0.3 * al))
	for m: Dictionary in motes:
		if bool(m.get("fume", false)):
			continue
		var al := clampf(float(m["life"]) / float(m["max"]), 0.0, 1.0)
		draw_circle(m["p"], float(m["s"]) * 0.6, Color((m["c"] as Color).lightened(0.4), 0.85 * al))
