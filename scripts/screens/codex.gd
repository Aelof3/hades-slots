extends GrimoireScreen
## The Codex: Hades' grimoire of judgment. A chapter index on the left and a
## page of framed entry cards on the right (icon or diagram, engraved name,
## tags, description), with a search field and rarity filter for upgrades.
## Built on the setup/menu sheet pieces like the other redesigned screens.

const CHAPTERS := [
	["rules", "The Rules", "extra/grimoire"],
	["tiles", "Tiles", "tiles/elysium"],
	["upgrades", "Upgrades", "extra/scythe"],
	["combos", "Combos & Lines", "extra/serpent"],
	["families", "Families", "extra/chalice"],
	["conditions", "Conditions", "extra/hourglass"],
	["machines", "Machines", "@setup/judgment_engine"],
]

func setup(args: Dictionary) -> void:
	back_target = String(args.get("back", "menu"))
	build_grimoire("The Codex", "The grimoire of judgment: every rule, symbol and blessing of your machine.", CHAPTERS)
	_open("rules")
	(_index_btns["rules"] as Button).grab_focus.call_deferred()

# --------------------------------------------------------------- pages ---

func _fill_page(id: String) -> void:
	_grid.columns = 1 if Touch.phone or id == "machines" else 2
	match id:
		"rules": _page_rules()
		"tiles": _page_tiles()
		"upgrades": _page_upgrades()
		"combos": _page_combos()
		"families": _page_families()
		"conditions": _page_conditions()
		"machines": _page_machines()

func _page_rules() -> void:
	var icons := {
		"Lines": "extra/serpent", "Elysium line": "tiles/elysium", "Asphodel line": "tiles/asphodel", "Obol line": "tiles/obol",
		"Tartarus line": "tiles/tartarus", "Length factor": "extra/lantern", "Wild": "tiles/wild", "Void / Gate Key": "tiles/void",
		"Glimmers": "extra/soulgem", "Mult": "extra/grimoire", "Combos": "extra/bident", "Score": "extra/urn",
		"Hold": "@hud/hold_icon", "Nudge": "@hud/nudge_icon", "Wager": "@hud/wager_icon", "Boon cards": "extra/rose",
		"Soul Points": "tiles/obol", "The Forge": "extra/chalice", "Growing the machine": "extra/eclipse",
	}
	_section("The payout table")
	for row: Array in Paytable.rows():
		_card(_icon_tex(String(icons.get(row[0], "extra/grimoire"))), String(row[0]), UI.GOLD, "", String(row[1]))
	_section("Key terms")
	for t: Array in [
		["Round", "extra/hourglass", "A soul target and a fixed number of spins. Reach the target before the spins run out or the run ends."],
		["Pending result", "extra/raven", "After a spin the result waits: nudge a wheel, wager it against the Fates, or collect it (pressing Spin again collects first)."],
		["Boons", "extra/rose", "Chosen from three cards at every 20% of the soul target. They last for the current round only."],
		["Relics, edits, structure", "extra/urn", "Bought in the Forge of Judgment between rounds; they last for the rest of the run."],
		["Legacy", "@setup/crown", "Earned when a run ends; spent in the Underworld on permanent unlocks."],
		["Landing weight", "extra/lantern", "Probability bonuses multiply a tile's landing weight (x1.5 means 1.5 times as likely relative to its wheel)."],
	]:
		_card(_icon_tex(String(t[1])), String(t[0]), Color("#8fe9ff"), "", String(t[2]))

func _page_tiles() -> void:
	var db := ContentDB.db()
	var counters := {"bomb": "Demolition Rites", "plague": "Pestilence Choir", "chains": "Unbound", "shade": "Lamentations",
		"cursed_coin": "Warded Purse", "rot": "Salted Earth"}
	for group: Array in [["Symbols", "base"], ["Special tiles", "special"], ["Hazards", "hazard"], ["Abyss tiles", "abyss"]]:
		_section(String(group[0]))
		for id in db.tile_order:
			var t: Dictionary = db.tiles[id]
			var kind := "abyss" if bool(t.get("abyss", false)) else ("special" if db.is_special(id) else ("hazard" if db.is_hazard(id) else "base"))
			if kind != String(group[1]):
				continue
			var locked := String(t.get("unlock", "")) != "" and not Persist.is_unlocked(String(t["unlock"]))
			var lnote := "Unlock in the Underworld."
			var ch := Loadout.unlocked_by("tile", id)
			if ch != "" and not Chronicle.is_cleared(Persist.profile, ch):
				locked = true
				lnote = "Unlock: clear %s in the Chronicle." % db.chapter(ch)["title"]
			var tags: PackedStringArray = []
			if kind == "abyss":
				tags.append("Abyss only: the Deep gifts one each depth; relics add more")
			elif kind == "special":
				tags.append("Special: counts toward your load-out")
			elif kind == "hazard":
				tags.append("Hazard: forced on you; ignores limits")
				if counters.has(id):
					tags.append("Countered by %s" % counters[id])
			if t.has("line_souls"): tags.append("Line %d souls" % int(t["line_souls"]))
			if t.has("claim"): tags.append("Claims %d" % int(t["claim"]))
			if t.has("line_points"): tags.append("%d SP per line" % int(t["line_points"]))
			_card(UI.tile_icon({"type": id}, 52), String(t["name"]), Color(String(t.get("color", "#e8dcff"))), " \u00b7 ".join(tags), String(t["desc"]), locked, lnote)
	_section("Enchantments")
	var r: Dictionary = db.rules
	for e: Array in [
		["Gilded", UI.GOLD, "+%d souls to any winning line through the tile." % int(r.get("gilded_souls", 5)), "extra/chalice"],
		["Haunted", UI.VIOLET, "+%s Mult whenever the tile is visible." % str(r.get("haunted_mult", 0.5)), "extra/raven"],
		["Cracked", Color("#e8dcff"), "Winning lines through it pay double, but after %d wins it shatters into a Void for good." % int(r.get("crack_limit", 3)), "extra/skull"],
		["Sealed", UI.CRIMSON, "While visible, its wheel holds for free on the next spin (once per round).", "extra/key"],
	]:
		_card(_icon_tex(String(e[3])), String(e[0]), e[1] as Color, "Enchantment: added in the Forge, copied by duplicates", String(e[2]))
	_section("The load-out")
	_card(_icon_tex("extra/urn"), "Machine limits", UI.GOLD, "Wheel capacity \u00b7 type cap \u00b7 special kinds",
		"Each wheel holds up to %d tiles, and no more than %d of any one type. Your machine carries at most %d different kinds of special tile (Hall of Relics and the Armoury of the Dead add more, up to %d). Hazards ignore the limits, but they take up space until you Exile or Purify them." % [
		int(r.get("wheel_capacity", 16)), int(r.get("type_cap", 8)), int(r.get("special_slots", 3)), int(r.get("special_slots_max", 5))])

func _page_upgrades() -> void:
	var db := ContentDB.db()
	var opts: Array = [["", "All", LIGHT]]
	for rar in ContentDB.RARITIES:
		opts.append([rar, rar, UI.rarity_color(rar)])
	_filter_buttons(opts)
	for rar in ContentDB.RARITIES:
		_section("%s upgrades" % rar.capitalize())
		for id in db.upgrade_order:
			var u := db.upgrade(id)
			if u["rarity"] != rar:
				continue
			var req := String(u.get("requires", ""))
			var locked := req != "" and not Persist.is_unlocked(req)
			var lnote := "Requires %s." % db.unlocks[req]["name"] if locked else ""
			if not Loadout.upgrade_open(Persist.profile, id):
				locked = true
				lnote = "Unlock: clear %s in the Chronicle." % db.chapter(Loadout.unlocked_by("upgrade", id))["title"]
			var kind := "Structure" if String(u.get("slot", "")) == "structure" else ("Reel edit" if Effects.is_edit(u) else "Relic / boon")
			var fam := String(u.get("family", ""))
			var tags := "%s · %s%s" % [rar.capitalize(), kind, (" · " + fam.capitalize()) if fam != "" else ""]
			var c := _card(UI.upgrade_tex(u), String(u["name"]), UI.rarity_color(rar), tags, String(u["desc"]), locked, lnote)
			c.set_meta("filter", rar)

func _page_combos() -> void:
	var db := ContentDB.db()
	_section("Combos")
	for cid in db.combo_order:
		var cd: Dictionary = db.combos[cid]
		var req := String(cd.get("requires", ""))
		var locked := req != "" and not Persist.is_unlocked(req)
		var bits: PackedStringArray = []
		if int(cd["souls"]) > 0: bits.append("+%d souls" % int(cd["souls"]))
		if int(cd["mult"]) > 0: bits.append("+%d Mult" % int(cd["mult"]))
		if float(cd["x"]) != 1.0: bits.append("x%s" % str(cd["x"]))
		_card(_icon_tex(String(cd.get("icon", "extra/bident"))), String(cd["name"]), Color("#8fe9ff"),
			"%s per level · needs %d rows" % [", ".join(bits), int(cd.get("min_rows", 1))], String(cd["desc"]), locked, "Unlock Ancient Combos in the Underworld.")
	_section("Paylines")
	for pid in Grid.PATTERN_ORDER:
		var pd: Dictionary = Grid.PATTERNS[pid]
		var plocked := pid in ["chalice", "steps", "twin_peaks"] and not Persist.is_unlocked("patterns_forbidden")
		_card(_line_diagram(pid), "Payline: %s" % pd["name"], UI.GOLD, "Needs %d rows" % int(pd["min_rows"]), String(pd["desc"]), plocked, "Unlock Forbidden Paylines in the Underworld.")

## A small 5-wheel grid with the payline traced through it.
func _line_diagram(pid: String) -> Control:
	var rows := maxi(3, int(Grid.PATTERNS[pid]["min_rows"]))
	var cells: Array = []
	for l: Dictionary in Grid.lines(5, rows, [pid]):
		if String(l["id"]) == pid:
			cells = l["cells"]
	var c := Control.new()
	c.custom_minimum_size = Vector2(60, 56)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var cw := 60.0 / 5.0
		var ch := 56.0 / rows
		for x in 5:
			for y in rows:
				c.draw_rect(Rect2(x * cw + 1, y * ch + 1, cw - 2, ch - 2), Color(0.3, 0.2, 0.45, 0.8))
		var pts := PackedVector2Array()
		for cell: Vector2i in cells:
			pts.append(Vector2((cell.x + 0.5) * cw, (cell.y + 0.5) * ch))
			c.draw_rect(Rect2(cell.x * cw + 1, cell.y * ch + 1, cw - 2, ch - 2), Color(UI.GOLD, 0.35))
		if pts.size() >= 2:
			c.draw_polyline(pts, UI.GOLD, 2.0, true)
		for p in pts:
			c.draw_circle(p, 2.2, Color("#fff1c2")))
	return c

func _page_families() -> void:
	var db := ContentDB.db()
	var fam_icon := {"laurel": "tiles/elysium", "mercy": "tiles/asphodel", "ferry": "tiles/obol", "fate": "extra/hourglass", "abyss": "tiles/tartarus"}
	var th: Array = Resonance.data().get("thresholds", [2, 4, 6])
	_section("Families")
	for f: Dictionary in Resonance.data().get("families", []):
		var members: PackedStringArray = []
		for id in db.upgrade_order:
			if db.upgrade(id).get("family", "") == f["id"]:
				members.append(String(db.upgrade(id)["name"]))
		var tiers: PackedStringArray = []
		var ti := 0
		for t: Dictionary in f["tiers"]:
			tiers.append("[b]%d · %s[/b]: %s" % [int(th[ti]), t["name"], t["desc"]])
			ti += 1
		_card(_icon_tex(String(f.get("icon", fam_icon.get(f["id"], "extra/chalice")))), String(f["name"]), Color(String(f["color"])),
			String(f["theme"]), "\n".join(tiers) + "\n[color=#9d90bd]Members: %s[/color]" % ", ".join(members))
	_section("Duets")
	for d: Dictionary in Resonance.data().get("duets", []):
		var req: Array = d["requires"]
		var a := db.upgrade(String(req[0]))
		var b := db.upgrade(String(req[1]))
		var pair := UI.hbox(0)
		pair.add_child(UI.icon_rect(UI.upgrade_tex(a), 30))
		pair.add_child(UI.icon_rect(UI.upgrade_tex(b), 30))
		_card(pair, String(d["name"]), Color("#8fe9ff"), "%s + %s" % [a["name"], b["name"]], String(d["desc"]))

func _page_conditions() -> void:
	var db := ContentDB.db()
	var tier_icon := {"mild": "extra/rose", "medium": "extra/hourglass", "hard": "extra/skull"}
	var tier_col := {"mild": Color("#b7f0c8"), "medium": Color("#ffe08a"), "hard": Color("#ff8a7a")}
	for id in db.condition_order:
		var c: Dictionary = db.conditions[id]
		var tier := String(c["tier"])
		_card(_icon_tex(String(c.get("icon", tier_icon.get(tier, "extra/skull")))), String(c["name"]), tier_col.get(tier, LIGHT) as Color,
			"%s · rounds %d-%d" % [tier.capitalize(), int(c["min_round"]), int(c["max_round"])],
			"%s\n[color=#9d90bd][i]%s[/i][/color]" % [c["desc"], c["decision"]])

func _page_machines() -> void:
	var db := ContentDB.db()
	var art := {"judgment": "setup/judgment_engine", "ferryman": "setup/ferryman", "mourning": "setup/mourning", "infernal": "setup/infernal"}
	for id in db.machine_order:
		var m: Dictionary = db.machines[id]
		var lines: PackedStringArray = []
		var w := 1
		for comp: Dictionary in m["wheels"]:
			var parts: PackedStringArray = []
			for k: String in comp:
				parts.append("%s %d" % [db.tile_name(k), int(comp[k])])
			lines.append("Wheel %d: %s" % [w, ", ".join(parts)])
			w += 1
		var locked := not Persist.is_unlocked(String(m.get("unlock", "")))
		_card(UI.stex(String(art.get(id, "setup/judgment_engine"))), String(m["name"]), UI.GOLD, "%d wheels" % (m["wheels"] as Array).size(),
			"%s\n[color=#9d90bd]%s[/color]" % [m["desc"], "\n".join(lines)], locked, "Unlock in the Underworld.", true)
