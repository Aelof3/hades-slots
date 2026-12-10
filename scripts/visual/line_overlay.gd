class_name LineOverlay
extends Control
## Traces paylines over the reel windows. Winning lines draw themselves left
## to right as glowing polylines through the winning cells; claims burn red.
## `preview` faintly shows every active payline (used briefly after the
## machine grows so new rows and patterns are readable).

var reels: Array = []          # ReelView nodes, left to right
var traces: Array = []         # {cells, color, p, delay, width}
var preview: Array = []        # line dicts from Grid.lines
var preview_a := 0.0
var _clock := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func cell_center(c: int, r: int) -> Vector2:
	if c < 0 or c >= reels.size():
		return Vector2.ZERO
	var reel: ReelView = reels[c]
	return reel.position + Vector2(reel.size.x * 0.5, reel.top_center() + r * reel.step())

func trace(cells: Array, color: Color, delay: float = 0.0, duration: float = 0.35) -> void:
	traces.append({"cells": cells, "color": color, "p": 0.0, "delay": delay, "speed": 1.0 / maxf(0.05, duration)})

func clear() -> void:
	traces.clear()
	queue_redraw()

func show_lines(lines: Array, seconds: float = 2.4) -> void:
	preview = lines
	preview_a = seconds

func _process(delta: float) -> void:
	_clock += delta
	preview_a = maxf(0.0, preview_a - delta)
	for t: Dictionary in traces:
		if float(t["delay"]) > 0.0:
			t["delay"] = float(t["delay"]) - delta
		else:
			t["p"] = minf(1.0, float(t["p"]) + delta * float(t["speed"]))
	if not traces.is_empty() or preview_a > 0.0:
		queue_redraw()

func _points(cells: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for cell: Vector2i in cells:
		pts.append(cell_center(cell.x, cell.y))
	return pts

## Catmull-Rom curve through the cell centres, so lines bend smoothly.
func _smooth(pts: PackedVector2Array, sub: int = 8) -> PackedVector2Array:
	if pts.size() < 2:
		return pts
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var p0 := pts[maxi(0, i - 1)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(pts.size() - 1, i + 2)]
		for k in sub:
			var t := float(k) / sub
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[pts.size() - 1])
	return out

## A flowing energy thread: the smooth path, rippled by a travelling wave.
func _flow(path: PackedVector2Array, amp: float, speed: float, phase: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := path.size()
	for i in n:
		var f := float(i) / maxf(1.0, n - 1)
		var tan := (path[mini(n - 1, i + 1)] - path[maxi(0, i - 1)]).normalized()
		var w := sin(f * TAU * 3.0 - _clock * speed + phase) * amp * sin(PI * f)
		out.append(path[i] + tan.orthogonal() * w)
	return out

func _draw() -> void:
	if preview_a > 0.0:
		var a := minf(1.0, preview_a) * 0.55
		var i := 0
		for l: Dictionary in preview:
			var pts := WispDraw.smooth(_points(l["cells"]))
			if pts.size() >= 2:
				var col := Color.from_hsv(fmod(0.12 + i * 0.17, 1.0), 0.55, 1.0, a)
				draw_polyline(_flow(pts, 2.0, 3.0, i), col, 2.0, true)
				draw_circle(pts[0] - Vector2(10, 0), 6, col)
			i += 1
	var pulse := 0.75 + 0.25 * sin(_clock * 7.0)
	var calm := bool(Prefs.s("reduced_flashes"))
	var ti := 0
	for t: Dictionary in traces:
		ti += 1
		if float(t["delay"]) > 0.0:
			continue
		var cells := _points(t["cells"])
		if cells.size() < 1:
			continue
		var col: Color = t["color"]
		var p := float(t["p"])
		var full := WispDraw.smooth(cells)
		var upto := maxi(2, int(round((full.size() - 1) * p)) + 1)
		var path := full.slice(0, mini(upto, full.size()))
		if path.size() >= 2:
			# Ghost-silk strands twisting along the winning line.
			var st := maxf(30.0, (reels[0] as ReelView).step() if not reels.is_empty() else 50.0)
			WispDraw.stroke(self, path, _clock, col, {"strands": 7, "amp": st * 0.2, "width": 3.0,
				"halo": 0.7 if calm else 1.0, "sparkle": 0.5 if calm else 1.0, "seed": ti * 31, "alpha": 0.8 if calm else 1.0})
			# A bright soul rides along the finished line.
			if p >= 1.0:
				var k := int(fmod(_clock * 0.7 + ti * 0.37, 1.0) * (full.size() - 1))
				SoulArt.glow(self, full[k], 18.0, Color(col.lightened(0.5), 0.7))
				SoulArt.glow(self, full[k], 6.0, Color(1, 1, 1, 0.9))
		for k2 in cells.size():
			if float(k2) <= (cells.size() - 1) * p + 0.01:
				SoulArt.glow(self, cells[k2], 14.0 + 4.0 * pulse, Color(col, 0.45))
