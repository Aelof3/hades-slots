class_name OverflowCheck
extends RefCounted
## Debug: finds text that does not fit (screen previews with --overflow).
## Reports, per visible text control (Label, RichTextLabel, Button):
##   spill   its rect pokes out of the nearest framed ancestor (a panel,
##           button or card with a stylebox) by more than SLACK px
##   clip    a clip_text Label / Button whose text is wider than its box
##   cut     a RichTextLabel / autowrap Label whose text is taller than its box
##   off     its rect leaves the viewport
## Children of ScrollContainers are only checked against the scroll's rect
## horizontally (vertical overflow there is the point of scrolling).

const SLACK := 3.0

static func run(root: Node, label: String) -> Array:
	var out: Array = []
	var vp := root.get_viewport().get_visible_rect()
	_seen = 0
	_skipped = 0
	_walk(root, vp, out)
	print("OVERFLOWSTAT [%s] text controls %d, skipped %d" % [label, _seen, _skipped])
	for line: String in out:
		print("OVERFLOW [%s] %s" % [label, line])
	return out

static var _seen := 0
static var _skipped := 0

static func _walk(n: Node, vp: Rect2, out: Array) -> void:
	for c in n.get_children():
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c is Control:
			_check(c as Control, vp, out)
		_walk(c, vp, out)

static func _name(c: Control) -> String:
	var t := ""
	if c is Label:
		t = (c as Label).text
	elif c is RichTextLabel:
		t = (c as RichTextLabel).get_parsed_text()
	elif c is Button:
		t = (c as Button).text
	t = t.replace("\n", " ").strip_edges()
	if t.length() > 48:
		t = t.substr(0, 45) + "..."
	var owner := c.get_parent()
	var trail := ""
	for i in 3:
		if owner == null:
			break
		trail = "%s/%s" % [owner.get_class() if owner.name.begins_with("@") else String(owner.name), trail]
		owner = owner.get_parent()
	return "\"%s\" (%s %s)" % [t, c.get_class(), trail.trim_suffix("/")]

static func _check(c: Control, vp: Rect2, out: Array) -> void:
	var is_text := c is Label or c is RichTextLabel or (c is Button and (c as Button).text != "")
	if not is_text or c.modulate.a < 0.05 or c.size.x < 1.0:
		return
	if _hidden_by_ancestor(c):
		return
	_seen += 1
	var r := c.get_global_rect()
	var xf := c.get_global_transform_with_canvas()
	if absf(xf.get_rotation()) > 0.01 or absf(xf.get_scale().x - 1.0) > 0.05:
		_skipped += 1
		return   # animated (popping / tilted): skip
	# Text taller / wider than its own box.
	if c is RichTextLabel:
		var rt := c as RichTextLabel
		if not rt.scroll_active and rt.get_content_height() > rt.size.y + SLACK:
			out.append("cut %s: %d px of text in %d px" % [_name(c), rt.get_content_height(), rt.size.y])
	elif c is Label:
		var l := c as Label
		var font := l.get_theme_font("font")
		var fsz := l.get_theme_font_size("font_size")
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var w := font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			if w > l.size.x + SLACK:
				out.append("clip %s: %d px of text in %d px" % [_name(c), w, l.size.x])
		else:
			var lines := l.get_line_count()
			var vis := l.get_visible_line_count()
			if l.max_lines_visible < 0 and vis < lines:
				out.append("cut %s: %d of %d lines shown" % [_name(c), vis, lines])
	elif c is Button:
		var b := c as Button
		if b.clip_text:
			var font := b.get_theme_font("font")
			var w := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			var sb := b.get_theme_stylebox("normal")
			var room := b.size.x - (sb.get_content_margin(SIDE_LEFT) + sb.get_content_margin(SIDE_RIGHT) if sb else 0.0)
			if b.icon != null:
				room -= b.icon.get_width()
			if w > room + SLACK:
				out.append("clip %s: %d px of text in %d px" % [_name(c), w, room])
	# Out of its frame.
	var frame := _frame_of(c)
	if frame != null:
		var fr := frame.get_global_rect()
		var scroll := _scroll_of(c)
		var spill := maxf(maxf(fr.position.x - r.position.x, r.end.x - fr.end.x), 0.0)
		if scroll == null or not frame.is_ancestor_of(scroll):
			spill = maxf(spill, maxf(fr.position.y - r.position.y, r.end.y - fr.end.y))
		if spill > SLACK and not _clipped_by(c, frame):
			out.append("spill %s: %d px out of its %s" % [_name(c), spill, frame.get_class()])
	if not vp.grow(1.0).encloses(r) and _scroll_of(c) == null:
		out.append("off %s at %s" % [_name(c), r])

## The nearest ancestor that draws a box (a panel / button / card).
static func _frame_of(c: Control) -> Control:
	var p := c.get_parent()
	while p != null and p is Control:
		var pc := p as Control
		if pc is ScrollContainer:
			return pc
		if pc is PanelContainer or pc is Panel:
			var sb := pc.get_theme_stylebox("panel")
			if sb != null and not (sb is StyleBoxEmpty):
				return pc
		if pc is Button and pc != c:
			return pc
		p = p.get_parent()
	return null

static func _scroll_of(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null

static func _clipped_by(c: Control, frame: Control) -> bool:
	var p := c.get_parent()
	while p != null and p != frame:
		if p is Control and (p as Control).clip_contents:
			return true
		p = p.get_parent()
	return frame.clip_contents

static func _hidden_by_ancestor(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is CanvasItem and (p as CanvasItem).modulate.a < 0.05:
			return true
		p = p.get_parent()
	return false
