class_name CursorManager
extends Node
## The game's custom cursors (assets/ui/cursors, sliced by tools/slice_cursors.gd):
##   arrow       normal / hover (over an enabled button) / pressed (mouse held)
##               / unavailable (over a disabled button) - swapped live
##   pointing    skeletal pointing finger (reels and other clickables)
##   drag        skeletal grabbing hand (the lever)
##   ibeam       text caret (seed field, search)
##   cross       targeting reticle (choosing wheels/tiles for an upgrade)
##   forbidden   unavailable
## One instance lives on the root. Only changes the OS cursor when needed.

const DIR := "res://assets/ui/cursors/"
var _tex: Dictionary = {}
var _hot: Dictionary = {}
var _arrow := ""

func _ready() -> void:
	process_priority = 100
	var f := FileAccess.open(DIR + "cursors.json", FileAccess.READ)
	if f == null:
		return
	_hot = JSON.parse_string(f.get_as_text())
	for k: String in _hot:
		_tex[k] = load(DIR + k + ".png")
	_use(Input.CURSOR_POINTING_HAND, "point")
	_use(Input.CURSOR_DRAG, "grab")
	_use(Input.CURSOR_CAN_DROP, "grab")
	_use(Input.CURSOR_MOVE, "grab")
	_use(Input.CURSOR_IBEAM, "caret")
	_use(Input.CURSOR_CROSS, "target")
	_use(Input.CURSOR_FORBIDDEN, "unavailable")
	_arrow_as("normal")

func _use(shape: Input.CursorShape, name: String) -> void:
	if _tex.has(name):
		var h: Array = _hot[name]
		Input.set_custom_mouse_cursor(_tex[name], shape, Vector2(float(h[0]), float(h[1])))

func _arrow_as(name: String) -> void:
	if name == _arrow:
		return
	_arrow = name
	_use(Input.CURSOR_ARROW, name)

func _process(_d: float) -> void:
	if _tex.is_empty():
		return
	var over := get_viewport().gui_get_hovered_control()
	var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var want := "pressed" if down else "normal"
	if over is BaseButton:
		if (over as BaseButton).disabled:
			want = "unavailable"
		elif not down:
			want = "hover"
	_arrow_as(want)

## Hand the OS cursors back before shutdown so their textures are released.
func _exit_tree() -> void:
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_DRAG, Input.CURSOR_CAN_DROP,
			Input.CURSOR_MOVE, Input.CURSOR_IBEAM, Input.CURSOR_CROSS, Input.CURSOR_FORBIDDEN]:
		Input.set_custom_mouse_cursor(null, shape)
