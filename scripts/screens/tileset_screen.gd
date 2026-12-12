extends GrimoireScreen
## Play the Odds: build the loadout a run starts from, outside gameplay.
##   Tilesets: every saved tileset (select, copy, delete, rename) and new tilesets
##          from the unlocked Engines' presets.
##   Tiles: the good tiles the wheels are dealt from (exact size, per-type
##          caps, a point budget, a limit on special kinds). Tartarus, Void
##          and hazards are added by the game and are shown for reference.
##   Upgrades: which unlocked upgrades the Forge and boon cards may offer.
## Everything is stored in the profile (Loadout) and saved on each change.

const CHAPTERS := [
	["tilesets", "Your Tilesets", "extra/grimoire"],
	["machine", "Machine", "@setup/judgment_engine"],
	["handle", "Handle", "extra/lever"],
	["tiles", "Tiles", "tiles/elysium"],
	["pool", "Upgrades", "extra/scythe"],
]
const ENGINE_ART := {"judgment": "setup/judgment_engine", "ferryman": "setup/ferryman", "mourning": "setup/mourning", "infernal": "setup/infernal"}

## The guided tour (after the tutorial, the first visit, or "Guided tour"):
## do = next (Continue), open:<page> (open that chapter), minus:/plus:<tile>.
const TOUR := [
	{"do": "next", "at": "summary", "say": "Here you [b]Play the Odds[/b], my lord. Every run is built from the tileset selected here: its [color=#f4c95d]machine[/color], its [color=#f4c95d]handle[/color], its [color=#f4c95d]tiles[/color] and its [color=#f4c95d]upgrade pool[/color]. This panel shows the tileset in use and whether it is ready."},
	{"do": "open:tilesets", "at": "idx:tilesets", "say": "Open [b]YOUR TILESETS[/b]."},
	{"do": "next", "at": "grid", "say": "Keep as many tilesets as you like. [b]Copy[/b] one to experiment, rename it at the top, and [b]Select[/b] the one to play. Starter tilesets below come from the original Engines."},
	{"do": "open:machine", "at": "idx:machine", "say": "Now the [b]MACHINE[/b]."},
	{"do": "next", "at": "grid", "say": "The machine base gives its own power, and decides the bad tiles every wheel carries: Tartarus, sometimes a Void. Clearing chapters of the Chronicle unlocks new machines."},
	{"do": "open:handle", "at": "idx:handle", "say": "Then the [b]HANDLE[/b]."},
	{"do": "next", "at": "grid", "say": "Your lever works each time you pull it: every few pulls, on the first or the last, after a dead spin... Choose one that suits your machine."},
	{"do": "open:tiles", "at": "idx:tiles", "say": "Now the heart of it: the [b]TILES[/b]."},
	{"do": "minus:asphodel", "at": "step:asphodel", "say": "Your wheels are dealt from exactly [b]60 good tiles[/b]. Each tile costs points from your budget and has a maximum, so no tileset is all Elysium. Press [b]−[/b] on Asphodel."},
	{"do": "plus:obol", "at": "step:obol", "say": "The tileset is one short. Press [b]+[/b] on Obol to fill the gap: more Soul Points, a little less salvation."},
	{"do": "next", "at": "summary", "say": "Keep it at 60 tiles and within the budget, or the run falls back to the Judgment preset. [color=#e0473f]Tartarus, Void and hazards[/color] are added by the game: you never pick them."},
	{"do": "open:pool", "at": "idx:pool", "say": "Last, the [b]UPGRADES[/b]."},
	{"do": "next", "at": "grid", "say": "Every upgrade starts [color=#8fe9a0]in the pool[/color]. Once you have [b]taken one in a run[/b], its padlock lets you leave it [color=#ff8a7a]out[/color] of what the Forge and boon cards may offer. Narrow it to chase a build, but at least 40 must stay in."},
	{"do": "next", "at": "", "say": "That is your loadout, my lord. Clear the chapters of the [b]Chronicle[/b] to unlock special tiles, machines, handles, upgrades and a bigger budget. Now go: the dead are waiting."},
]

var _coach: Coach = null
var _tour_i := -1
var _summary: RichTextLabel
var _counts := {}       # tile type -> Label
var _pool_btns := {}    # upgrade id -> Button

func setup(args: Dictionary) -> void:
	back_target = String(args.get("back", "menu"))
	build_grimoire("Play the Odds", "Try out builds: the machine, the handle, the tiles your wheels are dealt from and the upgrades the Fates may offer.", CHAPTERS)
	_summary = UI.rich("", 14)
	_summary.fit_content = true
	# The index column is fixed height: the summary grows only so far.
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		_summary.add_theme_font_size_override(k, UI.fs_cap(14, 1.25))
	_index_box.add_child(UI.divider())
	_index_box.add_child(_summary)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_index_box.add_child(spacer)
	var guide := UI.button("GUIDED TOUR", func() -> void: _start_tour())
	_plate_button(guide, "setup/back_button", 15)
	guide.custom_minimum_size = Vector2(0, 38)
	guide.tooltip_text = "Charon walks you through building a tileset."
	_index_box.add_child(guide)
	# The tour runs when asked for (the How to Play lesson hands over to it,
	# or Guided Tour), and on its own only on the very first visit.
	var seen := Persist.thread_flag("tileset_tour_done") or Persist.thread_flag("tileset_tour_offered")
	var tour := bool(args.get("tour", false)) or not seen
	if tour and not seen:
		Persist.set_thread_flag("tileset_tour_offered")
	_open("tilesets" if tour else String(args.get("page", "tilesets")))
	(_index_btns[_chapter] as Button).grab_focus.call_deferred()
	if tour:
		_start_tour.call_deferred()

# ----------------------------------------------------------------- tour ---

func _start_tour() -> void:
	if _coach == null:
		_coach = Coach.new()
		add_child(_coach)
		_coach.next_pressed.connect(func() -> void: _tour_did("next"))
		_coach.skippable = true
		_coach.skip_pressed.connect(_end_tour)
	_tour_i = 0
	_tour_show()

func _end_tour() -> void:
	_tour_i = -1
	if _coach != null:
		_coach.hide_task()
	Persist.set_thread_flag("tileset_tour_done")

func _tour_show() -> void:
	if _coach == null or _tour_i < 0 or _tour_i >= TOUR.size():
		return
	var st: Dictionary = TOUR[_tour_i]
	_coach.show_task(String(st["say"]), _tour_target(String(st["at"])), String(st["do"]) == "next")
	move_child(_coach, get_child_count() - 1)

func _tour_did(action: String) -> void:
	if _tour_i < 0 or _tour_i >= TOUR.size() or String(TOUR[_tour_i]["do"]) != action:
		return
	_tour_i += 1
	if _tour_i >= TOUR.size():
		_end_tour()
		return
	# Skip an "open" step for the page already showing.
	var nxt := String(TOUR[_tour_i]["do"])
	if nxt == "open:" + _chapter:
		_tour_did(nxt)
		return
	_tour_show.call_deferred()

func _tour_target(at: String) -> Callable:
	if at == "summary":
		return func() -> Rect2: return _summary.get_global_rect()
	if at == "grid":
		return func() -> Rect2: return _scroll.get_global_rect()
	if at.begins_with("idx:"):
		var id := at.substr(4)
		return func() -> Rect2: return (_index_btns[id] as Control).get_global_rect() if _index_btns.has(id) else Rect2()
	if at.begins_with("step:"):
		var t := at.substr(5)
		return func() -> Rect2:
			if not _counts.has(t) or not is_instance_valid(_counts[t]):
				return Rect2()
			return ((_counts[t] as Control).get_parent() as Control).get_global_rect()
	return Callable()

func go_back() -> void:
	if back_target == "setup":
		main.show_screen("setup")
	elif back_target == "chronicle":
		main.show_screen("chronicle")
	else:
		super.go_back()

func _profile() -> Dictionary:
	return Persist.profile

func _tileset() -> Dictionary:
	return Loadout.selected(_profile())

func _save() -> void:
	var got: Array[String] = []
	Achievements._try(Persist.profile, got, "architect", true)
	Persist.save_profile()
	if not got.is_empty():
		Game.achievements_unlocked.emit(got)
	_update_summary()

func _fill_page(id: String) -> void:
	_counts.clear()
	_overview = null
	_ov_cells.clear()
	_pool_btns.clear()
	_tour_did.call_deferred("open:" + id)
	match id:
		"tilesets": _page_tilesets()
		"machine": _page_machines()
		"handle": _page_handles()
		"tiles": _page_tiles()
		"pool": _page_pool()
	_update_summary()

# -------------------------------------------------------------- summary ---

func _update_summary() -> void:
	var p := _profile()
	var d := _tileset()
	var tiles: Dictionary = d["tiles"]
	var n := Loadout.count(tiles)
	var c := Loadout.cost(tiles)
	var b := Loadout.budget(p)
	var sk := Loadout.special_kinds(tiles).size()
	var ok := Loadout.problems(p, d, Persist.unlocked()).is_empty()
	var col := func(good: bool) -> String: return "#8fe9a0" if good else "#ff8a7a"
	_summary.text = "[b]%s[/b]\n[color=#9d90bd]%s · %s[/color]\nTiles [color=%s]%d / %d[/color]\nPoints [color=%s]%d / %d[/color]\nSpecial kinds [color=%s]%d / %d[/color]\nUpgrade pool [color=%s]%d[/color] (min %d)\n%s" % [
		d["name"], ContentDB.db().machines[d["engine"]]["name"], ContentDB.db().handles.get(Loadout.handle_of(d), {}).get("name", "-"),
		col.call(n == Loadout.size()), n, Loadout.size(),
		col.call(c <= b), c, b,
		col.call(sk <= Loadout.special_limit()), sk, Loadout.special_limit(),
		col.call(Loadout.pool_size(p, d) >= Loadout.min_pool(p)), Loadout.pool_size(p, d), Loadout.min_pool(p),
		"[color=#8fe9a0]Ready to play.[/color]" if ok else "[color=#ff8a7a]Not playable yet: the run uses the Engine's preset.[/color]"]
	for t: String in _counts:
		(_counts[t] as Label).text = "%d" % int(tiles.get(t, 0))
	if _overview != null and is_instance_valid(_overview):
		_fill_overview()

func _small(text: String, cb: Callable, w: int = 0) -> Button:
	var b := UI.button(text, cb, w)
	_plate_button(b, "setup/back_button", 14)
	b.custom_minimum_size = Vector2(maxf(w, 56), 56) if Touch.enabled else Vector2(maxf(w, 36), 34)
	return b

# ---------------------------------------------------------------- tilesets ---

func _page_tilesets() -> void:
	var p := _profile()
	var tilesets := Loadout.tilesets(p)
	var sel := clampi(int(p.get("tileset", 0)), 0, tilesets.size() - 1)
	# Rename the selected tileset in the header.
	var name_edit := LineEdit.new()
	name_edit.text = String(tilesets[sel]["name"])
	name_edit.max_length = 28
	name_edit.custom_minimum_size = Vector2(240, 34)
	name_edit.add_theme_stylebox_override("normal", UI.sbox("setup/seed_field", Color.WHITE, Vector4(8, 0, 8, 0)))
	name_edit.add_theme_stylebox_override("focus", UI.sbox("setup/seed_field", Color(1.2, 1.15, 1.3), Vector4(8, 0, 8, 0)))
	name_edit.tooltip_text = "Rename the selected tileset."
	name_edit.text_changed.connect(func(t: String) -> void:
		if t.strip_edges() != "":
			tilesets[sel]["name"] = t.strip_edges()
			_save())
	_filters.add_child(name_edit)
	_section("Saved tilesets")
	for i in tilesets.size():
		var d: Dictionary = tilesets[i]
		var tiles: Dictionary = d["tiles"]
		var bits: PackedStringArray = []
		for t: String in tiles:
			if int(tiles[t]) > 0:
				bits.append("%s %d" % [ContentDB.db().tiles[t]["name"], int(tiles[t])])
		var probs := Loadout.problems(p, d, Persist.unlocked())
		var tags := "%s · %d pts · %s" % [ContentDB.db().machines[d["engine"]]["name"], Loadout.cost(tiles), "ready" if probs.is_empty() else "[color=#ff8a7a]%s[/color]" % probs[0]]
		var acts := UI.vbox(4)
		var idx := i
		if i == sel:
			var on := UI.label("SELECTED", 14, UI.GOLD, true)
			on.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			acts.add_child(on)
		else:
			acts.add_child(_small("Select", func() -> void:
				Sfx.play("commit")
				p["tileset"] = idx
				_save()
				_reopen(), 96))
		acts.add_child(_small("Copy", func() -> void:
			var cp: Dictionary = tilesets[idx].duplicate(true)
			cp["name"] = "%s (copy)" % cp["name"]
			tilesets.append(cp)
			p["tileset"] = tilesets.size() - 1
			_save()
			_reopen(), 96))
		if tilesets.size() > 1:
			acts.add_child(_small("Delete", func() -> void: _confirm_delete(idx), 96))
		var hname := String(ContentDB.db().handles.get(Loadout.handle_of(d), {}).get("name", "-"))
		var c := _card(_icon_tex(_machine_icon(String(d["engine"]))), String(d["name"]), UI.GOLD if i == sel else LIGHT, tags.replace(" · %d pts" % Loadout.cost(tiles), " · %s · %d pts" % [hname, Loadout.cost(tiles)]), ", ".join(bits), false, "", false, acts)
		c.custom_minimum_size.y = 96
	_section("Starter tilesets")
	for eid: String in ContentDB.db().machine_order:
		var m: Dictionary = ContentDB.db().machines[eid]
		if not m.has("tileset"):
			continue
		var open := Loadout.machine_open(p, eid, Persist.unlocked())
		var bad: Dictionary = m.get("bad", {})
		var badtxt := "%d Tartarus per wheel%s" % [int(bad.get("tartarus", 1)), ", a Void on every %s wheel" % _nth(int(bad.get("void_every", 0))) if int(bad.get("void_every", 0)) > 0 else ""]
		var relics: PackedStringArray = []
		for uid: Variant in m.get("upgrades", []):
			relics.append(String(ContentDB.db().upgrade(String(uid))["name"]))
		var desc := "%s\n[color=#9d90bd]Bad tiles: %s.%s[/color]" % [m["desc"], badtxt, (" Starts with " + ", ".join(relics) + ".") if not relics.is_empty() else ""]
		var act: Control = null
		if open:
			var e := eid
			act = _small("New tileset", func() -> void:
				Sfx.play("commit")
				tilesets.append(Loadout.preset(e))
				p["tileset"] = tilesets.size() - 1
				_save()
				_open("tiles"), 120)
		_card(_icon_tex(_machine_icon(eid)), String(m["name"]).replace("Engine", "Tileset"), LIGHT, "Starter tileset on the %s" % m["name"], desc, not open, Loadout.lock_note("machine", eid), false, act)

func _machine_icon(id: String) -> String:
	return String(ContentDB.db().machines.get(id, {}).get("icon", "@setup/judgment_engine"))

## "1 Tartarus per wheel, a Void on every third wheel, 4 starting wheels".
func _bad_text(m: Dictionary) -> String:
	var bad: Dictionary = m.get("bad", {})
	var t := "%d Tartarus per wheel" % int(bad.get("tartarus", 1))
	if int(bad.get("void_every", 0)) == 1:
		t += ", a Void on every wheel"
	elif int(bad.get("void_every", 0)) > 1:
		t += ", a Void on every %s wheel" % _nth(int(bad["void_every"]))
	if int(m.get("start_wheels", 3)) != 3:
		t += ", %d starting wheels" % int(m["start_wheels"])
	return t

# -------------------------------------------------------------- machine ---

func _page_machines() -> void:
	var p := _profile()
	var db := ContentDB.db()
	for eid: String in db.machine_order:
		var m: Dictionary = db.machines[eid]
		var open := Loadout.machine_open(p, eid, Persist.unlocked())
		var relics: PackedStringArray = []
		for uid: Variant in m.get("upgrades", []):
			relics.append(String(db.upgrade(String(uid))["name"]))
		var desc := "%s\n[color=#9d90bd]%s.%s[/color]" % [m["desc"], _bad_text(m), (" Starts with " + ", ".join(relics) + ".") if not relics.is_empty() else ""]
		var act: Control = null
		if open:
			act = _use_button(_tileset()["engine"] == eid, func() -> void:
				_tileset()["engine"] = eid
				_save()
				_reopen())
		var c := _card(_icon_tex(_machine_icon(eid)), String(m["name"]), UI.GOLD if _tileset()["engine"] == eid else LIGHT, "Machine base", desc, not open, Loadout.lock_note("machine", eid), false, act)
		c.set_meta("search", ("%s %s" % [m["name"], m["desc"]]).to_lower())

# --------------------------------------------------------------- handle ---

func _page_handles() -> void:
	var p := _profile()
	var db := ContentDB.db()
	for hid: String in db.handle_order:
		var h: Dictionary = db.handles[hid]
		var open := Loadout.handle_open(p, hid)
		var act: Control = null
		if open:
			act = _use_button(Loadout.handle_of(_tileset()) == hid, func() -> void:
				_tileset()["handle"] = hid
				_save()
				_reopen())
		_card(_icon_tex(String(h.get("icon", "extra/scythe"))), String(h["name"]), UI.GOLD if Loadout.handle_of(_tileset()) == hid else LIGHT, "Handle: works when pulled", String(h["desc"]), not open, Loadout.lock_note("handle", hid), false, act)

func _use_button(in_use: bool, cb: Callable) -> Control:
	if in_use:
		var l := UI.label("IN USE", 14, UI.GOLD, true)
		l.custom_minimum_size = Vector2(96, 34)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return l
	return _small("Use", func() -> void:
		Sfx.play("commit")
		cb.call(), 96)

func _nth(n: int) -> String:
	return {2: "second", 3: "third", 4: "fourth"}.get(n, "%dth" % n)

func _confirm_delete(idx: int) -> void:
	var p := _profile()
	var tilesets := Loadout.tilesets(p)
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(o)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.banner("Delete this tileset?", 20))
	v.add_child(UI.label("\"%s\" will be gone for good." % tilesets[idx]["name"], 15))
	var h := UI.hbox(10)
	var keep := UI.button("Keep it", func() -> void: o.queue_free(), 180)
	h.add_child(keep)
	h.add_child(UI.button("Delete", func() -> void:
		tilesets.remove_at(idx)
		var s := int(p.get("tileset", 0))
		if s >= idx and s > 0:
			p["tileset"] = s - 1
		_save()
		o.queue_free()
		_reopen(), 180))
	v.add_child(h)
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	keep.grab_focus.call_deferred()

# ---------------------------------------------------------------- tiles ---

func _page_tiles() -> void:
	var p := _profile()
	var db := ContentDB.db()
	var d := _tileset()
	var tiles: Dictionary = d["tiles"]
	_filters.add_child(_small("Fill with Asphodel", func() -> void:
		var gap := Loadout.size() - Loadout.count(tiles)
		tiles["asphodel"] = clampi(int(tiles.get("asphodel", 0)) + gap, 0, Loadout.cap(p, "asphodel"))
		_save(), 0))
	_tile_overview()
	var rt: Dictionary = Loadout.rules()["tiles"]
	for group: Array in [["Symbols", false], ["Special tiles", true]]:
		_section(String(group[0]))
		for t: String in rt:
			if db.is_special(t) != bool(group[1]):
				continue
			var td: Dictionary = db.tiles[t]
			var open := Loadout.tile_open(p, t, Persist.unlocked())
			var note := ""
			if not open:
				var ch := Loadout.unlocked_by("tile", t)
				note = "Unlock: clear %s in the Chronicle." % db.chapter(ch)["title"] if ch != "" else "Unlock in the Underworld."
			var tags := "Cost %d · max %d%s" % [Loadout.cost_of(t), Loadout.cap(p, t), " · special" if db.is_special(t) else ""]
			var act: Control = null
			if open:
				act = _stepper(t)
			_card(UI.tile_icon({"type": t}, 52), String(td["name"]), Color(String(td.get("color", "#e8dcff"))), tags, String(td["desc"]), not open, note, false, act)
	_section("Added by the game, not by you")
	var bad: Dictionary = db.machines[d["engine"]].get("bad", {})
	_card(UI.tile_icon({"type": "tartarus"}, 52), "Tartarus", Color("#e0473f"), "Your engine: %d per wheel" % int(bad.get("tartarus", 1)),
		"Every wheel gets Tartarus from your Engine, one more on wheels forged from round %d on." % int(Loadout.rules().get("late_tartarus_round", 6)))
	_card(UI.tile_icon({"type": "void"}, 52), "Void", Color("#9d90bd"), "Your engine: %s" % ("every %s wheel" % _nth(int(bad.get("void_every", 0))) if int(bad.get("void_every", 0)) > 0 else "none"),
		"Breaks lines. Some Engines place one on every few wheels.")
	for h in ["bomb", "plague", "chains", "cursed_coin", "shade", "rot"]:
		var hd: Dictionary = db.tiles[h]
		_card(UI.tile_icon({"type": h}, 52), String(hd["name"]), Color(String(hd.get("color", "#e0473f"))), "Hazard: from round conditions and bargains", String(hd["desc"]))

## − count + for one tile type (shift-click moves 5).
## The whole tileset at a glance: one icon per tile (60 slots, empty ones
## outlined). Hovering an icon shows a red remove badge in its corner; clicking
## the icon opens a modal with its description and REMOVE / Cancel.
var _overview: GridContainer = null
var _ov_cells: Array = []   # [cell, badge]
const OV_CELL_DESK := 40.0

## Touch screens: tiles twice the size each way (each takes a 2x2 block's
## space), half as many per row, so they are easy to see and tap.
func _ov_cell() -> float:
	return OV_CELL_DESK * 2.0 if Touch.enabled else OV_CELL_DESK

func _ov_cols() -> int:
	if not Touch.enabled:
		return 20
	# As many as fit across the page (both card columns).
	return clampi(int((card_w * 2.0 + 12.0 - 24.0) / (_ov_cell() + 3.0)), 6, 20)

func _tile_overview() -> void:
	_section("Your %d tiles" % Loadout.size())
	# The panel spans both grid columns: it sits in a first-column holder and
	# overflows across the second (a pad of the same height), so the columns
	# keep their card width.
	var cs := _ov_cell()
	var rows := ceili(float(Loadout.size()) / float(_ov_cols()))
	var hgt := rows * cs + (rows - 1) * 3.0 + 18.0
	var gap := 10.0   # breathing room above the next section heading
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(card_w, hgt + gap)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UI.sbox("setup/seed_field", Color(0.75, 0.7, 0.85), Vector4(10, 8, 10, 8)))
	box.position = Vector2.ZERO
	box.size = Vector2(card_w * 2.0 + 12.0, hgt)
	holder.add_child(box)
	_overview = GridContainer.new()
	_overview.columns = _ov_cols()
	_overview.add_theme_constant_override("h_separation", 3)
	_overview.add_theme_constant_override("v_separation", 3)
	box.add_child(_overview)
	holder.set_meta("section", true)
	_grid.add_child(holder)
	if _grid.columns == 2:
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(0, hgt + gap)
		pad.set_meta("section", true)
		_grid.add_child(pad)
	_fill_overview()

func _fill_overview() -> void:
	for c in _overview.get_children():
		_overview.remove_child(c)
		c.queue_free()
	_ov_cells.clear()
	var tiles: Dictionary = _tileset()["tiles"]
	var order: Array = []
	for t: String in Loadout.rules()["tiles"]:
		for k in int(tiles.get(t, 0)):
			order.append(t)
	var cs := _ov_cell()
	for i in Loadout.size():
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(cs, cs)
		if i >= order.size():
			var empty := Panel.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.1, 0.05, 0.16, 0.5)
			sb.border_color = Color(0.55, 0.45, 0.7, 0.45)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(4)
			empty.add_theme_stylebox_override("panel", sb)
			empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			empty.tooltip_text = "An empty slot: add tiles below."
			cell.add_child(empty)
			_overview.add_child(cell)
			continue
		var t := String(order[i])
		var b := Button.new()
		b.flat = true
		b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.tooltip_text = String(ContentDB.db().tiles[t]["name"])
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func() -> void: _tile_modal(t))
		cell.add_child(b)
		var ic := UI.tile_icon({"type": t}, int(cs) - 4)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.position = Vector2(2, 2)
		cell.add_child(ic)
		# The remove badge: a white "-" in a solid red circle with a white border.
		var badge := RemoveBadge.new()
		badge.tooltip_text = "Remove one %s" % ContentDB.db().tiles[t]["name"]
		var bs := 1.5 if Touch.enabled else 1.0
		badge.scale = Vector2(bs, bs)
		badge.position = Vector2(cs - 16.0 * bs, -4.0 * bs)
		badge.visible = false
		badge.clicked.connect(func() -> void: _remove_tile(t))
		cell.add_child(badge)
		_overview.add_child(cell)
		_ov_cells.append([cell, badge])

func _process(_delta: float) -> void:
	# The remove badge shows while the mouse is over its icon (or the badge).
	if _ov_cells.is_empty() or _overview == null or not is_instance_valid(_overview):
		return
	for pair: Array in _ov_cells:
		var cell: Control = pair[0]
		var badge: Control = pair[1]
		if is_instance_valid(cell):
			var m := cell.get_local_mouse_position()
			# Touch has no hover: the badges stay visible.
			badge.visible = Touch.enabled or Rect2(Vector2(0, -4), cell.size + Vector2(4, 4)).has_point(m)

func _remove_tile(t: String) -> void:
	var tiles: Dictionary = _tileset()["tiles"]
	if int(tiles.get(t, 0)) <= 0:
		return
	tiles[t] = int(tiles[t]) - 1
	Sfx.play("ui", 0.8)
	_save()

func _tile_modal(t: String) -> void:
	var td: Dictionary = ContentDB.db().tiles[t]
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(o)
	# A click outside the modal (on the dimmed backdrop) closes it.
	var dim := UI.dim_overlay()
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			o.queue_free())
	o.add_child(dim)
	var v := UI.vbox(10)
	v.custom_minimum_size = Vector2(440, 0)
	v.add_child(UI.banner(String(td["name"]).to_upper(), 20))
	var ic := UI.tile_icon({"type": t}, 96)
	var ch := CenterContainer.new()
	ch.add_child(ic)
	v.add_child(ch)
	var count := int((_tileset()["tiles"] as Dictionary).get(t, 0))
	var meta := UI.label("In this tileset: %d   ·   Cost %d each   ·   max %d" % [count, Loadout.cost_of(t), Loadout.cap(_profile(), t)], 14, Color("#c9a8ff"), true)
	meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(meta)
	var d := UI.rich("[center]%s[/center]" % td["desc"], 15)
	d.custom_minimum_size = Vector2(420, 0)
	v.add_child(d)
	var h := UI.hbox(10)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	var cancel := UI.button("Cancel", func() -> void: o.queue_free(), 170)
	h.add_child(cancel)
	var rm := UI.button("REMOVE", func() -> void:
		_remove_tile(t)
		o.queue_free(), 170)
	rm.add_theme_color_override("font_color", Color("#ff8a7a"))
	h.add_child(rm)
	v.add_child(h)
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	cancel.grab_focus.call_deferred()

func _stepper(t: String) -> Control:
	var h := UI.hbox(4)
	var tiles: Dictionary = _tileset()["tiles"]
	var step := func(dir: int) -> void:
		var p := _profile()
		var n := 5 if Input.is_key_pressed(KEY_SHIFT) else 1
		var cur := int(tiles.get(t, 0))
		var nxt := clampi(cur + dir * n, 0, Loadout.cap(p, t))
		if dir > 0:
			nxt = mini(nxt, cur + maxi(0, Loadout.size() - Loadout.count(tiles)))
			if cur == 0 and ContentDB.db().is_special(t) and Loadout.special_kinds(tiles).size() >= Loadout.special_limit():
				main.show_toast("At most %d kinds of special tile in a tileset." % Loadout.special_limit())
				return
		if nxt == cur:
			if dir > 0:
				main.show_toast("The tileset is full (%d tiles) or this tile is at its maximum." % Loadout.size())
			_tour_did("%s:%s" % ["plus" if dir > 0 else "minus", t])   # the lesson still moves on
			return
		tiles[t] = nxt
		_save()
		_tour_did("%s:%s" % ["plus" if dir > 0 else "minus", t])
	h.add_child(_small("−", func() -> void: step.call(-1), 36))
	var l := UI.number("%d" % int(tiles.get(t, 0)), 20, UI.GOLD, 5)
	l.custom_minimum_size = Vector2(36, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(l)
	_counts[t] = l
	h.add_child(_small("+", func() -> void: step.call(1), 36))
	h.tooltip_text = UI.tap("Shift-click to move 5.")
	return h

# ----------------------------------------------------------------- pool ---

func _page_pool() -> void:
	var p := _profile()
	var db := ContentDB.db()
	var d := _tileset()
	var opts: Array = [["", "All", LIGHT], ["in", "In", Color("#8fe9a0")], ["out", "Out", Color("#ff8a7a")], ["new", "Undiscovered", Color("#9d90bd")]]
	_filter_buttons(opts)
	for rar in ContentDB.RARITIES:
		_section("%s upgrades" % rar.capitalize())
		for id in db.upgrade_order:
			var u := db.upgrade(id)
			if u["rarity"] != rar or not Loadout.poolable(id):
				continue
			var open := Loadout.upgrade_open(p, id)
			var known := Loadout.discovered(p, id)
			var note := ""
			if not open:
				note = "Unlock: clear %s in the Chronicle." % db.chapter(Loadout.unlocked_by("upgrade", id))["title"]
			var fam := String(u.get("family", ""))
			var kind := "Reel edit" if Effects.is_edit(u) else "Relic"
			var tags := "%s · %s%s" % [rar.capitalize(), kind, (" · " + fam.capitalize()) if fam != "" else ""]
			var desc := String(u["desc"])
			var act: Control = null
			if open and known:
				act = _pool_toggle(id)
			elif open:
				desc += "\n[color=#9d90bd][i]Undiscovered: always in the pool until you take it in a run.[/i][/color]"
			var c := _card(UI.upgrade_tex(u), String(u["name"]), UI.rarity_color(rar), tags, desc, not open, note, false, act)
			if open and not known:
				c.modulate = Color(0.85, 0.82, 0.92)
			c.set_meta("filter", "out" if Loadout.is_banned(p, d, id) or not open else ("in" if known else "new"))

## The pool toggle: an open padlock while the upgrade is in the pool, a closed
## one when this tileset leaves it out. Only discovered upgrades get one.
func _pool_toggle(id: String) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(52, 58)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var paint := func() -> void:
		var out: bool = (_tileset()["banned"] as Array).has(id)
		b.icon = UI.tex("res://assets/icons/controls/%s.png" % ("pool_out" if out else "pool_in"))
		b.tooltip_text = UI.tap("Left out of this tileset's pool. Click to put it back in." if out else "In the pool. Click to leave it out.")
		b.modulate = Color(1, 1, 1) if not out else Color(1.0, 0.8, 0.8)
	b.pressed.connect(func() -> void:
		var p := _profile()
		var d := _tileset()
		var banned: Array = d["banned"]
		if banned.has(id):
			banned.erase(id)
			Sfx.play("ui")
		else:
			if Loadout.pool_size(p, d) <= Loadout.min_pool(p):
				main.show_toast("The pool must keep at least %d upgrades." % Loadout.min_pool(p))
				return
			banned.append(id)
			Sfx.play("ui", 0.8)
		paint.call()
		_save())
	paint.call()
	_pool_btns[id] = b
	return b

## A round remove badge, drawn (a Button grows to its font's height).
class RemoveBadge extends Control:
	signal clicked
	var hot := false

	func _init() -> void:
		size = Vector2(18, 18)
		custom_minimum_size = size
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void:
			hot = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			hot = false
			queue_redraw())

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			clicked.emit()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		draw_circle(c, r, Color.WHITE, true, -1.0, true)
		draw_circle(c, r - 2.0, Color("#ff3b3b") if hot else Color("#d22a2a"), true, -1.0, true)
		draw_line(c - Vector2(r * 0.45, 0), c + Vector2(r * 0.45, 0), Color.WHITE, 2.0, true)
