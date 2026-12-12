class_name AchievementToast
extends Control
## The achievement showpiece (see Main._next_achievement): a banner drops in
## from the top with a back-ease, its icon spins up inside a rotating gold
## burst, a shimmer sweeps across, then the name, the flavour line and the
## reward (Legacy, plus any unlock). Holds, then rises away. Click to dismiss.

signal finished

var _panel: PanelContainer
var _icon: TextureRect
var _burst := 0.0
var _shine := -1.0
var _clock := 0.0
var _done := false

func setup(def: Dictionary) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UI.skin("modal_frame"))
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_leave())
	var h := UI.hbox(16)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(84, 84)
	_icon = TextureRect.new()
	_icon.texture = UI.tex(ContentDB.db().icon_path(String(def.get("icon", "tiles/elysium"))))
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size = Vector2(76, 76)
	_icon.position = Vector2(4, 4)
	_icon.pivot_offset = Vector2(38, 38)
	holder.add_child(_icon)
	holder.draw.connect(func() -> void:
		var c := Vector2(42, 42)
		var b := _burst
		# God-rays: soft wedges that widen and fade outwards, in two
		# counter-rotating layers of uneven length, over a warm bloom.
		SoulArt.glow(holder, c, 90.0 * b + 10.0, Color(UI.GOLD, 0.35 * b))
		for layer in 2:
			var n := 14 if layer == 0 else 9
			var spin := _clock * (0.25 if layer == 0 else -0.16)
			for k in n:
				var hr := absf(fmod(sin(float(k * 7 + layer * 31) * 12.9898) * 43758.5453, 1.0))
				var a := TAU * (float(k) + hr * 0.4) / n + spin
				var flick := 0.75 + 0.25 * sin(_clock * (1.5 + hr * 2.0) + k)
				var length := (70.0 + 60.0 * hr) * (0.4 + 0.6 * b) * flick
				var half := (0.06 + 0.07 * hr) if layer == 0 else (0.1 + 0.07 * hr)
				var d0 := Vector2(cos(a), sin(a))
				var side := d0.orthogonal()
				var p1 := c + Vector2(cos(a - half), sin(a - half)) * length
				var p2 := c + Vector2(cos(a + half), sin(a + half)) * length
				var core := Color("#fff1c2") if layer == 0 else UI.GOLD
				var a0 := (0.8 if layer == 0 else 0.45) * b * flick
				# Starts at the icon's rim (bright, narrow) and fans out to nothing.
				holder.draw_polygon(PackedVector2Array([c + d0 * 34.0 + side * 2.5, p1, p2, c + d0 * 34.0 - side * 2.5]),
					PackedColorArray([Color(core, a0), Color(UI.GOLD, 0.0), Color(UI.GOLD, 0.0), Color(core, a0)]))
		SoulArt.glow(holder, c, 46.0, Color("#fff1c2", 0.45 * b))
		holder.draw_arc(c, 40.0, 0.0, TAU, 48, Color(UI.GOLD, 0.35 + 0.4 * b), 1.5, true))
	holder.show_behind_parent = false
	h.add_child(holder)
	var v := UI.vbox(2)
	v.add_child(UI.label("ACHIEVEMENT UNLOCKED", 12, UI.CYAN, true))
	var nm := UI.label(String(def.get("name", "?")).to_upper(), 24, UI.GOLD, true)
	UI.use_display(nm)
	v.add_child(nm)
	var fl := UI.rich("[i]%s[/i]" % def.get("flavor", def.get("desc", "")), 15)
	fl.custom_minimum_size = Vector2(380, 0)
	v.add_child(fl)
	var reward := "[color=#7fe6ff]+%d Legacy[/color]" % int(def.get("legacy", 0))
	if String(def.get("unlock", "")) != "":
		var un: Dictionary = ContentDB.db().unlocks.get(String(def["unlock"]), {})
		reward += "   [color=#f4c95d]Unlocked: %s[/color]" % un.get("name", String(def["unlock"]).capitalize())
	v.add_child(UI.rich("%s   [color=#9d90bd]%s[/color]" % [reward, def.get("desc", "")], 13))
	h.add_child(v)
	_panel.add_child(h)
	add_child(_panel)
	_play.call_deferred()

func _play() -> void:
	var ps := _panel.get_combined_minimum_size()
	_panel.size = ps
	var x := (size.x - ps.x) * 0.5
	_panel.position = Vector2(x, -ps.y - 20)
	_icon.scale = Vector2.ZERO
	var calm := bool(Persist.settings.get("reduced_motion", false))
	var tw := create_tween()
	tw.tween_property(_panel, "position:y", 56.0, 0.15 if calm else 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_icon, "scale", Vector2.ONE * 1.25, 0.1 if calm else 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_icon, "rotation", 0.0 if calm else TAU, 0.1 if calm else 0.45).from(0.0)
	tw.parallel().tween_property(self, "_burst", 1.0, 0.3)
	tw.tween_callback(func() -> void: Sfx.play("achievement"))
	tw.tween_property(_icon, "scale", Vector2.ONE, 0.2)
	tw.tween_property(self, "_shine", 1.4, 0.7).from(-0.4)
	tw.tween_interval(2.8)
	tw.tween_callback(_leave)

func _leave() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_panel, "position:y", -_panel.size.y - 30.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "_burst", 0.0, 0.3)
	await tw.finished
	finished.emit()
	queue_free()

func _process(delta: float) -> void:
	_clock += delta
	if _icon:
		(_icon.get_parent() as Control).queue_redraw()
	queue_redraw()

func _draw() -> void:
	if _panel == null or _shine < -0.3 or _shine > 1.3:
		return
	# A diagonal shimmer sweeping across the banner.
	var r := Rect2(_panel.position, _panel.size)
	var x := r.position.x + r.size.x * _shine
	var pts := PackedVector2Array([Vector2(x - 30, r.position.y + 6), Vector2(x + 10, r.position.y + 6), Vector2(x - 30, r.end.y - 6), Vector2(x - 70, r.end.y - 6)])
	draw_colored_polygon(pts, Color(1, 0.95, 0.75, 0.16))
