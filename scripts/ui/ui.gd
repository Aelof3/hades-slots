class_name UI
extends RefCounted
## Shared palette, theme and widget helpers for code-built screens.

const BG := Color("#0b0718")
const PANEL := Color("#160f2a")
const PANEL_2 := Color("#22163d")
const BORDER := Color("#6b3fa0")
const BORDER_HI := Color("#b48cff")
const TEXT := Color("#e9e1ff")
const DIM := Color("#9d90bd")
const CYAN := Color("#7fe6ff")
const GOLD := Color("#f4c95d")
const CRIMSON := Color("#e0473f")
const VIOLET := Color("#b79cf2")
const DEST_COLORS := {"elysium": GOLD, "asphodel": VIOLET, "tartarus": CRIMSON}

static var _theme: Theme = null
static var _tex_cache: Dictionary = {}
static var _title_font: Font = null
static var _body_font: Font = null

## Fonts (bundled, SIL OFL, assets/fonts):
##  title_font  - Cinzel SemiBold: engraved Roman capitals for headings/buttons
##  number_font - Cinzel Black: bold serif figures (give them an outline)
##  body_font   - Crimson Pro: readable traditional serif for descriptions
## The game logo itself is an image (assets/ui/screens/title_logo.png).
static var _number_font: Font = null
static var _body_bold: Font = null
static var _body_italic: Font = null

static func _variant(path: String, weight: int) -> Font:
	var f := FontVariation.new()
	var base := load(path) as FontFile
	f.base_font = base
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f

static var _display: Font = null

## The carved underworld display font (tools/bake_underworld_font.gd): neutral
## shaded metal glyphs that take each label's font colour; capitals, digits
## and small-capital lowercase, other characters from Cinzel.
static func display_font(small := false) -> Font:
	if small:
		if _display_small == null:
			_display_small = _load_display("res://assets/fonts/underworld_font_small.fnt")
		return _display_small
	if _display == null:
		_display = _load_display("res://assets/fonts/underworld_font.fnt")
	return _display

static var _display_small: Font

static func _load_display(path: String) -> Font:
	var src: FontFile = load(path)
	if src == null:
		return title_font()
	var f: FontFile = src.duplicate()
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	f.generate_mipmaps = true
	f.fallbacks = [title_font()]
	return f

## Puts a Label / Button in the display font: smooth scaling (the project
## default filter is nearest) and no outline (the glyphs carry their own).
## Text at 22 px and under gets the small bake (crisp, solid strokes); call
## it after setting the font size.
static func use_display(c: Control) -> void:
	var px := c.get_theme_font_size("font_size") if c.has_theme_font_size_override("font_size") else 0
	c.add_theme_font_override("font", display_font(px > 0 and px <= 22))
	c.add_theme_constant_override("outline_size", 0)
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

static func title_font() -> Font:
	if _title_font == null:
		_title_font = _variant("res://assets/fonts/Cinzel.ttf", 600)
	return _title_font

static func number_font() -> Font:
	if _number_font == null:
		_number_font = _variant("res://assets/fonts/Cinzel.ttf", 900)
	return _number_font

static var _number_light: Font = null

## Cinzel at a lighter weight, for big display figures that should read
## elegant rather than heavy (the cutscene toll).
static func number_font_light() -> Font:
	if _number_light == null:
		_number_light = _variant("res://assets/fonts/Cinzel.ttf", 500)
	return _number_light

static func body_font() -> Font:
	if _body_font == null:
		_body_font = _variant("res://assets/fonts/CrimsonPro.ttf", 450)
	return _body_font

static func body_bold() -> Font:
	if _body_bold == null:
		_body_bold = _variant("res://assets/fonts/CrimsonPro.ttf", 700)
	return _body_bold

static func body_italic() -> Font:
	if _body_italic == null:
		_body_italic = _variant("res://assets/fonts/CrimsonPro-Italic.ttf", 450)
	return _body_italic

## Desktop retains its original metrics. Touch screens scale body text first.
const TEXT_SCALE_ENABLED := false

static func text_scale() -> float:
	if Touch.enabled:
		return 1.4 if Touch.phone else 1.22
	if not TEXT_SCALE_ENABLED:
		return 1.0
	return float(Persist.settings.get("text_scale", 1.0))

static func fs(size: int) -> int:
	if Touch.enabled:
		return maxi(19 if Touch.phone else 17, fs_cap(size, 1.4 if size <= 20 else 1.16))
	return int(round(size * text_scale()))

## fs() for big display text in fixed layouts (headings, chunky buttons):
## grows with the text size only up to `cap` x, since it is legible already.
static func fs_cap(size: int, cap: float = 1.2) -> int:
	return int(round(size * minf(text_scale(), cap)))

static func box(bg: Color, border: Color, bw: int = 2, radius: int = 3, pad: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s

static func theme() -> Theme:
	if _theme != null:
		return _theme
	rebuild_theme()
	return _theme

## Nine-patch margins (baked pixels) for each gothic UI texture in assets/ui/.
## [left, top, right, bottom] patch margins, then [h, v] content padding.
const SKINS := {
	"panel": [[16, 16, 16, 16], [14, 12]],
	"panel_square": [[16, 16, 16, 16], [12, 10]],
	"modal_frame": [[19, 19, 19, 19], [26, 22]],
	"card_frame_plain": [[16, 33, 16, 16], [14, 14]],
	"banner": [[17, 9, 17, 9], [24, 10]],
	"btn_normal": [[15, 13, 15, 13], [14, 6]],
	"btn_hover": [[15, 13, 15, 13], [14, 6]],
	"btn_danger": [[15, 13, 15, 13], [16, 8]],
	"btn_disabled": [[15, 13, 15, 13], [14, 6]],
	"field": [[8, 8, 8, 8], [10, 4]],
	"bar_fill": [[3, 3, 3, 3], [0, 0]],
	"slider_track_plain": [[12, 7, 12, 7], [0, 0]],
	"slider_fill": [[3, 3, 3, 3], [0, 0]],
	"scroll_track": [[6, 12, 6, 12], [0, 0]],
	"scroll_grabber": [[5, 8, 5, 8], [0, 0]],
}

static func ui_tex(name: String) -> Texture2D:
	return tex("res://assets/ui/%s.png" % name)

## Textured nine-patch stylebox from the gothic UI sheet.
static func skin(name: String, mod: Color = Color.WHITE, pad_scale: float = 1.0) -> StyleBoxTexture:
	var spec: Array = SKINS[name]
	var m: Array = spec[0]
	var pad: Array = spec[1]
	var s := StyleBoxTexture.new()
	s.texture = ui_tex(name)
	s.texture_margin_left = m[0]
	s.texture_margin_top = m[1]
	s.texture_margin_right = m[2]
	s.texture_margin_bottom = m[3]
	s.content_margin_left = maxf(float(m[0]) * 0.5, float(pad[0]) * pad_scale)
	s.content_margin_right = maxf(float(m[2]) * 0.5, float(pad[0]) * pad_scale)
	s.content_margin_top = maxf(float(m[1]) * 0.5, float(pad[1]) * pad_scale)
	s.content_margin_bottom = maxf(float(m[3]) * 0.5, float(pad[1]) * pad_scale)
	s.modulate_color = mod
	return s

## Focus is shown by FocusAura (a light-blue ghost-fire flare around the
## focused control), not by an outline box.
static func focus_box() -> StyleBox:
	return StyleBoxEmpty.new()

const HOVER_MOD := Color(1.22, 1.16, 1.3)
const PRESS_MOD := Color(1.3, 1.15, 0.85)

static func rebuild_theme() -> void:
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = fs(16)
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font_size("normal_font_size", "RichTextLabel", fs(15))
	t.set_font_size("bold_font_size", "RichTextLabel", fs(15))
	t.set_font_size("italics_font_size", "RichTextLabel", fs(15))
	t.set_font("normal_font", "RichTextLabel", body_font())
	t.set_font("bold_font", "RichTextLabel", body_bold())
	t.set_font("italics_font", "RichTextLabel", body_italic())
	var focus := focus_box()
	for cls in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls, skin("btn_normal"))
		t.set_stylebox("hover", cls, skin("btn_hover"))
		t.set_stylebox("pressed", cls, skin("btn_hover", PRESS_MOD))
		t.set_stylebox("hover_pressed", cls, skin("btn_hover", PRESS_MOD * HOVER_MOD))
		t.set_stylebox("disabled", cls, skin("btn_disabled"))
		t.set_stylebox("focus", cls, focus)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_focus_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, GOLD)
		t.set_color("font_hover_pressed_color", cls, GOLD)
		t.set_color("font_disabled_color", cls, Color("#6e6588"))
		t.set_color("font_outline_color", cls, Color("#0a0614"))
		t.set_constant("outline_size", cls, 4)
		t.set_constant("icon_max_width", cls, 22)
		t.set_constant("h_separation", cls, 8)
		t.set_font("font", cls, title_font())
		t.set_font_size("font_size", cls, fs(16))
	t.set_stylebox("panel", "PanelContainer", skin("panel"))
	t.set_stylebox("panel", "Panel", skin("panel"))
	# Sliders: plain track, purple fill, diamond grabber.
	t.set_stylebox("slider", "HSlider", skin("slider_track_plain"))
	t.set_stylebox("grabber_area", "HSlider", skin("slider_fill"))
	t.set_stylebox("grabber_area_highlight", "HSlider", skin("slider_fill", HOVER_MOD))
	t.set_icon("grabber", "HSlider", ui_tex("grabber"))
	t.set_icon("grabber_highlight", "HSlider", ui_tex("grabber_hi"))
	t.set_icon("grabber_disabled", "HSlider", ui_tex("grabber"))
	t.set_stylebox("focus", "HSlider", focus)
	t.set_constant("center_grabber", "HSlider", 1)
	t.set_stylebox("background", "ProgressBar", skin("slider_track_plain"))
	t.set_stylebox("fill", "ProgressBar", skin("bar_fill"))
	# Scrollbars.
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, skin("scroll_track"))
		t.set_stylebox("scroll_focus", sb, skin("scroll_track"))
		t.set_stylebox("grabber", sb, skin("scroll_grabber"))
		t.set_stylebox("grabber_highlight", sb, skin("scroll_grabber", HOVER_MOD))
		t.set_stylebox("grabber_pressed", sb, skin("scroll_grabber", PRESS_MOD))
	# Toggles, checkboxes and radios use the sheet's control art.
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6
	empty.content_margin_right = 6
	empty.content_margin_top = 4
	empty.content_margin_bottom = 4
	for cls in ["CheckButton", "CheckBox"]:
		for st in ["normal", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(st, cls, empty)
		t.set_stylebox("hover", cls, skin("field", Color(1, 1, 1, 0.55)))
		t.set_stylebox("focus", cls, focus)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, TEXT)
		t.set_color("font_hover_pressed_color", cls, Color.WHITE)
		t.set_color("font_focus_color", cls, Color.WHITE)
		t.set_font("font", cls, body_font())
		t.set_font_size("font_size", cls, fs(15))
		t.set_constant("icon_max_width", cls, 0)
		t.set_constant("h_separation", cls, 10)
	t.set_icon("checked", "CheckButton", ui_tex("toggle_on"))
	t.set_icon("unchecked", "CheckButton", ui_tex("toggle_off"))
	t.set_icon("checked_disabled", "CheckButton", ui_tex("toggle_disabled"))
	t.set_icon("unchecked_disabled", "CheckButton", ui_tex("toggle_disabled"))
	t.set_icon("checked_mirrored", "CheckButton", ui_tex("toggle_on"))
	t.set_icon("unchecked_mirrored", "CheckButton", ui_tex("toggle_off"))
	t.set_icon("checked", "CheckBox", ui_tex("check_on"))
	t.set_icon("unchecked", "CheckBox", ui_tex("check_off"))
	t.set_icon("checked_disabled", "CheckBox", ui_tex("check_disabled"))
	t.set_icon("unchecked_disabled", "CheckBox", ui_tex("check_disabled"))
	t.set_icon("radio_checked", "CheckBox", ui_tex("radio_on"))
	t.set_icon("radio_unchecked", "CheckBox", ui_tex("radio_off"))
	t.set_icon("radio_checked_disabled", "CheckBox", ui_tex("radio_disabled"))
	t.set_icon("radio_unchecked_disabled", "CheckBox", ui_tex("radio_disabled"))
	t.set_stylebox("panel", "TooltipPanel", skin("panel_square", Color.WHITE, 0.7))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_stylebox("normal", "LineEdit", skin("field"))
	t.set_stylebox("read_only", "LineEdit", skin("field", Color(0.7, 0.7, 0.75)))
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_stylebox("tab_selected", "TabContainer", skin("btn_hover", PRESS_MOD))
	t.set_stylebox("tab_unselected", "TabContainer", skin("btn_normal"))
	t.set_stylebox("tab_hovered", "TabContainer", skin("btn_hover"))
	t.set_stylebox("tab_focus", "TabContainer", focus)
	t.set_stylebox("panel", "TabContainer", skin("panel"))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", TEXT)
	t.set_color("font_hovered_color", "TabContainer", Color.WHITE)
	t.set_font("font", "TabContainer", title_font())
	t.set_stylebox("panel", "PopupMenu", skin("panel_square"))
	_theme = t

## A title on the gothic banner plate (arrow-tipped header).
static func banner(text: String, size: int = 20, color: Color = GOLD) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", skin("banner"))
	var l := label(text, size, color, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	use_display(l)
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p

## Ornamental divider: end caps, stretched rail and a centre gem (never stretched).
static func divider(width: int = 0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0:
		h.custom_minimum_size.x = width
		h.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	else:
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var parts := ["divider_cap_l", "divider_line", "divider_gem", "divider_line", "divider_cap_r"]
	for i in parts.size():
		var r := TextureRect.new()
		r.texture = ui_tex(parts[i])
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if parts[i] == "divider_line":
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_SCALE
			r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.custom_minimum_size = Vector2(8, 13)
		h.add_child(r)
	return h

## Square icon button from the controls sheet (e.g. "btn_settings", "icon_plus").
static func icon_button(icon_name: String, cb: Callable, tip: String = "", px: int = 0) -> Button:
	var b := Button.new()
	ControlFeedback.attach(b)
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	b.add_theme_stylebox_override("focus", focus_box())
	var tx := ui_tex(icon_name)
	b.icon = tx
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sz := px if px > 0 else (tx.get_width() if tx else 36)
	b.custom_minimum_size = Vector2(sz, sz)
	b.add_theme_constant_override("icon_max_width", sz)
	b.add_theme_color_override("icon_hover_color", HOVER_MOD)
	b.add_theme_color_override("icon_focus_color", HOVER_MOD)
	b.add_theme_color_override("icon_pressed_color", PRESS_MOD)
	b.add_theme_color_override("icon_disabled_color", Color(0.45, 0.42, 0.5, 0.8))
	b.tooltip_text = tip
	b.pressed.connect(func() -> void:
		Sfx.play("ui")
		cb.call())
	return b

static func tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = null
	if _warming.has(path):
		_warming.erase(path)
		t = ResourceLoader.load_threaded_get(path) as Texture2D
	elif ResourceLoader.exists(path):
		t = load(path)
	_tex_cache[path] = t
	return t

static var _warming := {}

## Starts loading every upgrade / tile / condition icon on background threads
## (called once from the main menu), so the Codex, Forge, boon cards and Play
## the Odds open without decoding ~150 icons on the spot.
static func warm_icons() -> void:
	if not _warming.is_empty() or _tex_cache.size() > 200:
		return
	var db := ContentDB.db()
	var paths: Array = []
	for id in db.upgrade_order:
		paths.append(db.icon_path(String(db.upgrade(id).get("icon", "extra/skull"))))
	for id in db.tile_order:
		paths.append(String(db.tile(id).get("icon", "")))
	for cid in db.conditions:
		var ic := String((db.conditions[cid] as Dictionary).get("icon", ""))
		if ic != "":
			paths.append(db.icon_path(ic))
	for p: String in paths:
		if p == "" or _tex_cache.has(p) or _warming.has(p) or not ResourceLoader.exists(p):
			continue
		if ResourceLoader.load_threaded_request(p, "Texture2D") == OK:
			_warming[p] = true

static func tile_tex(type: String) -> Texture2D:
	return tex(String(ContentDB.db().tile(type).get("icon", "res://assets/icons/tiles/void.png")))

## Placeholder tint for tiles whose art is borrowed (until their own art is
## sliced in): tiles.json "tint", else white.
static func tile_tint(type: String) -> Color:
	var t: Dictionary = ContentDB.db().tile(type)
	return Color(String(t["tint"])) if t.has("tint") else Color.WHITE

## A tile icon with its tint and a tooltip (name, enchantment).
static func tile_icon(tile: Dictionary, size: int) -> TextureRect:
	var ty := String(tile.get("type", "void"))
	var r := icon_rect(tile_tex(ty), size)
	r.modulate = tile_tint(ty)
	var tip := ContentDB.db().tile_name(ty)
	if String(tile.get("ench", "")) != "":
		tip += " (%s)" % String(tile["ench"]).capitalize()
	if bool(tile.get("temp", false)):
		tip += " (temporary)"
	r.tooltip_text = tip
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	return r

## A condition's icon path (res://), or "" when it has none.
static func condition_icon(cid: String) -> String:
	var c: Dictionary = ContentDB.db().conditions.get(cid, {})
	return ContentDB.db().icon_path(String(c["icon"])) if c.has("icon") else ""

## BBCode for an inline condition icon at `size` px (empty when it has none).
static func condition_img(cid: String, size: int) -> String:
	var path := condition_icon(cid)
	return "[img=%dx%d]%s[/img] " % [size, size, path] if path != "" else ""

static func upgrade_tex(def: Dictionary) -> Texture2D:
	return tex(ContentDB.db().icon_path(String(def.get("icon", "extra/skull"))))

## Shrinks a one-line Label / Button font until its text fits `width` px
## (large text sizes, long names). Never below `min_size`; returns the size.
static func fit_width(c: Control, width: float, min_size: int = 10) -> int:
	var text := ""
	if c is Label:
		text = (c as Label).text
		if (c as Label).uppercase:
			text = text.to_upper()
	elif c is Button:
		text = (c as Button).text
	var font := c.get_theme_font("font")
	var size := c.get_theme_font_size("font_size")
	if c.has_meta("fit_base"):
		size = int(c.get_meta("fit_base"))
	else:
		c.set_meta("fit_base", size)
	var outline := c.get_theme_constant("outline_size")
	while size > min_size and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + outline + 4 > width:
		size -= 1
	c.add_theme_font_size_override("font_size", size)
	if c is Label and not (c.get_parent() is Container) and not (c as Label).clip_text:
		c.size = Vector2.ZERO   # free-standing: shrink back to the new text
	return size

## A wrapping Label never breaks inside a word: whenever it is laid out,
## its font shrinks until the longest word fits its width.
static func keep_words(l: Label, min_size: int = 11) -> void:
	l.set_meta("fit_base", l.get_theme_font_size("font_size"))
	var fit := func() -> void:
		if l.size.x < 8.0:
			return
		var longest := ""
		for wd in l.text.split(" "):
			if wd.length() > longest.length():
				longest = wd
		if l.uppercase:
			longest = longest.to_upper()
		var f := l.get_theme_font("font")
		var size := int(l.get_meta("fit_base"))
		while size > min_size and f.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > l.size.x - 2.0:
			size -= 1
		if size != l.get_theme_font_size("font_size"):
			l.add_theme_font_size_override("font_size", size)
	l.resized.connect(fit)

## Shrinks a RichTextLabel's fonts until its text fits `height` px.
static func fit_rich_height(r: RichTextLabel, height: float, min_size: int = 10) -> void:
	var size := r.get_theme_font_size("normal_font_size")
	while size > min_size and r.get_content_height() > height:
		size -= 1
		for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
			r.add_theme_font_size_override(k, size)

static func label(text: String, size: int = 16, color: Color = TEXT, title: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", color)
	if title:
		l.add_theme_font_override("font", title_font())
	return l

## Wording for the pointer in use: on touch devices "click" reads "tap" and
## "right-click" reads "long-press" (Touch autoload).
static func tap(text: String) -> String:
	if not Touch.enabled:
		return text
	return text.replace("right-click", "long-press").replace("Right-click", "Long-press") \
		.replace("Shift-click", "Hold").replace("click", "tap").replace("Click", "Tap")

static func rich(bbcode: String, size: int = 15) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_size_override("normal_font_size", fs(size))
	r.add_theme_font_size_override("bold_font_size", fs(size))
	r.add_theme_font_size_override("italics_font_size", fs(size))
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	return r

## A number in bold outlined serif figures.
static func number(text: String, size: int, color: Color = Color.WHITE, outline: int = 6) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", number_font())
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.01, 0.08, 0.95))
	return l

static func button(text: String, cb: Callable, min_w: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	if Touch.enabled:
		b.custom_minimum_size.y = 60 if Touch.phone else 52
	ControlFeedback.attach(b)
	if min_w > 0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(func() -> void:
		Sfx.play("ui")
		cb.call())
	return b

static func icon_rect(t: Texture2D, size: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return r

static func panel(content: Control, _bg: Color = Color(PANEL, 0.92), border: Color = BORDER) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", skin("modal_frame") if border != BORDER else skin("panel"))
	p.add_child(content)
	return p

## Plain panel with the given skin name ("panel", "panel_square", "modal_frame", "card_frame_plain").
static func skinned(content: Control, skin_name: String = "panel") -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", skin(skin_name))
	p.add_child(content)
	return p

static func vbox(sep: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep: int = 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func rarity_color(r: String) -> Color:
	return ContentDB.RARITY_COLORS.get(r, TEXT)

## 1234567 -> "1,234,567".
static func big(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if neg else "") + s + out

## Short form for big counts: 120, 2.4k, 12.5k, 600k, 1.3m, 66.6m, 1b, 2.5t.
## One decimal below 100 of a unit (dropped when it is .0).
static func short(n: int) -> String:
	var neg := n < 0
	var v := float(absi(n))
	var units := [["t", 1e12], ["b", 1e9], ["m", 1e6], ["k", 1e3]]
	for u: Array in units:
		var d := float(u[1])
		if v >= d:
			var q := v / d
			var s := ("%.1f" % q) if q < 100.0 else str(int(floor(q)))
			if s.ends_with(".0"):
				s = s.trim_suffix(".0")
			return ("-" if neg else "") + s + String(u[0])
	return ("-" if neg else "") + str(int(v))

static func roman(n: int) -> String:
	var vals := [10, 9, 5, 4, 1]
	var syms := ["X", "IX", "V", "IV", "I"]
	var out := ""
	for i in vals.size():
		while n >= vals[i]:
			out += syms[i]
			n -= vals[i]
	return out

static func dim_overlay() -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.02, 0.0, 0.06, 0.78)
	Touch.full_bleed(c)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.set_meta("modal_dim", true)
	return c

## Back / Esc: closes the top-most dismissable modal among `root`'s children
## (a node holding a UI.dim_overlay; ones that need an answer set meta
## "no_back" on that node). Returns true if one was closed.
static func close_top_modal(root: Node) -> bool:
	for i in range(root.get_child_count() - 1, -1, -1):
		var c := root.get_child(i)
		if not (c is Control) or not (c as Control).visible or c.is_queued_for_deletion():
			continue
		for g in c.get_children():
			if g.has_meta("modal_dim"):
				if c.has_meta("no_back"):
					return false
				c.queue_free()
				return true
	return false

## Full description of an upgrade including scope.
## copies > 1: a stacking upgrade the run already owns; amounts read as the
## total after this pick (Effects.stacked_desc) and a level line is added.
static func upgrade_desc(def: Dictionary, scope: String, copies: int = 1) -> String:
	var dur := "Lasts: this round" if scope == "boon" else "Lasts: the rest of the run"
	if Effects.is_edit(def) and scope != "boon":
		dur = "Permanent wheel change for this run"
	var text := Effects.stacked_desc(def, copies)
	var lvl := ""
	if text != String(def.get("desc", "")):
		lvl = "\n[color=#8fe9ff]Level %d: totals shown[/color]" % copies
	return "%s%s\n[color=#9d90bd]%s[/color]" % [text, lvl, dur]

## Compact strip of a wheel's tiles in order, wrapping when long.
static func wheel_strip(wheel: Array, icon: int, max_per_row: int = 30) -> Control:
	var g := GridContainer.new()
	g.columns = mini(max_per_row, maxi(1, wheel.size()))
	g.add_theme_constant_override("h_separation", 1)
	g.add_theme_constant_override("v_separation", 1)
	for t: Dictionary in wheel:
		var r := tile_icon(t, icon)
		if String(t.get("ench", "")) != "":
			# A small coloured pip marks an enchanted tile.
			var pip := ColorRect.new()
			pip.color = {"gilded": GOLD, "haunted": VIOLET, "cracked": Color("#e8dcff"), "sealed": CRIMSON}.get(String(t["ench"]), GOLD)
			pip.size = Vector2(5, 5)
			pip.position = Vector2(icon - 6, 1)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.add_child(pip)
		g.add_child(r)
	return g

static func composition_text(wheel: Array) -> String:
	var comp := WheelOps.composition(wheel)
	var parts: PackedStringArray = []
	for ty: String in ContentDB.db().tile_order:
		if comp.has(ty):
			parts.append("%s %d" % [ContentDB.db().tile_name(ty), int(comp[ty])])
	return ", ".join(parts)

static func center_in(parent: Control, child: Control) -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Touch.enabled:
		var scroll := ScrollContainer.new()
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.follow_focus = true
		scroll.mouse_filter = Control.MOUSE_FILTER_PASS
		parent.add_child(scroll)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.add_child(c)
	else:
		parent.add_child(c)
	c.add_child(child)


## "You chose this card": a copy of the card lifts out of its row, glides to
## the centre of the window and zooms in over a burst of its rarity colour,
## then flares away. `others` fade out meanwhile. Await it before moving on.
static func showcase_card(card: Control, host: Control, color: Color, others: Array = []) -> void:
	if card == null or not is_instance_valid(card) or not card.is_inside_tree():
		return
	var tree := card.get_tree()
	var calm := bool(Persist.settings.get("reduced_motion", false))
	var g := card.get_global_rect()
	# Copy without scripts (the hover-feedback helper must not run on the ghost).
	var ghost := card.duplicate(Node.DUPLICATE_GROUPS) as Control
	# ...but the card's face (family border and pattern) is drawn by a script:
	# swap the bare copy for a real CardFace.
	for i in card.get_child_count():
		var src := card.get_child(i)
		if src is CardFace and i < ghost.get_child_count():
			var bare := ghost.get_child(i)
			var face := CardFace.new()
			face.family = (src as CardFace).family
			face.pattern = (src as CardFace).pattern
			face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			ghost.add_child(face)
			ghost.move_child(face, i)
			ghost.remove_child(bare)
			bare.queue_free()
	ghost.top_level = true
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in ghost.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(ghost)
	ghost.z_index = 80
	# The copy may need more room than the original had (its minimum size):
	# size it first, then pivot on its true middle, so it scales in place
	# and lands exactly in the centre of the screen.
	ghost.modulate = Color.WHITE
	ghost.size = Vector2(maxf(g.size.x, ghost.get_combined_minimum_size().x), maxf(g.size.y, ghost.get_combined_minimum_size().y))
	# `position` (not global_position, which is the scaled origin) so the
	# pivot keeps the card centred while it grows; top_level = screen space.
	ghost.position = g.get_center() - ghost.size * 0.5
	ghost.pivot_offset = ghost.size * 0.5
	card.modulate.a = 0.0
	# A rarity-coloured halo drawn behind the card.
	var halo := Control.new()
	halo.top_level = true
	halo.z_index = 79
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.size = host.get_viewport_rect().size
	var power := [0.0]
	halo.draw.connect(func() -> void:
		if not is_instance_valid(ghost):
			return
		# The card's true centre (its transform includes the pivot and the
		# showcase scale), in the halo's own coordinates.
		var c := halo.get_global_transform().affine_inverse() * (ghost.get_global_transform() * (ghost.size * 0.5))
		var p: float = power[0]
		var vr := halo.get_viewport_rect()
		halo.draw_rect(Rect2(halo.get_global_transform().affine_inverse() * vr.position, vr.size).grow(200), Color(0.02, 0.0, 0.06, 0.45 * p))
		# God-rays: soft wedges that run far past every screen edge and fade
		# along their length, so they never end in a visible ring.
		var spin := 0.0 if calm else Time.get_ticks_msec() / 6000.0
		var length := 2600.0
		for k in 14:
			var a := spin + TAU * k / 14.0
			var w := 0.05 + 0.03 * sin(k * 1.7)
			var a0 := 0.16 * p * (0.8 + 0.2 * sin(k * 2.3))
			var mid := 0.3
			var p1 := c + Vector2.from_angle(a - w) * length * mid
			var p2 := c + Vector2.from_angle(a + w) * length * mid
			var p3 := c + Vector2.from_angle(a + w) * length
			var p4 := c + Vector2.from_angle(a - w) * length
			halo.draw_polygon(PackedVector2Array([c, p2, p1]), PackedColorArray([Color(color, a0), Color(color, a0 * 0.5), Color(color, a0 * 0.5)]))
			halo.draw_polygon(PackedVector2Array([p1, p2, p3, p4]), PackedColorArray([Color(color, a0 * 0.5), Color(color, a0 * 0.5), Color(color, 0.0), Color(color, 0.0)]))
		SoulArt.glow(halo, c, 260.0 * p + 40.0, Color(color, 0.5 * p))
		SoulArt.glow(halo, c, 120.0 * p + 20.0, Color(color.lightened(0.5), 0.6 * p)))
	host.add_child(halo)
	host.move_child(halo, ghost.get_index())
	var redraw := func() -> void:
		if is_instance_valid(halo):
			halo.queue_redraw()
	tree.process_frame.connect(redraw)
	# If the host screen closes mid-showcase, stop redrawing.
	halo.tree_exiting.connect(func() -> void:
		if tree.process_frame.is_connected(redraw):
			tree.process_frame.disconnect(redraw))
	Sfx.play("upgrade")
	var center := host.get_viewport_rect().size * 0.5 - ghost.size * 0.5
	var tw := host.create_tween().set_parallel(true)
	for o: Variant in others:
		if o is Control and is_instance_valid(o) and o != card:
			tw.tween_property(o, "modulate:a", 0.0, 0.25)
	var t_move := 0.12 if calm else 0.38
	tw.tween_property(ghost, "position", center, t_move).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "scale", Vector2.ONE * (1.0 if calm else 1.45), t_move).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: power[0] = v, 0.0, 1.0, t_move)
	await tw.finished
	if not is_instance_valid(ghost):
		return
	Sfx.play("combo")
	var hold := host.create_tween()
	hold.tween_property(ghost, "scale", Vector2.ONE * (1.0 if calm else 1.55), 0.1 if calm else 0.45).set_trans(Tween.TRANS_SINE)
	await hold.finished
	if not is_instance_valid(ghost):
		return
	var out := host.create_tween().set_parallel(true)
	out.tween_property(ghost, "scale", Vector2.ONE * (1.0 if calm else 1.8), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	out.tween_property(ghost, "modulate:a", 0.0, 0.25)
	out.tween_method(func(v: float) -> void: power[0] = v, 1.0, 0.0, 0.25)
	await out.finished
	if is_instance_valid(ghost):
		ghost.queue_free()
	if is_instance_valid(halo):
		halo.queue_free()


const GAME_NAME := "Gambling Below Rock Bottom: Testing the Fates"

## The title lockup:
##   GAMBLING BELOW      (gold)
##   ROCK BOTTOM         (big, cracked-stone grey with a molten underglow)
##   ~ Greek-key band ~
##   TESTING THE FATES   (violet, small caps)
static func game_title(scale: float = 1.0, centered: bool = true) -> VBoxContainer:
	var v := vbox(int(1 * scale))
	var align := HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	var a := label("GAMBLING BELOW", int(34 * scale), GOLD, true)
	a.add_theme_color_override("font_outline_color", Color("#1a0830"))
	a.add_theme_constant_override("outline_size", int(9 * scale))
	a.horizontal_alignment = align
	v.add_child(a)
	var b := label("ROCK BOTTOM", int(60 * scale), Color("#d9cfe8"), true)
	b.add_theme_color_override("font_outline_color", Color("#3a0d12"))
	b.add_theme_constant_override("outline_size", int(12 * scale))
	b.add_theme_color_override("font_shadow_color", Color(0.9, 0.25, 0.12, 0.55))
	b.add_theme_constant_override("shadow_offset_y", int(4 * scale))
	b.add_theme_constant_override("shadow_outline_size", int(14 * scale))
	b.horizontal_alignment = align
	v.add_child(b)
	v.add_child(meander(int(300 * scale), int(12 * scale), centered))
	var c := label("TESTING THE FATES", int(22 * scale), Color("#c9a8ff"), true)
	c.add_theme_color_override("font_outline_color", Color("#1a0830"))
	c.add_theme_constant_override("outline_size", int(6 * scale))
	c.horizontal_alignment = align
	v.add_child(c)
	return v

## A Greek-key (meander) band, gold on dark.
static func meander(width: int, height: int, centered: bool = true) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, height + 4)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var h := float(height)
		var u := h / 4.0
		var cell := u * 5.0
		var n := int(float(width) / cell)
		var x0 := ((c.size.x - n * cell) * 0.5) if centered else 0.0
		var y0 := 2.0
		var col := Color(GOLD, 0.85)
		c.draw_line(Vector2(x0, y0 - 1), Vector2(x0 + n * cell, y0 - 1), Color(GOLD, 0.5), 1.0)
		c.draw_line(Vector2(x0, y0 + h + 1), Vector2(x0 + n * cell, y0 + h + 1), Color(GOLD, 0.5), 1.0)
		for i in n:
			var x := x0 + i * cell
			# One key unit: up, across, down, back, up (a squared spiral).
			var pts := PackedVector2Array([
				Vector2(x, y0 + h), Vector2(x + u * 4, y0 + h), Vector2(x + u * 4, y0),
				Vector2(x + u, y0), Vector2(x + u, y0 + u * 3), Vector2(x + u * 3, y0 + u * 3),
				Vector2(x + u * 3, y0 + u), Vector2(x + u * 2, y0 + u), Vector2(x + u * 2, y0 + u * 2),
			])
			c.draw_polyline(pts, col, maxf(1.0, u * 0.55))
			c.draw_line(Vector2(x + u * 4, y0 + h), Vector2(x + cell, y0 + h), col, maxf(1.0, u * 0.55)))
	return c

# ------------------------------------------------- screen design pieces ---
## Pieces sliced from the screen asset sheets by tools/slice_screens.gd:
## assets/ui/screens/{menu,setup,hud}/<name>.png (+ <name>_flat.png nine-patch
## variants with centre ornaments removed, margins in margins.json).

static var _screen_margins: Dictionary = {}

static func stex(name: String) -> Texture2D:
	return tex("res://assets/ui/screens/%s.png" % name)

static func _margins(name: String) -> Array:
	if _screen_margins.is_empty():
		var f := FileAccess.open("res://assets/ui/screens/margins.json", FileAccess.READ)
		if f != null:
			_screen_margins = JSON.parse_string(f.get_as_text())
	return _screen_margins.get(name, [8, 8, 8, 8])

## A nine-patch from a sheet piece ("hud/objective_panel"). pad: extra
## content padding on top of the texture margins (can be negative).
static var _sbox_cache := {}

## Shared per (piece, tint, padding): screens build hundreds of these, and a
## StyleBox is never changed after it is handed out.
static func sbox(name: String, modulate: Color = Color.WHITE, pad: Vector4 = Vector4.ZERO) -> StyleBoxTexture:
	var key := "%s|%s|%s" % [name, modulate, pad]
	var hit: StyleBoxTexture = _sbox_cache.get(key)
	if hit != null:
		return hit
	var sb := StyleBoxTexture.new()
	_sbox_cache[key] = sb
	sb.texture = stex(name + "_flat")
	var m := _margins(name)
	sb.texture_margin_left = float(m[0])
	sb.texture_margin_top = float(m[1])
	sb.texture_margin_right = float(m[2])
	sb.texture_margin_bottom = float(m[3])
	sb.content_margin_left = float(m[0]) * 0.6 + pad.x
	sb.content_margin_top = float(m[1]) * 0.6 + pad.y
	sb.content_margin_right = float(m[2]) * 0.6 + pad.z
	sb.content_margin_bottom = float(m[3]) * 0.6 + pad.w
	sb.modulate_color = modulate
	return sb

## Skins a button with a sheet's state pieces: <base>_normal/_hover/_pressed
## (/_disabled when the sheet has one).
static func skin_button(b: Button, base: String, has_disabled: bool = true, pad: Vector4 = Vector4.ZERO) -> Button:
	b.add_theme_stylebox_override("normal", sbox(base + "_normal", Color.WHITE, pad))
	b.add_theme_stylebox_override("hover", sbox(base + "_hover", Color.WHITE, pad))
	b.add_theme_stylebox_override("pressed", sbox(base + "_pressed", Color.WHITE, pad))
	b.add_theme_stylebox_override("hover_pressed", sbox(base + "_pressed", Color.WHITE, pad))
	b.add_theme_stylebox_override("disabled", sbox(base + ("_disabled" if has_disabled else "_normal"), Color.WHITE if has_disabled else Color(0.55, 0.5, 0.6), pad))
	b.add_theme_stylebox_override("focus", focus_box())
	return b

## The game logo image, `width` px wide.
static func title_logo(width: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = stex("title_logo")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(width, width * r.texture.get_height() / r.texture.get_width())
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Heading text in engraved capitals with a dark outline.
static func heading(text: String, size: int, color: Color = GOLD) -> Label:
	var l := label(text.to_upper(), size, color, true)
	use_display(l)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l
