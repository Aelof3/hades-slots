class_name SoulFlow
extends Control
## Moving souls for presentation: light pulses through the iron intake,
## wispy souls inside the glass chutes, and refunds flowing back. Each soul
## follows one continuous path through the gate and into its afterlife.
## soul_arrived fires only at the final destination, with no duplicate sprite.
## Visual only. `send(route, n, dur, total)` sends one soul per soul when
## total <= MAX_SHOWN; bigger batches split the total across MAX_SHOWN souls
## that grow with the value they carry. soul_arrived reports that value so
## the destination counter can tick up as souls land.

signal arrived(route: String)
signal soul_arrived(route: String, value: int)

const MAX_SHOWN := 40

var iron: Ironworks
var destinations: Dictionary = {}
var _parts: Array = []
var _t := 0.0
const COLORS := {"intake": Color("#9fe4ff"), "return": Color("#c8f4ff"), "elysium": Color("#fff2c0"), "asphodel": Color("#e0d4ff"), "tartarus": Color("#ffb0a0")}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Returns how many souls were actually launched (0: nothing will arrive).
func send(route: String, count: int, duration: float, total: int = 0) -> int:
	var shown := clampi(total if total > 0 else count, 0, MAX_SHOWN)
	if bool(Persist.settings.get("reduced_motion", false)):
		shown = mini(shown, 4)
	shown = mini(shown, maxi(0, 160 - _parts.size()))
	if shown <= 0:
		return 0
	# Stream them out over up to ~1.4s so a big haul reads as a big haul.
	var step := minf(0.09, 1.4 / float(shown))
	for i in shown:
		var v := 0
		if total > 0:
			@warning_ignore("integer_division")
			v = total / shown + (1 if i < total % shown else 0)
		_parts.append({"route": route, "f": 0.0, "delay": i * step,
			"dur": duration, "ph": randf() * 6.0, "last": i == shown - 1, "v": v})
	return shown

func busy() -> bool:
	return not _parts.is_empty()

func _point(route: String, f: float) -> Vector2:
	match route:
		"intake": return iron.intake_point(f)
		"return": return iron.intake_point(1.0 - f)
		"elysium", "asphodel", "tartarus":
			var index := ["elysium", "asphodel", "tartarus"].find(route)
			if f <= 0.62: return iron.chute_point(index, f / 0.62)
			var entry := iron.chute_point(index, 1.0)
			var goal: Vector2 = destinations.get(route, entry + Vector2(130, 0))
			var t := clampf((f - 0.62) / 0.38, 0, 1)
			var bend := entry + Vector2(75, -40 if route == "elysium" else 0)
			return entry.bezier_interpolate(bend, goal - Vector2(30, 0), goal, t)
	return Vector2.ZERO

func _process(delta: float) -> void:
	_t += delta
	if _parts.is_empty():
		return
	var keep: Array = []
	for p: Dictionary in _parts:
		if float(p["delay"]) > 0.0:
			p["delay"] = float(p["delay"]) - delta
			keep.append(p)
			continue
		p["f"] = float(p["f"]) + delta / maxf(0.05, float(p["dur"]))
		var route: String = p["route"]
		if route == "intake" or route == "return":
			iron.intake_glow = 1.0
		if float(p["f"]) >= 1.0:
			soul_arrived.emit(route, int(p.get("v", 0)))
			if bool(p["last"]):
				arrived.emit(route)
			continue
		keep.append(p)
	_parts = keep
	queue_redraw()

func _draw() -> void:
	# Batched: pipe glows, then all trails in one multiline, then every
	# spirit through SoulArt.draw_souls.
	var trails := PackedVector2Array()
	var tcols := PackedColorArray()
	var batch: Array = []
	var rm := bool(Prefs.s("reduced_motion"))
	var trail_a := 0.18 if bool(Prefs.s("reduced_flashes")) else 0.35
	for p: Dictionary in _parts:
		if float(p["delay"]) > 0.0:
			continue
		var f := float(p["f"])
		var route: String = p["route"]
		var pos := _point(route, f)
		var c: Color = COLORS.get(route, Color.WHITE)
		if route == "intake" or route == "return":
			# Inside the opaque iron pipe: only the soul's light shows through.
			SoulArt.glow(self, pos, 18, Color(c, 0.28))
			SoulArt.glow(self, pos, 7, Color(c, 0.5))
			continue
		if not rm:
			for j in range(1, 5):
				trails.append(_point(route, maxf(0.0, f - j * 0.022)))
				trails.append(_point(route, maxf(0.0, f - (j - 1) * 0.022)))
				tcols.append(Color(c, trail_a * (1.0 - j / 5.0)))
		var ahead := _point(route, minf(1.0, f + 0.03))
		var shrink := 1.0 - 0.5 * clampf((f - 0.68) / 0.32, 0, 1)
		var alpha := minf(1.0, (1.0 - f) / 0.12)
		# Souls carrying a share of a big batch are bigger.
		var big := 1.0 + clampf(log(maxf(1.0, float(p.get("v", 1)))) / log(10.0) * 0.3, 0.0, 0.9)
		batch.append([pos, ahead - pos, 8.0 * shrink * big, c, _t + float(p["ph"]), alpha])
	if not trails.is_empty():
		draw_multiline_colors(trails, tcols, 2.5)
	SoulArt.draw_souls(self, batch)
