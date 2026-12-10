class_name SoulBar
extends Control
## The round's experience bar: souls saved towards the target. Tick marks at
## every 20% are boon cards (lit once earned). A pending (uncollected) spin
## shows as a pale ghost extension, or a red bite when Tartarus will claim.

var target := 1
var value := 0.0             # displayed (animated) souls
var pending := 0             # uncollected spin score (may be negative)
var cards := 0               # cards earned this round (0..4)
var steps := 5
var _shown_value := 0.0
var _flash := 0.0
var _clock := 0.0
var _tween: Tween
var _frame_box: StyleBoxTexture
var _fill_tex: Texture2D
var _gem: Texture2D
var _plaque: StyleBoxTexture

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = "Souls saved this round. Every 20% of the target earns a boon card; reach 100% to clear the round."

func set_state(souls: int, tgt: int, p_cards: int, p_pending: int, animate: bool = true) -> void:
	target = maxi(1, tgt)
	pending = p_pending
	if p_cards > cards:
		_flash = 1.0
	cards = p_cards
	if _tween:
		_tween.kill()
	if animate:
		_tween = create_tween()
		_tween.tween_property(self, "value", float(souls), Prefs.anim_time(0.6)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		value = souls
	queue_redraw()

func _process(delta: float) -> void:
	_clock += delta
	_flash = maxf(0.0, _flash - delta * 1.2)
	queue_redraw()

func _x(v: float) -> float:
	return clampf(v / target, 0.0, 1.0) * size.x

func _draw() -> void:
	var h := size.y
	# Frame from the HUD sheet (progress_frame), fill clipped inside it.
	var frame := Rect2(0, h * 0.18, size.x, h * 0.64)
	if _frame_box == null:
		_frame_box = UI.sbox("hud/progress_frame")
		_fill_tex = UI.stex("hud/progress_fill_flat")
		_gem = UI.stex("hud/milestone")
		_plaque = UI.sbox("hud/verdict_heading")
	draw_style_box(_frame_box, frame)
	var bar := Rect2(frame.position.x + 14, frame.position.y + frame.size.y * 0.3, frame.size.x - 28, frame.size.y * 0.4)
	var fill := clampf(value / target, 0.0, 1.0) * bar.size.x
	if fill > 0.0:
		draw_texture_rect(_fill_tex, Rect2(bar.position, Vector2(fill, bar.size.y)), false)
		draw_rect(Rect2(bar.position, Vector2(fill, bar.size.y * 0.35)), Color(1, 0.97, 0.8, 0.25))
	if pending > 0:
		var to := clampf((value + pending) / target, 0.0, 1.0) * bar.size.x
		var a := 0.45 + 0.25 * sin(_clock * 6.0)
		draw_rect(Rect2(bar.position + Vector2(fill, 0), Vector2(to - fill, bar.size.y)), Color(1, 0.93, 0.6, a))
	elif pending < 0:
		var from := clampf(maxf(0.0, value + pending) / target, 0.0, 1.0) * bar.size.x
		draw_rect(Rect2(bar.position + Vector2(from, 0), Vector2(fill - from, bar.size.y)), Color(UI.CRIMSON, 0.55 + 0.3 * sin(_clock * 9.0)))
	# Boon milestones: gold gems at every 20%, bright once earned.
	for i in range(1, steps):
		var x := bar.position.x + bar.size.x * i / steps
		var lit := i <= cards
		var gs := h * 0.5
		var r := Rect2(x - gs * 0.5, h * 0.5 - gs * 0.5, gs, gs)
		draw_line(Vector2(x, frame.position.y + 3), Vector2(x, frame.end.y - 3), Color(UI.GOLD, 0.35), 1.0)
		if lit:
			SoulArt.glow(self, r.get_center(), gs * (0.9 + 0.8 * _flash), Color(UI.GOLD, 0.45 + 0.4 * _flash))
		draw_texture_rect(_gem, r, false, Color.WHITE if lit else Color(0.5, 0.45, 0.6, 0.9))
		if lit and _flash > 0.0 and i == cards:
			draw_rect(r.grow(4 + 10 * (1.0 - _flash)), Color(UI.GOLD, _flash * 0.6), false, 2)
	# Centre plaque with the count.
	var font := UI.number_font()
	var txt := "%s / %s" % [UI.big(int(round(value))), UI.big(target)]
	if pending != 0:
		txt += "  (%s%s)" % ["+" if pending > 0 else "", UI.big(pending)]
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var pr := Rect2(size.x * 0.5 - tw * 0.5 - 26, 0, tw + 52, h)
	draw_style_box(_plaque, pr)
	var base := h * 0.5 + 6
	draw_string_outline(font, Vector2(0, base), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, 5, Color(0.04, 0.01, 0.08, 0.95))
	draw_string(font, Vector2(0, base), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color("#f4ecff"))
