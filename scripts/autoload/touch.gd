extends Node
## Touch support (phones and tablets; forced on desktop with --touch for
## testing). Touch arrives as emulated mouse input, so taps already work as
## clicks; this adds what a finger cannot do:
##  - Long-press (LONG_PRESS s without moving) stands in for hover and the
##    right button: the pressed control (or an ancestor) runs `long_press()`
##    if it has one (a reel opens its inspector), else shows its tooltip in a
##    bubble by the finger. The release that follows is swallowed, so a long
##    press never also taps.
##  - Swipes (a quick flick of SWIPE_MIN px within SWIPE_TIME s) are reported
##    with `swiped(start, delta)`; screens use them as gestures (gameplay:
##    swipe a reel up/down to nudge it, swipe down on the machine to pull the
##    lever). The release of a swipe is swallowed so it never also taps.
##  - Android's Back button / back gesture acts as the pause / back action.

signal long_pressed(control: Control)
signal swiped(start: Vector2, delta: Vector2)

const SWIPE_MIN := 60.0
const SWIPE_TIME := 0.6

const LONG_PRESS := 0.45
const SLOP := 14.0            # px a finger may drift and still count as held

var enabled := false
var _down := false
var _t := 0.0
var _at := Vector2.ZERO
var _fired := false
var _start := Vector2.ZERO
var _start_ms := 0
var _bubble: PanelContainer
var _bubble_label: Label
var _layer: CanvasLayer
var _bubble_tw: Tween

func _ready() -> void:
	enabled = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 127
	add_child(_layer)

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_down = true
			_fired = false
			_t = 0.0
			_at = mb.position
			_start = mb.position
			_start_ms = Time.get_ticks_msec()
			_hide_bubble()
		else:
			_down = false
			var d := mb.position - _start
			if not _fired and d.length() >= SWIPE_MIN and Time.get_ticks_msec() - _start_ms <= int(SWIPE_TIME * 1000.0):
				# A swipe: report it, and do not let the release tap.
				get_viewport().set_input_as_handled()
				swiped.emit(_start, d)
				return
			if _fired:
				# The long press already acted: no tap on release.
				get_viewport().set_input_as_handled()
				_fired = false
	elif event is InputEventMouseMotion and _down:
		if (event as InputEventMouseMotion).position.distance_to(_at) > SLOP:
			_down = false

func _process(delta: float) -> void:
	if not _down or _fired:
		return
	_t += delta
	if _t >= LONG_PRESS:
		_fired = true
		_long_press()

func _long_press() -> void:
	var c := get_viewport().gui_get_hovered_control()
	var tip := ""
	while c != null:
		if c.has_method("long_press"):
			c.call("long_press")
			long_pressed.emit(c)
			Input.vibrate_handheld(25)
			return
		if tip == "" and c.tooltip_text != "":
			tip = c.tooltip_text
			break
		c = c.get_parent() as Control
	if tip != "":
		Input.vibrate_handheld(15)
		_show_bubble(tip)
	else:
		_fired = false   # nothing to show: let the release tap as usual

## A tooltip bubble above the finger (inside the screen), gone after a while
## or at the next touch.
func _show_bubble(text: String) -> void:
	if _bubble == null:
		_bubble = PanelContainer.new()
		_bubble.add_theme_stylebox_override("panel", UI.skin("panel_square"))
		_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bubble_label = UI.label("", 16)
		_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bubble_label.custom_minimum_size = Vector2(320, 0)
		_bubble.add_child(_bubble_label)
		_layer.add_child(_bubble)
	_bubble_label.text = text
	_bubble.size = Vector2.ZERO
	_bubble.reset_size()
	var vs := get_viewport().get_visible_rect().size
	var sz := _bubble.get_combined_minimum_size()
	var p := _at - Vector2(sz.x * 0.5, sz.y + 40)
	_bubble.position = p.clamp(Vector2(8, 8), vs - sz - Vector2(8, 8))
	_bubble.visible = true
	_bubble.modulate.a = 0.0
	if _bubble_tw:
		_bubble_tw.kill()
	_bubble_tw = create_tween()
	_bubble_tw.tween_property(_bubble, "modulate:a", 1.0, 0.12)
	_bubble_tw.tween_interval(3.5)
	_bubble_tw.tween_property(_bubble, "modulate:a", 0.0, 0.4)
	_bubble_tw.tween_callback(_hide_bubble)

func _hide_bubble() -> void:
	if _bubble != null:
		_bubble.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android Back: the same as Esc (pause / back).
		var ev := InputEventAction.new()
		ev.action = "pause"
		ev.pressed = true
		Input.parse_input_event(ev)
		var up := InputEventAction.new()
		up.action = "pause"
		up.pressed = false
		Input.parse_input_event(up)
