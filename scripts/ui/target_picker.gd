class_name TargetPicker
extends Control
## Modal targeting for wheel edits and targeted relics. Shows wheel previews,
## lets the player pick valid wheels (and a tile type when required), and
## previews the result. Cancelling never applies anything.

signal done(targets: Dictionary)
signal cancelled

var def: Dictionary
var wheels: Array
var picked: Array = []
var chosen_type := ""
var _rows: VBoxContainer
var _types: HBoxContainer
var _confirm: Button
var _hint: Label

func open(p_def: Dictionary, p_wheels: Array) -> void:
	def = p_def
	wheels = p_wheels
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.dim_overlay())
	var v := UI.vbox(8)
	v.custom_minimum_size = Vector2(900, 0)
	var head := UI.hbox(10)
	head.add_child(UI.icon_rect(UI.upgrade_tex(def), 48))
	var hv := UI.vbox(2)
	hv.add_child(UI.label(String(def["name"]), 22, UI.rarity_color(String(def["rarity"])), true))
	var d := UI.label(String(def["desc"]), 14)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 780
	hv.add_child(d)
	head.add_child(hv)
	v.add_child(head)
	_hint = UI.label("", 14, UI.CYAN)
	v.add_child(_hint)
	_rows = UI.vbox(6)
	v.add_child(_rows)
	_types = UI.hbox(6)
	v.add_child(_types)
	var h := UI.hbox(10)
	_confirm = UI.button("Confirm", _on_confirm, 200)
	_confirm.icon = UI.ui_tex("icon_check")
	h.add_child(_confirm)
	var back := UI.button("Back", func() -> void:
		cancelled.emit()
		queue_free(), 160)
	back.icon = UI.ui_tex("icon_close")
	h.add_child(back)
	v.add_child(h)
	UI.center_in(self, UI.panel(v, Color(UI.PANEL, 0.97), UI.BORDER_HI))
	_rebuild()

## Why wheel i can't take this edit (load-out limits), for the tooltip.
func _why_not(i: int) -> String:
	var p: Dictionary = def.get("params", {})
	var ty := String(p.get("type", p.get("to", "")))
	if ty != "":
		var why: Array = []
		WheelOps.room_for(wheels, i, ty, Effects.limits(), why)
		match String(why[0]) if not why.is_empty() else "":
			"full": return "This wheel is full (%d tiles)." % int(Effects.limits()["capacity"])
			"type": return "This wheel already holds the most %s it can." % ContentDB.db().tile_name(ty)
			"loadout": return "Your machine's special load-out is full: no room for a new kind of special tile."
	return "Nothing on this wheel can take this."

func _spec() -> Dictionary:
	return Effects.target_spec(def)

func _valid() -> Array[int]:
	if Effects.is_edit(def) and def["kind"] != "copy_wheel":
		return Effects.valid_wheels(def, wheels)
	var all: Array[int] = []
	for i in wheels.size():
		all.append(i)
	return all

func _rebuild() -> void:
	for c in _rows.get_children():
		c.queue_free()
	for c in _types.get_children():
		c.queue_free()
	var spec := _spec()
	var need := int(spec["pick"])
	var valid := _valid()
	if bool(spec["ordered"]):
		_hint.text = "Choose the SOURCE wheel, then the wheel to overwrite. (%d/2)" % picked.size()
	elif need > 0:
		_hint.text = "Choose %d wheel(s). (%d/%d)" % [need, picked.size(), need]
	for i in wheels.size():
		var row := UI.hbox(8)
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = picked.has(i)
		var tag := ""
		if bool(spec["ordered"]) and picked.has(i):
			tag = "  [source]" if picked.find(i) == 0 else "  [overwrite]"
		b.text = "Wheel %d%s" % [i + 1, tag]
		b.custom_minimum_size.x = 170
		b.disabled = not valid.has(i) and not picked.has(i)
		if b.disabled:
			b.tooltip_text = _why_not(i)
		b.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if b.disabled else Control.CURSOR_CROSS
		b.pressed.connect(func() -> void:
			Sfx.play("ui")
			if picked.has(i):
				picked.erase(i)
			elif picked.size() < need:
				picked.append(i)
			chosen_type = ""
			_rebuild())
		row.add_child(b)
		row.add_child(UI.wheel_strip(wheels[i], 26, 26))
		_rows.add_child(row)
	if bool(spec["choose_type"]) and picked.size() == 1:
		_types.add_child(UI.label("Tile type:", 15))
		for ty in Effects.valid_types(def, wheels[int(picked[0])]):
			var tb := Button.new()
			tb.toggle_mode = true
			tb.button_pressed = chosen_type == ty
			tb.icon = UI.tile_tex(ty)
			tb.expand_icon = true
			tb.custom_minimum_size = Vector2(110, 40)
			tb.mouse_default_cursor_shape = Control.CURSOR_CROSS
			tb.text = ContentDB.db().tile_name(ty)
			tb.pressed.connect(func() -> void:
				Sfx.play("ui")
				chosen_type = ty
				_rebuild())
			_types.add_child(tb)
	_confirm.disabled = not Effects.validate_targets(def, _targets(), wheels)
	if not _rows.get_children().is_empty():
		(_rows.get_child(0).get_child(0) as Control).grab_focus.call_deferred()

func _targets() -> Dictionary:
	var t := {"wheels": picked.duplicate()}
	if chosen_type != "":
		t["type"] = chosen_type
	return t

func _on_confirm() -> void:
	var t := _targets()
	if Effects.validate_targets(def, t, wheels):
		done.emit(t)
		queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
		queue_free()
