extends SceneTree
## Seeded balance simulation. Run:
##   godot --headless --path . -s res://tests/balance_sim.gd -- [runs] [machine]
##   ... -- 200 story [meta] [chapter,list]     per-chapter bot win rates
##   ... -- 20 campaign                         Chronicle in order with retries
##   ... -- 200 dive [vow,vow|none]             Dives into the Abyss: depth reached, per-depth pass, relics, shards
## A greedy bot plays: it holds promising left-hand wheels, nudges when a nudge
## improves the result, wagers only as a last-spin gamble, picks boons and
## Forge offers by a Monte Carlo estimate of the score they add. Simulation is
## evidence, not proof of balance.

const P := RunState.Phase

var synergy := true
var gamble := "last"     # last | never | often

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if args.size() > 0 else 200
	var machine := String(args[1]) if args.size() > 1 else "judgment"
	if machine == "story":
		var opts := String(args[2]) if args.size() > 2 else ""
		synergy = not opts.contains("nosyn")
		var only := String(args[3]).split(",") if args.size() > 3 else PackedStringArray()
		_story(runs, _meta_unlocks("all" if opts.contains("meta") else ""), only)
		quit(0)
		return
	if machine == "dive":
		var vows := String(args[2]).split(",", false) if args.size() > 2 and String(args[2]) != "none" else PackedStringArray()
		_dives(runs, Array(vows))
		quit()
		return
	if machine == "campaign":
		_campaign(runs)
		quit(0)
		return
	if args.size() > 2:
		gamble = String(args[2])
	print("== Full runs, machine=%s, greedy bot, gamble=%s (%d seeds) ==" % [machine, gamble, runs])
	_full_runs(runs, machine)
	quit(0)

# ------------------------------------------------------------- valuing ---

## Clone of a run for what-if estimates.
func _clone(run: RunState) -> RunState:
	return RunState.from_dict(run.to_dict().duplicate(true))

func _mean(run: RunState, samples: int = 24) -> float:
	return float(SpinResolver.estimate(run, samples)["mean"])

## Value of an upgrade: the relative gain in expected spin score it brings
## (Monte Carlo), plus fixed values for effects the estimate cannot see.
func _value(def: Dictionary, run: RunState, as_boon: bool, base: float = -1.0) -> float:
	var kind := String(def["kind"])
	var fixed := {
		"holds_add": 0.10, "nudges_add": 0.10, "wager_odds": 0.03, "wager_x": 0.03, "wager_safety": 0.02,
		"spins_add": 0.14, "reroll_dead": 0.12, "two_futures": 0.35, "interest": 0.05, "spare_spin_points": 0.03,
		"forge_discount": 0.06, "forge_slots": 0.08, "fortune": 0.04, "obol_points": 0.04, "line_points": 0.05, "claim_points": 0.02,
		"comeback": 0.08, "streak_mult": 0.10, "held_mult": 0.06, "nudge_mult": 0.06, "spin_xmult": 0.18,
	}
	var v := float(fixed.get(kind, 0.0))
	if not as_boon and String(def.get("scope", "both")) == "boon":
		return -1.0
	if base < 0.0:
		base = _mean(run)
	var trial := _clone(run)
	var targets := Effects.auto_targets(def, trial.round.wheels if as_boon else trial.wheels, trial.meta_rng)
	if Effects.is_edit(def):
		if as_boon:
			Effects.apply_edit(def, targets, trial.round.wheels, trial.uid_source())
		else:
			Effects.apply_edit(def, targets, trial.wheels, trial.uid_source())
			trial.round.wheels = WheelOps.copy_wheels(trial.wheels)
		trial.round.stops = []
	elif as_boon:
		trial.round.boons.append({"id": def["id"], "targets": targets})
	else:
		trial.upgrades.append({"id": def["id"], "targets": targets, "source": "forge"})
	var after := _mean(trial)
	v += (after - base) / maxf(1.0, base)
	if synergy and String(def.get("family", "")) != "":
		v += 0.03 * int(Resonance.counts(run).get(def["family"], 0))
	return v

# --------------------------------------------------------------- play ---

func _pick_boon(run: RunState) -> void:
	while run.phase == P.BOON_SELECTION:
		RunFlow.make_boon_offer(run)
		if run.boon_offer.is_empty():
			run.pending_boons = 0
			run.phase = P.READY
			return
		var best := 0
		var best_score := -999.0
		var base := _mean(run)
		for i in run.boon_offer.size():
			var sc := _value(ContentDB.db().upgrade(String(run.boon_offer[i])), run, true, base)
			if sc > best_score:
				best_score = sc
				best = i
		var def := ContentDB.db().upgrade(String(run.boon_offer[best]))
		if RunFlow.choose_boon(run, best, Effects.auto_targets(def, run.round.wheels, run.meta_rng)) != "":
			run.boon_offer.remove_at(best)
			if run.boon_offer.is_empty():
				run.pending_boons -= 1
				run.phase = P.READY if run.pending_boons <= 0 else P.BOON_SELECTION

func _good(t: String) -> bool:
	return t == "elysium" or t == "wild"

## Holds the leftmost wheel when it shows a majority of Elysium/Wild.
func _choose_holds(run: RunState) -> Array:
	var rs := run.round
	if not SpinResolver.can_hold_yet(run) or SpinResolver.holds_left(run) <= 0 or SpinResolver.spins_left(run) <= 1 or rs.stops.size() < rs.wheels.size():
		return []
	var rows := SpinResolver.rows(run)
	var held: Array = []
	var chained := SpinResolver.chained_wheels(run)
	for c in mini(2, rs.wheels.size() - 1):
		if chained.has(c):
			break
		var good := 0
		for r in rows:
			if _good(String(Grid.tile_at(rs.wheels, rs.stops, c, r)["type"])):
				good += 1
		if good * 2 > rows and held.size() < SpinResolver.holds_left(run):
			held.append(c)
		else:
			break
	return held

func _best_nudge(run: RunState) -> void:
	while SpinResolver.nudges_left(run) > 0 and not run.round.pending.is_empty():
		var sr := SpinResolver.new(run)
		var p: Dictionary = run.round.pending
		var cur := int(p["score"])
		var best_gain := 0
		var best := Vector2i(-1, 0)
		var chained: Array = (p["ev"] as Dictionary).get("chained", [])
		for c in run.round.wheels.size():
			if chained.has(c):
				continue   # Chains of Tartarus: this wheel cannot be nudged
			for d in [-1, 1]:
				var st: Array = (p["stops"] as Array).duplicate()
				st[c] = posmod(int(st[c]) + d, (run.round.wheels[c] as Array).size())
				var ctx: Dictionary = (p["ctx"] as Dictionary).duplicate()
				ctx["nudged"] = true
				var g := int(sr.evaluate(st, ctx)["score"]) - cur
				if g > best_gain:
					best_gain = g
					best = Vector2i(c, d)
		if best.x < 0:
			return
		if not bool(sr.nudge(best.x, best.y).get("ok", false)):
			return   # refused: never retry the same nudge forever

func _play_round(run: RunState) -> void:
	RunFlow.begin_play(run)
	_pick_boon(run)
	var guard := 0
	while not run.round.finished and guard < 100:
		guard += 1
		var res := SpinResolver.new(run).spin(_choose_holds(run))
		if not bool(res.get("ok", false)):
			break
		_best_nudge(run)
		var rs := run.round
		var score := int(rs.pending["score"])
		var need := rs.target - rs.souls
		match gamble:
			"last":
				while SpinResolver.spins_left(run) == 0 and score > 0 and score < need:
					score = int(SpinResolver.new(run).wager()["score"])
			"often":
				if score > 0 and score < need and rs.souls + score * 2 >= rs.target * 0.5:
					score = int(SpinResolver.new(run).wager()["score"])
		SpinResolver.new(run).collect()
		RunFlow.close_round(run)   # the bot banks the win (no Overtime)
		if run.pending_boons > 0 and not run.round.finished:
			run.phase = P.BOON_SELECTION
			_pick_boon(run)
			run.phase = P.READY

## A what-if copy of the run as the next round will see it (no boons, no
## round conditions, persistent wheels).
func _shop_view(run: RunState) -> RunState:
	var v := _clone(run)
	v.round.boons = []
	v.round.conditions.clear()
	v.round.wheels = WheelOps.copy_wheels(v.wheels)
	v.round.stops = []
	return v

func _shop(run: RunState) -> void:
	RunFlow.open_shop(run)
	var bought := true
	while bought:
		bought = false
		var offers: Array = run.shop["offers"]
		var best := -1
		var best_v := 0.0
		var view := _shop_view(run)
		var base := _mean(view)
		for i in offers.size():
			var o: Dictionary = offers[i]
			if bool(o["sold"]) or int(o["cost"]) > run.grace:
				continue
			var v := _value(ContentDB.db().upgrade(String(o["id"])), view, false, base) / maxf(1.0, float(o["cost"]))
			if v > best_v:
				best_v = v
				best = i
		if best >= 0:
			var def := ContentDB.db().upgrade(String(offers[best]["id"]))
			if RunFlow.purchase(run, best, Effects.auto_targets(def, run.wheels, run.meta_rng)) == "":
				bought = true
	RunFlow.leave_shop(run)

func _full_runs(runs: int, machine: String) -> void:
	var reached := {}
	var wins := 0
	var round_seen := {}
	var round_best := {}
	var round_spins := {}
	var round_won := {}
	var round_ratio := {}
	var shape := {}
	for s in runs:
		var run := RunFlow.new_run(10000 + s, machine, "mortal", "none", [])
		while true:
			_play_round(run)
			var k := run.round.index
			round_seen[k] = int(round_seen.get(k, 0)) + 1
			round_best[k] = int(round_best.get(k, 0)) + int(run.round.stats["best_spin"])
			round_spins[k] = int(round_spins.get(k, 0)) + run.round.spins_used
			round_won[k] = int(round_won.get(k, 0)) + (1 if run.round.outcome == "victory" else 0)
			round_ratio[k] = float(round_ratio.get(k, 0.0)) + minf(3.0, float(run.round.souls) / run.round.target)
			shape[k] = String(shape.get(k, "")) if shape.has(k) else "%dw%dr%dl" % [run.round.wheels.size(), SpinResolver.rows(run), SpinResolver.line_count(run)]
			RunFlow.complete_round(run)
			if run.phase == P.ROUND_COMPLETE:
				_shop(run)
				continue
			break
		var r := run.round_index if run.status == "defeat" else 10
		reached[r] = int(reached.get(r, 0)) + 1
		if run.status == "victory":
			wins += 1
	var keys := reached.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for k: Variant in keys:
		parts.append("%s:%d" % ["R%d" % (int(k) + 1) if int(k) < 10 else "WIN", reached[k]])
	print("  run win %.1f%%  fell in {%s}" % [100.0 * wins / runs, ", ".join(parts)])
	for k in range(10):
		if round_seen.has(k):
			var n := int(round_seen[k])
			print("  R%-2d reached %4d  pass %5.1f%%  target %7d  souls/target %.2f  best spin %8.0f  spins %.1f  e.g. %s" % [k + 1, n,
				100.0 * int(round_won[k]) / n, int(ContentDB.db().round_cfg(k)["target"]), float(round_ratio[k]) / n,
				float(round_best[k]) / n, float(round_spins[k]) / n, shape[k]])

## Dives (endless from depth 1). The bot takes the best-valued Abyss relic on
## offer (or refuses when none helps), plays like a full run, and stops at
## depth MAX_DIVE (counted as surviving that deep).
const MAX_DIVE := 40

func _dives(runs: int, vows: Array) -> void:
	print("== Dives, vows %s (%d seeds) ==" % [str(vows), runs])
	var seen := {}
	var won := {}
	var ratio := {}
	var deepest: Array = []
	var shards := 0
	var picks := {}
	for s in runs:
		var run := RunFlow.new_dive_run(20000 + s, "judgment", [] as Array[String], {}, [], "", vows)
		while true:
			_play_round(run)
			var d := run.round.index + 1
			seen[d] = int(seen.get(d, 0)) + 1
			won[d] = int(won.get(d, 0)) + (1 if run.round.outcome == "victory" else 0)
			ratio[d] = float(ratio.get(d, 0.0)) + minf(3.0, float(run.round.souls) / run.round.target)
			RunFlow.complete_round(run)
			if run.phase != P.ROUND_COMPLETE or d >= MAX_DIVE:
				break
			if not Abyss.offer(run).is_empty():
				var o := Abyss.offer(run)
				var best := -1
				var best_v := 0.0
				var view := _shop_view(run)
				var base := _mean(view)
				for i in o.size():
					var v := _value(ContentDB.db().upgrade(String(o[i])), view, false, base)
					if v > best_v:
						best_v = v
						best = i
				if best >= 0:
					picks[String(o[best])] = int(picks.get(String(o[best]), 0)) + 1
				Abyss.choose(run, best)
			_shop(run)
		var cleared := 0
		for h: Dictionary in run.history:
			if h["outcome"] == "victory":
				cleared += 1
		deepest.append(cleared)
		shards += Abyss.shards_for(run, cleared, {})
	deepest.sort()
	var mean := 0.0
	for x: int in deepest:
		mean += x
	mean /= maxf(1, deepest.size())
	var pct := func(q: float) -> int: return int(deepest[clampi(int(q * deepest.size()), 0, deepest.size() - 1)])
	print("  depths cleared: mean %.1f  median %d  p25 %d  p75 %d  p90 %d  max %d   shards/dive %.1f" % [mean, pct.call(0.5), pct.call(0.25), pct.call(0.75), pct.call(0.9), deepest.back(), float(shards) / runs])
	for c in [10, 15, 20, 25, 30]:
		var n := 0
		for x: int in deepest:
			if x >= c:
				n += 1
		print("  cleared depth %2d: %5.1f%%" % [c, 100.0 * n / runs])
	var ks := seen.keys()
	ks.sort()
	for d: int in ks:
		if int(seen[d]) >= 5:
			var tgt := 0
			print("  D%-2d reached %4d  pass %5.1f%%  souls/target %.2f" % [d, int(seen[d]), 100.0 * int(won[d]) / int(seen[d]), float(ratio[d]) / int(seen[d])])
	print("  relics taken: %s" % str(picks))

func _meta_unlocks(kind: String) -> Array[String]:
	var out: Array[String] = []
	if kind == "":
		return out
	for id in ContentDB.db().unlock_order:
		for i in Dominion.max_rank(id):
			out.append(id)
	return out

## Plays one chapter; returns [won, legacy, waves_cleared, spins].
func _play_chapter(id: String, seed_value: int, unlocked: Array[String]) -> Array:
	var run := RunFlow.new_story_run(seed_value, id, unlocked)
	var spins := 0
	var waves := 0
	while true:
		_play_round(run)
		spins += run.round.spins_used
		RunFlow.complete_round(run)
		if run.phase == P.ROUND_COMPLETE:
			waves += 1
			_shop(run)
			continue
		break
	if run.status == "victory":
		waves += 1
	return [run.status == "victory", RunFlow.legacy_for(run), waves, spins]

## Chronicle: win rate and spins per chapter with the same greedy bot.
func _story(runs: int, unlocked: Array[String], only: PackedStringArray = PackedStringArray()) -> void:
	print("== Chronicle chapters, greedy bot (%d seeds each, %s, synergy %s) ==" % [runs, "all Dominion ranks" if not unlocked.is_empty() else "no unlocks", synergy])
	for id in ContentDB.db().chapter_order:
		if not only.is_empty() and not only.has(id):
			continue
		var wins := 0
		var spins := 0
		var waves_cleared := 0
		for s in runs:
			var res := _play_chapter(id, 70000 + s, unlocked)
			wins += 1 if res[0] else 0
			waves_cleared += int(res[2])
			spins += int(res[3])
		print("  %-14s target %5d  win %5.1f%%  avg waves cleared %.2f/%d  avg spins %.0f" % [
			id, Chronicle.total_souls(id), 100.0 * wins / runs, float(waves_cleared) / runs,
			ContentDB.db().chapter_waves(id).size(), float(spins) / runs])

## A whole Chronicle campaign per profile: play chapters in order, retrying
## until cleared, spending earned Legacy on Dominion ranks (cheapest next rank
## first, after Capstone Relics). Reports attempts needed per chapter.
func _campaign(profiles: int) -> void:
	var db := ContentDB.db()
	var order := db.chapter_order
	var attempts := {}
	var unlocked_at := {}
	var stuck := 0
	var buy_order: Array[String] = ["dom_capacity", "dom_grace", "dom_fields", "relic_pool_resonance", "dom_heirloom", "dom_forge", "dom_choice", "dom_attune"]
	print("== Chronicle campaign: %d profiles, retry until cleared (max 25 tries/chapter), Legacy -> Dominion ==" % profiles)
	for p in profiles:
		var legacy := 0
		var unlocked: Array[String] = []
		var seed_value := 900000 + p * 1000
		var ok := true
		for id in order:
			var tries := 0
			var cleared := false
			while not cleared and tries < 25:
				tries += 1
				seed_value += 1
				var res := _play_chapter(id, seed_value, unlocked)
				cleared = res[0]
				legacy += int(res[1])
				# spend: cheapest affordable next rank in priority order
				var bought := true
				while bought:
					bought = false
					var best := ""
					var best_cost := 1 << 30
					for u in buy_order:
						var c := Dominion.next_cost(unlocked, u)
						if c >= 0 and c <= legacy and c < best_cost:
							best = u
							best_cost = c
					if best != "":
						legacy -= best_cost
						unlocked.append(best)
						bought = true
			attempts[id] = int(attempts.get(id, 0)) + tries
			var ranks := 0
			for u in unlocked:
				if u.begins_with("dom_") or u == "relic_pool_resonance":
					ranks += 1
			unlocked_at[id] = int(unlocked_at.get(id, 0)) + ranks
			if not cleared:
				ok = false
				break
		if not ok:
			stuck += 1
	for id in order:
		if attempts.has(id):
			print("  %-14s avg attempts %.2f   avg Dominion ranks owned after %.1f" % [id, float(attempts[id]) / profiles, float(unlocked_at[id]) / profiles])
	print("  profiles stuck (25 failures on one chapter): %d / %d" % [stuck, profiles])
