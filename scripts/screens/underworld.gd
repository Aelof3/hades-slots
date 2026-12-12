extends GrimoireScreen
## The Underworld in the grimoire layout: permanent unlocks bought with Legacy,
## grouped into chapters (Dominion ranks, machines and pacts, arcana,
## cosmetics) plus the record of past judgments. Each card shows its icon,
## rank pips, description and a buy button; the Legacy balance sits in the
## page header and the reset sits under the chapter index.

const CHAPTERS := [
	["dominion", "Dominion", "@setup/crown"],
	["engines", "Engines & Pacts", "@setup/judgment_engine"],
	["arcana", "Arcana", "extra/grimoire"],
	["cosmetics", "Cosmetics", "extra/rose"],
	["abyss", "Abyss Treasury", "extra/eclipse"],
	["history", "Past Judgments", "extra/tombstone"],
]
const CATEGORY := {
	"Dominion (ranked)": "dominion", "Machines": "engines", "Starting pacts": "engines", "Difficulty": "engines",
	"Tile families": "arcana", "Relic pools": "arcana", "Combos and patterns": "arcana", "Cosmetics": "cosmetics",
}
const ICONS := {
	"dom_capacity": "extra/chain", "dom_grace": "tiles/obol", "dom_forge": "extra/chalice", "dom_reroll": "conditions/loaded_dice", "dom_fields": "tiles/elysium",
	"machine_ferryman": "@setup/ferryman", "machine_mourning": "@setup/mourning", "machine_infernal": "@setup/infernal",
	"pact_thread": "@setup/sealed_pact", "pact_mourning": "@setup/sealed_pact", "pact_burden": "@setup/sealed_pact",
	"difficulty_judge": "@setup/crown", "difficulty_fated": "@setup/eclipse", "tile_keys": "extra/key",
	"relic_pool_ascent": "extra/urn", "relic_pool_resonance": "extra/chalice", "combos_ancient": "extra/bident",
	"patterns_forbidden": "extra/serpent", "cosmetic_gold_crown": "@setup/crown", "cosmetic_ember_trails": "tiles/tartarus",
}

var _legacy_lbl: Label

func setup(_args: Dictionary) -> void:
	build_grimoire("The Underworld", "Spend Legacy on lasting power. Dominion ranks strengthen every future run and chapter.", CHAPTERS, false)
	# Reset, under the chapter index.
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_index_box.add_child(spacer)
	var reset := UI.button("RESET ALL", _confirm_reset)
	_plate_button(reset, "setup/back_button", 15)
	reset.add_theme_color_override("font_color", Color("#ff9a8a"))
	reset.custom_minimum_size = Vector2(0, 56 if Touch.enabled else 40)
	reset.tooltip_text = "Refund every unlock and Dominion rank bought with Legacy. Unlocks earned through achievements stay."
	reset.name = "Reset"
	_index_box.add_child(reset)
	_open("dominion")
	(_index_btns["dominion"] as Button).grab_focus.call_deferred()

func _legacy() -> int:
	return int(Persist.profile.get("legacy", 0))

func _fill_page(id: String) -> void:
	# Legacy balance in the header.
	var h := UI.hbox(6)
	h.add_child(UI.icon_rect(UI.tex("res://assets/icons/extra/soulgem.png"), 26))
	_legacy_lbl = UI.number("%d LEGACY" % _legacy(), 20, Color("#8fe9ff"), 6)
	h.add_child(_legacy_lbl)
	_filters.add_child(h)
	var reset: Button = _index_box.get_node_or_null("Reset")
	if reset:
		reset.disabled = Persist.refundable_legacy() <= 0
	if id == "history":
		_page_history()
		return
	if id == "abyss":
		_page_abyss()
		return
	var db := ContentDB.db()
	for uid in db.unlock_order:
		var u: Dictionary = db.unlocks[uid]
		if CATEGORY.get(String(u["category"]), "arcana") != id:
			continue
		_unlock_card(uid, u)
	if id == "engines":
		var fated := Persist.is_unlocked("difficulty_fated")
		_card(_icon_tex(ICONS["difficulty_fated"]), "Fated Difficulty", UI.GOLD if fated else Color("#b9b3c9"),
			"Earned through achievements", "Salvation targets +20%. Paired conditions from round 4.", not fated, "Win a run to unlock.")

## Abyss Shards (earned by depth in Dives) buy glows, hand fire colours and
## crowns; owned ones are equipped per slot (one per slot, or none).
const SLOT_NAMES := {"machine_glow": "Machine glows", "handle_glow": "Handle glows", "hades_glow": "Hades' aura",
	"hand_glow": "Hand fire", "crown": "Crowns"}

func _page_abyss() -> void:
	for c in _filters.get_children():
		c.queue_free()
	var h := UI.hbox(6)
	h.add_child(UI.icon_rect(UI.tex("res://assets/icons/currency/abyss_shard.png"), 26))
	h.add_child(UI.number("%d SHARDS" % int(Persist.profile.get("shards", 0)), 20, Color("#c9a8ff"), 6))
	_filters.add_child(h)
	if not RunFlow.dive_unlocked(Persist.profile):
		_section("Win a standard run to open the Abyss")
	var prof := Persist.profile
	for slot: String in SLOT_NAMES:
		_section(String(SLOT_NAMES[slot]))
		for c: Dictionary in Abyss.data()["cosmetics"]:
			if String(c["slot"]) != slot:
				continue
			var cid := String(c["id"])
			var owned := (prof.get("cosmetics", []) as Array).has(cid)
			var on := String((prof.get("cosmetics_on", {}) as Dictionary).get(slot, "")) == cid
			var preview := UI.icon_rect(UI.tex(ContentDB.db().icon_path(String(c["icon"]))), 44)
			var act: Button
			if not owned:
				act = _small_btn("%d SHARDS" % int(c["cost"]), func() -> void:
					if Abyss.buy_cosmetic(Persist.profile, cid):
						Persist.save_profile()
						Sfx.play("coin")
						Sfx.play("equip")
						_reopen())
				act.disabled = int(prof.get("shards", 0)) < int(c["cost"])
			else:
				act = _small_btn("TAKE OFF" if on else "EQUIP", func() -> void:
					Abyss.equip(Persist.profile, "" if on else cid, slot)
					Persist.save_profile()
					Sfx.play("ui" if on else "equip")
					_reopen())
			_card(preview, String(c["name"]), UI.GOLD if on else LIGHT, "Equipped" if on else ("Owned" if owned else "Abyss cosmetic"), String(c["desc"]), false, "", false, act)

func _small_btn(text: String, cb: Callable) -> Button:
	var b := UI.button(text, cb)
	_plate_button(b, "setup/back_button", 13)
	b.add_theme_color_override("font_color", UI.GOLD)
	b.custom_minimum_size = Vector2(124, 58 if Touch.enabled else 44)
	return b

func _unlock_card(uid: String, u: Dictionary) -> void:
	var rank := Persist.rank(uid)
	var maxr := Dominion.max_rank(uid)
	var next := Dominion.next_cost(Persist.profile.get("unlocked", []), uid)
	var ranked := u.has("ranks")
	var owned := rank > 0
	var tags := ""
	if ranked:
		var pips := ""
		for i in maxr:
			pips += "◆" if i < rank else "◇"
		tags = "[color=#f4c95d]%s[/color]  Rank %d / %d" % [pips, rank, maxr]
	else:
		tags = "Unlocked" if owned else "Locked"
	var action: Control
	if next < 0:
		var done := UI.heading("MAX" if ranked else "OWNED", 15, Color("#8be38b"))
		done.custom_minimum_size = Vector2(118, 40)
		action = done
	else:
		var b := UI.button("", func() -> void: _buy(uid, u))
		_plate_button(b, "setup/back_button", 14)
		b.custom_minimum_size = Vector2(124, 58)
		b.disabled = _legacy() < next
		# Two tight lines (a Button cannot tighten its own line spacing),
		# inset from the plate's border.
		var lines := VBoxContainer.new()
		lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lines.offset_left = 14
		lines.offset_right = -14
		lines.offset_top = 9
		lines.offset_bottom = -9
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.add_theme_constant_override("separation", -3)
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for t: String in [("RANK %d" % (rank + 1)) if ranked else "UNLOCK", "%d Legacy" % next]:
			var l := UI.heading(t, 14 if t.begins_with("RANK") or t == "UNLOCK" else 13, UI.GOLD if not b.disabled else Color("#9d90bd"))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.fit_width(l, b.custom_minimum_size.x - 40.0)
			lines.add_child(l)
		b.add_child(lines)
		b.tooltip_text = "%d Legacy" % next
		action = b
	_card(_icon_tex(String(ICONS.get(uid, "extra/grimoire"))), String(u["name"]), UI.GOLD if owned else LIGHT, tags, String(u["desc"]), false, "", false, action)

func _buy(uid: String, u: Dictionary) -> void:
	if Persist.buy_unlock(uid):
		Sfx.play("win")
		main.show_toast("%s %s." % [u["name"], "rank %d" % Persist.rank(uid) if u.has("ranks") else "unlocked"])
	else:
		main.show_toast("Not enough Legacy.")
	_open(_chapter)

func _page_history() -> void:
	var db := ContentDB.db()
	var hist: Array = Persist.profile.get("history", [])
	if hist.is_empty():
		_card(_icon_tex("extra/tombstone"), "No judgments yet", LIGHT, "", "Finish a run and it will be recorded here.")
		return
	for h2: Dictionary in hist.slice(0, 30):
		var won := String(h2["status"]) in ["won", "victory"]
		var mname := String(db.machines.get(h2["machine"], {}).get("name", h2["machine"]))
		if String(h2.get("mode", "standard")) == "story":
			mname = "Chronicle: " + String(db.chapter(String(h2.get("chapter", ""))).get("title", "?"))
		_card(_icon_tex("tiles/elysium" if won else "extra/skull"), "%s — %s" % [String(h2["status"]).capitalize(), mname],
			UI.GOLD if won else Color("#ff9a8a"),
			"%s · %s · seed %d" % [String(h2.get("time", "")).replace("T", " "), db.difficulties.get(h2["difficulty"], {}).get("name", h2["difficulty"]), int(h2["seed"])],
			"Rounds cleared %d · souls saved %s · best spin %s · +%d Legacy" % [int(h2["rounds_cleared"]), UI.big(int(h2["score"])), UI.big(int(h2["best_spin"])), int(h2["legacy"])])

func _confirm_reset() -> void:
	var refund := Persist.refundable_legacy()
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	layer.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.label("Reset the Underworld?", 22, UI.GOLD, true))
	var t := UI.label("Every unlock and Dominion rank you bought is removed and its %d Legacy returned, so you can spend it again. Unlocks earned through achievements stay." % refund, 15)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 460
	v.add_child(t)
	var h := UI.hbox(10)
	var keep := UI.button("Keep them", func() -> void: layer.queue_free(), 180)
	h.add_child(keep)
	h.add_child(UI.button("Reset and refund", func() -> void:
		var got := Persist.reset_unlocks()
		Sfx.play("refund")
		main.show_toast("The Underworld is unmade. %d Legacy returned." % got)
		layer.queue_free()
		_open(_chapter), 220))
	v.add_child(h)
	UI.center_in(layer, UI.skinned(v, "modal_frame"))
	keep.grab_focus.call_deferred()
