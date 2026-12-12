class_name RunFlow
extends RefCounted
## Pure run/round lifecycle logic: creation, planning, boons, shop, round end.
## No nodes, no UI, no file IO. Game (autoload) wraps this with persistence.

const P := RunState.Phase

# ----------------------------------------------------------------- run ---

## tileset: tile counts to deal the wheels from (empty = the engine's preset
## tileset); pool: upgrade ids the Forge and boons may offer (empty = all).
static func new_run(seed_value: int, machine: String, difficulty: String, pact: String,
		unlocked: Array[String], practice: bool = false, tileset: Dictionary = {}, pool: Array = [], handle: String = "") -> RunState:
	var db := ContentDB.db()
	var run := RunState.new()
	run.seed_value = seed_value
	run.machine = machine if db.machines.has(machine) else "judgment"
	run.difficulty = difficulty if db.difficulties.has(difficulty) else "mortal"
	run.pact = pact if db.pacts.has(pact) else "none"
	run.practice = practice
	run.unlocked = unlocked.duplicate()
	run.reel_rng.seed = seed_value
	run.meta_rng.seed = hash(seed_value * 7919 + 104729)
	var mdef: Dictionary = db.machines[run.machine]
	run.tileset = (tileset if not tileset.is_empty() else mdef.get("tileset", db.machines["judgment"].get("tileset", {})) as Dictionary).duplicate()
	run.pool = pool.duplicate()
	run.handle = handle if db.handles.has(handle) else ""
	if run.tileset.is_empty():
		for comp: Dictionary in mdef["wheels"]:
			run.wheels.append(build_wheel(comp, run.uid_source()))
	else:
		for wi in int(mdef.get("start_wheels", 3)):
			run.wheels.append(Loadout.build(run, wi))
	for uid: Variant in mdef.get("upgrades", []):
		run.upgrades.append({"id": String(uid), "targets": {}, "source": "machine"})
	match run.pact:
		"pact_thread":
			WheelOps.add_tiles(run.wheels[0], "wild", 1, run.uid_source())
		"pact_mourning":
			run.upgrades.append({"id": "consolation", "targets": {}, "source": "pact"})
			for w: Array in run.wheels:
				WheelOps.remove_one(w, "elysium")
	Dominion.apply_start(run)
	run.plan = plan_rounds(run)
	start_round(run, 0)
	return run

## Dive into the Abyss (unlocked by a standard run win): an endless run from
## the first round. Depths 1-10 use the round table, named as Abyss depths,
## then keep generating (endless_round); it ends only in defeat. The score is
## the depth reached (profile.abyss_best).
## `vows` are Descent vows (Abyss). Checkpoint starts resume a saved run
## instead (Abyss.resume).
static func new_dive_run(seed_value: int, machine: String, unlocked: Array[String], tileset: Dictionary = {}, pool: Array = [], handle: String = "",
		vows: Array = []) -> RunState:
	var run := new_run(seed_value, machine, "mortal", "none", unlocked, false, tileset, pool, handle)
	run.mode = "dive"
	run.endless = true
	run.vows = vows.duplicate()
	run.charges["start_depth"] = 1
	for i in run.plan.size():
		(run.plan[i] as Dictionary)["name"] = "The Abyss, depth %d" % (i + 1)
	start_round(run, 0)
	return run

## A Dive is open once a standard run has been won.
static func dive_unlocked(profile: Dictionary) -> bool:
	return int(profile.get("wins", 0)) > 0

## Story mode: a Chronicle chapter. Its waves (target, spins, conditions,
## narration) come from data/chronicle.json; the chapter's kit grants Soul
## Points, upgrades and wheel edits up front so later catastrophes are playable.
static func new_story_run(seed_value: int, chapter_id: String, unlocked: Array[String], practice: bool = false, tileset: Dictionary = {}, pool: Array = [], machine: String = "judgment", handle: String = "") -> RunState:
	var db := ContentDB.db()
	var run := new_run(seed_value, machine, "mortal", "none", unlocked, practice, tileset, pool, handle)
	run.mode = "story"
	run.chapter = chapter_id
	var c := db.chapter(chapter_id)
	var kit: Dictionary = c.get("kit", {})
	run.grace += int(kit.get("grace", 0))
	for uid: Variant in kit.get("upgrades", []):
		run.upgrades.append({"id": String(uid), "targets": {}, "source": "chronicle"})
	for eid: Variant in kit.get("edits", []):
		var def := db.upgrade(String(eid))
		if Effects.has_valid_targets(def, run.wheels):
			var tg := Effects.auto_targets(def, run.wheels, run.meta_rng)
			if Effects.apply_edit(def, tg, run.wheels, run.uid_source(), next_wheel(run, def, run.wheels)) != "":
				run.upgrades.append({"id": String(eid), "targets": tg, "source": "chronicle"})
	run.plan = []
	for w: Dictionary in db.chapter_waves(chapter_id):
		run.plan.append({
			"spins": w["spins"], "target": w["target"], "conditions": w["conditions"], "name": w["name"],
			"text": w["text"], "cond_params": {"marked_wheel": run.meta_rng.randi_range(0, run.wheels.size() - 1)},
		})
	start_round(run, 0)
	return run

## The guided tutorial: a practice run on hand-built wheels with a script of
## outcomes so every lesson plays out (see Coach in gameplay.gd). Script
## entries in run.charges: "script" (spin stops / wager results, consumed in
## order), "script_boons" (boon offers), "script_shop" (Forge offers).
const TUTORIAL_WHEELS := [
	["elysium", "elysium", "wild", "tartarus", "obol", "asphodel", "asphodel", "void"],
	["elysium", "tartarus", "asphodel", "elysium", "elysium", "asphodel", "obol", "tartarus"],
	["asphodel", "elysium", "tartarus", "elysium", "elysium", "asphodel", "void", "obol"],
]

static func new_tutorial_run(seed_value: int) -> RunState:
	var empty: Array[String] = []
	var run := new_run(seed_value, "judgment", "mortal", "none", empty, true)
	run.mode = "tutorial"
	run.wheels = []
	for types: Array in TUTORIAL_WHEELS:
		var w: Array = []
		for t: Variant in types:
			w.append(WheelOps.make_tile(run.new_uid(), String(t)))
		run.wheels.append(w)
	run.plan[0]["target"] = 40
	run.plan[0]["conditions"] = ["still_waters"]
	run.plan[1]["conditions"] = ["still_waters"]
	run.charges["script"] = [
		{"stops": [0, 0, 1]},        # E E E: the first line
		{"stops": [2, 1, 2]},        # W T T: Tartarus claims
		{"stops": [2, 3, 0]},        # W E A: a near miss (wheel 1 held)
		{"wager": true},             # Hades yields
		{"stops": [0, 3, 3]},        # two rows, two Elysium lines
	]
	run.charges["script_boons"] = [["fervour", "golden_laurels", "choir_of_heroes"]]
	run.charges["script_shop"] = ["wider_window", "golden_laurels", "steady_hand"]
	run.charges["stops"] = [5, 5, 5]
	start_round(run, 0)
	return run

## Takes the next scripted entry of `kind` ("stops" or "wager"), or null.
static func script_take(run: RunState, kind: String) -> Variant:
	var sc: Array = run.charges.get("script", [])
	if sc.is_empty() or not (sc[0] as Dictionary).has(kind):
		return null
	var e: Dictionary = sc.pop_front()
	return e[kind]

## Spreads tile types around the wheel so identical tiles do not clump.
static func build_wheel(comp: Dictionary, uid_source: Callable) -> Array:
	var remaining := {}
	var total := 0
	var order: Array[String] = ["elysium", "asphodel", "tartarus", "wild", "void", "obol", "key"]
	for ty: String in comp:
		if not order.has(ty):
			order.append(ty)
	for ty: String in order:
		if comp.has(ty) and int(comp[ty]) > 0:
			remaining[ty] = int(comp[ty])
			total += int(comp[ty])
	var wheel: Array = []
	var last := ""
	for i in total:
		var best := ""
		for ty: String in remaining:
			if int(remaining[ty]) <= 0:
				continue
			if best == "" or (int(remaining[ty]) > int(remaining[best]) and ty != last) or (best == last and ty != last):
				best = ty
		wheel.append(WheelOps.make_tile(int(uid_source.call()), best))
		remaining[best] = int(remaining[best]) - 1
		last = best
	return wheel

## The wheel an add_wheel edit would add: dealt from the run's tileset ([] =
## the rules.new_wheel fallback for runs without a tileset).
static func next_wheel(run: RunState, def: Dictionary, wheels: Array) -> Array:
	if String(def.get("kind", "")) != "add_wheel":
		return []
	return Loadout.build(run, wheels.size())

static func plan_rounds(run: RunState) -> Array:
	var db := ContentDB.db()
	var diff: Dictionary = db.difficulties[run.difficulty]
	var mult := float(diff["target_mult"])
	if run.pact == "pact_burden":
		mult *= 1.15
	var plan: Array = []
	var used: Dictionary = {}
	for i in db.round_count():  # standard runs use the rules.json table
		var cfg := db.round_cfg(i)
		var target := int(ceil(float(cfg["target"]) * mult - 0.0001))
		var count := 2 if i + 1 >= int(diff["double_condition_from"]) else 1
		var conds := pick_conditions(run.meta_rng, i, count, used)
		for c in conds:
			used[c] = int(used.get(c, 0)) + 1
		plan.append({
			"spins": int(cfg["spins"]), "target": target, "conditions": conds,
			"cond_params": {"marked_wheel": run.meta_rng.randi_range(0, 2)},
		})
	return plan

static func pick_conditions(rng: RandomNumberGenerator, idx: int, count: int, used: Dictionary) -> Array[String]:
	var db := ContentDB.db()
	var out: Array[String] = []
	if idx == 0:
		out.append("still_waters")
		return out
	var allowed_tiers: Array = ["mild"] if idx < 3 else (["mild", "medium"] if idx < 5 else ["mild", "medium", "hard"])
	for attempt in count:
		var pool: Array[String] = []
		var weights: Array[float] = []
		for cid: String in db.condition_order:
			var c: Dictionary = db.conditions[cid]
			if cid == "still_waters" and (count > 1 or idx >= 5):
				continue
			if idx + 1 < int(c["min_round"]) or idx + 1 > int(c["max_round"]):
				continue
			if not allowed_tiers.has(String(c["tier"])):
				continue
			if out.has(cid) or not compatible(out, cid):
				continue
			if out.size() > 0 and c["tier"] == "hard" and _has_tier(out, "hard"):
				continue
			pool.append(cid)
			weights.append(1.0 / (1.0 + float(used.get(cid, 0))))
		if pool.is_empty():
			break
		out.append(pool[_weighted_index(rng, weights)])
	return out

static func _has_tier(ids: Array[String], tier: String) -> bool:
	for c in ids:
		if ContentDB.db().conditions[c]["tier"] == tier:
			return true
	return false

## Two conditions are incompatible when they share a group (e.g. commit limits).
static func compatible(existing: Array[String], cid: String) -> bool:
	var db := ContentDB.db()
	var groups: Array = db.conditions[cid]["groups"]
	for other in existing:
		for g: Variant in db.conditions[other]["groups"]:
			if groups.has(g):
				return false
	return true

static func _weighted_index(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w: float in weights:
		total += w
	var roll := rng.randf() * total
	var acc := 0.0
	for i in weights.size():
		acc += float(weights[i])
		if roll < acc:
			return i
	return weights.size() - 1

# --------------------------------------------------------------- round ---

static func start_round(run: RunState, idx: int) -> void:
	run.charges["max_wheels"] = maxi(int(run.charges.get("max_wheels", 0)), run.wheels.size())
	var cfg: Dictionary = run.plan[idx]
	var rs := RoundState.new()
	rs.index = idx
	rs.target = int(ceil(float(cfg["target"]) * Abyss.target_mult(run)))
	rs.spins_total = int(cfg["spins"])
	rs.conditions.assign(cfg["conditions"])
	rs.cond_params = (cfg["cond_params"] as Dictionary).duplicate(true)
	_spread_rot(run)
	rs.wheels = WheelOps.copy_wheels(run.wheels)
	var marked := clampi(int(rs.cond_params.get("marked_wheel", 0)), 0, rs.wheels.size() - 1)
	rs.cond_params["marked_wheel"] = marked
	for cid in rs.conditions:
		for e: Dictionary in ContentDB.db().conditions[cid]["effects"]:
			match String(e["kind"]):
				"setup_add":
					var targets: Array = range(rs.wheels.size()) if String(e["params"].get("wheels", "marked")) == "all" else [marked]
					for wi: int in targets:
						WheelOps.add_tiles(rs.wheels[wi], String(e["params"]["type"]), int(e["params"]["count"]), run.uid_source())
				"wandering_wild":
					var uid := run.new_uid()
					var t := WheelOps.make_tile(uid, "wild")
					t["temp"] = true
					var wheel: Array = rs.wheels[marked]
					@warning_ignore("integer_division")
					wheel.insert(wheel.size() / 2, t)
					rs.cond_params["star_uid"] = uid
					rs.cond_params["star_wheel"] = marked
	Abyss.on_round_start(run, rs.wheels, idx)
	var prev: Array = run.charges.get("stops", [])
	for i in rs.wheels.size():
		rs.stops.append(int(prev[i]) % (rs.wheels[i] as Array).size() if i < prev.size() else (i * 3) % (rs.wheels[i] as Array).size())
	run.round = rs
	run.round_index = idx
	rs.objective = choose_objective(run)
	run.boon_offer = []
	run.phase = P.BRIEFING

## Leaves the briefing. Deferred boons are offered first.
static func begin_play(run: RunState) -> void:
	if run.pending_boons > 0:
		make_boon_offer(run)
		run.phase = P.BOON_SELECTION
	else:
		run.phase = P.READY

static func choose_objective(run: RunState) -> Dictionary:
	var db := ContentDB.db()
	var rs := run.round
	var cands: Array = []
	cands.append({"id": "big_spin", "n": maxi(5, int(ceil(rs.target * 0.3)))})
	var lines := SpinResolver.line_count(run)
	if lines >= 2:
		cands.append({"id": "many_lines", "n": mini(lines, 2 if lines < 5 else 3)})
	if rs.wheels.size() >= 4:
		cands.append({"id": "long_line", "n": mini(rs.wheels.size(), 4 if rs.wheels.size() < 6 else 5)})
	cands.append({"id": "spare_spins", "n": 2})
	cands.append({"id": "no_claims", "n": 0})
	if rs.index >= 1:
		cands.append({"id": "brave_wager", "n": 1})
	var pick: Dictionary = cands[run.meta_rng.randi_range(0, cands.size() - 1)]
	var def: Dictionary = db.objectives[pick["id"]]
	@warning_ignore("integer_division")
	var later_bonus := rs.index / 2   # whole souls: +1 reward every two rounds
	return {
		"id": pick["id"], "n": pick["n"], "name": def["name"],
		"desc": String(def["desc"]).format({"n": pick["n"]}),
		"reward": int(def["reward"]) + later_bonus, "status": "active",
	}

## Called once the round is finished. Returns the round summary.
## Ends an Overtime round now (the target is met; nothing is pending).
static func close_round(run: RunState) -> bool:
	var rs := run.round
	if rs == null or rs.finished or not rs.pending.is_empty() or not bool(rs.counters.get("overtime", false)):
		return false
	rs.counters["closed"] = true
	SpinResolver.check_round_end(run)
	return rs.finished

## The Abyss: the next generated round past the table. Targets keep climbing
## (rules.endless_growth per round), more conditions stack, hazards loom.
static func endless_round(run: RunState, idx: int) -> Dictionary:
	var db := ContentDB.db()
	var r: Dictionary = db.rules
	var last: Dictionary = run.plan[run.plan.size() - 1]
	var depth := idx + 1 if run.mode == "dive" else idx - db.round_count() + 1
	# Growth accelerates with depth past the table, so a strong build still
	# meets its wall: growth + step x (depths past 10).
	var past := maxi(0, idx - db.round_count())
	var growth := float(r.get("endless_growth", 1.5)) + float(r.get("endless_growth_step", 0.0)) * past
	var target := int(ceil(float(last["target"]) * growth))
	@warning_ignore("integer_division")
	var count := mini(3, 2 + depth / 4)
	var used: Dictionary = {}
	for i in run.plan.size():
		for c: Variant in run.plan[i]["conditions"]:
			used[c] = int(used.get(c, 0)) + 1
	var conds := pick_conditions(run.meta_rng, mini(idx, 9), count, used)
	return {"spins": int(last["spins"]), "target": target, "conditions": conds,
		"cond_params": {"marked_wheel": run.meta_rng.randi_range(0, 2)}, "name": "The Abyss, depth %d" % depth}

static func complete_round(run: RunState) -> Dictionary:
	var db := ContentDB.db()
	var rs := run.round
	var effs := Effects.active_effects(run)
	var spare := SpinResolver.spins_left(run)
	var o := rs.objective
	if not o.is_empty() and o["status"] == "active":
		match String(o["id"]):
			"spare_spins":
				o["status"] = "done" if spare >= int(o["n"]) and rs.outcome == "victory" else "failed"
			"no_claims":
				o["status"] = "done" if int(rs.stats["claimed"]) == 0 and rs.outcome == "victory" else "failed"
			_:
				o["status"] = "failed"
	var rewards: Array = []
	if rs.outcome == "victory":
		var rr: Dictionary = db.rules["round_reward"]
		rewards.append(["Round cleared", int(rr["base"]) + int(rr["per_round"]) * rs.index])
		if spare > 0:
			rewards.append(["%d spare spin%s" % [spare, "" if spare == 1 else "s"], spare * (int(rr["per_spare_spin"]) + int(Effects.sum_param(effs, "spare_spin_points", "points")))])
		for e: Dictionary in effs:
			if e["kind"] == "interest":
				@warning_ignore("integer_division")
				var gain := mini(int(e["params"]["cap"]), run.grace / maxi(1, int(e["params"]["per"])))
				if gain > 0:
					rewards.append([String(e["name"]), gain])
		if not o.is_empty() and o["status"] == "done":
			rewards.append(["Objective: %s" % o["name"], int(o["reward"])])
		# Overkill: souls judged past the target in Overtime.
		if rs.souls > rs.target and rs.target > 0:
			var over := float(rs.souls - rs.target) / float(rs.target)
			var ok := mini(int(db.rules.get("overkill_cap", 25)), int(over * float(db.rules.get("overkill_per_100", 10))))
			if ok > 0:
				rewards.append(["Overkill +%d%%" % int(over * 100.0), ok])
	var bonus := 0
	for r: Array in rewards:
		bonus += int(r[1])
	run.grace += bonus
	run.grace_earned += bonus
	var expiring: Array = []
	for b: Dictionary in rs.boons:
		expiring.append(db.upgrade(String(b["id"])).get("name", b["id"]))
	var eff: Dictionary = rs.stats["effects"]
	var top: Array = eff.keys()
	top.sort_custom(func(a: Variant, b: Variant) -> bool: return int(eff[a]) > int(eff[b]))
	var summary := {
		"round": rs.index, "name": run.round_title(rs.index), "outcome": rs.outcome, "target": rs.target,
		"souls": rs.souls, "saved": rs.souls, "spins": rs.spins_used, "spare": spare, "rewards": rewards,
		"points": int(rs.stats["points"]) + bonus, "objective": o.duplicate(),
		"best_spin": int(rs.stats["best_spin"]), "lines": int(rs.stats["lines"]), "max_lines": int(rs.stats["max_lines"]),
		"longest": int(rs.stats["longest"]), "claimed": int(rs.stats["claimed"]), "holds": int(rs.stats["holds"]),
		"nudges": int(rs.stats["nudges"]), "wagers_won": int(rs.stats["wagers_won"]), "wagers_lost": int(rs.stats["wagers_lost"]),
		"top_effects": top.slice(0, 3), "expiring": expiring, "conditions": Array(rs.conditions),
	}
	run.history.append(summary)
	run.charges["stops"] = rs.stops.duplicate()
	if rs.outcome == "victory":
		Abyss.maybe_offer(run, Abyss.depth(run, rs.index))
		run.round_index = rs.index + 1
		if run.endless and run.round_index >= run.round_total():
			run.plan.append(endless_round(run, run.round_index))
		if run.round_index >= run.round_total():
			run.status = "victory"
			run.phase = P.RUN_VICTORY
		else:
			run.phase = P.ROUND_COMPLETE
	else:
		run.status = "defeat"
		run.phase = P.RUN_DEFEAT
	return summary

static func legacy_for(run: RunState) -> int:
	if run.practice:
		return 0
	var db := ContentDB.db()
	var cleared := 0
	for h: Dictionary in run.history:
		if h["outcome"] == "victory":
			cleared += 1
	if run.is_story():
		# Chronicle chapters pay a modest amount per wave plus the chapter bonus on victory.
		var bonus := int(db.chapter(run.chapter).get("legacy", 10)) if run.status == "victory" else 0
		return cleared * 3 + bonus
	var base := cleared * 5 + (30 if run.status == "victory" else 0)
	return int(round(base * float(db.difficulties[run.difficulty]["legacy_mult"])))

# --------------------------------------------------------------- boons ---

static func eligible_upgrade(run: RunState, def: Dictionary, wheels: Array, for_boon: bool) -> bool:
	if not run.pool.is_empty() and not run.pool.has(String(def["id"])):
		return false
	var scope := String(def.get("scope", "both"))
	if scope == "abyss" or (scope == "boon" and not for_boon) or (scope == "shop" and for_boon):
		return false
	# min_round: earliest round (1-based) the upgrade may be offered for.
	if run.round_index + 1 < int(def.get("min_round", 1)):
		return false
	var req := String(def.get("requires", ""))
	if req != "" and not run.unlocked.has(req):
		return false
	if def.get("kind", "") == "add_tiles" and def["params"]["type"] == "key" and not run.unlocked.has("tile_keys"):
		return false
	if def.get("stack", "") == "unique":
		if for_boon and run.owns(String(def["id"])):
			return false
		if not for_boon:
			for u: Dictionary in run.upgrades:
				if u["id"] == def["id"]:
					return false
	match String(def.get("kind", "")):
		"rows_add":
			if SpinResolver.rows(run) >= Grid.MAX_ROWS:
				return false
		"line_add":
			var line := String(def["params"]["line"])
			if SpinResolver.patterns(run).has(line) or SpinResolver.rows(run) < int(Grid.PATTERNS[line]["min_rows"]):
				return false
		"add_wheel":
			if not for_boon and upgrades_owned(run) < wheel_gate(wheels.size()):
				return false
		"combo_add":
			var cdef: Dictionary = ContentDB.db().combos.get(String(def["params"]["combo"]), {})
			if cdef.is_empty() or SpinResolver.rows(run) < int(cdef.get("min_rows", 1)):
				return false
	return Effects.has_valid_targets(def, wheels)

## Forge size: MIN_OFFERS guaranteed, more from `forge_slots` effects (and
## the Ferryman's Market condition), and each remaining slot up to MAX_OFFERS
## opens with a `fortune` percent chance.
const MIN_OFFERS := 3
const MAX_OFFERS := 5

static func fortune(run: RunState) -> int:
	return clampi(int(Effects.sum_param(Effects.active_effects(run), "fortune", "pct")), 0, 100)

static func forge_slots(run: RunState, rng: RandomNumberGenerator) -> int:
	var effs := Effects.active_effects(run)
	var n := MIN_OFFERS + int(Effects.sum_param(effs, "forge_slots", "n"))
	if Effects.has_kind(effs, "shop_extra_offer"):
		n += 1
	n = clampi(n, MIN_OFFERS, MAX_OFFERS)
	var luck := fortune(run)
	while n < MAX_OFFERS and luck > 0 and rng.randi_range(1, 100) <= luck:
		n += 1
	return n

## Upgrades bought or granted during the run (machine and pact gifts excluded).
static func upgrades_owned(run: RunState) -> int:
	var n := 0
	for u: Dictionary in run.upgrades:
		if not String(u.get("source", "")) in ["machine", "pact", "underworld"]:
			n += 1
	return n

## Upgrades needed before a machine with `wheels` wheels may forge another.
static func wheel_gate(wheels: int) -> int:
	var gate: Array = ContentDB.db().rules["wheel_gate"]
	return 999 if wheels >= Grid.MAX_WHEELS else int(gate[clampi(wheels, 0, gate.size() - 1)])

static func _weighted_pick(rng: RandomNumberGenerator, cands: Array[String], rarity_weights: Dictionary, count: int) -> Array[String]:
	var db := ContentDB.db()
	var pool := cands.duplicate()
	var out: Array[String] = []
	while out.size() < count and not pool.is_empty():
		var weights: Array[float] = []
		for id in pool:
			weights.append(float(rarity_weights.get(String(db.upgrade(id)["rarity"]), 0)))
		var total := 0.0
		for w in weights:
			total += w
		if total <= 0.0:
			break
		var i := _weighted_index(rng, weights)
		out.append(pool[i])
		pool.remove_at(i)
	return out

static func make_boon_offer(run: RunState) -> Array:
	if not run.boon_offer.is_empty():
		return run.boon_offer
	var db := ContentDB.db()
	var scripted: Array = run.charges.get("script_boons", [])
	if not scripted.is_empty():
		run.boon_offer = (scripted.pop_front() as Array).duplicate()
		return run.boon_offer
	var cands: Array[String] = []
	for id in db.upgrade_order:
		if eligible_upgrade(run, db.upgrade(id), run.round.wheels, true):
			cands.append(id)
	run.boon_offer = Array(_weighted_pick(run.meta_rng, cands, db.rules["boon_rarity_weights"], Dominion.boon_choices(run)))
	return run.boon_offer

## Applies the chosen boon to the round only. Returns "" on success or an error.
static func choose_boon(run: RunState, choice: int, targets: Dictionary) -> String:
	if run.phase != P.BOON_SELECTION or choice < 0 or choice >= run.boon_offer.size():
		return "No boon selection is open."
	var def := ContentDB.db().upgrade(String(run.boon_offer[choice]))
	var rs := run.round
	if Effects.is_edit(def):
		var summary := Effects.apply_edit(def, targets, rs.wheels, run.uid_source(), next_wheel(run, def, rs.wheels))
		if summary == "":
			return "Invalid targets."
	elif Effects.needs_targets(def) and not Effects.validate_targets(def, targets, rs.wheels):
		return "Invalid targets."
	rs.boons.append({"id": def["id"], "targets": targets})
	run.pending_boons -= 1
	run.boon_offer = []
	if run.pending_boons > 0:
		make_boon_offer(run)
	else:
		run.phase = P.READY
	return ""

# ---------------------------------------------------------------- shop ---

static func open_shop(run: RunState) -> void:
	run.shop = {"offers": [], "rerolls": 0, "slots": forge_slots(run, run.meta_rng), "first": not _had_shop(run)}
	_fill_shop(run)
	run.phase = P.SHOP

static func _had_shop(run: RunState) -> bool:
	return run.round_index > 1

## Fills the Forge with `shop.slots` offers (3-5): one Structure slot (a
## newly earned wheel always takes it), then a reel edit, a relic, and for
## larger Forges a premium (epic/legendary) offer and one more of anything.
static func _fill_shop(run: RunState) -> void:
	var db := ContentDB.db()
	var scripted: Array = run.charges.get("script_shop", [])
	if not scripted.is_empty():
		var offers2: Array = []
		for id: Variant in scripted:
			offers2.append(_offer(run, String(id), "Structure" if db.upgrade(String(id))["slot"] == "structure" else "Relic"))
		run.charges["script_shop"] = []
		run.shop["offers"] = offers2
		return
	var slots := clampi(int(run.shop.get("slots", MIN_OFFERS)), MIN_OFFERS, MAX_OFFERS)
	var offers: Array = []
	var taken: Array[String] = []
	var pools := {"structure": [], "edit": [], "relic": [], "premium": []}
	for id in db.upgrade_order:
		var def := db.upgrade(id)
		if not eligible_upgrade(run, def, run.wheels, false):
			continue
		if def["slot"] == "structure":
			(pools["structure"] as Array).append(id)
			continue
		(pools["edit" if def["slot"] == "edit" else "relic"] as Array).append(id)
		if def["rarity"] in ["epic", "legendary"]:
			(pools["premium"] as Array).append(id)
	var sw: Dictionary = db.rules["shop_rarity_weights"]
	var plan: Array = [["structure", "Structure"], ["edit", "Reel edit"], ["relic", "Relic"], ["premium", "Premium"], ["any", "Market"]]
	var order := plan.slice(0, slots)
	for slot: Array in order:
		var kind := String(slot[0])
		var cands: Array[String] = []
		var weights := sw
		if kind == "any":
			for k in ["edit", "relic", "structure"]:
				for id: String in pools[k]:
					if not taken.has(id):
						cands.append(id)
		else:
			for id: String in pools[kind]:
				if not taken.has(id):
					cands.append(id)
			if kind == "structure":
				weights = db.rules["structure_rarity_weights"]
				if cands.has("new_wheel"):
					cands.assign(["new_wheel"])
			elif kind == "premium":
				weights = db.rules["premium_rarity_weights"]
		if cands.is_empty():
			# Nothing fits this slot: fall back to any other eligible offer.
			for k in ["relic", "edit", "structure"]:
				for id: String in pools[k]:
					if not taken.has(id):
						cands.append(id)
		var pick := _weighted_pick(run.meta_rng, cands, weights, 1)
		if pick.is_empty():
			continue
		offers.append(_offer(run, pick[0], String(slot[1])))
		taken.append(pick[0])
	run.shop["offers"] = offers

static func _offer(run: RunState, id: String, slot: String) -> Dictionary:
	return {"id": id, "cost": price(run, id), "sold": false, "slot": slot}

## Forge price after structure scaling, pact surcharges and discounts.
static func price(run: RunState, id: String) -> int:
	var db := ContentDB.db()
	var def := db.upgrade(id)
	var cost := float(db.price_for(String(def["rarity"]), run.round_index))
	var sp: Dictionary = db.rules["structure_prices"]
	var kind := String(def.get("kind", ""))
	if def.get("slot", "") == "structure" and sp.has(kind):
		var owned := 0
		match kind:
			"add_wheel": owned = run.wheels.size() - 3
			"rows_add": owned = SpinResolver.rows(run) - 1
			"line_add": owned = SpinResolver.patterns(run).size()
		cost = float(sp[kind][0]) + float(sp[kind][1]) * maxi(0, owned)
	if run.pact == "pact_thread" and bool(run.shop.get("first", false)):
		cost = ceil(cost * 1.5)
	cost *= 1.0 - Dominion.forge_discount(run) / 100.0
	cost *= Abyss.price_mult(run)
	return maxi(1, int(round(cost)))

static func reroll_cost(run: RunState) -> int:
	var r: Dictionary = ContentDB.db().rules
	return int(r["reroll_base_cost"]) + int(r["reroll_cost_step"]) * int(run.shop.get("rerolls", 0))

## Rerolls per Forge visit: none until the Loaded Dice Dominion unlock, then
## one per rank (rules.reroll_limit caps it).
static func reroll_limit(run: RunState) -> int:
	return mini(Dominion.rank(run.unlocked, "dom_reroll"), int(ContentDB.db().rules["reroll_limit"]))

static func can_reroll(run: RunState) -> bool:
	return int(run.shop.get("rerolls", 0)) < reroll_limit(run) and run.grace >= reroll_cost(run)

static func reroll_shop(run: RunState) -> bool:
	if run.phase != P.SHOP or not can_reroll(run):
		return false
	var cost := reroll_cost(run)
	run.grace -= cost
	run.grace_spent += cost
	run.shop["rerolls"] = int(run.shop["rerolls"]) + 1
	_fill_shop(run)
	return true

## Atomic purchase: validates everything first; currency only moves on success.
## Rot creeps: at each round start every Rot tile may claim a neighbouring
## tile on its wheel for good (Salted Earth stops it).
static func _spread_rot(run: RunState) -> void:
	if Effects.has_kind(Effects.active_effects(run), "rot_ward"):
		return
	var chance := float(ContentDB.db().rules.get("rot_spread_chance", 0.3))
	for wheel: Array in run.wheels:
		var rots: Array = []
		for i in wheel.size():
			if String(wheel[i]["type"]) == "rot":
				rots.append(i)
		for i: int in rots:
			if run.meta_rng.randf() >= chance:
				continue
			var j := posmod(i + (1 if run.meta_rng.randf() < 0.5 else -1), wheel.size())
			var ty := String(wheel[j]["type"])
			if ty != "rot" and ty != "wild" and not ContentDB.db().is_special(ty):
				wheel[j]["type"] = "rot"
				wheel[j].erase("ench")

## A cursed offer's price: hazard tiles added to random wheels of the run.
static func apply_curse(run: RunState, def: Dictionary) -> Array:
	var placed: Array = []
	var curse: Dictionary = def.get("curse", {})
	if curse.is_empty() or run.wheels.is_empty():
		return placed
	for k in int(curse.get("count", 1)):
		var wi := run.meta_rng.randi_range(0, run.wheels.size() - 1)
		WheelOps.add_tiles(run.wheels[wi], String(curse["type"]), 1, run.uid_source())
		placed.append(wi)
	return placed

static func purchase(run: RunState, offer_idx: int, targets: Dictionary) -> String:
	if run.phase != P.SHOP:
		return "The Forge is closed."
	var offers: Array = run.shop.get("offers", [])
	if offer_idx < 0 or offer_idx >= offers.size():
		return "No such offer."
	var offer: Dictionary = offers[offer_idx]
	if bool(offer["sold"]):
		return "Already purchased."
	if run.grace < int(offer["cost"]):
		return "Not enough Soul Points."
	var def := ContentDB.db().upgrade(String(offer["id"]))
	if not eligible_upgrade(run, def, run.wheels, false):
		return "No valid targets."
	if Effects.is_edit(def):
		var trial := WheelOps.copy_wheels(run.wheels)
		var uid_before := run.next_uid
		if Effects.apply_edit(def, targets, trial, run.uid_source(), next_wheel(run, def, trial)) == "":
			run.next_uid = uid_before
			return "Invalid targets."
		run.wheels = trial
		run.upgrades.append({"id": def["id"], "targets": targets, "source": "forge"})
	else:
		if Effects.needs_targets(def) and not Effects.validate_targets(def, targets, run.wheels):
			return "Invalid targets."
		run.upgrades.append({"id": def["id"], "targets": targets, "source": "forge"})
	run.grace -= int(offer["cost"])
	run.grace_spent += int(offer["cost"])
	offer["sold"] = true
	apply_curse(run, def)
	# Discounts may have changed (Charon's Discount, a Ferry tier): re-price the rest.
	for o: Dictionary in offers:
		if not bool(o["sold"]):
			o["cost"] = price(run, String(o["id"]))
	return ""

static func leave_shop(run: RunState) -> void:
	if run.phase != P.SHOP:
		return
	run.shop = {}
	start_round(run, run.round_index)
