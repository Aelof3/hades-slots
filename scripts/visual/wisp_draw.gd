class_name WispDraw
extends RefCounted
## Ghost-silk strokes: the shared look for paylines and Hades' spells.
## A stroke along a path is drawn as
##   1. a soft smoke halo of drifting, curling puffs,
##   2. several thin translucent strands twisting around the path like a
##      helix (they cross and re-cross, brightest where they meet),
##   3. a hot core that tapers to a point at both ends,
##   4. twinkling sparkles scattered through the smoke.
## Everything is animated by `clock`, so strands keep writhing.

## Catmull-Rom curve through `pts`, `sub` samples per segment.
static func smooth(pts: PackedVector2Array, sub: int = 8) -> PackedVector2Array:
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

## Evenly spaced curve from a to b bowing by `bend`.
static func arc(a: Vector2, b: Vector2, bend: Vector2, n: int = 36) -> PackedVector2Array:
	var mid := a.lerp(b, 0.5) + bend
	var out := PackedVector2Array()
	for i in n + 1:
		var f := float(i) / n
		out.append(a.lerp(mid, f).lerp(mid.lerp(b, f), f))
	return out

static func _normals(path: PackedVector2Array) -> PackedVector2Array:
	var n := path.size()
	var out := PackedVector2Array()
	for i in n:
		var tng := (path[mini(n - 1, i + 1)] - path[maxi(0, i - 1)])
		out.append(tng.normalized().orthogonal() if tng.length() > 0.001 else Vector2.UP)
	return out

static func _hash(i: int) -> float:
	var x := sin(float(i) * 12.9898 + 78.233) * 43758.5453
	return x - floor(x)

## opts: strands (int), amp (px of twist), width (core px), halo (0..1),
## sparkle (0..1), seed (int), alpha (0..1), hot (Color for the core),
## taper ("both" = thin at both ends, "source" = thick and billowing at the
## start, forming out of a caster's aura, thinning to threads at the end).
static func stroke(ci: CanvasItem, path: PackedVector2Array, clock: float, color: Color, opts: Dictionary = {}) -> void:
	var n := path.size()
	if n < 2:
		return
	var strands := int(opts.get("strands", 7))
	var amp := float(opts.get("amp", 9.0))
	var width := float(opts.get("width", 3.0))
	var halo := float(opts.get("halo", 1.0))
	var sparkle := float(opts.get("sparkle", 1.0))
	var seed_v := int(opts.get("seed", 0))
	var alpha := float(opts.get("alpha", 1.0))
	var hot: Color = opts.get("hot", color.lightened(0.6))
	var source := String(opts.get("taper", "both")) == "source"
	var nrm := _normals(path)
	# Envelope along the path: symmetric, or swelling at the source.
	var envs := PackedFloat32Array()
	for i in n:
		var fe := float(i) / (n - 1)
		envs.append((0.18 + 1.0 * pow(1.0 - fe, 0.85)) * smoothstep(0.0, 0.06, fe + 0.02) if source else sin(PI * fe))
	if source:
		# A broad soft ribbon (edges fade out) that is widest at the source.
		var le := PackedVector2Array()
		var mid := PackedVector2Array()
		var ri := PackedVector2Array()
		var ce := PackedColorArray()
		var cm := PackedColorArray()
		for i in n:
			var fr := float(i) / (n - 1)
			# A tentacle: it curls with a travelling wave that grows towards
			# the tip, and narrows to a true point at the end.
			var curl := sin(fr * TAU * 1.3 - clock * 3.4 + float(seed_v % 7)) * amp * 0.9 * fr
			var point := 1.0 - smoothstep(0.7, 1.0, fr) * 0.95
			var w := amp * 2.4 * envs[i] * point * (1.0 + 0.2 * sin(clock * 5.0 + i * 0.7))
			var c := path[i] + nrm[i] * curl
			le.append(c + nrm[i] * w)
			mid.append(c)
			ri.append(c - nrm[i] * w)
			ce.append(Color(color, 0.0))
			cm.append(Color(color, 0.34 * alpha * minf(1.0, envs[i])))
		var idx := SoulArt._strip_indices(n)
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, le + mid, ce + cm)
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, mid + ri, cm + ce)
	# Arc length to keep the twist evenly spaced.
	var length := 0.0
	for i in range(1, n):
		length += path[i].distance_to(path[i - 1])
	var turns := maxf(1.0, length / 90.0)
	# 1. Smoke halo: puffs drift outwards and curl over time.
	if halo > 0.0:
		for i in range(0, n, 2):
			var env := envs[i]
			var h := _hash(seed_v * 131 + i)
			var drift := sin(clock * 0.9 + h * TAU) * amp * 1.6
			var lift := Vector2(cos(clock * 0.6 + h * 9.0), sin(clock * 0.7 + h * 7.0)) * amp * 0.6
			var p := path[i] + nrm[i] * drift + lift
			SoulArt.glow(ci, p, amp * (2.6 + 1.4 * h) * (0.5 + 0.5 * env), Color(color.darkened(0.1), 0.09 * halo * alpha * env))
	# 2. Twisting strands (a projected helix, each with its own radius/phase).
	for s in strands:
		var sh := _hash(seed_v * 17 + s * 3)
		var radius := amp * (0.45 + 0.75 * sh)
		var phase := float(s) / strands * TAU + sh * 2.0
		var speed := 2.2 + sh * 2.5
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in n:
			var f := float(i) / (n - 1)
			var env := envs[i]
			var w := sin(f * turns * TAU + phase - clock * speed)
			var wob := 0.35 * sin(f * turns * TAU * 2.3 + clock * 3.1 + sh * 6.0)
			pts.append(path[i] + nrm[i] * (w + wob) * radius * ((0.25 + 0.75 * env) * (1.6 if source else 1.0)))
			# Strands brighten where they cross the centre (front of the helix).
			var front := 1.0 - absf(w)
			var c := color.lerp(hot, front * 0.6)
			cols.append(Color(c, (0.28 + 0.55 * front) * minf(1.0, env) * alpha))
		ci.draw_polyline_colors(pts, cols, (1.4 + 2.0 * sh) * (1.3 if source else 1.0), true)
	# 3. Hot core tapering to points at both ends.
	var core := PackedColorArray()
	for i in n:
		var f := float(i) / (n - 1)
		# From the source the core only condenses as the strands converge.
		var ca := pow(sin(PI * f), 0.6) if not source else smoothstep(0.1, 0.55, f) * (1.0 - smoothstep(0.92, 1.0, f) * 0.6)
		core.append(Color(hot, 0.85 * ca * alpha))
	ci.draw_polyline_colors(path, core, width, true)
	var core2 := PackedColorArray()
	for i in n:
		var f := float(i) / (n - 1)
		var ca2 := pow(sin(PI * f), 1.5) if not source else smoothstep(0.25, 0.7, f) * (1.0 - smoothstep(0.92, 1.0, f) * 0.6)
		core2.append(Color(1, 1, 1, 0.6 * ca2 * alpha))
	ci.draw_polyline_colors(path, core2, maxf(1.0, width * 0.35), true)
	# 4. Sparkles: deterministic positions, twinkling in and out.
	if sparkle > 0.0:
		var count := int(n * 0.6 * sparkle)
		for k in count:
			var h1 := _hash(seed_v * 977 + k * 7)
			var h2 := _hash(seed_v * 389 + k * 13)
			var i := int(h1 * (n - 1))
			var tw := sin(clock * (3.0 + h2 * 5.0) + h2 * TAU)
			if tw < 0.3:
				continue
			var p := path[i] + nrm[i] * (h2 - 0.5) * amp * 4.0
			var r := (1.5 + 2.5 * h2) * tw
			var sc := Color(hot.lightened(0.3), 0.9 * tw * alpha)
			ci.draw_line(p - Vector2(r * 2.2, 0), p + Vector2(r * 2.2, 0), sc, 1.0, true)
			ci.draw_line(p - Vector2(0, r * 2.2), p + Vector2(0, r * 2.2), sc, 1.0, true)
			SoulArt.glow(ci, p, r * 3.5, Color(hot, 0.35 * tw * alpha))

## Jagged lightning channel along a path, with short forks.
static func lightning(ci: CanvasItem, path: PackedVector2Array, clock: float, color: Color, jag: float, width: float, alpha: float, seed_v: int) -> void:
	var n := path.size()
	if n < 2:
		return
	var nrm := _normals(path)
	var r := RandomNumberGenerator.new()
	r.seed = seed_v + int(clock * 22.0)
	var pts := PackedVector2Array()
	@warning_ignore("integer_division")
	var step := maxi(1, n / 12)
	var idx: Array[int] = []
	for i in range(0, n, step):
		idx.append(i)
	if idx.back() != n - 1:
		idx.append(n - 1)
	for k in idx.size():
		var i: int = idx[k]
		var f := float(i) / (n - 1)
		pts.append(path[i] + nrm[i] * r.randf_range(-jag, jag) * sin(PI * f))
	var hot := color.lightened(0.55)
	ci.draw_polyline(pts, Color(color, 0.25 * alpha), width * 3.5, true)
	ci.draw_polyline(pts, Color(hot, 0.95 * alpha), width, true)
	ci.draw_polyline(pts, Color(1, 1, 1, 0.8 * alpha), maxf(1.0, width * 0.35), true)
	for k in range(1, pts.size() - 1):
		if r.randf() < 0.45:
			var dir := (pts[k + 1] - pts[k - 1]).normalized().rotated(r.randf_range(-1.2, 1.2))
			var br := PackedVector2Array([pts[k]])
			var q := pts[k]
			for j in 3:
				q += dir.rotated(r.randf_range(-0.7, 0.7)) * r.randf_range(10, 24)
				br.append(q)
			ci.draw_polyline(br, Color(hot, 0.6 * alpha), maxf(1.0, width * 0.45), true)

## Hand magic: wisps of aura smoke slithering along a path. Two or three
## soft-edged translucent ribbons wind around each other on a travelling
## S-wave (thick and billowing at the source, narrowing to a soft point at
## the leading head), smoke puffs flow along it and drift off its sides, and
## a gentle glow marks the head. No hard lines, so it reads as smoke.
## opts: amp (px), alpha, seed, ribbons, speed
static func smoke_stream(ci: CanvasItem, path: PackedVector2Array, clock: float, color: Color, opts: Dictionary = {}) -> void:
	var n := path.size()
	if n < 2:
		return
	var amp := float(opts.get("amp", 14.0))
	var alpha := float(opts.get("alpha", 1.0))
	var seed_v := int(opts.get("seed", 0))
	var ribbons := int(opts.get("ribbons", 3))
	var speed := float(opts.get("speed", 1.0))
	var nrm := _normals(path)
	var rid := ci.get_canvas_item()
	var idx := SoulArt._strip_indices(n)
	# 1. Soft smoke body: puffs flowing from source to head (one glow batch).
	var puffs := 18
	for k in puffs:
		var h := _hash(seed_v * 37 + k)
		var f := fmod(float(k) / puffs + clock * 0.45 * speed + h * 0.3, 1.0)
		var i := int(f * (n - 1))
		var width := amp * (1.5 * pow(1.0 - f, 0.7) + 0.35)
		var drift := sin(clock * 1.7 + h * 9.0) * width * 0.6
		var p := path[i] + nrm[i] * drift + Vector2(0, -8.0 * f * sin(clock + h * 5.0))
		var keep_f := 1.0 - smoothstep(0.45, 0.85, f)   # smoke gives way to the threads
		SoulArt.glow(ci, p, width * (1.6 + 0.6 * h) * (0.5 + 0.5 * keep_f), Color(color, 0.22 * alpha * (0.45 + 0.55 * sin(PI * f)) * keep_f))
	# 2. Slithering ribbons, soft at the edges (centre-bright triangle strips).
	for r in ribbons:
		var ph := float(r) * TAU / ribbons + float(seed_v % 13)
		var le := PackedVector2Array()
		var mid := PackedVector2Array()
		var ri := PackedVector2Array()
		var ce := PackedColorArray()
		var cm := PackedColorArray()
		for i in n:
			var f := float(i) / (n - 1)
			var slither := sin(f * TAU * 1.6 - clock * 4.2 * speed + ph) * amp * (0.35 + 0.45 * (1.0 - f))
			var w := amp * (1.25 * pow(1.0 - f, 0.75) + 0.12) * (1.0 - smoothstep(0.8, 1.0, f) * 0.9) \
				* (1.0 + 0.25 * sin(clock * 5.0 + f * 9.0 + ph))
			var c := path[i] + nrm[i] * slither
			le.append(c + nrm[i] * w)
			mid.append(c)
			ri.append(c - nrm[i] * w)
			ce.append(Color(color, 0.0))
			var a := alpha * (0.46 + 0.16 * sin(f * 7.0 - clock * 3.0 + ph)) * smoothstep(0.0, 0.08, f + 0.03) \
				* (1.0 - smoothstep(0.45, 0.88, f))
			cm.append(Color(color.lightened(0.25 * f), a))
		RenderingServer.canvas_item_add_triangle_array(rid, idx, le + mid, ce + cm)
		RenderingServer.canvas_item_add_triangle_array(rid, idx, mid + ri, cm + ce)
	# 3. The smoke condenses into ghost-silk threads that carry on to the
	# target (they take over from ~40% of the way along).
	var from_i := int((n - 1) * 0.38)
	if n - from_i >= 3:
		stroke(ci, path.slice(from_i), clock, color, {"strands": 5, "amp": amp * 0.45, "width": maxf(1.5, amp * 0.18),
			"halo": 0.6, "sparkle": 0.5, "seed": seed_v, "alpha": alpha})
	# 4. The head: a soft bright knot leading the way.
	var head := path[n - 1]
	SoulArt.glow(ci, head, amp * 1.6, Color(color, 0.4 * alpha))
	SoulArt.glow(ci, head, amp * 0.6, Color(color.lightened(0.5), 0.7 * alpha))
