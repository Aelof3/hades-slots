class_name GrimoireScreen
extends ScreenBase
## Shared "grimoire" layout for the reference/meta screens (Codex,
## Achievements, Underworld): a title banner + subtitle + Back plate, an
## optional chapter index on the left, and a framed page with a header (title,
## filter buttons, search) over a two-column grid of icon cards. Subclasses
## call build_grimoire() and fill pages in _fill_page(id) with _card()/_section().

const LIGHT := Color("#e8dcff")

var chapters: Array = []        # [id, name, icon]
var _chapter := ""
var _filter_val := ""           # cards with meta "filter" must match (empty = all)
var _page_title: Label
var _search: LineEdit
var _filters: HBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _index_btns: Dictionary = {}
var _index_box: VBoxContainer   # subclasses may add extras under the chapters
var _canvas: Control
var _screen_title := ""
var card_w := 446.0

func build_grimoire(title: String, subtitle: String, p_chapters: Array, with_search: bool = true) -> void:
	chapters = p_chapters
	_screen_title = title
	var bgr := TextureRect.new()
	bgr.texture = UI.tex("res://assets/source/background.png")
	bgr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bgr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bgr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bgr.modulate = Color(0.5, 0.45, 0.66)
	add_child(bgr)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(1280, 720)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_canvas)
	# Title banner, subtitle and back.
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UI.sbox("setup/title_banner", Color.WHITE, Vector4(30, -2, 30, 0)))
	banner.add_child(UI.heading(title, 32))
	banner.position = Vector2(400, 8)
	banner.size = Vector2(480, 54)
	_canvas.add_child(banner)
	var sub := UI.label(subtitle, 17, Color("#d8cdee"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(200, 64)
	sub.size = Vector2(880, 26)
	_canvas.add_child(sub)
	var back := UI.button("BACK", go_back)
	_plate_button(back, "setup/back_button", 17)
	back.position = Vector2(30, 16)
	back.size = Vector2(150, 38)
	_canvas.add_child(back)
	var page_x := 30.0
	if not chapters.is_empty():
		var index := PanelContainer.new()
		index.add_theme_stylebox_override("panel", UI.sbox("setup/briefing_panel", Color.WHITE, Vector4(8, 26, 8, 10)))
		index.position = Vector2(30, 112)
		index.size = Vector2(250, 584)
		_index_box = UI.vbox(8)
		for ch: Array in chapters:
			var b := _chapter_button(String(ch[0]), String(ch[1]), String(ch[2]))
			_index_box.add_child(b)
			_index_btns[ch[0]] = b
		index.add_child(_index_box)
		_canvas.add_child(index)
		var ih := _heading_plate("Chapters")
		ih.position = Vector2(30 + (250 - 200) * 0.5, 96)
		_canvas.add_child(ih)
		page_x = 296.0
	else:
		card_w = 593.0
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", UI.sbox("setup/briefing_panel", Color.WHITE, Vector4(14, 26, 10, 10)))
	page.position = Vector2(page_x, 112)
	page.size = Vector2(1250 - page_x, 584)
	var pv := UI.vbox(8)
	var top := UI.hbox(12)
	_page_title = UI.heading("", 24, UI.GOLD)
	_page_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_page_title)
	_filters = UI.hbox(6)
	top.add_child(_filters)
	_search = LineEdit.new()
	_search.placeholder_text = "Search..."
	_search.custom_minimum_size = Vector2(220, 34)
	_search.add_theme_stylebox_override("normal", UI.sbox("setup/seed_field", Color.WHITE, Vector4(8, 0, 8, 0)))
	_search.add_theme_stylebox_override("focus", UI.sbox("setup/seed_field", Color(1.2, 1.15, 1.3), Vector4(8, 0, 8, 0)))
	_search.add_theme_font_size_override("font_size", UI.fs(16))
	_search.text_changed.connect(func(_t: String) -> void: _apply_filter())
	_search.visible = with_search
	top.add_child(_search)
	pv.add_child(top)
	pv.add_child(UI.divider())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_grid)
	pv.add_child(_scroll)
	page.add_child(pv)
	_canvas.add_child(page)

# ------------------------------------------------------------- chrome ---

func _plate_button(b: Button, piece: String, size: int) -> void:
	b.add_theme_stylebox_override("normal", UI.sbox(piece))
	b.add_theme_stylebox_override("hover", UI.sbox(piece, UI.HOVER_MOD))
	b.add_theme_stylebox_override("pressed", UI.sbox(piece, UI.PRESS_MOD))
	b.add_theme_stylebox_override("hover_pressed", UI.sbox(piece, UI.PRESS_MOD))
	b.add_theme_stylebox_override("focus", UI.sbox(piece, UI.HOVER_MOD))
	b.add_theme_font_override("font", UI.title_font())
	b.add_theme_font_size_override("font_size", UI.fs(size))
	b.add_theme_color_override("font_color", LIGHT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_constant_override("outline_size", 5)
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.09, 0.95))

func _heading_plate(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.sbox("setup/section_heading", Color.WHITE, Vector4(18, -4, 18, -4)))
	p.add_child(UI.heading(text, 17, LIGHT))
	p.size = Vector2(200, 32)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _icon_tex(spec: String) -> Texture2D:
	if spec.begins_with("@"):
		return UI.stex(spec.substr(1))
	if spec.begins_with("tiles/"):
		return UI.tile_tex(spec.substr(6))
	return UI.tex("res://assets/icons/%s.png" % spec)

func _chapter_button(id: String, text: String, icon: String) -> Button:
	var b := UI.button(text.to_upper(), func() -> void: _open(id))
	b.toggle_mode = true
	UI.skin_button(b, "menu/secondary", true, Vector4(46, 0, 8, 0))
	b.add_theme_stylebox_override("pressed", UI.sbox("menu/secondary_hover", Color.WHITE, Vector4(46, 0, 8, 0)))
	b.add_theme_stylebox_override("hover_pressed", UI.sbox("menu/secondary_hover", Color.WHITE, Vector4(46, 0, 8, 0)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", UI.title_font())
	b.add_theme_font_size_override("font_size", UI.fs(16))
	b.add_theme_color_override("font_color", LIGHT)
	b.add_theme_color_override("font_pressed_color", UI.GOLD)
	b.add_theme_color_override("font_hover_pressed_color", UI.GOLD)
	b.add_theme_constant_override("outline_size", 5)
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.09, 0.95))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 50)
	var ic := UI.icon_rect(_icon_tex(icon), 30)
	ic.position = Vector2(14, 10)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	return b

# --------------------------------------------------------------- pages ---

## Shows a chapter (or the single page when there are no chapters).
func _open(id: String) -> void:
	_chapter = id
	for k: String in _index_btns:
		(_index_btns[k] as Button).set_pressed_no_signal(k == id)
	# Detach before freeing: _section's column parity counts the children,
	# and queued ones would still be counted (misplacing headings and cards).
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for c in _filters.get_children():
		_filters.remove_child(c)
		c.queue_free()
	_search.text = ""
	_filter_val = ""
	_scroll.scroll_vertical = 0
	var title := _screen_title
	for ch: Array in chapters:
		if ch[0] == id:
			title = String(ch[1])
	_page_title.text = title.to_upper()
	_grid.columns = 2
	_fill_page(id)
	_apply_filter()

## Override: add the chapter's cards.
func _fill_page(_id: String) -> void:
	pass

## Header filter toggles: options are [value, label, color]; "" = all.
func _filter_buttons(options: Array) -> void:
	for o: Array in options:
		var b := Button.new()
		b.text = String(o[1]).to_upper()
		b.toggle_mode = true
		b.button_pressed = String(o[0]) == _filter_val
		_plate_button(b, "setup/back_button", 13)
		b.add_theme_color_override("font_color", o[2] as Color)
		b.custom_minimum_size = Vector2(0, 32)
		var val := String(o[0])
		b.pressed.connect(func() -> void:
			Sfx.play("ui")
			_filter_val = val
			for c in _filters.get_children():
				if c is Button:
					(c as Button).set_pressed_no_signal(c == b)
			_apply_filter())
		_filters.add_child(b)

## One entry card. art: Texture2D or a Control (diagram). tags: small line
## under the name. locked: dimmed with a padlock and `lock_note`.
func _card(art: Variant, name: String, name_color: Color, tags: String, desc: String, locked: bool = false, lock_note: String = "", wide: bool = false, action: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.sbox("setup/choice_normal", Color.WHITE, Vector4(4, 2, 4, 2)))
	p.custom_minimum_size = Vector2(card_w * 2.0 + 12.0 if wide else card_w, 0)
	var h := UI.hbox(12)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UI.sbox("setup/seed_field", Color(0.8, 0.75, 0.9), Vector4(-4, 4, -4, 4)))
	frame.custom_minimum_size = Vector2(70, 70)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var holder := CenterContainer.new()
	if art is Texture2D:
		holder.add_child(UI.icon_rect(art, 52))
	elif art is Control:
		holder.add_child(art)
	frame.add_child(holder)
	h.add_child(frame)
	var v := UI.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := UI.hbox(6)
	var nl := UI.label(name.to_upper(), 17, name_color, true)
	nl.add_theme_constant_override("outline_size", 5)
	nl.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.09, 0.95))
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nl)
	if locked:
		head.add_child(UI.icon_rect(UI.stex("setup/padlock"), 18))
	v.add_child(head)
	if tags != "":
		v.add_child(UI.rich("[color=#9d90bd]%s[/color]" % tags, 13))
	var d := UI.rich(desc + ("\n[color=#c9a8ff]%s[/color]" % lock_note if locked and lock_note != "" else ""), 15)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	h.add_child(v)
	if action != null:
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(action)
	p.add_child(h)
	if locked:
		p.modulate = Color(0.72, 0.68, 0.8)
	p.set_meta("search", ("%s %s %s" % [name, tags, desc]).to_lower())
	_grid.add_child(p)
	return p

## A section heading spanning both columns.
func _section(text: String) -> void:
	# Always start on a new row of the two-column grid.
	if _grid.columns == 2 and _grid.get_child_count() % 2 == 1:
		var fill := Control.new()
		fill.set_meta("section", true)
		_grid.add_child(fill)
	var l := UI.heading(text, 18, Color("#c9a8ff"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.set_meta("section", true)
	_grid.add_child(l)
	if _grid.columns == 2:
		var pad := Control.new()
		pad.set_meta("section", true)
		_grid.add_child(pad)

func _apply_filter() -> void:
	var q := _search.text.strip_edges().to_lower()
	for c in _grid.get_children():
		if c.has_meta("section"):
			(c as Control).visible = q == "" and _filter_val == ""
			continue
		var ok := q == "" or String(c.get_meta("search", "")).contains(q)
		if _filter_val != "" and c.has_meta("filter"):
			ok = ok and String(c.get_meta("filter")) == _filter_val
		(c as Control).visible = ok
