class_name Paytable
extends RefCounted
## Player-facing rules text for the codex and inspector, read from data so it
## always matches the resolver.

static func rows() -> Array:
	var db := ContentDB.db()
	var f: Array = db.rules["length_factor"]
	var fl: PackedStringArray = []
	for n in range(3, f.size()):
		fl.append("%d: x%s" % [n, str(f[n]) if float(f[n]) != floor(float(f[n])) else str(int(f[n]))])
	return [
		["Lines", "Every visible row is a payline; Payline upgrades add diagonal, V and zig-zag lines. A line wins with %d or more matching symbols in a row, anywhere along it (a line can hold several wins; Wilds join the runs on both sides)." % int(db.rules["min_line"])],
		["Elysium line", "Saves %d souls x the length factor and pays %d Soul Point." % [int(db.tile("elysium")["line_souls"]), int(db.tile("elysium")["line_points"])]],
		["Asphodel line", "Saves %d souls x the length factor." % int(db.tile("asphodel")["line_souls"])],
		["Obol line", "Saves %d souls and pays %d Soul Points, both x the length factor." % [int(db.tile("obol")["line_souls"]), int(db.tile("obol")["line_points"])]],
		["Tartarus line", "CLAIMS %d souls x the length factor from your progress (unless the Abyss makes it pay)." % int(db.tile("tartarus")["claim"])],
		["Length factor", ", ".join(fl) + ". More wheels make longer lines possible."],
		["Wild", "Stands in for any symbol. A line of only Wilds pays as Elysium."],
		["Void / Gate Key", "Break any line. Each visible Gate Key adds +%d Mult." % int(db.tile("key").get("visible_mult", 1))],
		["Glimmers", "Every visible Elysium adds +%d soul, line or not. Every visible Obol pays %d Soul Point." % [int(db.tile("elysium")["glimmer"]), int(db.tile("obol")["visible_points"])]],
		["Mult", "Starts at 1. Each winning line after the first adds +%s (the Chorus). Upgrades add more, and x-multipliers multiply it." % str(db.rules["chorus_mult"])],
		["Combos", "Grid shapes (a full column, a 2x2 block, the four corners, a cross, five Elysium anywhere, every row winning...) that pay extra souls, Mult or xMult once owned. Each copy levels a combo up."],
		["Score", "(Souls - claims) x Mult x xMult. If claims outweigh souls, the difference is lost unmultiplied."],
		["Hold", "Click a wheel before spinning to keep it in place. Holds per round: %d + upgrades." % int(db.rules["base_holds"])],
		["Nudge", "After a spin, shift one wheel up or down by a tile; the result is re-judged. Nudges per round: %d + upgrades. Not after a wager." % int(db.rules["base_nudges"])],
		["Wager", "Double or nothing against the Fates on the pending result (%d%% to win, before upgrades). Every wager lost lowers the odds by 5%% for the rest of the round, down to 0%%; a wager won at under 50%% gives 5%% of that back." % int(db.rules["base_wager_odds"])],
		["Boon cards", "Every 20% of the round's soul target earns a boon card. Boons last for the round."],
		["Soul Points", "Earned by delivering souls (lines and Obols) plus round rewards (+1 per spare spin). Spend them in the Forge between rounds."],
		["The Forge", "Shows %d to %d offers between rounds. Hephaestus' Anvil adds a guaranteed offer; Fortune gives each remaining slot a chance to open." % [RunFlow.MIN_OFFERS, RunFlow.MAX_OFFERS]],
		["Growing the machine", "The Forge sells rows (up to %d), paylines and new wheels (up to %d). A new wheel needs enough upgrades owned first." % [Grid.MAX_ROWS, Grid.MAX_WHEELS]],
	]
