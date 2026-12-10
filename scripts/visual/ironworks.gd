class_name Ironworks
extends Control
## Blackened-iron intake pipe (left) and three glass output chutes (right).
## Drawn in two layers so souls appear INSIDE the glass: this node draws the
## pipe and the chutes' dark glass interiors; `IronworksFront` draws iron bands,
## glass highlights and collars over the travelling souls.

var mouth := Vector2(285, 400)
var mouth_r := 62.0
var intake_end := Vector2(452, 552)
var chute_start := Vector2(860, 552)
var chute_ends: Array[Vector2] = [Vector2(1000, 150), Vector2(1000, 350), Vector2(1000, 550)]
var chute_colors: Array[Color] = [UI.GOLD, UI.VIOLET, UI.CRIMSON]
var glow := [0.0, 0.0, 0.0]
var intake_glow := 0.0
var _was_active := true

const IRON := Color("#1d1826")
const IRON_HI := Color("#3a3150")
const IRON_LO := Color("#0b0812")
const RIVET := Color("#5a4d74")
const CHUTE_W := 24.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	for i in 3:
		glow[i] = maxf(0.0, glow[i] - delta * 0.5)
	intake_glow = maxf(0.0, intake_glow - delta * 0.6)
	# The pipes are static: redraw only while a glow is fading (and once more
	# to clear it). Layout changes call queue_redraw directly.
	var active: bool = intake_glow > 0.0 or glow[0] > 0.0 or glow[1] > 0.0 or glow[2] > 0.0
	if active or _was_active:
		queue_redraw()
	_was_active = active

func chute_point(i: int, f: float) -> Vector2:
	var a := chute_start
	var b: Vector2 = chute_ends[i]
	return a.bezier_interpolate(a + Vector2(70, 0), b - Vector2(70, 0), b, f)

func intake_point(f: float) -> Vector2:
	var a := mouth + Vector2(20, 0)
	var b := intake_end
	return a.bezier_interpolate(a + Vector2(110, 0), b - Vector2(0, 60), b, f)

func chute_points(i: int, n: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n + 1:
		pts.append(chute_point(i, float(k) / n))
	return pts

func _iron_tube(pts: PackedVector2Array, w: float) -> void:
	draw_polyline(pts, IRON_LO, w + 8)
	draw_polyline(pts, IRON, w)
	var hi := PackedVector2Array()
	for p in pts:
		hi.append(p + Vector2(0, -w * 0.28))
	draw_polyline(hi, IRON_HI, maxf(2.0, w * 0.18))
	for i in range(2, pts.size() - 1, 4):
		var nrm := (pts[i + 1] - pts[i - 1]).normalized().orthogonal()
		draw_line(pts[i] + nrm * w * 0.55, pts[i] - nrm * w * 0.55, IRON_LO, 3)
		draw_circle(pts[i] + nrm * w * 0.4, 2.0, RIVET)
		draw_circle(pts[i] - nrm * w * 0.4, 2.0, RIVET)

func _draw() -> void:
	# Intake pipe body, with a faint inner light while souls rush through it.
	var pts := PackedVector2Array()
	for i in 21:
		pts.append(intake_point(i / 20.0))
	_iron_tube(pts, 46)
	if intake_glow > 0.0:
		for i in range(1, 20, 3):
			SoulArt.glow(self, pts[i], 16, Color(UI.CYAN, 0.12 * intake_glow))
	# Heavy flanged mouth with a dark throat.
	draw_circle(mouth, mouth_r + 10, IRON_LO)
	draw_circle(mouth, mouth_r + 4, IRON_HI)
	draw_circle(mouth, mouth_r - 2, IRON)
	draw_circle(mouth, mouth_r - 12, Color("#05030a"))
	for k in 5:
		draw_circle(mouth + Vector2(4 + k * 2, 1), mouth_r - 16 - k * 7, Color(0.02, 0.01, 0.05, 0.5))
	for i in 12:
		var a := TAU * i / 12.0
		draw_circle(mouth + Vector2(cos(a), sin(a)) * (mouth_r - 6), 3.0, RIVET)
	# Glass chutes: dark interior + coloured inner light.
	for c in 3:
		var cp := chute_points(c)
		draw_polyline(cp, IRON_LO, CHUTE_W + 8)
		draw_polyline(cp, Color(0.06, 0.05, 0.12, 0.92), CHUTE_W)
		var col: Color = chute_colors[c]
		draw_polyline(cp, Color(col.darkened(0.3), 0.08 + 0.16 * glow[c]), CHUTE_W * 0.75)
		draw_polyline(cp, Color(col, 0.05 + 0.18 * glow[c]), CHUTE_W * 0.25)
	draw_rect(Rect2(chute_start.x - 14, chute_start.y - 22, 22, 44), IRON_LO)

## Called by IronworksFront to draw over the souls.
func draw_front(ci: CanvasItem) -> void:
	for c in 3:
		var cp := chute_points(c)
		var col: Color = chute_colors[c]
		var top := PackedVector2Array()
		var bot := PackedVector2Array()
		for i in cp.size():
			var t := (cp[mini(i + 1, cp.size() - 1)] - cp[maxi(i - 1, 0)]).normalized()
			var nrm := t.orthogonal()
			top.append(cp[i] + nrm * CHUTE_W * 0.5)
			bot.append(cp[i] - nrm * CHUTE_W * 0.5)
		ci.draw_polyline(top, IRON_HI, 3)
		ci.draw_polyline(bot, IRON_LO, 3)
		# glass sheen
		var sheen := PackedVector2Array()
		for i in cp.size():
			var t2 := (cp[mini(i + 1, cp.size() - 1)] - cp[maxi(i - 1, 0)]).normalized()
			sheen.append(cp[i] + t2.orthogonal() * CHUTE_W * 0.28)
		ci.draw_polyline(sheen, Color(1, 1, 1, 0.13), 2)
		# iron bands with rivets
		for i in range(3, cp.size() - 1, 5):
			var t3 := (cp[i + 1] - cp[i - 1]).normalized()
			var nrm3 := t3.orthogonal()
			ci.draw_line(cp[i] + nrm3 * (CHUTE_W * 0.5 + 3), cp[i] - nrm3 * (CHUTE_W * 0.5 + 3), IRON_LO, 6)
			ci.draw_line(cp[i] + nrm3 * (CHUTE_W * 0.5 + 2), cp[i] - nrm3 * (CHUTE_W * 0.5 + 2), IRON_HI, 2)
			ci.draw_circle(cp[i] + nrm3 * (CHUTE_W * 0.5 + 1), 1.8, RIVET)
		# collar where the chute meets the gate
		var end: Vector2 = chute_ends[c]
		ci.draw_rect(Rect2(end.x - 12, end.y - 19, 14, 38), IRON_LO)
		ci.draw_rect(Rect2(end.x - 10, end.y - 16, 10, 32), IRON_HI.lerp(col, 0.25 + glow[c] * 0.6))
		if glow[c] > 0.0:
			SoulArt.glow(ci, end, 26, Color(col, 0.35 * glow[c]))
