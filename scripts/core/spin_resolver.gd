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
	var effs := Effects.active_effects(p_run)
	if Effects.has_kind(effs, "no_wager"):
		return 0
	var o := clampi(int(ContentDB.db().rules["base_wager_odds"]) + int(Effects.sum_param(effs, "wager_odds", "pct")), 5, 90)
	# Cursed Coins in the pending result weigh against you (unless warded).
	if p_run.round != null and not p_run.round.pending.is_empty() and not Effects.has_kind(effs, "curse_ward"):
		o -= int(ContentDB.db().rules.get("cursed_coin_odds", 10)) * int((p_run.round.pending["ev"] as Dictionary).get("cursed", 0))
	if p_run.round != null:
		# Each lost wager costs odds; a won wager made below 50% gives some
		# back (never more than the losses took: wager_restore counter).
		var lost := int(ContentDB.db().rules.get("wager_loss_penalty", 5)) * int(p_run.round.stats.get("wagers_lost", 0))
		o -= lost - mini(lost, int(p_run.round.counters.get("wager_restore", 0)))
	return maxi(0, o)

static func wager_multiplier(p_run: RunState) -> int:
	var x := maxi(2, int(Effects.max_param(Effects.active_effects(p_run), "wager_x", "x")))
	if p_run.round != null and not p_run.round.pending.is_empty():
		x += int((p_run.round.pending["ev"] as Dictionary).get("cursed", 0))
	return x

## Wheels whose visible window (at `stops`) shows a tile matching `pred`.
static func wheels_showing(p_run: RunState, stops: Array, pred: Callable) -> Array:
	var r := p_run.round
	var out: Array = []
	if r == null or stops.size() < r.wheels.size():
		return out
	var win := Grid.window(r.wheels, stops, rows(p_run))
	for c in win.size():
		for t: Dictionary in win[c]:
			if pred.call(t):
				out.append(c)
				break
	return out

## Wheels bound by Chains of Tartarus right now (cannot hold or nudge).
static func chained_wheels(p_run: RunState) -> Array:
	if p_run.round == null:
		return []
	var stops: Array = p_run.round.pending.get("stops", p_run.round.stops) if not p_run.round.pending.is_empty() else p_run.round.stops
	return wheels_showing(p_run, stops, func(t: Dictionary) -> bool: return String(t["type"]) == "chains")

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
	@warning_ignore("integer_division")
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

## Holds (and sealed tiles) keep a wheel from the previous spin, so nothing
## can be held before the round's first pull.
static func can_hold_yet(p_run: RunState) -> bool:
	return p_run.round != null and int(p_run.round.counters.get("pulls", 0)) > 0

func spin(held: Array) -> Dictionary:
	if rs == null or rs.finished:
		return {"ok": false, "error": "The round is over."}
	if not rs.pending.is_empty():
		return {"ok": false, "error": "Collect the current result first."}
	if spins_left(run) <= 0:
		return {"ok": false, "error": "No spins remain."}
	_ensure_stops()
	if not held.is_empty() and not can_hold_yet(run):
		return {"ok": false, "error": "Spin first: a hold keeps a wheel from your last spin."}
	var hold: Array = []
	for h: Variant in held:
		var hi := int(h)
		if hi >= 0 and hi < rs.wheels.size() and not hold.has(hi):
			hold.append(hi)
	for hc: int in hold:
		if chained_wheels(run).has(hc):
			return {"ok": false, "error": "That wheel is bound in chains."}
	if hold.size() > holds_left(run):
		return {"ok": false, "error": "Not enough holds."}
	# Sealed tiles keep their wheel in place for free (once per round each).
	var free_holds: Array = []
	var used: Array = rs.counters.get("sealed_used", [])
	if rs.stops.size() >= rs.wheels.size() and can_hold_yet(run):
		var win0 := Grid.window(rs.wheels, rs.stops, rows(run, effects))
		for c0 in win0.size():
			if hold.has(c0):
				continue
			for t0: Dictionary in win0[c0]:
				if String(t0.get("ench", "")) == "sealed" and not used.has(int(t0["uid"])):
					free_holds.append(c0)
					used.append(int(t0["uid"]))
					break
	rs.counters["sealed_used"] = used
	if hold.size() >= rs.wheels.size():
		return {"ok": false, "error": "At least one wheel must spin."}
	rs.spins_used += 1
	rs.holds_used += hold.size()
	rs.stats["holds"] = int(rs.stats["holds"]) + hold.size()
	for fh: int in free_holds:
		if hold.size() < rs.wheels.size() - 1:
			hold.append(fh)
	var prev := rs.stops.duplicate()
	var events: Array = []
	rs.counters["pulls"] = int(rs.counters.get("pulls", 0)) + 1
	# Handle actions on this pull (effects were gathered for it).
	for e: Dictionary in Effects.of_kind(effects, "pull_points"):
		var pts := int(e["params"].get("points", 1))
		run.grace += pts
		run.grace_earned += pts
		events.append({"type": "effect", "text": "%s: +%d Soul Point%s" % [e["name"], pts, "" if pts == 1 else "s"]})
	if Effects.has_kind(effects, "pull_refund"):
		rs.spins_used -= 1
		events.append({"type": "effect", "free": true, "text": "%s: this spin is free" % Effects.of_kind(effects, "pull_refund")[0]["name"]})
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
	if ((rs.pending["ev"] as Dictionary).get("chained", []) as Array).has(c):
		return {"ok": false, "error": "That wheel is bound in chains."}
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
	var cursed_wheel := -1
	var restored := 0
	if won:
		score *= x
		rs.stats["wagers_won"] = int(rs.stats["wagers_won"]) + 1
		# A bold win (odds under 50%) restores some of the odds lost this round.
		var lost := int(db.rules.get("wager_loss_penalty", 5)) * int(rs.stats.get("wagers_lost", 0))
		var have := int(rs.counters.get("wager_restore", 0))
		if odds < int(db.rules.get("wager_restore_below", 50)) and have < lost:
			restored = mini(int(db.rules.get("wager_win_restore", 5)), lost - have)
			rs.counters["wager_restore"] = have + restored
	else:
		rs.stats["wagers_lost"] = int(rs.stats["wagers_lost"]) + 1
		if Effects.has_kind(effects, "wager_safety") and not bool(rs.counters.get("hedge_used", false)):
			rs.counters["hedge_used"] = true
			@warning_ignore("integer_division")
			score = score / 2
			saved_half = true
		else:
			score = 0
		# The Fates may leave a Cursed Coin behind on a wheel (this round).
		if forced == null and rng.randf() < float(db.rules.get("wager_curse_chance", 0.25)):
			var wi := rng.randi_range(0, rs.wheels.size() - 1)
			var coin := WheelOps.make_tile(run.new_uid(), "cursed_coin")
			coin["temp"] = true
			(rs.wheels[wi] as Array).insert(rng.randi_range(0, (rs.wheels[wi] as Array).size()), coin)
			cursed_wheel = wi
	rs.pending["score"] = score
	rs.pending["wagers"] = int(rs.pending["wagers"]) + 1
	(rs.pending["wager_log"] as Array).append({"won": won, "score": score})
	if won and not run.practice:
		run.charges["wagers_won_total"] = int(run.charges.get("wagers_won_total", 0)) + 1
	return {"ok": true, "won": won, "score": score, "odds": odds, "x": x, "hedged": saved_half, "cursed_wheel": cursed_wheel, "restored": restored}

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
		@warning_ignore("integer_division")
		var crossed := mini(int(db.rules["card_steps"]) - 1, (mini(rs.souls, rs.target) * int(db.rules["card_steps"])) / rs.target)
		cards = maxi(0, crossed - rs.cards_given)
		rs.cards_given += cards
		run.pending_boons += cards
	_update_objective(ev, score)
	var tile_fx := _apply_tile_effects(p)
	rs.pending = {}
	check_round_end(run)
	return {"ok": true, "score": score, "points": points, "cards": cards, "before": before, "souls": rs.souls,
		"finished": rs.finished, "outcome": rs.outcome, "tiles": tile_fx}

## After a result is banked, the tiles it showed act on the wheels:
## bomb fuses burn (exploded bombs re-arm), Plague infects a neighbour (this
## round), Cracked tiles wear and shatter (for good), the Golden Bough grows
## (for good) and the Hourglass gives the spin back (once per round).
## Permanent changes are mirrored onto the run's wheels by uid.
func _apply_tile_effects(p: Dictionary) -> Dictionary:
	var ev: Dictionary = p["ev"]
	var out := {"exploded": ev.get("exploded", []), "infected": [], "shattered": [], "hourglass": false}
	var stops: Array = p["stops"]
	var win := Grid.window(rs.wheels, stops, int(ev.get("rows", rows(run, effects))))
	var exploded: Array = ev.get("exploded", [])
	for col: Array in win:
		for t: Dictionary in col:
			if String(t["type"]) == "bomb":
				t["fuse"] = int(db.rules.get("bomb_fuse", 3)) if exploded.has(int(t["uid"])) else maxi(1, int(t.get("fuse", 3)) - 1)
	for pl: Array in ev.get("plagues", []):
		var wheel: Array = rs.wheels[int(pl[0])]
		var at := -1
		for i in wheel.size():
			if int(wheel[i]["uid"]) == int(pl[1]):
				at = i
				break
		if at < 0:
			continue
		var cands: Array = []
		for d in [-1, 1]:
			var j := posmod(at + d, wheel.size())
			var ty := String(wheel[j]["type"])
			if ty != "plague" and ty != "wild" and not db.is_special(ty):
				cands.append(j)
		if not cands.is_empty():
			var j2: int = cands[rng.randi_range(0, cands.size() - 1)]
			wheel[j2]["type"] = "plague"
			wheel[j2]["temp"] = true
			(out["infected"] as Array).append(int(wheel[j2]["uid"]))
	var limit := int(db.rules.get("crack_limit", 3))
	var cracks_seen := {}
	for uid: int in ev.get("cracked", []):
		if cracks_seen.has(uid):
			continue
		cracks_seen[uid] = true
		for k in 2:
			var wheels: Array = rs.wheels if k == 0 else run.wheels
			var at2 := WheelOps.find_uid(wheels, uid)
			if at2.is_empty():
				continue
			var t2: Dictionary = (wheels[at2[0]] as Array)[at2[1]]
			t2["cracks"] = int(t2.get("cracks", 0)) + 1
			if int(t2["cracks"]) >= limit:
				t2["type"] = "void"
				t2.erase("ench")
				t2.erase("cracks")
				if k == 0:
					(out["shattered"] as Array).append(uid)
	var grow_max := int(db.rules.get("bough_max", 4))
	for uid2: int in ev.get("boughs", []):
		for k2 in 2:
			var wheels2: Array = rs.wheels if k2 == 0 else run.wheels
			var at3 := WheelOps.find_uid(wheels2, uid2)
			if not at3.is_empty():
				var t3: Dictionary = (wheels2[at3[0]] as Array)[at3[1]]
				t3["bonus"] = mini(grow_max, int(t3.get("bonus", 0)) + 1)
	if bool(ev.get("hourglass", false)) and not bool(rs.counters.get("hourglass_used", false)) and rs.spins_used > 0:
		rs.spins_used -= 1
		rs.counters["hourglass_used"] = true
		out["hourglass"] = true
	return out

## Overtime: reaching the target with spins to spare does not end the round.
## The victory is locked in, and the player may keep judging (boons still
## live) for an Overkill bonus, or close the judgment (RunFlow.close_round).
static func overtime_allowed(p_run: RunState) -> bool:
	return bool(ContentDB.db().rules.get("overtime", true)) and not p_run.is_tutorial()

static func check_round_end(p_run: RunState) -> void:
	var r := p_run.round
	if r == null or r.finished or not r.pending.is_empty():
		return
	var won := r.souls >= r.target or bool(r.counters.get("overtime", false))
	if won and spins_left(p_run) > 0 and overtime_allowed(p_run) and not bool(r.counters.get("closed", false)):
		r.counters["overtime"] = true
		return
	if won:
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
	var plague_asp := Effects.has_kind(effects, "plague_asphodel")
	var cats: Array = []
	var visible := {}
	for c in cols:
		var col: Array = []
		for r in R:
			var ty := String((win[c] as Array)[r]["type"])
			visible[ty] = int(visible.get(ty, 0)) + 1
			var cat := db.tile_cat(ty)
			if ty == "obol" and obol_wild:
				cat = "wild"
			elif ty == "plague" and plague_asp:
				cat = "asphodel"
			elif cat == "mirror":
				# Mirror of Lethe reflects the (already resolved) tile to its left.
				cat = String((cats[c - 1] as Array)[r]) if c > 0 else "void"
			col.append(cat)
		cats.append(col)
	# Soul Bombs whose fuse has burnt down explode this spin: the tiles around
	# them break, and the blast claims souls (or pays, with Demolition Rites).
	var exploded: Array = []
	var bomb_claim := 0.0
	var bomb_souls := 0.0
	for c in cols:
		for r in R:
			var bt: Dictionary = (win[c] as Array)[r]
			if String(bt["type"]) == "bomb" and int(bt.get("fuse", 3)) <= 1:
				exploded.append(int(bt["uid"]))
				for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var cc := c + d.x
					var rr := r + d.y
					if cc >= 0 and cc < cols and rr >= 0 and rr < R:
						(cats[cc] as Array)[rr] = "void"
				if Effects.has_kind(effects, "bomb_pays"):
					bomb_souls += float(rules.get("bomb_pay", 12))
				else:
					bomb_claim += float(rules.get("bomb_claim", 10))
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
	var cracked: Array = []
	for L: Dictionary in Grid.lines(cols, R, patterns(run, effects)):
		var cells: Array = L["cells"]
		var lc: Array = []
		for cell: Vector2i in cells:
			lc.append((cats[cell.x] as Array)[cell.y])
		# Every run on the line, anywhere along it; Wilds where a run breaks
		# are shared with the next run (Grid.read_runs).
		for rd: Dictionary in Grid.read_runs(lc):
			var sym := String(rd["symbol"])
			var n := int(rd["length"])
			var st := int(rd["start"])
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
			var entry := {"line": L["id"], "name": L["name"], "cells": cells.slice(st, st + n), "symbol": sym, "length": n,
				"souls": 0, "claim": 0, "mult": 0.0, "paid_as": sym}
			var pay_sym := sym
			var line_tiles: Array = []
			for cell2: Vector2i in cells.slice(st, st + n):
				line_tiles.append((win[cell2.x] as Array)[cell2.y])
			var fury_line := false
			for lt: Dictionary in line_tiles:
				if String(lt["type"]) == "fury":
					fury_line = true
			if sym == "tartarus":
				if tart_mode == "claim" and not fury_line:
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
			var base := float(tdef.get("redeemed_souls", 8)) if sym == "tartarus" and (tart_mode == "pays" or fury_line) else float(tdef.get("line_souls", 0))
			if fury_line and tart_mode == "claim":
				trig["Fury"] = true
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
			# Tiles on the line: Gilded adds souls, a Lantern or a Cracked tile
			# doubles the line (Cracked tiles wear out, see collect()).
			var dbl := 1.0
			for lt2: Dictionary in line_tiles:
				match String(lt2.get("ench", "")):
					"gilded":
						s += float(rules.get("gilded_souls", 5))
						trig["Gilded"] = true
					"cracked":
						dbl = 2.0
						cracked.append(int(lt2["uid"]))
						trig["Cracked"] = true
				if String(lt2["type"]) == "lantern":
					dbl = 2.0
					trig["Charon's Lantern"] = true
				elif String(lt2["type"]) == "obsidian":
					# Abyss tile: +1 Mult per 5 Abyss depths (at least +1).
					@warning_ignore("integer_division")
					m += maxf(1.0, float(Abyss.depth(run) / 5))
					trig["Obsidian Wild"] = true
			s *= dbl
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
	# Special and hazard tiles in view.
	var poms := int(visible.get("pomegranate", 0))
	if poms > 0:
		var pm := float(rules.get("pomegranate_mult", 0.5)) * poms * poms
		mult += pm
		breakdown.append(["Pomegranates x%d" % poms, "mult", pm])
	var haunted := 0
	var boughs: Array = []
	var plagues: Array = []
	var chained: Array = []
	for c in cols:
		for r in R:
			var vt: Dictionary = (win[c] as Array)[r]
			if String(vt.get("ench", "")) == "haunted":
				haunted += 1
			match String(vt["type"]):
				"bough":
					boughs.append(int(vt["uid"]))
					points += 1 + int(vt.get("bonus", 0))
					trig["Golden Bough"] = true
				"plague":
					plagues.append([c, int(vt["uid"])])
				"chains":
					if not chained.has(c):
						chained.append(c)
	if haunted > 0:
		var hm := float(rules.get("haunted_mult", 0.5)) * haunted
		mult += hm
		breakdown.append(["Haunted tiles x%d" % haunted, "mult", hm])
	if bomb_souls > 0.0:
		souls += bomb_souls
		breakdown.append(["Soul Bomb (Demolition Rites)", "souls", int(bomb_souls)])
	var hazards_seen := 0
	for hz: String in visible:
		if db.is_hazard(hz):
			hazards_seen += int(visible[hz])
	for e: Dictionary in effects:
		var hp: Dictionary = e["params"]
		var hadd := 0.0
		match String(e["kind"]):
			"chains_mult":
				hadd = float(hp["mult"]) * int(visible.get("chains", 0))
			"hazard_mult":
				hadd = float(hp["mult"]) * hazards_seen
		if hadd > 0.0:
			mult += hadd
			trig[e["name"]] = true
			breakdown.append([String(e["name"]), "mult", hadd])
	# Abyss tiles: Eyes feed on visible Tartarus, Void Crystals on Voids.
	var eyes := int(visible.get("abyss_eye", 0))
	if eyes > 0 and int(visible.get("tartarus", 0)) > 0:
		var em := 0.5 * eyes * int(visible.get("tartarus", 0))
		mult += em
		breakdown.append(["Eyes of the Abyss x%d" % eyes, "mult", em])
	var crystals := int(visible.get("void_crystal", 0))
	if crystals > 0:
		var cm2 := 1.0 * crystals * (int(visible.get("void", 0)) + crystals)
		mult += cm2
		breakdown.append(["Void Crystals x%d" % crystals, "mult", cm2])
	var shades := int(visible.get("shade", 0))
	if shades > 0:
		var sm := float(rules.get("shade_mult", 1.0)) * shades
		if Effects.has_kind(effects, "shade_mult"):
			mult += sm
			breakdown.append(["Weeping Shades (Lamentations)", "mult", sm])
		else:
			mult -= sm
			breakdown.append(["Weeping Shades x%d" % shades, "mult", -sm])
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
	if bomb_claim > 0.0:
		claims += bomb_claim
		breakdown.append(["Soul Bomb explodes", "claim", -int(bomb_claim)])
	# Heads of Cerberus devour the largest claims (lines or blasts).
	var heads := int(visible.get("cerberus", 0))
	if heads > 0 and claims > 0.0:
		var pile: Array = []
		for lw: Dictionary in line_wins:
			if int(lw["claim"]) > 0:
				pile.append(lw)
		pile.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["claim"]) > int(b["claim"]))
		var eaten := 0.0
		for k in mini(heads, pile.size()):
			eaten += float((pile[k] as Dictionary)["claim"])
			(pile[k] as Dictionary)["devoured"] = true
		if heads > pile.size() and bomb_claim > 0.0:
			eaten += bomb_claim
		eaten = minf(eaten, claims)
		if eaten > 0.0:
			claims -= eaten
			trig["Head of Cerberus"] = true
			breakdown.append(["Cerberus devours", "souls", int(eaten)])
	var ferries := int(visible.get("ferry", 0))
	if ferries > 0:
		var rescue := minf(claims, float(rules.get("ferry_rescue", 3)) * ferries)
		if rescue > 0.0:
			claims -= rescue
			souls += rescue
			breakdown.append(["Styx Ferry rescues", "souls", int(rescue)])
		else:
			points += ferries
		trig["Styx Ferry"] = true
	mult = maxf(1.0, mult)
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
		# Tileset-building state the collect step applies (see _apply_tile_effects).
		"exploded": exploded, "cracked": cracked, "boughs": boughs, "plagues": plagues, "chained": chained,
		"hourglass": int(visible.get("hourglass", 0)) > 0, "cursed": int(visible.get("cursed_coin", 0)),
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
