class_name ImpactFX
extends Control
## Bounded, presentation-only impact compositor. Never consumes the run RNG.
const MAX_PARTICLES := 320
var particles: Array[Dictionary] = []
var rings: Array[Dictionary] = []
var captions: Array[Dictionary] = []
var arcs: Array[Dictionary] = []
var sigils: Array[Dictionary] = []
var rays: Array[Dictionary] = []
var _was_busy := true
var _rng := RandomNumberGenerator.new()
var _clock := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()

func motion() -> bool:
	return not bool(Prefs.s("reduced_motion"))

func burst(at: Vector2, color: Color, power: float = 1.0) -> void:
	var count := int(24 * clampf(power, 0.5, 3.0)) if motion() else 5
	for i in mini(count, MAX_PARTICLES - particles.size()):
		var direction := Vector2.from_angle(_rng.randf_range(0, TAU))
		particles.append({"p": at, "v": direction * _rng.randf_range(45, 190) * power,
			"age": 0.0, "life": _rng.randf_range(0.35, 0.85), "c": color,
			"s": _rng.randf_range(2, 5)})
	if rings.size() < 20:
		rings.append({"p": at, "c": color, "age": 0.0, "life": 0.55, "r": 45.0 * power})

func caption(text: String, at: Vector2, color: Color, large: bool = false, delay: float = 0.0) -> void:
	_add_caption({"text": text, "p": at, "c": color, "age": -delay,
		"life": 1.7 if large else 1.15, "size": 26 if large else 16})

func number(value: int, label: String, at: Vector2, color: Color, large: bool = false, delay: float = 0.0) -> void:
	if value <= 0: return
	_add_caption({"text": "", "value": value, "label": label, "p": at,
		"c": color, "age": -delay, "life": 2.1, "size": 46 if large else 32})

func _add_caption(item: Dictionary) -> void:
	# Replace the same lane's previous message; do not stack unreadable text.
	for i in range(captions.size() - 1, -1, -1):
		if Vector2(captions[i]["p"]).distance_to(item["p"]) < 18:
			captions.remove_at(i)
	if captions.size() >= 12: captions.pop_front()
	captions.append(item)

func sigil(at: Vector2, color: Color, radius: float = 150.0) -> void:
	if sigils.size() >= 3: sigils.pop_front()
	sigils.append({"p": at, "c": color, "r": radius, "age": 0.0, "life": 1.6})

func ring_at(at: Vector2, color: Color, radius: float) -> void:
	if rings.size() < 20:
		rings.append({"p": at, "c": color, "age": 0.0, "life": 0.5, "r": radius})

## Rotating god-rays behind a big result.
func ray_burst(at: Vector2, color: Color, power: float = 1.0) -> void:
	if rays.size() >= 3: rays.pop_front()
	rays.append({"p": at, "c": color, "age": 0.0, "life": 1.3 + power * 0.4, "power": power, "rot": _rng.randf_range(0, TAU)})

## Embers/coins raining down from above (falls with gravity).
func shower(color: Color, count: int, from_y: float = -20.0) -> void:
	if not motion():
		count = mini(count, 8)
	for i in mini(count, MAX_PARTICLES - particles.size()):
		particles.append({"p": Vector2(_rng.randf_range(300, 980), from_y - _rng.randf_range(0, 160)),
			"v": Vector2(_rng.randf_range(-40, 40), _rng.randf_range(60, 200)), "g": 420.0, "drag": 0.4,
			"age": 0.0, "life": _rng.randf_range(1.2, 2.0), "c": color.lerp(Color.WHITE, _rng.randf_range(0, 0.35)),
			"s": _rng.randf_range(3, 6)})

func arc(from: Vector2, to: Vector2, color: Color) -> void:
	if arcs.size() >= 16:
		return
	var points := PackedVector2Array()
	for i in 9:
		var f := float(i) / 8.0
		points.append(from.lerp(to, f) + Vector2(0, sin(f * PI) * _rng.randf_range(-24, 24)))
	arcs.append({"points": points, "c": color, "age": 0.0, "life": 0.28})

func _process(delta: float) -> void:
	_clock += delta
	# Match the player's presentation speed without changing the simulation.
	var dt := delta / maxf(0.05, Prefs.anim_time(1.0))
	for p in particles:
		p["age"] = float(p["age"]) + dt
		if motion():
			p["p"] += p["v"] * dt
			p["v"] *= exp(-float(p.get("drag", 3.0)) * dt)
			if p.has("g"):
				p["v"] += Vector2(0, float(p["g"]) * dt)
	particles = particles.filter(func(p: Dictionary) -> bool: return p["age"] < p["life"])
	for collection in [rings, captions, arcs, sigils, rays]:
		for item: Dictionary in collection:
			item["age"] = float(item["age"]) + dt
	for i in range(rings.size() - 1, -1, -1):
		if rings[i]["age"] >= rings[i]["life"]: rings.remove_at(i)
	for i in range(captions.size() - 1, -1, -1):
		if captions[i]["age"] >= captions[i]["life"]: captions.remove_at(i)
	for i in range(arcs.size() - 1, -1, -1):
		if arcs[i]["age"] >= arcs[i]["life"]: arcs.remove_at(i)
	for i in range(sigils.size() - 1, -1, -1):
		if sigils[i]["age"] >= sigils[i]["life"]: sigils.remove_at(i)
	for i in range(rays.size() - 1, -1, -1):
		if rays[i]["age"] >= rays[i]["life"]: rays.remove_at(i)
	var busy := not (particles.is_empty() and rings.is_empty() and captions.is_empty() and arcs.is_empty() and sigils.is_empty() and rays.is_empty())
	if busy or _was_busy:
		queue_redraw()
	_was_busy = busy

func _draw() -> void:
	var flash_scale := 0.25 if bool(Prefs.s("reduced_flashes")) else 1.0
	for ry in rays:
		var f := float(ry["age"]) / float(ry["life"])
		var alpha := sin(minf(1.0, f * 4.0) * PI * 0.5) * (1.0 - f) * flash_scale
		var center: Vector2 = ry["p"]
		var count := 14
		var spin := float(ry["rot"]) + (f * 0.6 if motion() else 0.0)
		# Rays run far past any screen edge (zoomed or not) and fade gently
		# along their length, so they never end in a visible circle.
		var length := 2600.0
		var col: Color = ry["c"]
		for i in count:
			var ang := spin + TAU * i / count
			var w := 0.06 + 0.035 * sin(i * 1.7)
			var a0 := alpha * (0.18 + 0.04 * sin(i * 2.3))
			var mid := 0.35 + 0.15 * sin(i * 1.3 + 0.5)
			var p1 := center + Vector2.from_angle(ang - w) * length * mid
			var p2 := center + Vector2.from_angle(ang + w) * length * mid
			var p3 := center + Vector2.from_angle(ang + w) * length
			var p4 := center + Vector2.from_angle(ang - w) * length
			draw_polygon(PackedVector2Array([center, p2, p1]), PackedColorArray([Color(col, a0), Color(col, a0 * 0.55), Color(col, a0 * 0.55)]))
			draw_polygon(PackedVector2Array([p1, p2, p3, p4]), PackedColorArray([Color(col, a0 * 0.55), Color(col, a0 * 0.55), Color(col, a0 * 0.2), Color(col, a0 * 0.2)]))
		draw_circle(center, 70.0 * float(ry["power"]), Color(ry["c"], alpha * 0.22))
	for sig in sigils:
		var progress := float(sig["age"]) / float(sig["life"])
		var alpha := sin(progress * PI) * flash_scale
		var center: Vector2 = sig["p"]
		var radius := float(sig["r"]) * (0.85 + progress * 0.25 if motion() else 1.0)
		var rotation_offset := progress * 0.35 if motion() else 0.0
		var color: Color = sig["c"]
		for layer in 3:
			draw_arc(center, radius - layer * 8, 0, TAU, 96, Color(color, alpha * (0.28 if layer == 0 else 0.10)), 2)
		for i in 16:
			var angle := TAU * i / 16.0 + rotation_offset
			var direction := Vector2.from_angle(angle)
			var side := direction.orthogonal()
			var point := center + direction * radius
			var diamond := PackedVector2Array([point + direction * 9, point + side * 4, point - direction * 9, point - side * 4, point + direction * 9])
			draw_polyline(diamond, Color(color, alpha * 0.65), 2)
			if motion():
				draw_line(center + direction * (radius + 14), center + direction * (radius + 28 + 40 * progress), Color(color, alpha * 0.25), 2)
	for ring in rings:
		var f := float(ring["age"]) / float(ring["life"])
		var radius := lerpf(12, float(ring["r"]), 1.0 - pow(1.0 - f, 3)) if motion() else 18.0
		draw_arc(ring["p"], radius, 0, TAU, 48, Color(ring["c"], (1.0 - f) * 0.65 * flash_scale), 2)
	for a in arcs:
		var alpha := (1.0 - float(a["age"]) / float(a["life"])) * flash_scale
		draw_polyline(a["points"], Color(a["c"], alpha * 0.15), 9)
		draw_polyline(a["points"], Color(a["c"], alpha * 0.85), 2)
	for p in particles:
		var alpha := 1.0 - float(p["age"]) / float(p["life"])
		var pos: Vector2 = p["p"]
		var s: float = p["s"]
		var color := Color(p["c"], alpha * flash_scale)
		if motion(): draw_line(pos, pos - Vector2(p["v"]) * 0.045, Color(color, color.a * 0.45), 2)
		draw_rect(Rect2(pos.floor(), Vector2(s, s)), color)
	for c in captions:
		var age := float(c["age"])
		if age < 0.0: continue
		var f := age / float(c["life"])
		var pos: Vector2 = c["p"]
		var pop := 1.0
		if motion():
			pos.y -= 30 * (1.0 - pow(1.0 - f, 2))
			pop = 1.0 + sin(minf(1.0, age / 0.32) * PI) * 0.25
		var alpha := minf(1.0, (1.0 - f) * 4.0)
		var font := UI.title_font()
		var fs := int(int(c["size"]) * pop)
		var text: String = c["text"]
		if c.has("value"):
			var count := int(c["value"])
			if motion(): count = maxi(1, int(ceil(count * (1.0 - pow(1.0 - minf(1.0, age / 0.45), 3)))))
			text = "+" + UI.short(count)   # 600k, 1.3m, 1b
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var origin := pos - Vector2(width * 0.5, 0)
		draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.02, 0.01, 0.04, alpha))
		draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(c["c"], alpha))
		if c.has("label"):
			var label: String = c["label"]
			var label_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var below := pos + Vector2(-label_width * 0.5, 20)
			draw_string_outline(font, below, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.02, 0.01, 0.04, alpha))
			draw_string(font, below, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(c["c"], alpha * 0.9))
