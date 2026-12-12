class_name ScreenBase
extends Control
## Shared chrome for menu-style screens: dimmed background, title, scroll body, back button.

var main: Node
var back_target := "menu"
var body: VBoxContainer

## The fixed 1280x720 design canvas (centred, over a covering background)
## with the shared chrome every menu window uses: the title banner centred at
## the top, an optional subtitle under it and the BACK plate at top left.
func chrome(title: String, subtitle: String = "") -> Control:
	var bgr := TextureRect.new()
	bgr.texture = UI.tex("res://assets/source/background.png")
	Touch.full_bleed(bgr)
	bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bgr.modulate = Color(0.5, 0.45, 0.66)
	add_child(bgr)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var canvas := Control.new()
	var w := design_w()
	canvas.custom_minimum_size = Vector2(w, design_h())
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(canvas)
	# Title banner, centred (long titles widen it both ways).
	var top := CenterContainer.new()
	top.position = Vector2(0, 8)
	top.size = Vector2(w, 54)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UI.sbox("setup/title_banner", Color.WHITE, Vector4(30, -2, 30, 0)))
	banner.custom_minimum_size = Vector2(480, 54)
	var th := UI.heading(title, 32)
	# The banner sits above a fixed subtitle line: the title grows only a little.
	th.add_theme_font_size_override("font_size", UI.fs_cap(32, 1.1))
	banner.add_child(th)
	top.add_child(banner)
	canvas.add_child(top)
	if subtitle != "":
		var sub := UI.label(subtitle, 17, Color("#d8cdee"))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.position = Vector2(200, 72)
		sub.size = Vector2(w - 400, 26)
		UI.fit_width(sub, w - 400)
		sub.size = Vector2(w - 400, 26)   # keep the full width: centred under the title
		canvas.add_child(sub)
	var back := UI.button("BACK", go_back)
	plate_button(back, "setup/back_button", 17)
	back.position = Vector2(30, 16)
	back.size = Vector2(175, 60) if Touch.enabled else Vector2(150, 38)
	canvas.add_child(back)
	back.set_meta("back", true)
	_back_btn = back
	return canvas

var _back_btn: Button
## Wide screens (the grimoires) stretch their canvas across wider-than-16:9
## displays (phones), up to MAX_W, instead of staying 1280 wide.
var wide := false
var fixed_body := false
const MAX_W := 1680.0

func design_h() -> float:
	return maxf(720.0, floorf(size.y)) if Touch.enabled else 720.0

func design_w() -> float:
	if not wide:
		return 1280.0
	return clampf(floorf(size.x), 1280.0, MAX_W)

## Skins a button with one of the screen-sheet plates.
func plate_button(b: Button, piece: String, p_size: int) -> void:
	b.add_theme_stylebox_override("normal", UI.sbox(piece))
	b.add_theme_stylebox_override("hover", UI.sbox(piece, UI.HOVER_MOD))
	b.add_theme_stylebox_override("pressed", UI.sbox(piece, UI.PRESS_MOD))
	b.add_theme_stylebox_override("hover_pressed", UI.sbox(piece, UI.PRESS_MOD))
	b.add_theme_stylebox_override("focus", UI.sbox(piece, UI.HOVER_MOD))
	b.add_theme_font_override("font", UI.title_font())
	b.add_theme_font_size_override("font_size", UI.fs(p_size))
	b.add_theme_color_override("font_color", Color("#e8dcff"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	UI.use_display(b)

## A menu window: the shared chrome plus one scrolling panel (`body`) of the
## given width filling the rest of the canvas.
func build(title: String, width: int = 1000, subtitle: String = "") -> void:
	wide = Touch.enabled
	var canvas := chrome(title, subtitle)
	if Touch.enabled:
		width = mini(int(design_w()) - 60, width + 220)
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", UI.sbox("setup/briefing_panel", Color.WHITE, Vector4(16, 22, 12, 12)))
	page.position = Vector2((design_w() - width) * 0.5, 112)
	page.size = Vector2(width, design_h() - 136)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body = UI.vbox(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	page.add_child(scroll)
	canvas.add_child(page)
	if not (Touch.enabled and fixed_body):
		_pad_scroll_end.call_deferred()
	_back_btn.grab_focus.call_deferred()

## Room after the last item of a scrolling page, so it can scroll clear of
## the bottom edge (on phones the system gesture bar lives there).
func _pad_scroll_end() -> void:
	if body == null or not is_instance_valid(body):
		return
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 72 if Touch.enabled else 24)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(pad)

func go_back() -> void:
	if back_target == "menu" or Game.run == null:
		main.show_screen("menu")
	else:
		main.go_to_run()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		# Back (Esc, Android Back): close an open dialog first.
		if UI.close_top_modal(self):
			return
		go_back()
