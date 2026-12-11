class_name Dominion
extends RefCounted
## Ranked permanent upgrades bought with Legacy (unlocks with a `ranks` cost
## list). A rank is stored by repeating the unlock id in profile.unlocked, so
## the run's `unlocked` snapshot carries ranks without a new save field.

static func rank(unlocked: Array, id: String) -> int:
	var n := 0
	for u: Variant in unlocked:
		if String(u) == id:
			n += 1
	return n

static func max_rank(id: String) -> int:
	var def: Dictionary = ContentDB.db().unlocks.get(id, {})
	return (def["ranks"] as Array).size() if def.has("ranks") else 1

## Cost of the next rank, or -1 when maxed.
static func next_cost(unlocked: Array, id: String) -> int:
	var def: Dictionary = ContentDB.db().unlocks.get(id, {})
	if def.is_empty():
		return -1
	var r := rank(unlocked, id)
	if not def.has("ranks"):
		return -1 if r > 0 else int(def["cost"])
	var ranks: Array = def["ranks"]
	return -1 if r >= ranks.size() else int(ranks[r])

## Legacy still worth earning: what every unbought unlock and rank costs,
## minus the Legacy already held. Once nothing is left to buy, no more Legacy
## is earned (runs, chapters and achievements are all capped by this).
static func legacy_room(profile: Dictionary) -> int:
	var owned: Array = profile.get("unlocked", [])
	var left := 0
	for id: String in ContentDB.db().unlocks:
		var def: Dictionary = ContentDB.db().unlocks[id]
		if def.has("ranks"):
			var ranks: Array = def["ranks"]
			for r in range(rank(owned, id), ranks.size()):
				left += int(ranks[r])
		elif not owned.has(id) and def.has("cost"):
			left += int(def["cost"])
	return maxi(0, left - int(profile.get("legacy", 0)))

## Undoing every Underworld purchase: {"keep": unlocks not bought with
## Legacy (achievement rewards), "refund": Legacy each rank cost}.
static func refund_plan(unlocked: Array) -> Dictionary:
	var db := ContentDB.db()
	var keep: Array = []
	var counted: Array = []
	var refund := 0
	for u: Variant in unlocked:
		var id := String(u)
		if db.unlocks.has(id):
			refund += maxi(0, next_cost(counted, id))
			counted.append(id)
		else:
			keep.append(id)
	return {"keep": keep, "refund": refund}

## Forge price reduction in percent from ranks and owned effects (capped).
static func forge_discount(run: RunState) -> int:
	var pct := 10 * rank(run.unlocked, "dom_forge")
	pct += int(Effects.sum_param(Effects.active_effects(run), "forge_discount", "pct"))
	return mini(pct, 60)

static func boon_choices(run: RunState) -> int:
	return 3 + rank(run.unlocked, "dom_choice")

## Applies starting ranks to a freshly built run (before its first round).
static func apply_start(run: RunState) -> void:
	var u := run.unlocked
	# dom_capacity (+1 hold and +1 nudge per round per rank) is read by SpinResolver.
	run.grace += 5 * rank(u, "dom_grace")
	var fields := rank(u, "dom_fields")
	if fields > 0:
		for w: Array in run.wheels:
			WheelOps.add_tiles(w, "elysium", fields, run.uid_source())
	var heir := rank(u, "dom_heirloom")
	if heir > 0:
		_heirlooms(run, heir)

## Draws `count` distinct rare relics from one family so they resonate.
static func _heirlooms(run: RunState, count: int) -> void:
	var db := ContentDB.db()
	var by_family := {}
	for id in db.upgrade_order:
		var d := db.upgrade(id)
		if d["slot"] != "relic" or d["rarity"] != "rare" or String(d.get("family", "")) == "":
			continue
		if String(d.get("scope", "both")) == "boon" or not RunFlow.eligible_upgrade(run, d, run.wheels, false):
			continue
		var arr: Array = by_family.get(d["family"], [])
		arr.append(id)
		by_family[d["family"]] = arr
	var fams: Array = []
	for f: Variant in by_family:
		if (by_family[f] as Array).size() >= count:
			fams.append(f)
	if fams.is_empty():
		return
	fams.sort()
	var pool: Array = (by_family[fams[run.meta_rng.randi_range(0, fams.size() - 1)]] as Array).duplicate()
	for i in count:
		var id: String = pool.pop_at(run.meta_rng.randi_range(0, pool.size() - 1))
		run.upgrades.append({"id": id, "targets": Effects.auto_targets(db.upgrade(id), run.wheels, run.meta_rng), "source": "heirloom"})
