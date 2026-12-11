class_name HandFlames
extends Control
## Ghost-fire on Hades' hands. The fire itself is a shader on each hand
## (HadesRig.set_hand_fire, shaders/hand_aura.gdshader) that uses the hand's
## silhouette as fuel, so the glow envelops the hand and flames rise out of
## it. This node drives its strength and colour (a faint smoulder at rest,
## `flare` to blaze in a spell's colour) and draws rising embers above the HUD.

const IDLE := 0.34
const TONGUES := 24

var rig: HadesRig
var _power := [IDLE, IDLE]        # left, right
var _color := [Color("#b79cf2"), Color("#b79cf2")]
var _embers: Array = []
var _clock := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if rig != null:
		_color = [rig.rest_hand(), rig.rest_hand()]
	_rng.randomize()

## hand: -1 both, 0 left, 1 right.
func flare(hand: int, color: Color, strength: float = 1.0) -> void:
	for i in 2:
		if hand < 0 or hand == i:
			_power[i] = maxf(float(_power[i]), strength)
			_color[i] = color

## Point at the top of a hand's flame (where spells leave from).
func crest(left: bool) -> Vector2:
	if rig == null:
		return Vector2.ZERO
	return rig.palm_canvas(left) + Vector2(0, -40.0 * (0.5 + float(_power[0 if left else 1])))

func _calm() -> bool:
	return bool(Persist.settings.get("reduced_flashes", false)) or bool(Persist.settings.get("reduced_motion", false))

func _process(delta: float) -> void:
	_clock += delta * (0.5 if bool(Persist.settings.get("reduced_motion", false)) else 1.0)
	if rig == null:
		return
	for i in 2:
		_power[i] = maxf(IDLE, float(_power[i]) - delta * 0.7)
		if float(_power[i]) <= IDLE + 0.01:
			_color[i] = (_color[i] as Color).lerp(rig.rest_hand(), delta * 2.0)
		# Embers rise off the flame tips; more when blazing.
		var rate := float(_power[i]) * 24.0 * delta
		while rate > 0.0 and _embers.size() < 160:
			if _rng.randf() > rate:
				break
			rate -= 1.0
			var p := _palm_here(i == 0) + Vector2(_rng.randf_range(-34, 34), _rng.randf_range(-50, 0) * float(_power[i]))
			_embers.append({"p": p, "v": Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-90, -40)), "life": _rng.randf_range(0.6, 1.4),
				"max": 1.4, "c": _color[i], "s": _rng.randf_range(1.2, 2.6), "ph": _rng.randf() * TAU})
	for i in 2:
		if rig.engulf > 0.01:
			_power[i] = maxf(float(_power[i]), 1.3 * rig.engulf)
			_color[i] = (_color[i] as Color).lerp(rig.engulf_color, rig.engulf)
		rig.set_hand_fire(i, float(_power[i]), _color[i])
	var keep: Array = []
	for e: Dictionary in _embers:
		e["life"] = float(e["life"]) - delta
		var v: Vector2 = e["v"]
		e["p"] = (e["p"] as Vector2) + (v + Vector2(sin(_clock * 4.0 + float(e["ph"])) * 14.0, 0)) * delta
		if float(e["life"]) > 0.0:
			keep.append(e)
	_embers = keep
	queue_redraw()

## A palm in this node's own coordinates (the world may be zoomed/tilted).
func _palm_here(left: bool) -> Vector2:
	return get_global_transform().affine_inverse() * rig.palm_global(left)

func _hash(i: int) -> float:
	var x := sin(float(i) * 91.3458 + 47.853) * 23421.631
	return x - floor(x)

func _draw() -> void:
	if rig == null:
		return
	for e: Dictionary in _embers:
		var a := clampf(float(e["life"]) / float(e["max"]), 0.0, 1.0)
		var c: Color = e["c"]
		SoulArt.glow(self, e["p"], float(e["s"]) * 4.0, Color(c, 0.35 * a))
		draw_circle(e["p"], float(e["s"]) * 0.7, Color(c.lightened(0.6), 0.9 * a))
