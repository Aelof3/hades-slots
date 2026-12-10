class_name SpinResolver
extends RefCounted
## Resolves spins on the grid.
##
## spin(held): samples a stop for every wheel that is not held, evaluates the
## grid and stores it as the round's PENDING result. While a result is pending
## the player may nudge a wheel one tile (re-evaluated) or wager the score with
## Hades (double or nothing), then collect it. collect() banks the souls into
## the round's experience bar, pays Soul Points, grants a boon card at every
## 20% of the target and ends the round on victory or when spins run out.
##
## Score = (line souls + glimmers + bonuses - Tartarus claims) x Mult x xMult.
## A negative total (claims outweigh souls) is subtracted unmultiplied.
## Evaluation is a pure function of the run, the stops and the spin context,
## so presentation can preview it and reloads never resolve a spin twice.

var run: RunState
var rs: RoundState
var db: ContentDB
var effects: Array = []
var rng: RandomNumberGenerator

func _init(p_run: RunState) -> void:
	run = p_run
	rs = run.round
	db = ContentDB.db()
	effects = Effects.active_effects(run)
	rng = run.reel_rng

# ------------------------------------------------------------ structure ---

static func rows(p_run: RunState, effs: Array = []) -> int:
	if effs.is_empty():
		effs = Effects.active_effects(p_run)
	var r := int(ContentDB.db().rules["base_rows"]) + int(Effects.sum_param(effs, "rows_add", "n"))
	return clampi(r, 1, Grid.MAX_ROWS)

static func patterns(p_run: RunState, effs: Array = []) -> Array:
	if effs.is_empty():
		effs = Effects.active_effects(p_run)
	var out: Array = []
	for e: Dictionary in effs:
		if e["kind"] == "line_add":
			var l := String(e["params"]["line"])
			if not out.has(l):
				out.append(l)
	return out

## Owned combos and their levels (each copy of a combo upgrade is a level).
static func combos(p_run: RunState, effs: Array = []) -> Dictionary:
	if effs.is_empty():
		effs = Effects.active_effects(p_run)
	var out := {}
	for e: Dictionary in effs:
		if e["kind"] == "combo_add":
			var id := String(e["params"]["combo"])
			out[id] = int(out.get(id, 0)) + 1
	return out

static func line_count(p_run: RunState) -> int:
	var effs := Effects.active_effects(p_run)
	return Grid.lines(p_run.current_wheels().size(), rows(p_run, effs), patterns(p_run, effs)).size()

static func spins_total(p_run: RunState) -> int:
	if p_run.round == null:
		return 0
	return maxi(1, p_run.round.spins_total + int(Effects.sum_param(Effects.active_effects(p_run), "spins_add", "n")))

static func spins_left(p_run: RunState) -> int:
	return 0 if p_run.round == null else maxi(0, spins_total(p_run) - p_run.round.spins_used)

static func holds_left(p_run: RunState) -> int:
	if p_run.round == null:
		return 0
	var total := int(ContentDB.db().rules["base_holds"]) + int(Effects.sum_param(Effects.active_effects(p_run), "holds_add", "n"))
	total += Dominion.rank(p_run.unlocked, "dom_capacity")
	return maxi(0, total - p_run.round.holds_used)

static func nudges_left(p_run: RunState) -> int:
	if p_run.round == null:
		return 0
	var total := int(ContentDB.db().rules["base_nudges"]) + int(Effects.sum_param(Effects.active_effects(p_run), "nudges_add", "n"))
	total += Dominion.rank(p_run.unlocked, "dom_capacity")
	return maxi(0, total - p_run.round.nudges_used)

## Chance to win a wager. Every wager lost this round costs
## `rules.wager_loss_penalty` points (5), down to 0%: the Fates tire of you.
static func wager_odds(p_run: RunState) -> int:
	var o := clampi(int(ContentDB.db().rules["base_wager_odds"]) + int(Effects.sum_param(Effects.active_effects(p_run), "wager_odds", "pct")), 5, 90)
	if p_run.round != null:
		o -= int(ContentDB.db().rules.get("wager_loss_penalty", 5)) * int(p_run.round.stats.get("wagers_lost", 0))
	return maxi(0, o)

static func wager_multiplier(p_run: RunState) -> int:
	return maxi(2, int(Effects.max_param(Effects.active_effects(p_run), "wager_x", "x")))

static func can_spin(p_run: RunState) -> bool:
	var r := p_run.round
	return r != null and not r.finished and (not r.pending.is_empty() or spins_left(p_run) > 0)

# ----------------------------------------------------------------- spin ---

func _ensure_stops() -> void:
	while rs.stops.size() < rs.wheels.size():
		rs.stops.append(0)
	if rs.stops.size() > rs.wheels.size():
		rs.stops.resize(rs.wheels.size())

func _tile_weight(wi: int, tile: Dictionary) -> float:
	var ty := String(tile["type"])
	var w := float(db.tile(ty).get("weight", 1.0))
	for e: Dictionary in effects:
		if e["kind"] == "weight_mult" and String(e["params"]["type"]) == ty and Effects.applies_to_wheel(e, wi):
			w *= float(e["params"]["mult"])
	return maxf(w, 0.0001)

## Samples new stops; held wheels keep theirs. The tile in the middle visible
## row anchors the weighting.
func _sample(held: Array) -> Array:
	var out := rs.stops.duplicate()
	var anchor := rows(run, effects) / 2
	for c in rs.wheels.size():
		if held.has(c):
			continue
		var w: Array = rs.wheels[c]
		var weights: Array[float] = []
		var total := 0.0
		for s in w.size():
			var wt := _tile_weight(c, w[(s + anchor) % w.size()])
			weights.append(wt)
			total += wt
		var roll := rng.randf() * total
		var acc := 0.0
		var pick := w.size() - 1
		for s in w.size():
			acc += weights[s]
			if roll < acc:
				pick = s
				break
		out[c] = pick
	return out

func spin(held: Array) -> Dictionary:
	if rs == null or rs.finished:
		return {"ok": false, "error": "The round is over."}
	if not rs.pending.is_empty():
		return {"ok": false, "error": "Collect the current result first."}
	if spins_left(run) <= 0:
		return {"ok": false, "error": "No spins remain."}
	_ensure_stops()
	var hold: Array = []
	for h: Variant in held:
		var hi := int(h)
		if hi >= 0 and hi < rs.wheels.size() and not hold.has(hi):
			hold.append(hi)
	if hold.size() > holds_left(run):
		return {"ok": false, "error": "Not enough holds."}
	if hold.size() >= rs.wheels.size():
		return {"ok": false, "error": "At least one wheel must spin."}
	rs.spins_used += 1
	rs.holds_used += hold.size()
	rs.stats["holds"] = int(rs.stats["holds"]) + hold.size()
	var prev := rs.stops.duplicate()
	var events: Array = []
	var ctx := {"held": hold.size(), "nudged": false, "spin_no": rs.spins_used, "last": spins_left(run) == 0}
	var stops := _sample(hold)
	var scripted: Variant = RunFlow.script_take(run, "stops")
	if scripted != null:
		stops = (scripted as Array).duplicate()
	var ev := evaluate(stops, ctx)
	if scripted == null and Effects.has_kind(effects, "two_futures"):
		var alt := _sample(hold)
		var ev2 := evaluate(alt, ctx)
		if int(ev2["score"]) > int(ev["score"]):
			stops = alt
			ev = ev2
			events.append({"type": "effect", "text": "Two Futures: the better fate is chosen"})
		else:
			events.append({"type": "effect", "text": "Two Futures: the first fate was better"})
	if int(ev["wins"]) == 0 and scripted == null:
		var chance := Effects.max_param(effects, "reroll_dead", "chance")
		if chance > 0.0 and rng.randf() * 100.0 < chance:
			var again := _sample(hold)
			var ev3 := evaluate(again, ctx)
			events.append({"type": "reroll", "first": stops.duplicate(), "text": "Second Chance: the dead spin turns again"})
			if int(ev3["score"]) >= int(ev["score"]):
				stops = again
				ev = ev3
	rs.stops = stops
	rs.held = []
	rs.pending = {
		"stops": stops, "prev": prev, "held": hold, "ctx": ctx, "ev": ev, "score": int(ev["score"]),
		"wagers": 0, "wager_log": [], "nudges": 0, "events": events, "spin_no": rs.spins_used,
	}
	return {"ok": true, "pending": rs.pending}

## Nudges wheel `c` by one tile (dir -1 shows the tile above, +1 the tile below).
func nudge(c: int, dir: int) -> Dictionary:
	if rs == null or rs.pending.is_empty():
		return {"ok": false, "error": "Nothing to nudge."}
	if int(rs.pending["wagers"]) > 0:
		return {"ok": false, "error": "A wagered result cannot be nudged."}
	if nudges_left(run) <= 0:
		return {"ok": false, "error": "No nudges left."}
	if c < 0 or c >= rs.wheels.size() or absi(dir) != 1:
		return {"ok": false, "error": "Invalid nudge."}
	rs.nudges_used += 1
	rs.stats["nudges"] = int(rs.stats["nudges"]) + 1
	var stops: Array = (rs.pending["stops"] as Array).duplicate()
	stops[c] = posmod(int(stops[c]) + dir, (rs.wheels[c] as Array).size())
	var ctx: Dictionary = (rs.pending["ctx"] as Dictionary).duplicate()
	ctx["nudged"] = true
	var ev := evaluate(stops, ctx)
	rs.stops = stops
	rs.pending["stops"] = stops
	rs.pending["ctx"] = ctx
	rs.pending["ev"] = ev
	rs.pending["score"] = int(ev["score"])
	rs.pending["nudges"] = int(rs.pending["nudges"]) + 1
	return {"ok": true, "pending": rs.pending}

## Double or nothing with Hades on the pending score.
func wager() -> Dictionary:
	if rs == null or rs.pending.is_empty():
		return {"ok": false, "error": "Nothing to wager."}
	var score := int(rs.pending["score"])
	if score <= 0:
		return {"ok": false, "error": "Only a positive result can be wagered."}
	var odds := wager_odds(run)
	if odds <= 0:
		return {"ok": false, "error": "The Fates will take no more wagers this round."}
	var x := wager_multiplier(run)
	var won := rng.randi_range(1, 100) <= odds
	var forced: Variant = RunFlow.script_take(run, "wager")
	if forced != null:
		won = bool(forced)
	var saved_half := false
	if won:
		score *= x
		rs.stats["wagers_won"] = int(rs.stats["wagers_won"]) + 1
	else:
		rs.stats["wagers_lost"] = int(rs.stats["wagers_lost"]) + 1
		if Effects.has_kind(effects, "wager_safety") and not bool(rs.counters.get("hedge_used", false)):
			rs.counters["hedge_used"] = true
			score = score / 2
			saved_half = true
		else:
			score = 0
	rs.pending["score"] = score
	rs.pending["wagers"] = int(rs.pending["wagers"]) + 1
	(rs.pending["wager_log"] as Array).append({"won": won, "score": score})
	if won and not run.practice:
		run.charges["wagers_won_total"] = int(run.charges.get("wagers_won_total", 0)) + 1
	return {"ok": true, "won": won, "score": score, "odds": odds, "x": x, "hedged": saved_half}

## Banks the pending result.
func collect() -> Dictionary:
	if rs == null or rs.pending.is_empty():
		return {"ok": false, "error": "Nothing to collect."}
	var p := rs.pending
	var ev: Dictionary = p["ev"]
	var score := int(p["score"])
	var before := rs.souls
	rs.souls = maxi(0, rs.souls + score)
	if score > 0:
		run.score += score
	var points := int(ev["points"])
	run.grace += points
	run.grace_earned += points
	rs.stats["points"] = int(rs.stats["points"]) + points
	var wins := int(ev["wins"])
	if wins > 0:
		rs.counters["streak"] = int(rs.counters.get("streak", 0)) + 1
		rs.counters["dead"] = 0
	else:
		rs.counters["streak"] = 0
		rs.counters["dead"] = int(rs.counters.get("dead", 0)) + 1
		rs.stats["dead_spins"] = int(rs.stats["dead_spins"]) + 1
	rs.stats["best_spin"] = maxi(int(rs.stats["best_spin"]), score)
	rs.stats["lines"] = int(rs.stats["lines"]) + wins
	rs.stats["max_lines"] = maxi(int(rs.stats["max_lines"]), wins)
	rs.stats["longest"] = maxi(int(rs.stats["longest"]), int(ev["longest"]))
	rs.stats["claimed"] = int(rs.stats["claimed"]) + int(ev["claims"])
	run.best_spin = maxi(run.best_spin, score)
	var raw := 0.0
	var a_raw := 0.0
	for lw: Dictionary in ev["lines"]:
		if int(lw["claim"]) == 0:
			raw += float(lw["souls"])
			if String(lw["paid_as"]) == "asphodel":
				a_raw += float(lw["souls"])
	if score > 0 and raw > 0.0:
		rs.stats["asphodel_souls"] = int(rs.stats.get("asphodel_souls", 0)) + int(score * a_raw / maxf(1.0, float(ev["souls"])))
	for name: Variant in ev["triggered"]:
		rs.add_effect_stat(String(name), 1)
		run.effect_totals[name] = int(run.effect_totals.get(name, 0)) + 1
	var cards := 0
	# Boon cards are earned while the round is still being played: the spin
	# that clears the round pays in spare spins instead.
	if rs.target > 0 and rs.souls < rs.target:
		var crossed := mini(int(db.rules["card_steps"]) - 1, (mini(rs.souls, rs.target) * int(db.rules["card_steps"])) / rs.target)
		cards = maxi(0, crossed - rs.cards_given)
		rs.cards_given += cards
		run.pending_boons += cards
	_update_objective(ev, score)
	rs.pending = {}
	check_round_end(run)
	return {"ok": true, "score": score, "points": points, "cards": cards, "before": before, "souls": rs.souls,
		"finished": rs.finished, "outcome": rs.outcome}

static func check_round_end(p_run: RunState) -> void:
	var r := p_run.round
	if r == null or r.finished or not r.pending.is_empty():
		return
	if r.souls >= r.target:
		r.finished = true
		r.outcome = "victory"
	elif spins_left(p_run) <= 0:
		r.finished = true
		r.outcome = "defeat"

func _update_objective(ev: Dictionary, score: int) -> void:
	var o := rs.objective
	if o.is_empty() or o["status"] != "active":
		return
	var n := int(o["n"])
	match String(o["id"]):
		"big_spin":
			if score >= n:
				o["status"] = "done"
		"many_lines":
			if int(ev["wins"]) >= n:
				o["status"] = "done"
		"long_line":
			if int(ev["longest"]) >= n:
				o["status"] = "done"
		"brave_wager":
			if int(rs.stats["wagers_won"]) >= n:
				o["status"] = "done"

# ------------------------------------------------------------- scoring ---

func _sym_ok(p: Dictionary, sym: String) -> bool:
	var s := String(p.get("symbol", "any"))
	return s == "any" or s == sym

## Evaluates the grid at `stops`. ctx: {held, nudged, spin_no, last}.
## Returns {window, cats, lines, wins, longest, souls, claims, mult, xmult,
## score, points, breakdown: [[label, type, value]], triggered: [names]}.
func evaluate(stops: Array, ctx: Dictionary) -> Dictionary:
	var R := rows(run, effects)
	var cols := rs.wheels.size()
	var rules: Dictionary = db.rules
	var obol_wild := Effects.has_kind(effects, "obol_wild")
	var tart_mode := "claim"
	if Effects.has_kind(effects, "tartarus_as_elysium"):
		tart_mode = "elysium"
	elif Effects.has_kind(effects, "tartarus_pays"):
		tart_mode = "pays"
	var win := Grid.window(rs.wheels, stops, R)
	var cats: Array = []
	var visible := {}
	for c in cols:
		var col: Array = []
		for r in R:
			var ty := String((win[c] as Array)[r]["type"])
			visible[ty] = int(visible.get(ty, 0)) + 1
			col.append("wild" if ty == "obol" and obol_wild else ty)
		cats.append(col)
	var factor: Array = rules["length_factor"]
	var min_len := int(rules["min_line"])
	var short := {}
	for e: Dictionary in effects:
		if e["kind"] == "short_lines":
			short[String(e["params"].get("symbol", "any"))] = e["name"]
	var trig := {}
	var breakdown: Array = []
	var line_wins: Array = []
	var souls := 0.0
	var mult := 1.0
	var xmult := 1.0
	var claims := 0.0
	var points := 0
	var claim_pct := 100.0 + Effects.sum_param(effects, "claim_mult", "pct")
	var reduce := minf(100.0, Effects.sum_param(effects, "claim_reduce", "pct"))
	var longest := 0
	for L: Dictionary in Grid.lines(cols, R, patterns(run, effects)):
		var cells: Array = L["cells"]
		var lc: Array = []
		for cell: Vector2i in cells:
			lc.append((cats[cell.x] as Array)[cell.y])
		var rd := Grid.read_line(lc)
		var sym := String(rd["symbol"])
		var n := int(rd["length"])
		if sym == "":
			continue
		var need := min_len
		var short_name := ""
		if short.has(sym) or short.has("any"):
			need = mini(need, 2)
			short_name = String(short.get(sym, short.get("any", "")))
		if n < need:
			continue
		if n < min_len and short_name != "":
			trig[short_name] = true
		var f := float(factor[mini(n, factor.size() - 1)])
		var entry := {"line": L["id"], "name": L["name"], "cells": cells.slice(0, n), "symbol": sym, "length": n,
			"souls": 0, "claim": 0, "mult": 0.0, "paid_as": sym}
		var pay_sym := sym
		if sym == "tartarus":
			if tart_mode == "claim":
				var cl := float(db.tile("tartarus").get("claim", 6)) * f * claim_pct / 100.0 * (100.0 - reduce) / 100.0
				entry["claim"] = int(round(cl))
				claims += float(entry["claim"])
				if reduce > 0.0:
					for e: Dictionary in effects:
						if e["kind"] == "claim_reduce":
							trig[e["name"]] = true
				breakdown.append(["Tartarus x%d - %s" % [n, L["name"]], "claim", -int(entry["claim"])])
				line_wins.append(entry)
				continue
			elif tart_mode == "elysium":
				pay_sym = "elysium"
				entry["paid_as"] = "elysium"
				for e: Dictionary in Effects.of_kind(effects, "tartarus_as_elysium"):
					trig[e["name"]] = true
			else:
				for e: Dictionary in Effects.of_kind(effects, "tartarus_pays"):
					trig[e["name"]] = true
		longest = maxi(longest, n)
		var tdef := db.tile(pay_sym)
		var base := float(tdef.get("redeemed_souls", 8)) if sym == "tartarus" and tart_mode == "pays" else float(tdef.get("line_souls", 0))
		for e: Dictionary in effects:
			if e["kind"] == "symbol_pay" and String(e["params"]["symbol"]) == pay_sym:
				base *= float(e["params"]["pct"]) / 100.0
				trig[e["name"]] = true
		var s := base * f
		var m := 0.0
		for e: Dictionary in effects:
			var p: Dictionary = e["params"]
			match String(e["kind"]):
				"line_bonus":
					if _sym_ok(p, pay_sym):
						s += float(p["souls"])
						trig[e["name"]] = true
				"cell_souls":
					s += float(p["souls"]) * n
					trig[e["name"]] = true
				"line_mult":
					if _sym_ok(p, pay_sym):
						m += float(p["mult"])
						trig[e["name"]] = true
				"length_bonus":
					if n >= int(p["min"]):
						m += float(p["mult"])
						trig[e["name"]] = true
		var times := 1
		for e: Dictionary in effects:
			if e["kind"] == "retrigger" and n >= int(e["params"]["min_len"]):
				times = 2
				trig[e["name"]] = true
		entry["souls"] = int(round(s * times))
		entry["mult"] = m * times
		souls += float(entry["souls"])
		mult += float(entry["mult"])
		var lp := int(tdef.get("line_points", 0))
		if pay_sym == "obol":
			lp = int(round(lp * f))
		for e: Dictionary in effects:
			if e["kind"] == "line_points":
				lp += int(e["params"]["points"])
				trig[e["name"]] = true
		points += lp
		var label := "%s x%d - %s%s" % [String(db.tile(sym).get("name", sym)), n, L["name"], "  (twice)" if times > 1 else ""]
		breakdown.append([label, "souls", int(entry["souls"])])
		if float(entry["mult"]) > 0.0:
			breakdown.append(["  line bonuses", "mult", float(entry["mult"])])
		line_wins.append(entry)
	var wins := 0
	for lw: Dictionary in line_wins:
		if int(lw["claim"]) == 0:
			wins += 1
	if wins > 1:
		var chorus := float(rules["chorus_mult"]) * (wins - 1)
		mult += chorus
		breakdown.append(["Chorus of %d lines" % wins, "mult", chorus])
	# Scatter: visible tiles anywhere in the window.
	var glim := float(db.tile("elysium").get("glimmer", 0)) * int(visible.get("elysium", 0))
	for e: Dictionary in effects:
		if e["kind"] == "glimmer":
			var gs := float(e["params"]["souls"]) * int(visible.get(String(e["params"]["symbol"]), 0))
			if gs > 0.0:
				glim += gs
				trig[e["name"]] = true
	if glim > 0.0:
		souls += glim
		breakdown.append(["Glimmers", "souls", int(round(glim))])
	var keys := float(db.tile("key").get("visible_mult", 0)) * int(visible.get("key", 0))
	if keys > 0.0:
		mult += keys
		breakdown.append(["Gate Keys x%d" % int(visible.get("key", 0)), "mult", keys])
	points += int(db.tile("obol").get("visible_points", 0)) * int(visible.get("obol", 0))
	for e: Dictionary in effects:
		var p: Dictionary = e["params"]
		var add := 0.0
		match String(e["kind"]):
			"mult_per_visible":
				add = float(p["mult"]) * int(visible.get(String(p["symbol"]), 0))
			"obol_points":
				var op := int(p["points"]) * int(visible.get("obol", 0))
				if op > 0:
					points += op
					trig[e["name"]] = true
			"flat_mult":
				add = float(p["mult"])
			"row_mult":
				add = float(p["mult"]) * R
			"held_mult":
				add = float(p["mult"]) * int(ctx.get("held", 0))
			"nudge_mult":
				add = float(p["mult"]) if bool(ctx.get("nudged", false)) else 0.0
			"streak_mult":
				add = float(p["mult"]) * int(rs.counters.get("streak", 0)) if wins > 0 else 0.0
			"comeback":
				add = float(p["mult"]) * int(rs.counters.get("dead", 0)) if wins > 0 else 0.0
		if add > 0.0:
			mult += add
			trig[e["name"]] = true
			breakdown.append([String(e["name"]), "mult", add])
	# Combos: grid shapes that pay on top of the lines, scaled by level.
	var combo_hits: Array = []
	var owned := combos(run, effects)
	for cid: String in db.combo_order:
		if not owned.has(cid):
			continue
		var cdef: Dictionary = db.combos[cid]
		if R < int(cdef.get("min_rows", 1)):
			continue
		var hit := Grid.find_combo(String(cdef["check"]), cats, R, line_wins, "tartarus" if tart_mode == "claim" else "")
		if hit.is_empty():
			continue
		var lvl := int(owned[cid])
		var cs := float(cdef.get("souls", 0)) * lvl
		var cm := float(cdef.get("mult", 0)) * lvl
		var cx := 1.0 + (float(cdef.get("x", 1.0)) - 1.0) * lvl
		souls += cs
		mult += cm
		xmult *= cx
		trig["Combo: %s" % cdef["name"]] = true
		var label := "%s%s" % [cdef["name"], " Lv %d" % lvl if lvl > 1 else ""]
		combo_hits.append({"id": cid, "name": label, "cells": hit["cells"], "souls": int(cs), "mult": cm, "x": cx})
		if cs > 0.0:
			breakdown.append([label, "souls", int(cs)])
		if cm > 0.0:
			breakdown.append([label, "mult", cm])
		if cx != 1.0:
			breakdown.append([label, "x", cx])
	for e: Dictionary in effects:
		var p: Dictionary = e["params"]
		var x := 1.0
		match String(e["kind"]):
			"xmult_lines":
				if wins >= int(p["min_lines"]):
					x = float(p["x"])
			"xmult_symbol":
				for lw: Dictionary in line_wins:
					if int(lw["claim"]) == 0 and String(lw["paid_as"]) == String(p["symbol"]) and int(lw["length"]) >= int(p["min_len"]):
						x = float(p["x"])
						break
			"xmult_flat":
				x = float(p["x"])
			"spin_xmult":
				if (String(p["which"]) == "first" and int(ctx.get("spin_no", 0)) == 1) or (String(p["which"]) == "last" and bool(ctx.get("last", false))):
					x = float(p["x"])
		if x != 1.0:
			xmult *= x
			trig[e["name"]] = true
			breakdown.append([String(e["name"]), "x", x])
	if claims > 0.0:
		for e: Dictionary in effects:
			if e["kind"] == "claim_points":
				var cp := int(claims / maxf(1.0, float(e["params"]["per"])))
				if cp > 0:
					points += cp
					trig[e["name"]] = true
	var net := souls - claims
	var score := int(floor(net * mult * xmult + 0.0001)) if net >= 0.0 else int(round(net))
	var types: Array = []
	for c in cols:
		var col2: Array = []
		for r in R:
			col2.append(String((win[c] as Array)[r]["type"]))
		types.append(col2)
	return {
		"window": types, "cats": cats, "rows": R, "lines": line_wins, "combos": combo_hits, "wins": wins, "longest": longest,
		"souls": int(round(souls)), "claims": int(round(claims)), "mult": mult, "xmult": xmult, "score": score,
		"points": points, "breakdown": breakdown, "triggered": trig.keys(),
	}

## Monte Carlo estimate of the next spin (no holds): hit rate and mean score.
static func estimate(p_run: RunState, samples: int = 200) -> Dictionary:
	if p_run.round == null:
		return {"hit": 0.0, "mean": 0.0}
	var sr := SpinResolver.new(p_run)
	sr._ensure_stops()
	var rng_backup := RandomNumberGenerator.new()
	rng_backup.seed = 12345
	sr.rng = rng_backup
	var hits := 0
	var total := 0.0
	var ctx := {"held": 0, "nudged": false, "spin_no": p_run.round.spins_used + 1, "last": false}
	for i in samples:
		var ev := sr.evaluate(sr._sample([]), ctx)
		if int(ev["wins"]) > 0:
			hits += 1
		total += int(ev["score"])
	return {"hit": float(hits) / samples, "mean": total / samples}
