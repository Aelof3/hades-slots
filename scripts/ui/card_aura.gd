class_name CardAura
extends Control
## Ghost-fire burning around a card's border in its rarity colour, the same
## look as Hades' hand fire (`shaders/card_aura.gdshader`: a fuel band along
## the frame, flames advected upward and broken up by noise). Intensity is
## proportional to rarity: commons smoulder, rares burn, epics lick high,
## legendaries blaze with embers flying off. Drawn behind the card
## (show_behind_parent) and stoked while the card is hovered or focused.

const SHADER := preload("res://shaders/card_aura.gdshader")
# strength, rise (px), wild, embers
const POWER := {
	"common": [0.22, 16.0, 0.5, 0],
	"rare": [0.42, 32.0, 0.8, 0],
	"epic": [0.6, 50.0, 1.1, 8],
	"legendary": [0.8, 72.0, 1.4, 16],
}

var color := Color.WHITE
## How far inside the card's rect its visible frame starts (CardFace borders
## sit ~6% in): the fire hugs the frame, not the rect, or an unlit gap
## between them reads as a dark box around the card.
var frame_inset := 0.0
var _p: Array = POWER["common"]
var _fire: ColorRect
var _mat: ShaderMaterial
var _clock := 0.0
var _hover := 0.0

static func attach(card: Control, rarity: String) -> CardAura:
	var a := CardAura.new()
	a.color = UI.rarity_color(rarity)
	a._p = POWER.get(rarity, POWER["common"])
	a.show_behind_parent = true
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(a)
	a.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return a

func _ready() -> void:
	_clock = randf() * 20.0
	var rise_max := maxf(float(_p[1]) * 1.8, 56.0)
	var m := rise_max + 28.0
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("flame_color", color)
	_mat.set_shader_parameter("core_color", color.lightened(0.7))
	_mat.set_shader_parameter("margin", m)
	# Wispy, uneven tongues rather than an even band; a lighter halo.
	_mat.set_shader_parameter("spiky", 0.75)
	_mat.set_shader_parameter("halo_amt", 0.45)
	_fire = ColorRect.new()
	_fire.material = _mat
	_fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fire)
	_fire.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fire.offset_left = -m + frame_inset
	_fire.offset_right = m - frame_inset
	_fire.offset_top = -m + frame_inset
	_fire.offset_bottom = m - frame_inset

func _calm() -> bool:
	return bool(Persist.settings.get("reduced_motion", false)) or bool(Persist.settings.get("reduced_flashes", false))

func _process(delta: float) -> void:
	var calm := _calm()
	_clock += delta * (0.35 if calm else 1.0)
	var card := get_parent() as Control
	var want := 0.0
	if card is BaseButton and ((card as BaseButton).is_hovered() or card.has_focus()) and not (card as BaseButton).disabled:
		want = 1.0
	_hover = move_toward(_hover, want, delta * (6.0 if want > _hover else 3.0))
	# Selected (hovered/focused): the fire flares up, at least to a rare's blaze.
	_mat.set_shader_parameter("rect_size", _fire.size)
	_mat.set_shader_parameter("clock", _clock)
	var base_s := float(_p[0])
	var base_r := float(_p[1])
	_mat.set_shader_parameter("strength", lerpf(base_s, maxf(base_s * 1.4, 0.7), _hover) * (0.7 if calm else 1.0))
	_mat.set_shader_parameter("rise", lerpf(base_r, maxf(base_r * 1.8, 56.0), _hover))
	_mat.set_shader_parameter("wild", (float(_p[2]) + 0.4 * _hover) * (0.5 if calm else 1.0))
	_mat.set_shader_parameter("sparks", _hover)
	if int(_p[3]) > 0 or _hover > 0.0:
		queue_redraw()

func _draw() -> void:
	# Embers flying off the top of epic and legendary cards.
	var n := int(_p[3])
	for k in n:
		var h1 := fmod(float(k) * 0.618 + 0.21, 1.0)
		var h2 := fmod(float(k) * 0.414 + 0.57, 1.0)
		var life := fmod(_clock * (0.35 + 0.35 * h2) + h1, 1.0)
		var x := h1 * size.x + sin(_clock * 2.0 + k) * 10.0 * life
		var q := Vector2(x, -life * (float(_p[1]) * 2.2 + 30.0))
		var a := sin(PI * life)
		SoulArt.glow(self, q, 7.0, Color(color, 0.45 * a))
		draw_circle(q, 1.6, Color(color.lightened(0.75), 0.9 * a))
	# Selected: bright light-blue motes spiralling up off the card.
	if _hover > 0.0:
		var cyan := Color("#8ff0ff")
		for k in 56:
			var h1 := fmod(float(k) * 0.754 + 0.11, 1.0)
			var h2 := fmod(float(k) * 0.329 + 0.43, 1.0)
			var life := fmod(_clock * (0.5 + 0.5 * h2) + h1, 1.0)
			var on_side := k % 3 != 0
			var x := (h1 * size.x) if not on_side else ((-6.0 - 14.0 * h2) if k % 2 == 0 else size.x + 6.0 + 14.0 * h2)
			var y0 := 0.0 if not on_side else h1 * size.y
			var q := Vector2(x + sin(_clock * 3.0 + k * 1.7) * 9.0, y0 - life * (70.0 + 40.0 * h2))
			var a := sin(PI * life) * _hover
			SoulArt.glow(self, q, 8.0 + 4.0 * h2, Color(cyan, 0.6 * a))
			draw_circle(q, 1.6 + 1.2 * h2, Color(0.9, 1.0, 1.0, 0.95 * a))
