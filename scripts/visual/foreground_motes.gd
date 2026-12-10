class_name ForegroundMotes
extends Control
## The nearest parallax layer: large, soft, out-of-focus soul motes and wisps
## of haze drifting across the front of the scene. Stage offsets this layer
## MORE than the world, so camera moves and mouse-look read as depth.

var shift := Vector2.ZERO      # parallax offset supplied by Stage each frame
var zoom := 1.0
var _motes: Array = []
var _clock := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 7
	for i in 26:
		_motes.append({"p": Vector2(_rng.randf_range(-60, size.x + 60), _rng.randf_range(-40, size.y + 40)),
			"v": Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-14, -4)), "r": _rng.randf_range(10, 34),
			"a": _rng.randf_range(0.03, 0.09), "ph": _rng.randf() * TAU,
			"c": [Color("#b79cf2"), Color("#7fe6ff"), Color("#f4c95d")][_rng.randi_range(0, 2)]})

func _process(delta: float) -> void:
	var calm := bool(Persist.settings.get("reduced_motion", false))
	_clock += delta * (0.3 if calm else 1.0)
	for m: Dictionary in _motes:
		var p: Vector2 = m["p"] + (m["v"] as Vector2) * delta * (0.3 if calm else 1.0)
		if p.y < -60:
			p = Vector2(_rng.randf_range(-60, size.x + 60), size.y + 50)
		m["p"] = p
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	for m: Dictionary in _motes:
		var p: Vector2 = m["p"]
		p += Vector2(sin(_clock * 0.7 + float(m["ph"])) * 10.0, 0)
		# Near layer: exaggerated zoom about the centre plus a large shift.
		p = c + (p - c) * (1.0 + (zoom - 1.0) * 1.8) + shift
		var tw := 0.7 + 0.3 * sin(_clock * 1.3 + float(m["ph"]))
		var col: Color = m["c"]
		SoulArt.glow(self, p, float(m["r"]) * 2.2, Color(col, float(m["a"]) * tw))
		SoulArt.glow(self, p, float(m["r"]) * 0.5, Color(col.lightened(0.5), float(m["a"]) * 1.6 * tw))
