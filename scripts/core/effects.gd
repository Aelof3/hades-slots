class_name Effects
extends RefCounted
## Effect kinds shared by upgrades (boons + Forge) and round conditions.
## An upgrade definition names a `kind` plus `params`; this file owns:
##   - which kinds exist and whether they are instant wheel edits or passives,
##   - targeting rules and validity,
##   - application of wheel edits,
##   - assembling the ordered list of active passive effects for a spin.
## Passive kinds are interpreted by SpinResolver.

const EDIT_KINDS: Array[String] = [
	"add_tiles", "replace_tiles", "replace_all", "remove_tile", "duplicate_tile", "adjacency_bless", "copy_wheel",
	"add_wheel", "enchant", "purge_hazards", "transmute",
]

const PASSIVE_KINDS: Array[String] = [
	# structure
	"rows_add", "line_add", "spins_add", "combo_add",
	# souls (added before the multiplier)
	"line_bonus", "glimmer", "cell_souls", "short_lines", "symbol_pay", "retrigger",
	# multiplier
	"line_mult", "length_bonus", "mult_per_visible", "flat_mult", "row_mult", "streak_mult", "comeback",
	"held_mult", "nudge_mult",
	# x multipliers
	"xmult_lines", "xmult_symbol", "xmult_flat", "spin_xmult",
	# Tartarus
	"claim_reduce", "claim_mult", "tartarus_pays", "tartarus_as_elysium", "claim_points",
	# Obols and Soul Points
	"obol_points", "line_points", "interest", "spare_spin_points", "obol_wild", "forge_discount", "shop_extra_offer",
	"forge_slots", "fortune",
	# fate: agency and luck
	"holds_add", "nudges_add", "wager_odds", "wager_x", "wager_safety", "reroll_dead", "two_futures", "weight_mult",
	# condition setup
	"setup_add", "wandering_wild",
	# combinations (see Resonance)
	"family_scale",
	# tileset-building: load-out and hazard counters
	"special_slots", "bomb_pays", "plague_asphodel", "chains_mult", "shade_mult", "curse_ward", "rot_ward", "hazard_mult", "no_wager",
	# handles: on-pull actions (SpinResolver.spin)
	"pull_points", "pull_refund",
]

## Machine load-out limits for the current run (WheelOps.limits). The bonus
## special slots are refreshed whenever a run's active effects are computed.
static var _slot_bonus := 0

static func limits() -> Dictionary:
	return WheelOps.limits(_slot_bonus)

static var KNOWN_KINDS: Array[String] = EDIT_KINDS + PASSIVE_KINDS

# Deterministic processing order of effect sources.
const SOURCE_ORDER := {"condition": 0, "pact": 1, "run": 2, "boon": 3, "resonance": 4}

static func is_edit(def: Dictionary) -> bool:
	return EDIT_KINDS.has(String(def.get("kind", "")))

static func wheels_param(def: Dictionary) -> Variant:
	return (def.get("params", {}) as Dictionary).get("wheels", null)

## Describes the targeting needed to apply an upgrade.
## {pick: int wheels the player chooses, choose_type: bool, ordered: bool}
static func target_spec(def: Dictionary) -> Dictionary:
	var kind: String = def.get("kind", "")
	var w: Variant = wheels_param(def)
	var spec := {"pick": 0, "choose_type": false, "ordered": false}
	match kind:
		"add_tiles", "replace_tiles", "replace_all", "adjacency_bless", "weight_mult", "wider":
			if w is float or w is int:
				spec["pick"] = int(w)
		"remove_tile", "duplicate_tile", "enchant", "transmute":
			spec["pick"] = 1
			spec["choose_type"] = true
		"purge_hazards":
			spec["pick"] = 1
		"copy_wheel":
			spec["pick"] = 2
			spec["ordered"] = true
	return spec

static func needs_targets(def: Dictionary) -> bool:
	var spec := target_spec(def)
	return int(spec["pick"]) > 0 or bool(spec["choose_type"])

static func _count_param(p: Dictionary) -> int:
	var c: Variant = p.get("count", 1)
	if c is String:
		return -1 if c == "all" else -2  # -2 = half_up
	return int(c)

## Wheels that can legally be chosen for this upgrade.
static func valid_wheels(def: Dictionary, wheels: Array) -> Array[int]:
	var kind: String = def.get("kind", "")
	var p: Dictionary = def.get("params", {})
	var out: Array[int] = []
	var lim := limits()
	for i in wheels.size():
		var wheel: Array = wheels[i]
		var ok := true
		match kind:
			"add_tiles":
				ok = WheelOps.room_for(wheels, i, String(p["type"]), lim) > 0
			"replace_tiles":
				var from: String = p["from"]
				var to: String = p["to"]
				if WheelOps.convert_room(wheels, i, to, lim) <= 0:
					ok = false
				elif from == "any_non_wild":
					ok = false
					for t: Dictionary in wheel:
						if t["type"] != "wild" and t["type"] != to:
							ok = true
							break
				else:
					ok = WheelOps.count_type(wheel, from) > 0
			"replace_all":
				ok = not WheelOps.all_of_type(wheel, String(p["to"])) and WheelOps.convert_room(wheels, i, String(p["to"]), lim) > 0
			"remove_tile":
				ok = wheel.size() >= 2 and not valid_types(def, wheel).is_empty()
			"duplicate_tile", "enchant":
				ok = not valid_types(def, wheel, wheels, i).is_empty()
			"transmute":
				ok = WheelOps.convert_room(wheels, i, String(p["to"]), lim) > 0 and not valid_types(def, wheel, wheels, i).is_empty()
			"purge_hazards":
				ok = WheelOps.hazard_count(wheel) > 0 and wheel.size() >= 2
			"adjacency_bless":
				ok = WheelOps.ring_candidates(wheel) > 0 if p.get("mode", "single") == "ring" else WheelOps.single_bless_possible(wheel)
		if ok:
			out.append(i)
	return out

## Tile types the player may pick on `wheel` for a type-choosing edit.
## Pass the machine and the wheel index so load-out limits can apply.
static func valid_types(def: Dictionary, wheel: Array, wheels: Array = [], wi: int = -1) -> Array[String]:
	var kind := String(def.get("kind", ""))
	var p: Dictionary = def.get("params", {})
	var db := ContentDB.db()
	var out: Array[String] = []
	for ty in WheelOps.types_present(wheel):
		if ty == "wild":
			continue
		match kind:
			"duplicate_tile":
				if db.is_hazard(ty):
					continue
				if wi >= 0 and WheelOps.room_for(wheels, wi, ty, limits()) <= 0:
					continue
			"enchant":
				if db.is_hazard(ty):
					continue
				var free := false
				for t: Dictionary in wheel:
					if String(t["type"]) == ty and String(t.get("ench", "")) == "":
						free = true
						break
				if not free:
					continue
			"transmute":
				if ty == String(p.get("to", "")) or db.is_special(ty):
					continue
		out.append(ty)
	return out

## Whether the upgrade has at least one complete valid target set.
static func has_valid_targets(def: Dictionary, wheels: Array) -> bool:
	if not is_edit(def):
		return true
	var kind: String = def["kind"]
	if kind == "add_wheel":
		return wheels.size() < Grid.MAX_WHEELS
	if kind == "copy_wheel":
		for i in wheels.size():
			for j in wheels.size():
				if i != j and _wheel_signature(wheels[i]) != _wheel_signature(wheels[j]):
					return true
		return false
	var valid := valid_wheels(def, wheels)
	var w: Variant = wheels_param(def)
	if w is String:  # "all": at least one wheel must change
		return not valid.is_empty()
	return valid.size() >= int(target_spec(def)["pick"])

static func _wheel_signature(wheel: Array) -> String:
	var parts: PackedStringArray = []
	for t: Dictionary in wheel:
		parts.append(String(t["type"]))
	return ",".join(parts)

static func validate_targets(def: Dictionary, targets: Dictionary, wheels: Array) -> bool:
	var spec := target_spec(def)
	var picked: Array = targets.get("wheels", [])
	if int(spec["pick"]) != picked.size():
		return false
	var seen := {}
	for w: Variant in picked:
		var wi := int(w)
		if wi < 0 or wi >= wheels.size() or seen.has(wi):
			return false
		seen[wi] = true
	if def["kind"] == "copy_wheel":
		return picked.size() == 2 and _wheel_signature(wheels[int(picked[0])]) != _wheel_signature(wheels[int(picked[1])])
	if is_edit(def):
		var valid := valid_wheels(def, wheels)
		for w: Variant in picked:
			if not valid.has(int(w)):
				return false
	if bool(spec["choose_type"]):
		var ty: String = targets.get("type", "")
		if picked.is_empty() or not valid_types(def, wheels[int(picked[0])], wheels, int(picked[0])).has(ty):
			return false
	return true

## Applies an instant wheel edit. Returns a human-readable summary, or "" on failure.
## new_wheel: the wheel add_wheel appends (dealt from the run's tileset; empty =
## built from rules.new_wheel).
static func apply_edit(def: Dictionary, targets: Dictionary, wheels: Array, uid_source: Callable, new_wheel: Array = []) -> String:
	var kind: String = def["kind"]
	if kind == "add_wheel":
		if wheels.size() >= Grid.MAX_WHEELS:
			return ""
		wheels.append(new_wheel if not new_wheel.is_empty() else RunFlow.build_wheel(ContentDB.db().rules["new_wheel"], uid_source))
		return "%s: wheel %d joins the machine." % [def.get("name", kind), wheels.size()]
	if not validate_targets(def, targets, wheels):
		return ""
	var p: Dictionary = def.get("params", {})
	var picked: Array[int] = []
	var w: Variant = wheels_param(def)
	if w is String and w == "all":
		for i in wheels.size():
			picked.append(i)
	else:
		for x: Variant in targets.get("wheels", []):
			picked.append(int(x))
	var changed := 0
	var lim := limits()
	match kind:
		"add_tiles":
			for wi in picked:
				var n := mini(int(p["count"]), WheelOps.room_for(wheels, wi, String(p["type"]), lim))
				if n > 0:
					WheelOps.add_tiles(wheels[wi], String(p["type"]), n, uid_source)
					changed += n
		"replace_tiles":
			var c := _count_param(p)
			for wi in picked:
				var n := c
				if c == -2:
					n = int(ceil(WheelOps.count_type(wheels[wi], String(p["from"])) / 2.0))
				var room := WheelOps.convert_room(wheels, wi, String(p["to"]), lim)
				n = room if n < 0 else mini(n, room)
				changed += WheelOps.replace_tiles(wheels[wi], String(p["from"]), String(p["to"]), n)
		"replace_all":
			for wi in picked:
				var room2 := WheelOps.convert_room(wheels, wi, String(p["to"]), lim)
				changed += WheelOps.replace_tiles(wheels[wi], "any_non_wild", String(p["to"]), room2)
		"enchant":
			changed = WheelOps.enchant(wheels[picked[0]], String(targets["type"]), String(p["ench"]), int(p.get("count", 1)))
		"purge_hazards":
			changed = WheelOps.purge_hazards(wheels[picked[0]])
		"transmute":
			var room3 := WheelOps.convert_room(wheels, picked[0], String(p["to"]), lim)
			changed = WheelOps.transmute(wheels[picked[0]], String(targets["type"]), String(p["to"]), room3)
		"remove_tile":
			if WheelOps.remove_one(wheels[picked[0]], String(targets["type"])):
				changed = 1
		"duplicate_tile":
			var copies := mini(int(p.get("copies", 2)), WheelOps.room_for(wheels, picked[0], String(targets["type"]), lim))
			if copies > 0 and WheelOps.duplicate_type(wheels[picked[0]], String(targets["type"]), copies, uid_source):
				changed = copies
		"adjacency_bless":
			var before: Array = (wheels[picked[0]] as Array).duplicate(true)
			changed = WheelOps.adjacency_bless(wheels[picked[0]], String(p.get("mode", "single")))
			# Keep within the Elysium type cap: undo the excess conversions.
			var w2: Array = wheels[picked[0]]
			var i2 := w2.size() - 1
			while WheelOps.count_type(w2, "elysium") > int(lim["type_cap"]) and i2 >= 0:
				if String(w2[i2]["type"]) == "elysium" and String(before[i2]["type"]) != "elysium":
					w2[i2]["type"] = before[i2]["type"]
					changed -= 1
				i2 -= 1
		"copy_wheel":
			wheels[picked[1]] = WheelOps.copy_wheel_into(wheels[picked[0]], uid_source)
			changed = (wheels[picked[1]] as Array).size()
	if changed <= 0 and kind != "copy_wheel":
		return "%s had no effect." % def.get("name", kind)
	return "%s: %d tile(s) changed." % [def.get("name", kind), changed]

## Heuristic targets for simulations and quick-pick. Deterministic given rng.
static func auto_targets(def: Dictionary, wheels: Array, _rng: RandomNumberGenerator) -> Dictionary:
	var spec := target_spec(def)
	var pick := int(spec["pick"])
	var out := {"wheels": []}
	if pick == 0 and not bool(spec["choose_type"]):
		return out
	if def["kind"] == "copy_wheel":
		var best := 0
		var worst := 0
		for i in wheels.size():
			if _e_frac(wheels[i]) > _e_frac(wheels[best]):
				best = i
			if _e_frac(wheels[i]) < _e_frac(wheels[worst]):
				worst = i
		if best == worst:
			worst = (best + 1) % wheels.size()
		out["wheels"] = [best, worst]
		return out
	var valid: Array[int] = valid_wheels(def, wheels) if is_edit(def) else _all_indices(wheels.size())
	valid.sort_custom(func(a: int, b: int) -> bool: return _e_frac(wheels[a]) < _e_frac(wheels[b]))
	var chosen: Array = []
	for i in mini(pick, valid.size()):
		chosen.append(valid[i])
	out["wheels"] = chosen
	if bool(spec["choose_type"]) and not chosen.is_empty():
		var types := valid_types(def, wheels[int(chosen[0])], wheels, int(chosen[0]))
		if def["kind"] == "remove_tile":
			# Exile hazards first, then the worst tiles.
			var db2 := ContentDB.db()
			for ty2 in types:
				if db2.is_hazard(ty2):
					out["type"] = ty2
					return out
			for pr in WheelOps.REPLACE_PRIORITY:
				if types.has(pr):
					out["type"] = pr
					break
		else:
			for pr in ["elysium", "asphodel", "obol", "key", "tartarus", "void"]:
				if types.has(pr):
					out["type"] = pr
					break
	return out

static func _all_indices(n: int) -> Array[int]:
	var out: Array[int] = []
	for i in n:
		out.append(i)
	return out

static func _e_frac(wheel: Array) -> float:
	if wheel.is_empty():
		return 0.0
	return float(WheelOps.count_type(wheel, "elysium") + WheelOps.count_type(wheel, "wild")) / wheel.size()

## Builds one active effect entry.
static func make_entry(source: String, idx: int, id: String, name: String, kind: String, params: Dictionary, targets: Dictionary) -> Dictionary:
	return {
		"key": "%s:%d:%s" % [source, idx, id], "id": id, "name": name, "kind": kind,
		"params": params, "targets": targets, "source": source,
	}

## Ordered active passive effects: conditions, pact, run upgrades, round
## boons, then resonance (family tiers and duets). Capstones are expanded.
static func active_effects(run: RunState) -> Array:
	var db := ContentDB.db()
	var out: Array = []
	var cnt := Resonance.counts(run)
	var rs := run.round
	if rs != null:
		for ci in rs.conditions.size():
			var cid: String = rs.conditions[ci]
			var c: Dictionary = db.conditions.get(cid, {})
			var ei := 0
			for e: Dictionary in c.get("effects", []):
				var params: Dictionary = (e["params"] as Dictionary).duplicate()
				var targets := {}
				if params.get("wheels", null) is String and params["wheels"] == "marked":
					targets["wheels"] = [int(rs.cond_params.get("marked_wheel", 0))]
					params["wheels"] = 1
				out.append(make_entry("condition", ci * 10 + ei, cid, String(c["name"]), String(e["kind"]), params, targets))
				ei += 1
	if run.pact == "pact_burden":
		out.append(make_entry("pact", 0, "pact_burden", "Heavy Tithe", "flat_mult", {"mult": 1}, {}))
	# The machine base and the handle (not in the tutorial's scripted run).
	if not run.is_tutorial():
		var m: Dictionary = db.machines.get(run.machine, {})
		var mi := 0
		for e: Dictionary in m.get("effects", []):
			out.append(make_entry("machine", mi, run.machine, String(m["name"]), String(e["kind"]), e["params"], {}))
			mi += 1
		var h: Dictionary = db.handles.get(run.handle, {})
		var hi := 0
		for e: Dictionary in h.get("effects", []):
			if rs != null and handle_fires(run, e.get("on", {})):
				out.append(make_entry("handle", hi, run.handle, String(h["name"]), String(e["kind"]), e["params"], {}))
			hi += 1
	for i in run.upgrades.size():
		var owned: Dictionary = run.upgrades[i]
		var def := db.upgrade(String(owned["id"]))
		if def.is_empty() or is_edit(def):
			continue
		_push(out, make_entry("run", i, String(def["id"]), String(def["name"]), String(def["kind"]), def["params"], owned.get("targets", {})), cnt)
	if rs != null and not rs.finished:
		for i in rs.boons.size():
			var b: Dictionary = rs.boons[i]
			var def := db.upgrade(String(b["id"]))
			if def.is_empty() or is_edit(def):
				continue
			_push(out, make_entry("boon", i, String(def["id"]), String(def["name"]), String(def["kind"]), def["params"], b.get("targets", {})), cnt)
	out.append_array(Abyss.vow_effects(run))
	out.append_array(Resonance.effects(run, cnt))
	_slot_bonus = int(sum_param(out, "special_slots", "n")) + Dominion.rank(run.unlocked, "dom_arsenal")
	return out

## The pull a handle effect applies to: the next one while no result is
## pending, the current one while it is (nudges re-evaluate it).
static func pull_no(run: RunState) -> int:
	var rs := run.round
	return int(rs.counters.get("pulls", 0)) + (0 if not rs.pending.is_empty() else 1)

## Whether a handle effect's `on` condition holds for that pull:
## {} always, {"every": n}, {"odd"}, {"even"}, {"after_dead"}.
static func handle_fires(run: RunState, on: Dictionary) -> bool:
	var n := pull_no(run)
	if on.has("every"):
		return n % maxi(1, int(on["every"])) == 0
	if on.has("odd"):
		return n % 2 == 1
	if on.has("even"):
		return n % 2 == 0
	if on.has("after_dead"):
		return int(run.round.counters.get("dead", 0)) > 0 and n > 1
	return true

static func _push(out: Array, entry: Dictionary, cnt: Dictionary) -> void:
	if entry["kind"] == Resonance.SCALE_KIND:
		out.append_array(Resonance.expand_scale(entry, cnt))
	else:
		out.append(entry)

static func of_kind(effects: Array, kind: String) -> Array:
	var out: Array = []
	for e: Dictionary in effects:
		if e["kind"] == kind:
			out.append(e)
	return out

static func has_kind(effects: Array, kind: String) -> bool:
	for e: Dictionary in effects:
		if e["kind"] == kind:
			return true
	return false

static func sum_param(effects: Array, kind: String, key: String) -> float:
	var s := 0.0
	for e: Dictionary in effects:
		if e["kind"] == kind:
			s += float((e["params"] as Dictionary).get(key, 0))
	return s

static func max_param(effects: Array, kind: String, key: String) -> float:
	var m := 0.0
	for e: Dictionary in effects:
		if e["kind"] == kind:
			m = maxf(m, float((e["params"] as Dictionary).get(key, 0)))
	return m

## Effect applies to wheel `wi`? (all wheels when no wheel targets were set)
static func applies_to_wheel(e: Dictionary, wi: int) -> bool:
	var p: Dictionary = e["params"]
	var w: Variant = p.get("wheels", "all")
	if w is String:
		return true
	var tw: Array = (e.get("targets", {}) as Dictionary).get("wheels", [])
	for x: Variant in tw:
		if int(x) == wi:
			return true
	return false


# ------------------------------------------------------ stacked descriptions ---

## How many copies of upgrade `id` the run would hold after taking one more
## (run upgrades plus this round's live boons, + 1).
static func copies_after_pick(run: RunState, id: String) -> int:
	var n := 1
	for u: Dictionary in run.upgrades:
		if String(u.get("id", "")) == id:
			n += 1
	if run.round != null and not run.round.finished:
		for b: Dictionary in run.round.boons:
			if String(b.get("id", "")) == id:
				n += 1
	return n

## Params that describe a threshold or a unit, not an amount that stacks.
const FIXED_PARAMS := ["min", "min_len", "per", "chance", "count", "wheels", "symbol", "type", "which"]
const PLURALS := {"soul": "souls", "spin": "spins", "Hold": "Holds", "Nudge": "Nudges", "offer": "offers", "Soul Point": "Soul Points"}

## The description of `def` as it reads with `copies` copies owned: amounts of
## a stacking ("stack": "add") upgrade show their total (sums; xMult multiplies;
## percentages cap at 100). Only numbers written as an amount are touched:
## "+6", "x1.3", "25%", "1 more".
static func stacked_desc(def: Dictionary, copies: int) -> String:
	var desc := String(def.get("desc", ""))
	if copies <= 1 or String(def.get("stack", "")) != "add":
		return desc
	var kind := String(def.get("kind", ""))
	if kind == "reroll_dead":
		return desc
	var params: Dictionary = def.get("params", {})
	if kind == "claim_points":
		return desc.replace("Earn 1 Soul Point", "Earn %d Soul Points" % copies)
	var values: Array = []
	var x_linear := false
	if kind == "combo_add":
		# Combo levels scale the combo's souls / Mult, and its xMult as
		# 1 + (x - 1) x level (SpinResolver.evaluate).
		var cdef: Dictionary = ContentDB.db().combos.get(String(params.get("combo", "")), {})
		for k2: String in ["souls", "mult", "x"]:
			if cdef.has(k2) and float(cdef[k2]) != (1.0 if k2 == "x" else 0.0):
				values.append(float(cdef[k2]))
		x_linear = true
	for k: String in params:
		var v: Variant = params[k]
		if (v is int or v is float) and not FIXED_PARAMS.has(k):
			values.append(float(v))
	if values.is_empty():
		return desc
	var re := RegEx.create_from_string("(\\+|x)?(\\d+(?:\\.\\d+)?)(%| more)?")
	var out := ""
	var at := 0
	for m in re.search_all(desc):
		var pre := m.get_string(1)
		var post := m.get_string(3)
		var v := float(m.get_string(2))
		if (pre == "" and post == "") or not _has_value(values, v):
			continue
		var total: float
		if pre == "x":
			total = 1.0 + (v - 1.0) * copies if x_linear else pow(v, copies)
		elif post == "%":
			total = minf(100.0, v * copies)
		else:
			total = v * copies
		out += desc.substr(at, m.get_start() - at) + pre + _num(total) + post
		at = m.get_end()
		# "+1 soul" becomes "+2 souls".
		if v == 1.0 and total != 1.0:
			var rest := desc.substr(at)
			for one: String in PLURALS:
				for lead: String in [" ", " more "]:
					if rest.begins_with(lead + one) and not rest.begins_with(lead + String(PLURALS[one])):
						out += lead + String(PLURALS[one])
						at += (lead + one).length()
						rest = ""
						break
				if rest == "":
					break
	return out + desc.substr(at)

static func _has_value(values: Array, v: float) -> bool:
	for x: float in values:
		if absf(x - v) < 0.0001:
			return true
	return false

static func _num(v: float) -> String:
	if absf(v - round(v)) < 0.0001:
		return str(int(round(v)))
	return String.num(v, 2).rstrip("0").rstrip(".")
