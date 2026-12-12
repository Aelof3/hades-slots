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
##  - Tap assist: a tap that just misses a button (within ASSIST px of it, and
##    on nothing else that takes taps) lands on the nearest one, so small
##    controls are easier to hit with a finger. Inside an open dialog only the
##    dialog's own buttons count.
##  - Android's Back button / back gesture acts as the pause / back action.

signal long_pressed(control: Control)
signal swiped(start: Vector2, delta: Vector2)

const SWIPE_MIN := 60.0
const SWIPE_TIME := 0.6

const ASSIST := 30.0          # px a tap may miss a button by and still hit it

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
var _shift := Vector2.ZERO    # tap-assist offset applied until the release
## A swipe handler sets this when it acted on the swipe; only then is the
## release swallowed (scroll lists and everything else see it normally).
var swipe_used := false

func _ready() -> void:
	enabled = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 127
	add_child(_layer)

var _reposting := false

func _input(event: InputEvent) -> void:
	if not enabled or _reposting:
		return
	var left := event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if left and (event as InputEventMouseButton).pressed:
		_shift = _assist((event as InputEventMouseButton).position)
	var ev := event
	if _shift != Vector2.ZERO and (left or event is InputEventMouseMotion):
		# Tap assist: the GUI must see the moved copy, not this event.
		ev = event.duplicate()
		(ev as InputEventMouse).position += _shift
		(ev as InputEventMouse).global_position += _shift
		if left and not (ev as InputEventMouseButton).pressed:
			_shift = Vector2.ZERO
		get_viewport().set_input_as_handled()
	var swallow := _track(ev, left)
	if ev != event:
		if not swallow:
			_reposting = true
			get_viewport().push_input(ev, true)
			_reposting = false
	elif swallow:
		get_viewport().set_input_as_handled()

## Long-press / swipe bookkeeping; true when the event must not reach the GUI
## (the release of a swipe or of a long press that already acted).
func _track(event: InputEvent, left: bool) -> bool:
	if left:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_down = true
			_fired = false
			_t = 0.0
			_at = mb.position
			_start = mb.position
			_start_ms = Time.get_ticks_msec()
			_hide_bubble()
			return false
		_down = false
		var d := mb.position - _start
		if not _fired and d.length() >= SWIPE_MIN and Time.get_ticks_msec() - _start_ms <= int(SWIPE_TIME * 1000.0):
			swipe_used = false
			swiped.emit(_start, d)
			if swipe_used:
				return true
		if _fired:
			_fired = false
			return true
	elif event is InputEventMouseMotion and _down:
		if (event as InputEventMouseMotion).position.distance_to(_at) > SLOP:
			_down = false
	return false

## The nudge that moves a tap at `at` onto the nearest button it just missed,
## or zero when it hit something that takes taps (or nothing is near).
func _assist(at: Vector2) -> Vector2:
	var scope: Node = get_tree().root
	var modal := _top_modal(scope)
	if modal != null:
		scope = modal
	var best := ASSIST
	var shift := Vector2.ZERO
	for c: Control in _targets(scope, []):
		var r := c.get_global_rect()
		if r.has_point(at):
			return Vector2.ZERO
		var nearest := at.clamp(r.position + Vector2(2, 2), r.end - Vector2(2, 2))
		var d := nearest.distance_to(at)
		if d < best:
			best = d
			shift = nearest - at
	return shift

## Visible controls that take taps: buttons, fields, sliders and scripted
## widgets with their own input (reels, cards).
func _targets(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is CanvasLayer and c != _layer:
			continue
		if not (c is Control):
			if c is CanvasItem and not (c as CanvasItem).visible:
				continue
			_targets(c, out)
			continue
		var ctl := c as Control
		if not ctl.visible:
			continue
		if ctl.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			var takes := ctl is BaseButton or ctl is LineEdit or ctl is Range and not (ctl is ScrollBar) \
				or _own_input(ctl) or not ctl.gui_input.get_connections().is_empty()
			if takes and not (ctl is BaseButton and (ctl as BaseButton).disabled):
				out.append(ctl)
		_targets(ctl, out)
	return out

var _input_scripts := {}

## Whether a scripted control handles input itself (its script, or a script it
## extends, defines _gui_input): reels, cards and the like.
func _own_input(ctl: Control) -> bool:
	var sc := ctl.get_script() as Script
	if sc == null:
		return false
	if not _input_scripts.has(sc):
		var has := false
		var s := sc
		while s != null and not has:
			for m: Dictionary in s.get_script_method_list():
				if String(m["name"]) == "_gui_input":
					has = true
					break
			s = s.get_base_script()
		_input_scripts[sc] = has
	return bool(_input_scripts[sc])

## The node holding the top-most open dialog (a UI.dim_overlay), if any.
func _top_modal(root: Node) -> Node:
	var found: Node = null
	for c in root.get_children():
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c.has_meta("modal_dim") and not c.is_queued_for_deletion():
			found = c.get_parent()
		var deeper := _top_modal(c)
		if deeper != null:
			found = deeper
	return found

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
