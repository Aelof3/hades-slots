extends GrimoireScreen
## Achievements in the grimoire layout: one page of icon cards (earned ones
## framed in gold on dark gold with their flavour line, locked ones in grey
## with a greyed icon and a padlock), with
## All / Earned / Locked filters and a progress count.

func setup(_args: Dictionary) -> void:
	var db := ContentDB.db()
	var got: Dictionary = Persist.profile.get("achievements", {})
	build_grimoire("Achievements", "Deeds of the Lord of the Dead. Earned in standard runs; each reward is claimed once.", [])
	_open("all")
	_page_title.text = "%d / %d EARNED" % [got.size(), db.achievement_order.size()]

func _fill_page(_id: String) -> void:
	var db := ContentDB.db()
	var got: Dictionary = Persist.profile.get("achievements", {})
	_filter_buttons([["", "All", LIGHT], ["earned", "Earned", UI.GOLD], ["locked", "Locked", Color("#9d90bd")]])
	for id in db.achievement_order:
		var a: Dictionary = db.achievements[id]
		var done := got.has(id)
		var tags := "+%d Legacy" % int(a["legacy"])
		if String(a.get("unlock", "")) != "":
			var un: Dictionary = db.unlocks.get(String(a["unlock"]), {})
			tags += " · unlocks %s" % String(un.get("name", String(a["unlock"]).replace("_", " ").capitalize()))
		var desc := String(a["desc"])
		if done:
			desc += "\n[i][color=#ffe6bc]%s[/color][/i]" % a.get("flavor", "")
		var icon := UI.tex(db.icon_path(String(a.get("icon", "tiles/elysium"))))
		# Tag line in the card's own palette (muted gold / grey, not purple).
		var tag_line := "[color=%s]%s[/color]" % ["#ffdb85" if done else "#8e8b94", ("Earned · " if done else "") + tags]
		var c := _card(icon, String(a["name"]), UI.GOLD if done else Color("#a8a6ad"), tag_line, desc, not done, "")
		c.set_meta("filter", "earned" if done else "locked")
		c.set_meta("search", ("%s %s %s" % [a["name"], tags, a["desc"]]).to_lower())   # without the colour tags
		_recolor(c, done)

const GOLD_METAL := preload("res://shaders/achievement_gold.gdshader")
const RAMP := preload("res://shaders/tint_ramp.gdshader")
var _ramps := {}

## A shared ramp material: gold frames on dark gold, grey frames, grey icons.
func _ramp(kind: String) -> ShaderMaterial:
	if not _ramps.has(kind):
		var m := ShaderMaterial.new()
		m.shader = RAMP
		var cols: Array = {"gold": [Color("#3a1d02"), Color("#ffb83d"), 1.9, 2.0],
			"grey": [Color("#151417"), Color("#9c99a3"), 1.9, 2.2],
			"icon": [Color("#0c0c0e"), Color("#b4b2b8"), 1.3, 1.0]}[kind]
		m.set_shader_parameter("dark", cols[0])
		m.set_shader_parameter("light", cols[1])
		m.set_shader_parameter("gain", cols[2])
		m.set_shader_parameter("curve", cols[3])
		_ramps[kind] = m
	return _ramps[kind]

## Earned: the card and its icon frame turn gold on dark gold. Locked: grey
## frames, a greyed icon and neutral (not purple) dimming.
func _recolor(c: PanelContainer, done: bool) -> void:
	var frame_mat := _ramp("gold" if done else "grey")
	if done:
		var metal := ShaderMaterial.new()
		metal.shader = GOLD_METAL
		metal.set_shader_parameter("animate", not (Prefs.s("reduced_motion") or Prefs.s("reduced_flashes")))
		c.material = metal
		c.resized.connect(_resize_metal.bind(c, metal))
		_resize_metal(c, metal)
	else:
		c.material = frame_mat
	var row := c.get_child(0) as HBoxContainer
	var frame := row.get_child(0) as PanelContainer
	frame.material = frame_mat
	var head := (row.get_child(1) as VBoxContainer).get_child(0) as HBoxContainer
	if done:
		var title := head.get_child(0) as Label
		title.add_theme_font_override("font", UI.title_font())
		title.add_theme_color_override("font_color", Color("#ffedac"))
		title.add_theme_color_override("font_outline_color", Color("#291100"))
		title.add_theme_constant_override("outline_size", 4)
	else:
		c.modulate = Color(0.82, 0.82, 0.82)
		var icon := frame.get_child(0).get_child(0) as CanvasItem
		if icon != null:
			icon.material = _ramp("icon")
		# The padlock (last in the name row) greys out too.
		var lock := head.get_child(head.get_child_count() - 1) as TextureRect
		if lock != null:
			lock.material = _ramp("icon")


func _resize_metal(card: Control, metal: ShaderMaterial) -> void:
	metal.set_shader_parameter("bounds", card.size)
