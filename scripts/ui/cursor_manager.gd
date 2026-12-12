class_name CursorManager
extends CanvasLayer
## The game's custom cursors (assets/ui/cursors, sliced by tools/slice_cursors.gd):
##   arrow       normal / hover (over an enabled button) / pressed (mouse held)
##               / unavailable (over a disabled button) - swapped live
##   pointing    skeletal pointing finger (reels and other clickables)
##   drag        skeletal grabbing hand (the lever)
##   ibeam       text caret (seed field, search)
##   cross       targeting reticle (choosing wheels/tiles for an upgrade)
##   forbidden   unavailable
## Drawn in software: the OS pointer is hidden over the window and a sprite on
## the topmost layer follows the mouse. (OS custom cursors were unreliable:
## macOS put its own arrow back as soon as the mouse moved.) The shape comes
## from the hovered control's mouse_default_cursor_shape, as usual.
## One instance lives on the root.

const DIR := "res://assets/ui/cursors/"
const SHAPES := {
	Input.CURSOR_POINTING_HAND: "point", Input.CURSOR_DRAG: "grab", Input.CURSOR_CAN_DROP: "grab",
	Input.CURSOR_MOVE: "grab", Input.CURSOR_IBEAM: "caret", Input.CURSOR_CROSS: "target",
	Input.CURSOR_FORBIDDEN: "unavailable",
}
var _tex: Dictionary = {}
var _hot: Dictionary = {}
var _arrow := ""   # the cursor shown (kept under this name for the screenshot tour)
var _sprite: TextureRect
var _inside := true
# Automated runs (smoke tour, screenshots, the sizzle reel) keep the OS
# pointer and never draw the sprite, so captures stay clean.
var _auto := OS.get_cmdline_user_args().has("--smoke")
# Touch devices have no pointer to draw (Touch autoload decides).
var _touch := false

func _ready() -> void:
	layer = 128
	_touch = Touch.enabled
	if _touch:
		_auto = true
	process_priority = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open(DIR + "cursors.json", FileAccess.READ)
	if f == null:
		return
	_hot = JSON.parse_string(f.get_as_text())
	for k: String in _hot:
		_tex[k] = load(DIR + k + ".png")
	_sprite = TextureRect.new()
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)
	if not _auto:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	get_window().mouse_entered.connect(func() -> void: _inside = true)
	get_window().mouse_exited.connect(func() -> void: _inside = false)
	_show("normal")

func _show(p_name: String) -> void:
	if p_name == _arrow or not _tex.has(p_name):
		return
	_arrow = p_name
	_sprite.texture = _tex[p_name]
	_sprite.size = (_tex[p_name] as Texture2D).get_size()

func _want() -> String:
	var over := get_viewport().gui_get_hovered_control()
	var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if over != null:
		var shape := over.get_cursor_shape(over.get_local_mouse_position())
		if SHAPES.has(shape):
			return String(SHAPES[shape])
	if over is BaseButton:
		if (over as BaseButton).disabled:
			return "unavailable"
		if not down:
			return "hover"
	return "pressed" if down else "normal"

func _process(_d: float) -> void:
	_follow()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_follow()

func _follow() -> void:
	if _tex.is_empty():
		return
	# Something (a dialog, a captured mouse) may have changed the mode.
	if not _auto and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_show(_want())
	var h: Array = _hot[_arrow]
	_sprite.position = (get_viewport().get_mouse_position() - Vector2(float(h[0]), float(h[1]))).round()
	_sprite.visible = _inside and not _auto

## Give the OS pointer back before shutdown.
func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
