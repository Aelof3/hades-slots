class_name FocusAura
extends Control
## Keyboard/controller focus indicator for the whole game: instead of an
## outline box, the focused control gets a very thin line of light-blue
## ghost-fire hugging its edge, with short spiky wisps billowing outward and a
## few sparks (shaders/focus_aura.gdshader). It is drawn over the control but
## never inside it, so transparent corners never show a box. One instance
## lives on the root and follows the viewport's focus. Cards draw their own
## aura (CardAura) and are skipped.

const SHADER := preload("res://shaders/focus_aura.gdshader")
const REACH := 12.0
const MARGIN := 30.0

var _target: Control = null
var _holder: Node2D          # carries the focused control's full transform
var _fire: ColorRect
var _mat: ShaderMaterial
var _clock := 0.0
var _a := 0.0

func _ready() -> void:
	top_level = true
	z_index = 90
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Run after tweens/feedback have moved the control this frame.
	process_priority = 100
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("margin", MARGIN)
	_mat.set_shader_parameter("reach", REACH)
	_holder = Node2D.new()
	_holder.top_level = true
	add_child(_holder)
	_fire = ColorRect.new()
	_fire.material = _mat
	_fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(_fire)
	get_viewport().gui_focus_changed.connect(func(c: Control) -> void:
		if c != _target:
			_a = 0.0
		_target = c)

func _process(delta: float) -> void:
	var calm := bool(Persist.settings.get("reduced_motion", false)) or bool(Persist.settings.get("reduced_flashes", false))
	_clock += delta * (0.35 if calm else 1.0)
	var shown := _target != null and is_instance_valid(_target) and _target.is_visible_in_tree() and _target.has_focus() \
		and not _target.has_meta("card")
	if not shown:
		_a = 0.0
		visible = false
		return
	visible = true
	_a = minf(1.0, _a + delta * 6.0)
	# The flame lives in the control's own space: its global transform
	# (hover/press scale, camera zoom, tilt and skew) is copied exactly.
	_holder.global_transform = _target.get_global_transform()
	var sz := _target.size
	_fire.position = -Vector2(MARGIN, MARGIN)
	_fire.size = sz + Vector2(MARGIN, MARGIN) * 2.0
	_mat.set_shader_parameter("rect_size", _fire.size)
	# Rounded corners roughly follow chamfered button ends.
	_mat.set_shader_parameter("corner", clampf(sz.y * 0.22, 3.0, 12.0))
	_set_art()
	_mat.set_shader_parameter("clock", _clock)
	_mat.set_shader_parameter("strength", 0.75 * _a * (0.7 if calm else 1.0))
	_mat.set_shader_parameter("sparks", 0.6 * _a)

## Hands the shader the control's current nine-patch texture (when it has
## one) so the flame follows the art's silhouette.
func _set_art() -> void:
	var sb: StyleBox = null
	if _target is BaseButton:
		var b := _target as BaseButton
		var st := "disabled" if b.disabled else ("pressed" if b.is_pressed() and b.toggle_mode else ("hover" if b.is_hovered() else "normal"))
		sb = _target.get_theme_stylebox(st)
	elif _target is LineEdit:
		sb = _target.get_theme_stylebox("normal")
	var tsb := sb as StyleBoxTexture
	if tsb == null or tsb.texture == null or tsb.region_rect.size != Vector2.ZERO:
		_mat.set_shader_parameter("use_tex", false)
		return
	_mat.set_shader_parameter("use_tex", true)
	_mat.set_shader_parameter("art", tsb.texture)
	_mat.set_shader_parameter("art_size", Vector2(tsb.texture.get_size()))
	_mat.set_shader_parameter("art_margins", Vector4(tsb.texture_margin_left, tsb.texture_margin_top, tsb.texture_margin_right, tsb.texture_margin_bottom))
	_mat.set_shader_parameter("ctrl_size", _target.size)
