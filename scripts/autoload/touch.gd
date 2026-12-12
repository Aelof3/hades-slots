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
##  - Drag to scroll: a finger that moves inside a ScrollContainer scrolls it,
##    even when it started on a card or button (those would otherwise keep
##    the drag from ever reaching the list); the press it began is cancelled
##    so it never also clicks, and the list glides on after a fling.
##  - Android's Back button / back gesture acts as the pause / back action.

signal long_pressed(control: Control)
signal swiped(start: Vector2, delta: Vector2)

const SWIPE_MIN := 60.0
const SWIPE_TIME := 0.6

const ASSIST := 30.0          # px a tap may miss a button by and still hit it

const LONG_PRESS := 0.45
const SLOP := 14.0            # px a finger may drift and still count as held

var enabled := false

# Landscape phones and split-screen tablets have less physical height.
# Use the short edge in density-independent units, not raw pixel count.
var phone := false
var safe_rect := Rect2()
var _insets := Vector4.ZERO

func configure_canvas(host: Control) -> void:
	if not enabled:
		return
	var win := get_window()
	var pixels := Vector2(win.size)
	if pixels.x < 1 or pixels.y < 1:
		return
	var safe := Rect2(Vector2.ZERO, pixels)
	var density := 1.0
	if OS.has_feature("mobile"):
		var bounds := Rect2(DisplayServer.get_display_safe_area())
		bounds.position -= Vector2(win.position)
		if safe.intersects(bounds):
			safe = safe.intersection(bounds)
		density = maxf(1.0, DisplayServer.screen_get_scale()) if OS.has_feature("ios") else maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	phone = minf(safe.size.x, safe.size.y) / density < 600.0
	# Keep a full design canvas *inside* the cutout and home indicator.
	var units := maxf(1280.0 / safe.size.x, 720.0 / safe.size.y)
	var canvas := Vector2i((pixels * units).ceil())
	if canvas != win.content_scale_size:
		win.content_scale_size = canvas
	# Use the actual canvas scale after integer rounding. Only the interactive
	# layout is inset. Art and full-screen effects extend behind system UI.
	var logical := win.get_visible_rect().size
	var factor := logical / pixels
	var first := (safe.position * factor).floor()
	var last := ((pixels - safe.end) * factor).floor()
	safe_rect = Rect2(first, logical - first - last)
	host.offset_left = first.x
	host.offset_top = first.y
	host.offset_right = -last.x
	host.offset_bottom = -last.y
	_insets = Vector4(first.x, first.y, last.x, last.y)
	for layer in get_tree().get_nodes_in_group("screen_backdrops"):
		_extend_edges(layer)

## For layers parented to a safe-area-sized screen, never its buttons or HUD.
func full_bleed(layer: Control) -> void:
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if enabled:
		layer.add_to_group("screen_backdrops")
		_extend_edges(layer)

func _extend_edges(layer: Control) -> void:
	layer.offset_left = -_insets.x
	layer.offset_top = -_insets.y
	layer.offset_right = _insets.z
	layer.offset_bottom = _insets.w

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
var _sc: ScrollContainer = null   # the list under the finger
var _sc_dragging := false
var _sc_moved := 0.0
var _sc_vel := 0.0                # px/s, for the glide after a fling
var _sc_glide: ScrollContainer = null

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
	if _scroll_input(event):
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

## Drag-to-scroll. Returns true when the event was used (and swallowed).
func _scroll_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_sc = _scroll_at(mb.position)
			_sc_vel = 0.0
			_sc_dragging = false
			_sc_moved = 0.0
			_sc_glide = null
			return false
		if _sc_dragging:
			# The drag ends: glide on, and the release clicks nothing.
			_sc_glide = _sc
			_shift = Vector2.ZERO
			_sc_dragging = false
			_sc = null
			_down = false
			get_viewport().set_input_as_handled()
			return true
		_sc = null
		return false
	if event is InputEventMouseMotion and _sc != null and is_instance_valid(_sc):
		var mm := event as InputEventMouseMotion
		if not _sc_dragging:
			_sc_moved += absf(mm.relative.y)
			if _sc_moved <= SLOP:
				return false
			_sc_dragging = true
			_down = false
			_fired = false
			_hide_bubble()
			# Cancel the press the drag began on (a release far away
			# clicks nothing), so a scroll never also presses a button.
			var cancel := InputEventMouseButton.new()
			cancel.button_index = MOUSE_BUTTON_LEFT
			cancel.pressed = false
			cancel.position = Vector2(-10000, -10000)
			cancel.global_position = cancel.position
			_reposting = true
			get_viewport().push_input(cancel, true)
			_reposting = false
		_sc.scroll_vertical -= int(roundf(mm.relative.y))
		var dt := maxf(get_process_delta_time(), 0.001)
		_sc_vel = lerpf(_sc_vel, -mm.relative.y / dt, 0.4)
		get_viewport().set_input_as_handled()
		return true
	return false

## The innermost visible ScrollContainer (that can scroll) under a point.
func _scroll_at(at: Vector2) -> ScrollContainer:
	var found: ScrollContainer = null
	var modal := _top_modal(get_tree().root)
	var scope := modal if modal != null else get_tree().root
	for n in scope.find_children("*", "ScrollContainer", true, false):
		var sc := n as ScrollContainer
		if sc.is_visible_in_tree() and sc.get_global_rect().has_point(at) \
				and sc.get_v_scroll_bar().max_value > sc.get_v_scroll_bar().page + 1.0:
			if sc.get_v_scroll_bar().is_visible_in_tree() and sc.get_v_scroll_bar().get_global_rect().has_point(at):
				return null   # on the bar itself: let it work as a scroll bar
			found = sc
	return found

## The nudge that moves a tap at `at` onto the nearest button it just missed,
## or zero when it hit something that takes taps (or nothing is near).
func _assist(at: Vector2) -> Vector2:
	var scope: Node = get_tree().root
	var modal := _top_modal(scope)
	if modal != null:
		scope = modal
	var best := ASSIST
	var shift := Vector2.ZERO
	for sb in get_tree().root.find_children("*", "ScrollBar", true, false):
		if (sb as Control).is_visible_in_tree() and (sb as Control).get_global_rect().grow(6.0).has_point(at):
			return Vector2.ZERO   # a scroll bar: leave the touch where it is
	for c: Control in _targets(scope, []):
		var r := c.get_global_rect()
		var parent := c.get_parent()
		while parent is Control:
			if parent.clip_contents:
				r = r.intersection(parent.get_global_rect())
			parent = parent.get_parent()
		if not r.has_area():
			continue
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
	if _sc_glide != null and is_instance_valid(_sc_glide) and absf(_sc_vel) > 20.0:
		_sc_glide.scroll_vertical += int(roundf(_sc_vel * delta))
		_sc_vel *= pow(0.04, delta)   # eases to a stop in about a second
	elif _sc_glide != null:
		_sc_glide = null
		_sc_vel = 0.0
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
	var bounds := safe_rect if safe_rect.has_area() else get_viewport().get_visible_rect()
	var sz := _bubble.get_combined_minimum_size()
	var p := _at - Vector2(sz.x * 0.5, sz.y + 40)
	_bubble.position = p.clamp(bounds.position + Vector2(8, 8), bounds.end - sz - Vector2(8, 8))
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
