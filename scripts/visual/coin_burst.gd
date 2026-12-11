class_name CoinBurst
extends Node2D
## A spray of small spinning obols bursting out from behind the wager coin
## on a win: they fly outward (biased upward), tumble edge over edge, fall
## under gravity and fade. Add it just below the coin and call burst().

var _coins: Array = []
var _tex: Texture2D
var _t := 0.0

const GRAVITY := 900.0
const RIM := Color("#8a5a14")
const RIM_HI := Color("#f4c95d")

func burst(count: int = 40, power: float = 1.0) -> void:
	_tex = UI.tile_tex("obol")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in count:
		var a := rng.randf() * TAU
		var sp := rng.randf_range(260.0, 620.0) * power
		var v := Vector2(cos(a), sin(a)) * sp + Vector2(0, -rng.randf_range(120.0, 320.0))
		_coins.append({
			"p": Vector2(cos(a), sin(a)) * rng.randf_range(4.0, 30.0), "v": v,
			"r": rng.randf_range(7.0, 15.0), "spin": rng.randf_range(7.0, 16.0) * (1.0 if rng.randf() < 0.5 else -1.0),
			"ph": rng.randf() * TAU, "rot": rng.randf_range(-0.6, 0.6),
			"age": 0.0, "life": rng.randf_range(1.0, 1.6), "delay": rng.randf() * 0.12,
		})

func _process(delta: float) -> void:
	_t += delta
	var keep: Array = []
	for c: Dictionary in _coins:
		if float(c["delay"]) > 0.0:
			c["delay"] = float(c["delay"]) - delta
			keep.append(c)
			continue
		c["age"] = float(c["age"]) + delta
		var v: Vector2 = c["v"]
		v.y += GRAVITY * delta
		v *= 1.0 - 0.6 * delta
		c["v"] = v
		c["p"] = (c["p"] as Vector2) + v * delta
		c["ph"] = float(c["ph"]) + float(c["spin"]) * delta
		if float(c["age"]) < float(c["life"]):
			keep.append(c)
	_coins = keep
	queue_redraw()
	if _coins.is_empty() and _t > 0.3:
		queue_free()

func _draw() -> void:
	for c: Dictionary in _coins:
		if float(c["delay"]) > 0.0:
			continue
		var r: float = c["r"]
		var age: float = c["age"]
		var life: float = c["life"]
		var alpha := clampf(age * 10.0, 0.0, 1.0) * clampf((life - age) / 0.45, 0.0, 1.0)
		var flip := cos(float(c["ph"]))
		var w := maxf(absf(flip), 0.12) * r
		draw_set_transform(c["p"], float(c["rot"]), Vector2.ONE)
		# Rim (the edge shows as the coin turns), then the face.
		draw_colored_polygon(_ellipse(w + 1.5, r + 1.5), Color(RIM, alpha * 0.9))
		if absf(flip) > 0.2 and _tex != null:
			var tint := Color(1.25, 1.15, 0.8, alpha) if flip > 0.0 else Color(0.95, 0.8, 0.5, alpha)
			draw_texture_rect(_tex, Rect2(-w, -r, w * 2.0, r * 2.0), false, tint)
		else:
			draw_colored_polygon(_ellipse(w, r), Color(RIM_HI, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _ellipse(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts
