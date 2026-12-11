class_name Loadout
extends RefCounted
## The player's tileset: the good tiles their wheels are dealt from, plus the
## upgrade pool the Forge and boon cards draw on. Built outside a run (the Tileset
## screen) and stored in the profile:
##   profile.tilesets = [{"name", "engine" (machine base), "handle", "tiles": {type: count}, "banned": [upgrade ids]}]
##   profile.tileset  = index of the selected tileset
## Bad tiles (Tartarus, Void) and hazards are never in the tileset: the engine's
## `bad` profile, the round and the round conditions add them.
## Limits (rules.tileset): exactly `size` tiles, a per-type `cap`, a point
## `budget` (each tile type has a `cost`), at most `special_slots` special
## kinds. Clearing Chronicle chapters (`unlocks` in chronicle.json) adds
## special tiles, upgrades, budget and caps.

const BASE_TILES: Array[String] = ["elysium", "asphodel", "obol", "wild"]

static func rules() -> Dictionary:
	return ContentDB.db().rules["tileset"]

static func size() -> int:
	return int(rules()["size"])

static func cost_of(type: String) -> int:
	return int((rules()["tiles"] as Dictionary).get(type, {}).get("cost", 0))

# ------------------------------------------------------------ unlocks ---

## Everything the cleared chapters have granted: {tiles, upgrades, budget, caps}.
static func rewards(profile: Dictionary) -> Dictionary:
	var out := {"tiles": [], "upgrades": [], "budget": 0, "caps": {}}
	var done := Chronicle.cleared(profile)
	for id: String in ContentDB.db().chapter_order:
		if not done.has(id):
			continue
		var u: Dictionary = ContentDB.db().chapter(id).get("unlocks", {})
		(out["tiles"] as Array).append_array(u.get("tiles", []))
		(out["upgrades"] as Array).append_array(u.get("upgrades", []))
		out["budget"] = int(out["budget"]) + int(u.get("budget", 0))
		var caps: Dictionary = u.get("caps", {})
		for t: String in caps:
			out["caps"][t] = int(out["caps"].get(t, 0)) + int(caps[t])
	return out

## The chapter whose clear unlocks this tile or upgrade ("" = always open).
## Tile purchases (tile_x / boon_x) follow their tile.
static func unlocked_by(kind: String, id: String) -> String:
	var db := ContentDB.db()
	var look := id
	if kind == "upgrade":
		var def := db.upgrade(id)
		if String(def.get("kind", "")) == "add_tiles" and db.is_special(String(def["params"].get("type", ""))):
			kind = "tile"
			look = String(def["params"]["type"])
	var key := String({"tile": "tiles", "upgrade": "upgrades", "machine": "machines", "handle": "handles"}[kind])
	for ch: String in db.chapter_order:
		var u: Dictionary = db.chapter(ch).get("unlocks", {})
		if (u.get(key, []) as Array).has(look):
			return ch
	return ""

## Machine bases open by default, through the Underworld (`unlock`) or a chapter.
static func machine_open(profile: Dictionary, id: String, unlocked: Array = []) -> bool:
	var m: Dictionary = ContentDB.db().machines.get(id, {})
	if m.is_empty():
		return false
	var u := String(m.get("unlock", ""))
	if u != "" and not unlocked.has(u):
		return false
	var ch := unlocked_by("machine", id)
	return ch == "" or Chronicle.is_cleared(profile, ch)

static func handle_open(profile: Dictionary, id: String) -> bool:
	if not ContentDB.db().handles.has(id):
		return false
	var ch := unlocked_by("handle", id)
	return ch == "" or Chronicle.is_cleared(profile, ch)

## Where a locked machine or handle comes from, for tooltips.
static func lock_note(kind: String, id: String) -> String:
	var ch := unlocked_by(kind, id)
	if ch != "":
		return "Unlock: clear %s in the Chronicle." % ContentDB.db().chapter(ch)["title"]
	return "Unlock in the Underworld."

## What clearing a chapter adds to Play the Odds, as one line.
static func chapter_gifts(id: String) -> String:
	var db := ContentDB.db()
	var u: Dictionary = db.chapter(id).get("unlocks", {})
	var bits: PackedStringArray = []
	for t: Variant in u.get("tiles", []):
		bits.append("%s tile" % db.tiles[String(t)]["name"])
	for m: Variant in u.get("machines", []):
		bits.append("%s machine" % db.machines[String(m)]["name"])
	for h: Variant in u.get("handles", []):
		bits.append("%s handle" % db.handles[String(h)]["name"])
	for up: Variant in u.get("upgrades", []):
		bits.append(String(db.upgrade(String(up))["name"]))
	if int(u.get("budget", 0)) > 0:
		bits.append("+%d tileset points" % int(u["budget"]))
	var caps: Dictionary = u.get("caps", {})
	for t: String in caps:
		bits.append("+%d max %s" % [int(caps[t]), db.tiles[t]["name"]])
	return ", ".join(bits)

static func tile_open(profile: Dictionary, type: String, unlocked: Array = []) -> bool:
	if not (rules()["tiles"] as Dictionary).has(type):
		return false
	if type == "key":
		return unlocked.has("tile_keys")
	var ch := unlocked_by("tile", type)
	return ch == "" or Chronicle.is_cleared(profile, ch)

static func upgrade_open(profile: Dictionary, id: String) -> bool:
	var ch := unlocked_by("upgrade", id)
	return ch == "" or Chronicle.is_cleared(profile, ch)

static func budget(profile: Dictionary) -> int:
	return int(rules()["budget"]) + int(rewards(profile)["budget"])

static func cap(profile: Dictionary, type: String) -> int:
	var base := int((rules()["tiles"] as Dictionary).get(type, {}).get("cap", 0))
	return base + int((rewards(profile)["caps"] as Dictionary).get(type, 0))

# -------------------------------------------------------------- tilesets ---

static func preset(engine: String) -> Dictionary:
	var db := ContentDB.db()
	var m: Dictionary = db.machines.get(engine, db.machines["judgment"])
	var tiles: Dictionary = m.get("tileset", db.machines["judgment"]["tileset"])
	return {"name": String(m["name"]).replace(" Engine", "") + " Tileset", "engine": String(m["id"]), "handle": DEFAULT_HANDLE,
		"tiles": tiles.duplicate(), "banned": []}

const DEFAULT_HANDLE := "bone"

static func handle_of(tileset: Dictionary) -> String:
	return String(tileset.get("handle", DEFAULT_HANDLE))

## The profile's tilesets, seeded with the Judgment preset the first time.
static func tilesets(profile: Dictionary) -> Array:
	# Profiles saved before the rename kept them under "decks" / "deck".
	if profile.has("decks") and not profile.has("tilesets"):
		profile["tilesets"] = profile["decks"]
		profile["tileset"] = int(profile.get("deck", 0))
		profile.erase("decks")
		profile.erase("deck")
	var d: Array = profile.get("tilesets", [])
	for ts: Variant in d:
		# Presets saved before the rename were called "<Engine> Deck".
		if ts is Dictionary and String((ts as Dictionary).get("name", "")).ends_with(" Deck"):
			(ts as Dictionary)["name"] = String(ts["name"]).trim_suffix(" Deck") + " Tileset"
	if d.is_empty():
		d.append(preset("judgment"))
		profile["tilesets"] = d
		profile["tileset"] = 0
	return d

static func selected(profile: Dictionary) -> Dictionary:
	var d := tilesets(profile)
	var i := clampi(int(profile.get("tileset", 0)), 0, d.size() - 1)
	return d[i]

static func count(tiles: Dictionary) -> int:
	var n := 0
	for t: String in tiles:
		n += int(tiles[t])
	return n

static func cost(tiles: Dictionary) -> int:
	var n := 0
	for t: String in tiles:
		n += int(tiles[t]) * cost_of(t)
	return n

static func special_kinds(tiles: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for t: String in tiles:
		if int(tiles[t]) > 0 and ContentDB.db().is_special(t):
			out.append(t)
	return out

static func special_limit() -> int:
	return int(ContentDB.db().rules.get("special_slots", 3))

## Every reason the tileset cannot be played (empty = valid).
static func problems(profile: Dictionary, tileset: Dictionary, unlocked: Array = []) -> Array[String]:
	var out: Array[String] = []
	var tiles: Dictionary = tileset.get("tiles", {})
	var n := count(tiles)
	if n != size():
		out.append("The tileset holds %d tiles; it needs exactly %d." % [n, size()])
	var c := cost(tiles)
	if c > budget(profile):
		out.append("It costs %d points; the budget is %d." % [c, budget(profile)])
	for t: String in tiles:
		if int(tiles[t]) <= 0:
			continue
		var nm := String(ContentDB.db().tiles.get(t, {}).get("name", t))
		if not tile_open(profile, t, unlocked):
			out.append("%s is not unlocked." % nm)
		elif int(tiles[t]) > cap(profile, t):
			out.append("At most %d %s." % [cap(profile, t), nm])
	if special_kinds(tiles).size() > special_limit():
		out.append("At most %d kinds of special tile." % special_limit())
	if pool_size(profile, tileset) < min_pool(profile):
		out.append("The upgrade pool needs at least %d upgrades." % min_pool(profile))
	if not machine_open(profile, String(tileset.get("engine", "")), unlocked):
		out.append("The machine is not unlocked.")
	if not handle_open(profile, handle_of(tileset)):
		out.append("The handle is not unlocked.")
	return out

# --------------------------------------------------------------- pool ---

## Upgrades the player may leave out: everything but Structure.
static func poolable(id: String) -> bool:
	var def := ContentDB.db().upgrade(id)
	return String(def.get("slot", "")) != "structure" and String(def.get("scope", "")) != "abyss"

## Upgrades are discovered "in the wild": picked as a boon or bought in the
## Forge (profile.discovered). Only a discovered upgrade may be left out of a
## pool; undiscovered ones always stay in (a ban on one is ignored).
static func discovered(profile: Dictionary, id: String) -> bool:
	return (profile.get("discovered", []) as Array).has(id)

## Records upgrades the run has taken. Returns the newly discovered ids.
static func discover(profile: Dictionary, ids: Array) -> Array:
	var known: Array = profile.get("discovered", [])
	profile["discovered"] = known
	var fresh: Array = []
	for id: Variant in ids:
		if poolable(String(id)) and not known.has(String(id)):
			known.append(String(id))
			fresh.append(String(id))
	return fresh

## Whether this tileset leaves the upgrade out (only discovered ones can be).
static func is_banned(profile: Dictionary, tileset: Dictionary, id: String) -> bool:
	return poolable(id) and discovered(profile, id) and (tileset.get("banned", []) as Array).has(id)

## Ids the Forge and boons may offer in a run with this tileset: open upgrades
## not banned (Structure and undiscovered upgrades always stay).
static func pool(profile: Dictionary, tileset: Dictionary) -> Array:
	var out: Array = []
	for id: String in ContentDB.db().upgrade_order:
		if not upgrade_open(profile, id):
			continue
		if is_banned(profile, tileset, id):
			continue
		out.append(id)
	return out

static func pool_size(profile: Dictionary, tileset: Dictionary) -> int:
	var n := 0
	for id: String in pool(profile, tileset):
		if poolable(id):
			n += 1
	return n

## The pool may not shrink below this (or below what is open, if smaller).
static func min_pool(profile: Dictionary) -> int:
	var open := 0
	for id: String in ContentDB.db().upgrade_order:
		if poolable(id) and upgrade_open(profile, id):
			open += 1
	return mini(int(rules()["min_pool"]), open)

# ------------------------------------------------------------ dealing ---

## Deals the tileset into Grid.MAX_WHEELS piles, one per wheel the machine may
## ever have: types in a seeded order, dealt round-robin from a seeded start,
## so every wheel carries close to the tileset's proportions.
static func deal(tiles: Dictionary, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value * 31 + 977)
	var types: Array[String] = []
	for t: String in tiles:
		if int(tiles[t]) > 0:
			types.append(t)
	types.sort()
	for i in range(types.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := types[i]
		types[i] = types[j]
		types[j] = tmp
	var piles: Array = []
	for i in Grid.MAX_WHEELS:
		piles.append({})
	var k := rng.randi_range(0, Grid.MAX_WHEELS - 1)
	for t in types:
		for n in int(tiles[t]):
			var p: Dictionary = piles[k % Grid.MAX_WHEELS]
			p[t] = int(p.get(t, 0)) + 1
			k += 1
	return piles

## Bad tiles for wheel `wi`: the engine's Tartarus (+1 for wheels forged from
## rules.tileset.late_tartarus_round on) and a Void on every `void_every`-th wheel.
static func bad_for(engine: String, wi: int, round_index: int) -> Dictionary:
	var m: Dictionary = ContentDB.db().machines.get(engine, {})
	var bad: Dictionary = m.get("bad", {"tartarus": 1, "void_every": 3})
	var out := {"tartarus": int(bad.get("tartarus", 1))}
	if round_index + 1 >= int(rules().get("late_tartarus_round", 99)):
		out["tartarus"] = int(out["tartarus"]) + 1
	var every := int(bad.get("void_every", 0))
	if every > 0 and (wi + 1) % every == 0:
		out["void"] = 1
	return out

## The composition of wheel `wi` for this run: its pile plus bad tiles.
static func wheel_comp(run: RunState, wi: int) -> Dictionary:
	var piles := deal(run.tileset, run.seed_value)
	var comp: Dictionary = (piles[clampi(wi, 0, piles.size() - 1)] as Dictionary).duplicate()
	var bad := bad_for(run.machine, wi, run.round_index)
	for t: String in bad:
		comp[t] = int(comp.get(t, 0)) + int(bad[t])
	return comp

## A freshly built wheel `wi` (or [] when the run has no tileset: old saves).
static func build(run: RunState, wi: int) -> Array:
	if run.tileset.is_empty():
		return []
	return RunFlow.build_wheel(wheel_comp(run, wi), run.uid_source())
