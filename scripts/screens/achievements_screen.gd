extends GrimoireScreen
## Achievements in the grimoire layout: one page of icon cards (earned ones in
## gold with their flavour line, locked ones dimmed with a padlock), with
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
			desc += "\n[i][color=#c8bde6]%s[/color][/i]" % a.get("flavor", "")
		var icon := UI.tex(db.icon_path(String(a.get("icon", "tiles/elysium"))))
		var c := _card(icon, String(a["name"]), UI.GOLD if done else Color("#b9b3c9"), ("Earned · " if done else "") + tags, desc, not done, "")
		c.set_meta("filter", "earned" if done else "locked")
