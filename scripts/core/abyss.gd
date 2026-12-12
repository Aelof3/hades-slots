class_name Abyss
extends RefCounted
## The Abyss (data/abyss.json): everything that makes deep runs worth it.
##  - Abyss relics: upgrades with "scope": "abyss" (cursed, powerful), never in
##    the Forge or boons; a choice of `relic_choices` is offered after every
##    `relic_every` depths cleared (run.charges.abyss_offer, chosen in the Forge).
##  - Abyss tiles (tiles with "abyss": true): a random one joins a wheel at the
##    start of every Abyss depth; relics add more.
##  - Checkpoints: a Dive entering depth 11, 21, ... saves a snapshot of the run
##    (profile.abyss_saves[depth]); later Dives may resume from it, or start fresh.
##  - Descent vows: optional handicaps picked before a Dive (run.vows), each
##    raising the Abyss Shards it earns.
##  - Abyss Shards (profile.shards): earned per depth cleared in a Dive, spent
##    on cosmetics (glows, hand fire colours, crowns: profile.cosmetics,
##    equipped in profile.cosmetics_on by slot).

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open("res://data/abyss.json", FileAccess.READ)
		_data = JSON.parse_string(f.get_as_text())
	return _data

## The Abyss depth of the round being played (0 = not in the Abyss).
static func depth(run: RunState, idx: int = -1) -> int:
	if run == null:
		return 0
	var i := idx if idx >= 0 else (run.round.index if run.round != null else run.round_index)
	if run.is_dive():
		return i + 1
	var table := ContentDB.db().round_count()
	if run.endless and not run.is_story() and i >= table:
		return i - table + 1
	return 0

# ------------------------------------------------------------------ vows ---

static func vow(id: String) -> Dictionary:
	for v: Dictionary in data()["vows"]:
		if String(v["id"]) == id:
			return v
	return {}

## Effect entries for the run's vows (read like any other passive effect).
static func vow_effects(run: RunState) -> Array:
	var out: Array = []
	for i in run.vows.size():
		var v := vow(String(run.vows[i]))
		var k := 0
		for e: Dictionary in v.get("effects", []):
			out.append(Effects.make_entry("vow", i * 10 + k, String(v["id"]), String(v["name"]), String(e["kind"]), e["params"], {}))
			k += 1
	return out

static func _vow_sum(run: RunState, key: String) -> float:
	var t := 0.0
	for id: Variant in run.vows:
		t += float(vow(String(id)).get(key, 0))
	return t

static func target_mult(run: RunState) -> float:
	return 1.0 + _vow_sum(run, "target_pct") / 100.0

static func price_mult(run: RunState) -> float:
	return 1.0 + _vow_sum(run, "price_pct") / 100.0

static func shards_mult(vows: Array) -> float:
	var t := 0.0
	for id: Variant in vows:
		t += float(vow(String(id)).get("shards_pct", 0))
	return 1.0 + t / 100.0

## Setup at the start of an Abyss depth, on this depth's wheels only: vow
## hazards and the Deep's gift (one random Abyss tile on a random wheel).
static func on_round_start(run: RunState, wheels: Array, idx: int) -> void:
	var d := depth(run, idx)
	if d <= 0 or wheels.is_empty():
		return
	for id: Variant in run.vows:
		var hz := String(vow(String(id)).get("ruin", ""))
		if hz != "":
			WheelOps.add_tiles(wheels[run.meta_rng.randi_range(0, wheels.size() - 1)], hz, 1, run.uid_source())
	if d >= int(data().get("tile_gift_from", 1)):
		var tiles: Array = data()["tiles"]
		var t := String(tiles[run.meta_rng.randi_range(0, tiles.size() - 1)])
		WheelOps.add_tiles(wheels[run.meta_rng.randi_range(0, wheels.size() - 1)], t, 1, run.uid_source())

# ---------------------------------------------------------------- relics ---

static func relic_ids() -> Array:
	var out: Array = []
	for id: String in ContentDB.db().upgrade_order:
		if String(ContentDB.db().upgrade(id).get("scope", "")) == "abyss":
			out.append(id)
	return out

## After a depth is cleared: every `relic_every` depths, offer unowned relics.
static func maybe_offer(run: RunState, cleared_depth: int) -> void:
	var every := int(data()["relic_every"])
	if cleared_depth <= 0 or cleared_depth % every != 0:
		return
	var pool: Array = []
	for id: String in relic_ids():
		if not run.owns(id):
			pool.append(id)
	var out: Array = []
	while not pool.is_empty() and out.size() < int(data()["relic_choices"]):
		out.append(pool.pop_at(run.meta_rng.randi_range(0, pool.size() - 1)))
	if not out.is_empty():
		run.charges["abyss_offer"] = out

static func offer(run: RunState) -> Array:
	return run.charges.get("abyss_offer", [])

## Takes relic `i` of the offer (or none with i = -1). Returns "" or an error.
static func choose(run: RunState, i: int) -> String:
	var o := offer(run)
	if o.is_empty():
		return "No relic is offered."
	run.charges.erase("abyss_offer")
	if i < 0 or i >= o.size():
		return ""
	return grant(run, String(o[i]), "abyss")

static func grant(run: RunState, id: String, source: String) -> String:
	var def := ContentDB.db().upgrade(id)
	if def.is_empty():
		return "Unknown relic."
	var tg := {}
	if Effects.is_edit(def):
		if not Effects.has_valid_targets(def, run.wheels):
			return "Nothing for it to change."
		tg = Effects.auto_targets(def, run.wheels, run.meta_rng)
		if Effects.apply_edit(def, tg, run.wheels, run.uid_source(), RunFlow.next_wheel(run, def, run.wheels)) == "":
			return "Nothing for it to change."
	run.upgrades.append({"id": id, "targets": tg, "source": source})
	RunFlow.apply_curse(run, def)
	return ""

# ----------------------------------------------------------- checkpoints ---

## Start depths open to the profile: 1 (a fresh start), then every checkpoint
## a Dive has reached (11, 21, ...), each a saved snapshot of that run.
static func checkpoints(profile: Dictionary) -> Array:
	var out: Array = [1]
	var keys: Array = []
	for k: Variant in (profile.get("abyss_saves", {}) as Dictionary):
		keys.append(int(k))
	keys.sort()
	out.append_array(keys)
	return out

## A depth where a checkpoint is kept (11, 21, ... with checkpoint_every 10).
static func is_checkpoint(d: int) -> bool:
	var every := int(data()["checkpoint_every"])
	return d > 1 and (d - 1) % every == 0

## Saves the run as the checkpoint for the depth it is about to play
## (called as a Dive leaves the Forge into depth 11, 21, ...).
static func store_checkpoint(profile: Dictionary, run: RunState) -> bool:
	if not run.is_dive() or run.round == null:
		return false
	var d := depth(run)
	if not is_checkpoint(d):
		return false
	var saves: Dictionary = profile.get("abyss_saves", {})
	saves[str(d)] = run.to_dict().duplicate(true)
	profile["abyss_saves"] = saves
	return true

## Resumes a Dive from the checkpoint at depth `d`: the saved machine, a new
## seed, this Dive's vows, a clean record (shards count from here).
static func resume(profile: Dictionary, d: int, vows: Array, seed_value: int) -> RunState:
	var snap: Dictionary = (profile.get("abyss_saves", {}) as Dictionary).get(str(d), {})
	if snap.is_empty():
		return null
	var run := RunState.from_dict(snap.duplicate(true))
	run.seed_value = seed_value
	run.reel_rng.seed = seed_value
	run.meta_rng.seed = hash(seed_value * 7919 + 104729)
	run.vows = vows.duplicate()
	run.history = []
	run.score = 0
	run.charges["start_depth"] = d
	run.charges.erase("abyss_offer")
	RunFlow.start_round(run, d - 1)
	return run

# ---------------------------------------------------------------- shards ---

## Shards a finished Dive earns: per depth cleared, a bonus per checkpoint
## passed, raised by vows; capped at what the cosmetics left to buy cost.
static func shards_for(run: RunState, cleared: int, profile: Dictionary) -> int:
	if not run.is_dive() or run.practice:
		return 0
	var s: Dictionary = data()["shards"]
	var start := int(run.charges.get("start_depth", 1))
	var reached := start - 1 + cleared
	@warning_ignore("integer_division")
	var passed := reached / int(data()["checkpoint_every"]) - (start - 1) / int(data()["checkpoint_every"])
	var n := int(round((cleared * int(s["per_depth"]) + passed * int(s["per_checkpoint"])) * shards_mult(run.vows)))
	return mini(n, shard_room(profile))

## Shards still worth earning: the cost of unowned cosmetics minus the balance.
static func shard_room(profile: Dictionary) -> int:
	var left := 0
	var owned: Array = profile.get("cosmetics", [])
	for c: Dictionary in data()["cosmetics"]:
		if not owned.has(String(c["id"])):
			left += int(c["cost"])
	return maxi(0, left - int(profile.get("shards", 0)))

# ------------------------------------------------------------- cosmetics ---

static func cosmetic(id: String) -> Dictionary:
	for c: Dictionary in data()["cosmetics"]:
		if String(c["id"]) == id:
			return c
	return {}

static func buy_cosmetic(profile: Dictionary, id: String) -> bool:
	var c := cosmetic(id)
	var owned: Array = profile.get("cosmetics", [])
	if c.is_empty() or owned.has(id) or int(profile.get("shards", 0)) < int(c["cost"]):
		return false
	profile["shards"] = int(profile.get("shards", 0)) - int(c["cost"])
	owned.append(id)
	profile["cosmetics"] = owned
	equip(profile, id)
	return true

## Equips an owned cosmetic in its slot ("" id clears the slot `slot`).
static func equip(profile: Dictionary, id: String, slot: String = "") -> void:
	var on: Dictionary = profile.get("cosmetics_on", {})
	profile["cosmetics_on"] = on
	if id == "":
		on.erase(slot)
		return
	var c := cosmetic(id)
	if not c.is_empty() and (profile.get("cosmetics", []) as Array).has(id):
		on[String(c["slot"])] = id

## The equipped colour for a slot, or `fallback`.
static func slot_color(profile: Dictionary, slot: String, fallback: Color) -> Color:
	var id := String((profile.get("cosmetics_on", {}) as Dictionary).get(slot, ""))
	var c := cosmetic(id)
	return Color(String(c["color"])) if not c.is_empty() else fallback

static func slot_on(profile: Dictionary, slot: String) -> bool:
	return (profile.get("cosmetics_on", {}) as Dictionary).has(slot)
