class_name ScreenBase
extends Control
## Shared chrome for menu-style screens: dimmed background, title, scroll body, back button.

var main: Node
var back_target := "menu"
var body: VBoxContainer

func build(title: String, width: int = 1000) -> void:
	var bgr := TextureRect.new()
	bgr.texture = UI.tex("res://assets/source/background.png")
	bgr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bgr.modulate = Color(0.5, 0.45, 0.65)
	add_child(bgr)
	var v := UI.vbox(8)
	v.custom_minimum_size = Vector2(width, 640)
	var head := UI.hbox(16)
	head.add_child(UI.banner(title, 26))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var back := UI.button("Back [%s]" % Prefs.key_label("pause"), go_back, 150)
	back.icon = UI.ui_tex("btn_left")
	head.add_child(back)
	v.add_child(head)
	v.add_child(UI.divider())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body = UI.vbox(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	v.add_child(UI.panel(scroll, Color(UI.PANEL, 0.92)))
	(v.get_child(2) as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	UI.center_in(self, v)
	back.grab_focus.call_deferred()

func go_back() -> void:
	if back_target == "menu" or Game.run == null:
		main.show_screen("menu")
	else:
		main.go_to_run()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		go_back()
