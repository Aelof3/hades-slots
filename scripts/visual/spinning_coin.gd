class_name SpinningCoin
extends Control
## Charon's obol for the wager, drawn as a solid coin turning about its
## vertical axis: the face narrows to cos(angle), the far face sits behind
## it, and the rim between them (stacked slices with reeding lines and a
## lit middle) shows the coin's thickness edge-on. Heads is the gold obol
## art; tails is the same art mirrored and blood red (always, so a tails
## landing reads as a loss the moment it shows). `angle` (radians) drives it;
## `toss(...)` spins it up in an arc and lands heads or tails.

signal half_turn            # every time the coin passes edge-on (for ticks)

var face: Texture2D
var radius := 70.0
var thickness := 0.22        # rim depth as a fraction of the radius
var angle := 0.0:
	set(v):
		var before := int(floor((angle + PI * 0.5) / PI))
		angle = v
		if int(floor((angle + PI * 0.5) / PI)) != before:
			half_turn.emit()
		queue_redraw()
var lift := 0.0:             # toss height, px (draw offset)
	set(v):
		lift = v
		queue_redraw()
var glow := 0.0:
	set(v):
		glow = v
		queue_redraw()

const GOLD_HI := Color("#ffe9a3")
const GOLD := Color("#e2b24a")
const GOLD_LO := Color("#7a5216")
const EDGE_DARK := Color("#5a3a0e")

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Spins up in an arc and lands heads (won) or tails. Returns the tween.
func toss(heads: bool, turns: int, duration: float) -> Tween:
	var target := TAU * turns + (0.0 if heads else PI)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "angle", target, duration).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var up := create_tween()
	up.tween_property(self, "lift", radius * 1.1, duration * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	up.tween_property(self, "lift", 0.0, duration * 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	return tw

func _ellipse(c: Vector2, rx: float, ry: float, n: int = 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

func _draw() -> void:
	var c := size * 0.5 - Vector2(0, lift)
	var r := radius
	var cs := cos(angle)
	var sn := sin(angle)
	var w := maxf(r * absf(cs), 0.6)
	var depth := r * thickness
	# Offset between the two faces on screen (the coin's normal projected).
	var off := Vector2(sn * depth, 0)
	var heads_c := c + off * 0.5
	var tails_c := c - off * 0.5
	var near_c := heads_c if cs >= 0.0 else tails_c
	var far_c := tails_c if cs >= 0.0 else heads_c
	# Soft gold glow and a shadow below.
	SoulArt.glow(self, c, r * (1.8 + glow), Color(GOLD, 0.25 + 0.35 * glow))
	draw_colored_polygon(_ellipse(size * 0.5 + Vector2(0, r * 1.15), r * 0.8 * (1.0 - lift / (r * 3.0)), r * 0.12), Color(0, 0, 0, 0.35))
	# Far face (a plain dark disc: only its rim edge ever shows).
	draw_colored_polygon(_ellipse(far_c, w, r), GOLD_LO if cs >= 0.0 else Color("#3a0809"))
	# Rim: slices from the far face to the near face, lit in the middle.
	var steps := maxi(2, int(absf(off.x)) + 1)
	for k in steps:
		var f := float(k) / float(steps - 1)
		var light := 1.0 - absf(f - 0.5) * 2.0
		var col := EDGE_DARK.lerp(GOLD, 0.35 + 0.65 * light)
		draw_colored_polygon(_ellipse(far_c.lerp(near_c, f), w, r), col)
	# Reeding: fine ridges across the rim on the visible side.
	if absf(off.x) > 1.5:
		var side := signf(near_c.x - far_c.x)   # rim shows on this side of the near face
		for i in 22:
			var phi := -PI * 0.5 + PI * (float(i) + 0.5) / 22.0
			var y := sin(phi) * r * 0.97
			var x := cos(phi) * w * -side
			var a := far_c + Vector2(x, y)
			var b := near_c + Vector2(x, y)
			draw_line(a, b, Color(EDGE_DARK, 0.6 * cos(phi)), 1.0, true)
	# Near face: heads is the gold obol, tails the art mirrored in blood red.
	var lit := 0.55 + 0.45 * absf(cs)
	var tails := cs < 0.0
	var mod := Color(lit, lit, lit) if not tails else Color(lit * 1.15, lit * 0.28, lit * 0.24)
	if w < 2.5:
		return   # edge-on: only the rim shows
	draw_colored_polygon(_ellipse(near_c, w, r), GOLD.darkened(0.25) if not tails else Color("#5a0d10"))
	if face != null:
		var flip := -1.0 if cs < 0.0 else 1.0
		draw_set_transform(near_c, 0.0, Vector2(flip * w / r, 1.0))
		draw_texture_rect(face, Rect2(Vector2(-r, -r), Vector2(r, r) * 2.0), false, mod)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Rim highlight on the near face's edge and a glint that sweeps across.
	draw_polyline(_ellipse(near_c, w, r, 48) + PackedVector2Array([near_c + Vector2(w, 0)]), Color(GOLD_HI if not tails else Color("#ff6a5a"), 0.55 * lit), 1.5, true)
	var glint := clampf(sn * 0.8, -1.0, 1.0)
	SoulArt.glow(self, near_c + Vector2(glint * w * 0.5, -r * 0.35), r * 0.45, Color(1, 0.97, 0.85, 0.35 * absf(cs)))
