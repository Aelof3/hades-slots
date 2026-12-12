class_name MachineFrame
extends Control
## The slot-machine cabinet, assembled from slices of slot-machine.png so it
## can hold 3-10 wheels and 1-5 rows: left tower + lever, one column unit
## (window + pillar) per wheel, the right tower, the skull crest centred on a
## beam that stretches with the width, and the arched base below.
## All geometry is in source pixels; `s` maps source -> design pixels.

const SRC := "res://assets/source/slot-machine-nolever.png"   # painted lever erased (tools/bake_lever.gd)
const LEVER_DIR := "res://assets/scene/lever/"
const LEFT_W := 297.0          # left tower incl. lever, up to the first window
const UNIT_X := 297.0          # window + pillar repeated per wheel
const UNIT_W := 244.0
const WIN_W := 181.0           # window width
const LAST_X := 786.0          # the last window (without pillar)
const LAST_W := 179.0
const RIGHT_X := 965.0
const RIGHT_W := 289.0
const TOP_H := 549.0           # crest band
const BAND_Y := 549.0
const BAND_H := 328.0          # source window height
const BOT_Y := 877.0
const BOT_H := 377.0
const TOWER_W := 330.0         # top band: towers either side of the crest
const CREST_X := 330.0
const CREST_W := 594.0
const BEAM_Y := 478.0          # beam rows used to widen the crest band
const BEAM_X := 404.0
const BEAM_W := 30.0
const STEP_SRC := 167.0        # tile step in source pixels
const EDGE_ROWS := 0.6         # partial rows visible above + below

var wheels := 3
var rows := 1
var s := 0.4
var tex: Texture2D
## Animated lever (6 frames, upright -> fully pulled). `lever_t` is the
## frame position (0..5); pull() snaps it down and springs it back.
signal lever_clicked
var lever_t := 0.0:
	set(v):
		lever_t = v
		queue_redraw()
var _lever: Array[Texture2D] = []
var _lever_box := Rect2()
var _lever_tween: Tween
var _lever_hit: Control

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The cabinet and lever art is drawn at ~0.4x: smooth, mipmapped sampling
	# (mipmaps on in their .import files) instead of the project's nearest
	# filter, which left the edges jagged.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# ...and the hard pixel-art alpha edges are softened by ~1 screen pixel.
	if not silhouette:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/smooth_edges.gdshader")
		m.set_shader_parameter("radius", 1.0 / maxf(0.05, s))
		material = m
	if silhouette:
		return
	var cabinet_path := SRC
	var lever_path := LEVER_DIR
	if Game.run != null:
		var skin := "res://assets/source/machines/%s.png" % Game.run.machine
		if ResourceLoader.exists(skin):
			cabinet_path = skin
		var handle_dir := LEVER_DIR + Game.run.handle + "/"
		if FileAccess.file_exists(handle_dir + "lever.json"):
			lever_path = handle_dir
	tex = UI.tex(cabinet_path)
	for i in 6:
		_lever.append(UI.tex(lever_path + "lever_%d.png" % i))
	var f := FileAccess.open(lever_path + "lever.json", FileAccess.READ)
	if f != null:
		var d: Dictionary = JSON.parse_string(f.get_as_text())
		_lever_box = Rect2(float(d["x"]), float(d["y"]), float(d["w"]), float(d["h"]))
	# Clicking the lever pulls it (the screen decides what that does).
	_lever_hit = Control.new()
	_lever_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_lever_hit.mouse_default_cursor_shape = Control.CURSOR_DRAG   # grab the lever
	_lever_hit.tooltip_text = "Pull the lever (spin)"
	_lever_hit.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			lever_clicked.emit())
	add_child(_lever_hit)
	_sync_glow.call_deferred()

## The lever is pulled: down fast, a beat, then it springs back up.
func pull() -> void:
	if _lever_tween:
		_lever_tween.kill()
	var calm := bool(Persist.settings.get("reduced_motion", false))
	_lever_tween = create_tween()
	_lever_tween.tween_property(self, "lever_t", 5.0, 0.1 if calm else 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_lever_tween.tween_interval(0.08)
	_lever_tween.tween_property(self, "lever_t", 0.0, 0.2 if calm else 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Where the lever's knob is right now (parent/design coordinates). The
## forward pull brings the knob down towards the viewer, onto the mount.
func knob_point() -> Vector2:
	var f := clampf(lever_t / 5.0, 0.0, 1.0)
	var up := Vector2(_lever_box.position.x + _lever_box.size.x * 0.14, _lever_box.position.y + _lever_box.size.y * 0.06)
	var dn := Vector2(_lever_box.position.x + _lever_box.size.x * 0.55, _lever_box.position.y + _lever_box.size.y * 0.72)
	return position + up.lerp(dn, f * f) * s

static func src_width(n: int) -> float:
	return LEFT_W + UNIT_W * (n - 1) + LAST_W + RIGHT_W

static func window_h_src(r: int) -> float:
	return STEP_SRC * (r + EDGE_ROWS)

static func src_height(r: int) -> float:
	return TOP_H + window_h_src(r) + BOT_H

## Lays the frame out for n wheels and r rows inside `area` (design px).
func configure(n: int, r: int, area: Rect2, max_scale: float = 0.40) -> void:
	wheels = n
	rows = r
	s = minf(max_scale, minf(area.size.x / src_width(n), area.size.y / src_height(r)))
	size = Vector2(src_width(n), src_height(r)) * s
	position = Vector2(area.position.x + (area.size.x - size.x) * 0.5, area.end.y - size.y).floor()
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("radius", 1.0 / maxf(0.05, s))
	queue_redraw()
	if is_inside_tree():
		_sync_glow.call_deferred()

## Window rect of wheel i in design coordinates (parent space).
func window_rect(i: int) -> Rect2:
	var x := LEFT_W + UNIT_W * i
	return Rect2(position + Vector2(x, TOP_H) * s, Vector2(WIN_W, window_h_src(rows)) * s)

func tile_step() -> float:
	return STEP_SRC * s

## Where the intake pipe meets the cabinet and where the chutes leave it.
func intake_point() -> Vector2:
	return position + Vector2(170, TOP_H + window_h_src(rows) + 100) * s

func chute_point() -> Vector2:
	return position + Vector2(size.x / s - 154, TOP_H + window_h_src(rows) + 100) * s

func _piece(src: Rect2, dst: Rect2) -> void:
	draw_texture_rect_region(tex, Rect2(dst.position * s, dst.size * s), src)

func _row(y_src: float, h_src: float, y_dst: float, h_dst: float) -> void:
	_piece(Rect2(0, y_src, LEFT_W, h_src), Rect2(0, y_dst, LEFT_W, h_dst))
	var x := LEFT_W
	for i in wheels - 1:
		_piece(Rect2(UNIT_X, y_src, UNIT_W, h_src), Rect2(x, y_dst, UNIT_W, h_dst))
		x += UNIT_W
	_piece(Rect2(LAST_X, y_src, LAST_W, h_src), Rect2(x, y_dst, LAST_W, h_dst))
	x += LAST_W
	_piece(Rect2(RIGHT_X, y_src, RIGHT_W, h_src), Rect2(x, y_dst, RIGHT_W, h_dst))

## Abyss cosmetics: a pulsing glow behind the cabinet and around the handle.
var _glow_t := 0.0

## silhouette: a bare copy (cabinet pieces only) rendered off-screen as the
## shape the machine glow cosmetic blurs (shaders/machine_glow.gdshader).
var silhouette := false
var _glow_vp: SubViewport = null
var _glow_copy: MachineFrame = null
var _glow_rect: TextureRect = null
const GLOW_MARGIN := 48.0

func _process(delta: float) -> void:
	if silhouette:
		return
	if Abyss.slot_on(Persist.profile, "handle_glow"):
		_glow_t += delta
		queue_redraw()

## The machine glow: a copy of the cabinet in a SubViewport, shown behind the
## real one through the glow shader, so the light hugs the machine's outline.
func _sync_glow() -> void:
	var on := not silhouette and Abyss.slot_on(Persist.profile, "machine_glow")
	if not on:
		if _glow_vp != null:
			_glow_vp.queue_free()
			_glow_rect.queue_free()
			_glow_vp = null
		return
	if _glow_vp == null:
		_glow_vp = SubViewport.new()
		_glow_vp.transparent_bg = true
		_glow_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_glow_copy = MachineFrame.new()
		_glow_copy.silhouette = true
		_glow_vp.add_child(_glow_copy)
		add_child(_glow_vp)
		_glow_rect = TextureRect.new()
		_glow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_glow_rect.show_behind_parent = true
		_glow_rect.texture = _glow_vp.get_texture()
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/machine_glow.gdshader")
		_glow_rect.material = m
		add_child(_glow_rect)
	(_glow_rect.material as ShaderMaterial).set_shader_parameter("glow_color", Abyss.slot_color(Persist.profile, "machine_glow", Color.WHITE))
	_glow_copy.wheels = wheels
	_glow_copy.rows = rows
	_glow_copy.s = s
	_glow_copy.tex = tex
	_glow_copy.size = size
	_glow_copy.position = Vector2(GLOW_MARGIN, GLOW_MARGIN)
	_glow_copy.queue_redraw()
	_glow_vp.size = Vector2i((size + Vector2.ONE * GLOW_MARGIN * 2.0).ceil())
	_glow_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_glow_rect.position = -Vector2.ONE * GLOW_MARGIN
	_glow_rect.size = Vector2(_glow_vp.size)

func _draw() -> void:
	if tex == null:
		return
	var w := src_width(wheels)
	var wh := window_h_src(rows)
	# Top: towers at both ends, crest centred, beam filling the gaps.
	_piece(Rect2(0, 0, TOWER_W, TOP_H), Rect2(0, 0, TOWER_W, TOP_H))
	_piece(Rect2(RIGHT_X + RIGHT_W - TOWER_W, 0, TOWER_W, TOP_H), Rect2(w - TOWER_W, 0, TOWER_W, TOP_H))
	var crest_x := (w - CREST_W) * 0.5
	var gap := crest_x - TOWER_W
	if gap > 0.5:
		_piece(Rect2(BEAM_X, BEAM_Y, BEAM_W, TOP_H - BEAM_Y), Rect2(TOWER_W, BEAM_Y, gap, TOP_H - BEAM_Y))
		_piece(Rect2(BEAM_X, BEAM_Y, BEAM_W, TOP_H - BEAM_Y), Rect2(crest_x + CREST_W, BEAM_Y, gap, TOP_H - BEAM_Y))
	_piece(Rect2(CREST_X, 0, CREST_W, TOP_H), Rect2(crest_x, 0, CREST_W, TOP_H))
	# Window band stretched to the number of rows, then the base.
	_row(BAND_Y, BAND_H, TOP_H, wh)
	_row(BOT_Y, BOT_H, TOP_H + wh, BOT_H)
	if silhouette:
		# Solid windows: the glow only rises off the outer silhouette.
		draw_rect(Rect2(Vector2(LEFT_W - 28, TOP_H - 28) * s, Vector2(UNIT_W * (wheels - 1) + WIN_W + 56, wh + 56) * s), Color.WHITE)
		return
	# The lever, fixed in size on the tower's side.
	if not silhouette and not _lever.is_empty() and _lever_box.size != Vector2.ZERO:
		var fr: Texture2D = _lever[clampi(int(round(lever_t)), 0, 5)]
		if Abyss.slot_on(Persist.profile, "handle_glow"):
			var hc := Abyss.slot_color(Persist.profile, "handle_glow", Color.WHITE)
			var kp := (knob_point() - position)
			var hp := 0.75 + 0.25 * sin(_glow_t * 3.1)
			var lb := Rect2(_lever_box.position * s, _lever_box.size * s)
			SoulArt.glow(self, lb.get_center(), lb.size.y * 0.55, Color(hc, 0.22 * hp))
			SoulArt.glow(self, kp, 34.0 * s / 0.4, Color(hc, 0.55 * hp))
		if fr != null:
			draw_texture_rect(fr, Rect2(_lever_box.position * s, _lever_box.size * s), false)
		_lever_hit.position = Vector2(_lever_box.position.x + _lever_box.size.x * 0.25, _lever_box.position.y) * s
		_lever_hit.size = Vector2(_lever_box.size.x * 0.75, _lever_box.size.y * 0.7) * s
