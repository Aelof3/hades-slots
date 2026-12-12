class_name SoulArt
extends RefCounted
## Wispy, translucent souls: a soft glowing head with a faint hollow-eyed face,
## a long sinuous smoke trail that thins to nothing, and two flickering
## tendrils (one reaching forward like an arm). Built from a soft radial glow
## texture so souls read as light and vapour rather than solid shapes.

static var _glow: Texture2D = null

static func glow_tex() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_glow = t
	return _glow

static func glow(ci: CanvasItem, p: Vector2, r: float, c: Color) -> void:
	ci.draw_texture_rect(glow_tex(), Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, c)

## Many glows in one draw command: add() them, then flush() onto a canvas
## item (draw order = flush order). Much cheaper than one glow() per sprite
## when a layer draws dozens or hundreds of them every frame.
class GlowBatch:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var n := 0

	func add(p: Vector2, r: float, c: Color) -> void:
		pts.append(Vector2(p.x - r, p.y - r))
		pts.append(Vector2(p.x + r, p.y - r))
		pts.append(Vector2(p.x + r, p.y + r))
		pts.append(Vector2(p.x - r, p.y + r))
		cols.append(c)
		cols.append(c)
		cols.append(c)
		cols.append(c)
		n += 1

	func flush(ci: CanvasItem) -> void:
		if n == 0:
			return
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), SoulArt._quad_indices(n), pts, cols,
			SoulArt._quad_uvs(n), PackedInt32Array(), PackedFloat32Array(), SoulArt.glow_tex().get_rid())
		pts = PackedVector2Array()
		cols = PackedColorArray()
		n = 0

static var _qidx := PackedInt32Array()
static var _quv := PackedVector2Array()

## Index / UV lists for `n` quads (grown on demand, sliced per call).
static func _quad_indices(n: int) -> PackedInt32Array:
	while _qidx.size() < n * 6:
		@warning_ignore("integer_division")
		var b := (_qidx.size() / 6) * 4
		_qidx.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))
	return _qidx.slice(0, n * 6)

static func _quad_uvs(n: int) -> PackedVector2Array:
	while _quv.size() < n * 4:
		_quv.append_array(PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]))
	return _quv.slice(0, n * 4)

## pos = head position, dir = travel direction, size ~ head radius in px.
## An ethereal spirit: a soft glowing hood with a faint face, and a veil-like
## robe that widens behind it, ripples, fades at its edges and frays into
## three drifting wisps of smoke. Short and broad, not a tadpole.
static func draw_soul(ci: CanvasItem, pos: Vector2, dir: Vector2, size: float, color: Color, t: float, alpha: float = 1.0) -> void:
	draw_souls(ci, [[pos, dir, size, color, t, alpha]])

## Many spirits at once, drawn in four passes (haze glows, every robe as one
## triangle array, hood and smoke glows, eyes) so a whole stream costs a
## handful of draw calls. Each entry: [pos, dir, size, color, t, alpha].
static func draw_souls(ci: CanvasItem, souls: Array) -> void:
	var live: Array = []
	for e: Array in souls:
		if float(e[5]) > 0.01:
			live.append(e)
	if live.is_empty():
		return
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var frames: Array = []
	var haze := GlowBatch.new()
	for e: Array in live:
		var pos: Vector2 = e[0]
		var dir: Vector2 = e[1]
		var size := float(e[2])
		var color: Color = e[3]
		var t := float(e[4])
		var alpha := float(e[5])
		var d := dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
		var n := Vector2(-d.y, d.x)
		var length := size * 4.2
		# Small spirits need fewer robe segments (the cost is per vertex).
		var steps := clampi(int(size * 0.7), 6, 12)
		var strip := _strip_indices(steps + 1)
		frames.append([pos, d, n, size, color, t, alpha, length])
		# Pass 1: soft body haze.
		haze.add(pos - d * size * 1.4, size * 3.4, Color(color, alpha * 0.16))
		haze.add(pos - d * size * 2.6, size * 3.0, Color(color, alpha * 0.10))
		# Robe rows (edge, centre, edge) into the shared triangle array.
		var le := PackedVector2Array()
		var mid := PackedVector2Array()
		var ri := PackedVector2Array()
		var ce := PackedColorArray()
		var cm := PackedColorArray()
		for i in steps + 1:
			var f := float(i) / steps
			var wave := sin(t * 3.2 - f * 5.0) * size * 0.45 * f
			var c := pos - d * length * f + n * wave
			var w := size * lerpf(0.55, 1.6, smoothstep(0.0, 0.7, f)) * (1.0 + 0.18 * sin(t * 4.5 + f * 8.0))
			le.append(c + n * w)
			mid.append(c)
			ri.append(c - n * w * (1.0 + 0.1 * sin(t * 3.7 + f * 6.0)))
			ce.append(Color(color, 0.0))
			cm.append(Color(color.lightened(0.2 * (1.0 - f)), alpha * lerpf(0.5, 0.0, pow(f, 0.8))))
		for pair: Array in [[le, mid, ce, cm], [mid, ri, cm, ce]]:
			var base := verts.size()
			verts.append_array(pair[0])
			verts.append_array(pair[1])
			cols.append_array(pair[2])
			cols.append_array(pair[3])
			for v in strip:
				idx.append(base + v)
	haze.flush(ci)
	# Pass 2: every robe in one call.
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, verts, cols)
	# Pass 3: hem wisps and glowing hoods.
	var hoods := GlowBatch.new()
	for fr: Array in frames:
		var pos: Vector2 = fr[0]
		var d: Vector2 = fr[1]
		var n: Vector2 = fr[2]
		var size := float(fr[3])
		var color: Color = fr[4]
		var t := float(fr[5])
		var alpha := float(fr[6])
		var hem: Vector2 = pos - d * float(fr[7])
		for k in 3:
			var side := float(k - 1)
			for i in range(1, 4):
				var f := float(i) / 3.0
				var q := hem + n * side * size * (0.8 + 0.6 * f) - d * size * 1.5 * f \
					+ n * sin(t * 4.0 + k * 2.0 + f * 3.0) * size * 0.4 * f
				hoods.add(q, size * (1.1 - 0.5 * f), Color(color, alpha * 0.16 * (1.0 - f)))
		hoods.add(pos - d * size * 0.15, size * 1.6, Color(color.lightened(0.35), alpha * 0.45))
		hoods.add(pos, size * 0.85, Color(color.lightened(0.6), alpha * 0.5))
	hoods.flush(ci)
	# Pass 4: faint hollow eyes looking where each spirit travels.
	for fr: Array in frames:
		var pos: Vector2 = fr[0]
		var d: Vector2 = fr[1]
		var n: Vector2 = fr[2]
		var size := float(fr[3])
		var hollow := Color(0.04, 0.02, 0.1, float(fr[6]) * 0.35)
		var er := maxf(0.7, size * 0.1)
		ci.draw_circle(pos + d * size * 0.2 + n * size * 0.17, er, hollow)
		ci.draw_circle(pos + d * size * 0.2 - n * size * 0.17, er, hollow)

static var _strips: Dictionary = {}

## Index list for a ribbon whose first `n` vertices are one edge and next
## `n` the other (cached per length).
static func _strip_indices(n: int) -> PackedInt32Array:
	if _strips.has(n):
		return _strips[n]
	var idx := PackedInt32Array()
	for i in n - 1:
		idx.append_array([i, i + 1, n + i, n + i, i + 1, n + i + 1])
	_strips[n] = idx
	return idx
