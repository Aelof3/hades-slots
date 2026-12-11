extends SceneTree
## Headless test suite. Run:
##   godot --headless --path . -s res://tests/test_runner.gd
## Exits with code 0 when every test passes.

const P := RunState.Phase

var _failures: Array[String] = []
var _checks := 0
var _current := ""

func _init() -> void:
	var tests: Array[String] = [
		"test_content_loads", "test_grid_lines", "test_read_line", "test_scoring_basic", "test_long_lines_and_chorus",
		"test_tartarus", "test_scatter_and_effects", "test_combos", "test_wager_restore", "test_abyss_rewards", "test_dive_into_the_abyss", "test_wild_shared_by_two_lines", "test_stacked_descriptions", "test_hold_and_nudge", "test_wager", "test_collect_cards_and_round_end",
		"test_deterministic_seeds", "test_save_load_consistency", "test_boon_expiration", "test_shop_structure_and_purchase",
		"test_structure_limits", "test_forge_size", "test_every_upgrade_applies", "test_condition_plans_compatible",
		"test_chronicle_data_escalates", "test_story_chapter_flow", "test_story_progress_and_save",
		"test_resonance_tiers_and_duets", "test_tutorial_script", "test_capstones_scale", "test_dominion_ranks", "test_underworld_reset", "test_special_tiles", "test_hazards", "test_loadout_limits", "test_overtime_and_abyss", "test_backdrops", "test_tileset_building", "test_machines_and_handles", "test_new_achievements",
	]
	for t in tests:
		_current = t
		call(t)
	print("")
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d tests, %d checks)" % [tests.size(), _checks])
		quit(0)
	else:
		for f in _failures:
			print("FAIL: ", f)
		print("%d FAILURE(S) out of %d checks" % [_failures.size(), _checks])
		quit(1)

func check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append("%s: %s" % [_current, msg])

# ------------------------------------------------------------- helpers ---

func make_run(seed_value: int = 1234, unlocked: Array[String] = []) -> RunState:
	var run := RunFlow.new_run(seed_value, "judgment", "mortal", "none", unlocked)
	run.machine = "bare"   # no machine effects: exact-score tests stay about the rule under test
	RunFlow.begin_play(run)
	return run

## Replaces the round's wheels: each entry is a type (6 identical tiles) or an array of types.
func set_round_wheels(run: RunState, types: Array) -> void:
	var wheels: Array = []
	for ty: Variant in types:
		var w: Array = []
		if ty is Array:
			for t: Variant in ty:
				w.append(WheelOps.make_tile(run.new_uid(), String(t)))
		else:
			for i in 6:
				w.append(WheelOps.make_tile(run.new_uid(), String(ty)))
		wheels.append(w)
	run.round.wheels = wheels
	run.round.stops = []
	for i in wheels.size():
		run.round.stops.append(0)

func score_at(run: RunState, stops: Array, ctx: Dictionary = {}) -> Dictionary:
	var c := {"held": 0, "nudged": false, "spin_no": 1, "last": false}
	c.merge(ctx, true)
	return SpinResolver.new(run).evaluate(stops, c)

func zeros(n: int) -> Array:
	var a: Array = []
	for i in n:
		a.append(0)
	return a

func auto_boons(run: RunState) -> void:
	while run.pending_boons > 0 and not run.round.finished:
		run.phase = P.BOON_SELECTION
		RunFlow.make_boon_offer(run)
		if run.boon_offer.is_empty():
			run.pending_boons = 0
			break
		var def := ContentDB.db().upgrade(String(run.boon_offer[0]))
		if RunFlow.choose_boon(run, 0, Effects.auto_targets(def, run.round.wheels, run.meta_rng)) != "":
			run.boon_offer = []
			run.pending_boons -= 1
	run.phase = P.READY

## Spin + collect (with boon auto-pick). Returns the collect result.
func spin_collect(run: RunState, held: Array = []) -> Dictionary:
	var s := SpinResolver.new(run).spin(held)
	if not bool(s.get("ok", false)):
		return s
	var c := SpinResolver.new(run).collect()
	auto_boons(run)
	return c

## Spin + collect without picking boons.
func sc(run: RunState) -> Dictionary:
	SpinResolver.new(run).spin([])
	return SpinResolver.new(run).collect()

func play_round_random(run: RunState, rng: RandomNumberGenerator) -> void:
	var guard := 0
	while not run.round.finished and guard < 200:
		guard += 1
		var held: Array = []
		if SpinResolver.holds_left(run) > 0 and rng.randf() < 0.3:
			held.append(rng.randi_range(0, run.round.wheels.size() - 1))
		var s := SpinResolver.new(run).spin(held)
		if not bool(s.get("ok", false)):
			break
		if SpinResolver.nudges_left(run) > 0 and rng.randf() < 0.3:
			SpinResolver.new(run).nudge(rng.randi_range(0, run.round.wheels.size() - 1), -1 if rng.randf() < 0.5 else 1)
		if int(run.round.pending["score"]) > 0 and rng.randf() < 0.2:
			SpinResolver.new(run).wager()
		SpinResolver.new(run).collect()
		RunFlow.close_round(run)   # tests take the win as soon as it is met
		auto_boons(run)

# --------------------------------------------------------------- tests ---

## Special tiles and enchantments change scoring as described.
func test_special_tiles() -> void:
	var run := make_run(77)
	# Plain Elysium x3 as the baseline.
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	var base := int(score_at(run, zeros(3))["souls"])
	# A Lantern stands in for Elysium and doubles the line (glimmers aside).
	set_round_wheels(run, ["elysium", "lantern", "elysium"])
	var lan := score_at(run, zeros(3))
	check(int(lan["wins"]) == 1 and String((lan["lines"] as Array)[0]["symbol"]) == "elysium", "lantern is wild")
	check(int((lan["lines"] as Array)[0]["souls"]) == 2 * int(db_tile_line("elysium")), "lantern doubles the line")
	# A Mirror copies the tile to its left.
	set_round_wheels(run, ["asphodel", "mirror", "asphodel"])
	check(int(score_at(run, zeros(3))["wins"]) == 1, "mirror reflects asphodel")
	set_round_wheels(run, ["mirror", "asphodel", "asphodel"])
	check(int(score_at(run, zeros(3))["wins"]) == 0, "mirror on the first wheel reflects nothing")
	# A Fury makes a Tartarus line pay instead of claim.
	set_round_wheels(run, ["tartarus", "fury", "tartarus"])
	var fy := score_at(run, zeros(3))
	check(int(fy["claims"]) == 0 and int(fy["souls"]) > 0, "fury line pays")
	set_round_wheels(run, ["tartarus", "tartarus", "tartarus"])
	var cl := int(score_at(run, zeros(3))["claims"])
	check(cl > 0, "plain tartarus claims")
	# Cerberus devours the claim; a Ferry rescues up to 3.
	set_round_wheels(run, [["tartarus"], ["tartarus"], ["tartarus"], ["cerberus"]])
	check(int(score_at(run, zeros(4))["claims"]) == 0, "cerberus devours the largest claim")
	set_round_wheels(run, [["tartarus"], ["tartarus"], ["tartarus"], ["ferry"]])
	var fe := score_at(run, zeros(4))
	check(int(fe["claims"]) == cl - 3 or int(fe["claims"]) == 0, "ferry rescues 3 claimed souls")
	# Pomegranates: 0.5 x n^2 Mult.
	set_round_wheels(run, ["pomegranate", "pomegranate", "void"])
	check(absf(float(score_at(run, zeros(3))["mult"]) - 3.0) < 0.01, "two pomegranates add +2 Mult")
	# Enchantments: Gilded +5 on a winning line, Haunted +0.5 Mult when seen.
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	run.round.wheels[1][0]["ench"] = "gilded"
	check(int(score_at(run, zeros(3))["souls"]) == base + 5, "gilded adds +5 souls")
	run.round.wheels[1][0]["ench"] = "haunted"
	check(absf(float(score_at(run, zeros(3))["mult"]) - 1.5) < 0.01, "haunted adds +0.5 Mult")
	# Cracked doubles the line and shatters after 3 wins (on the run's wheels too).
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	run.wheels = WheelOps.copy_wheels(run.round.wheels)
	run.round.wheels[1][0]["ench"] = "cracked"
	run.wheels[1][0]["ench"] = "cracked"
	var cuid := int(run.round.wheels[1][0]["uid"])
	for k in 3:
		run.round.pending = {}
		run.round.finished = false
		run.round.souls = 0
		run.round.target = 99999
		run.round.stops = zeros(3)
		var sr := SpinResolver.new(run)
		run.round.pending = {"stops": zeros(3), "ev": sr.evaluate(zeros(3), {}), "score": 0, "wagers": 0, "wager_log": []}
		run.round.pending["score"] = int(run.round.pending["ev"]["score"])
		sr.collect()
	var at := WheelOps.find_uid(run.wheels, cuid)
	check(String((run.wheels[at[0]] as Array)[at[1]]["type"]) == "void", "cracked tile shatters for good after 3 wins")

func db_tile_line(id: String) -> int:
	return int(ContentDB.db().tile(id).get("line_souls", 0)) * int((ContentDB.db().rules["length_factor"] as Array)[3])

## Hazards: bombs, plague, chains, shades, cursed coins, rot, curses.
func test_hazards() -> void:
	var run := make_run(78)
	# Soul Bomb: fuse burns each collect; at 1 it explodes, claims and breaks neighbours.
	set_round_wheels(run, ["elysium", "bomb", "elysium"])
	run.wheels = WheelOps.copy_wheels(run.round.wheels)
	var fuse := int(run.round.wheels[1][0]["fuse"])
	check(fuse == 3, "bombs start with a 3 fuse")
	run.round.target = 99999
	var exploded := false
	for k in 3:
		var sr := SpinResolver.new(run)
		var ev := sr.evaluate(zeros(3), {})
		if not (ev["exploded"] as Array).is_empty():
			exploded = true
			check(int(ev["claims"]) >= 10, "the blast claims souls")
		run.round.stops = zeros(3)
		run.round.pending = {"stops": zeros(3), "ev": ev, "score": int(ev["score"]), "wagers": 0, "wager_log": []}
		sr.collect()
	check(exploded, "the bomb explodes once its fuse burns down")
	check(int(run.round.wheels[1][0]["fuse"]) == 3, "an exploded bomb re-arms")
	# Demolition Rites turns the blast into souls.
	run.upgrades.append({"id": "demolition_rites", "targets": {}})
	run.round.wheels[1][0]["fuse"] = 1
	var ev2 := SpinResolver.new(run).evaluate(zeros(3), {})
	check(int(ev2["claims"]) == 0 and int(ev2["souls"]) >= 12, "demolition rites: explosions pay")
	run.upgrades.pop_back()
	# Plague spreads into a neighbour on its wheel when seen.
	set_round_wheels(run, [["elysium", "plague", "asphodel"], "elysium", "elysium"])
	run.round.stops = [1, 0, 0]
	var sr2 := SpinResolver.new(run)
	var ev3 := sr2.evaluate([1, 0, 0], {})
	run.round.pending = {"stops": [1, 0, 0], "ev": ev3, "score": int(ev3["score"]), "wagers": 0, "wager_log": []}
	sr2.collect()
	check(WheelOps.count_type(run.round.wheels[0], "plague") == 2, "plague infects a neighbour")
	# Chains: the wheel cannot be held while they show, nor nudged.
	run.round.finished = false
	set_round_wheels(run, ["chains", "elysium", "elysium"])
	run.round.counters["pulls"] = 1
	check(not SpinResolver.new(run).spin([0])["ok"], "a chained wheel cannot be held")
	# Weeping Shade steals Mult (never below 1); Lamentations flips it.
	set_round_wheels(run, [["elysium"], ["elysium"], ["elysium"], ["shade"], ["pomegranate"]])
	check(absf(float(SpinResolver.new(run).evaluate(zeros(5), {})["mult"]) - 1.0) < 0.01, "shade cancels the pomegranate's Mult")
	# Cursed Coin: wagers are 10% less likely while it shows.
	set_round_wheels(run, ["cursed_coin", "elysium", "elysium"])
	run.round.stats["wagers_lost"] = 0
	var evc := SpinResolver.new(run).evaluate(zeros(3), {})
	run.round.pending = {"stops": zeros(3), "ev": evc, "score": 10, "wagers": 0, "wager_log": []}
	check(SpinResolver.wager_odds(run) == int(ContentDB.db().rules["base_wager_odds"]) - 10, "cursed coin lowers wager odds")
	run.round.pending = {}
	# A cursed bargain adds its hazards to the run's wheels.
	var before := 0
	for w: Array in run.wheels:
		before += WheelOps.count_type(w, "bomb")
	RunFlow.apply_curse(run, ContentDB.db().upgrade("infernal_bargain"))
	var after := 0
	for w: Array in run.wheels:
		after += WheelOps.count_type(w, "bomb")
	check(after == before + 2, "infernal bargain wires 2 bombs into the wheels")

## Load-out limits: wheel capacity, per-type cap, special type slots.
func test_loadout_limits() -> void:
	var run := make_run(79)
	var lim := WheelOps.limits()
	var wheels: Array = [[], []]
	for i in int(lim["type_cap"]):
		wheels[0].append(WheelOps.make_tile(run.new_uid(), "elysium"))
	check(WheelOps.room_for(wheels, 0, "elysium", lim) == 0, "no more Elysium past the type cap")
	check(WheelOps.room_for(wheels, 0, "asphodel", lim) > 0, "other types still fit")
	for i in int(lim["capacity"]) - wheels[0].size():
		wheels[0].append(WheelOps.make_tile(run.new_uid(), "void"))
	check(WheelOps.room_for(wheels, 0, "asphodel", lim) == 0, "a full wheel takes nothing more")
	check(WheelOps.room_for(wheels, 0, "rot", lim) > 0, "hazards ignore the limits")
	var specials := ["lantern", "mirror", "pomegranate", "cerberus"]
	for k in int(lim["special_slots"]):
		wheels[1].append(WheelOps.make_tile(run.new_uid(), specials[k]))
	check(WheelOps.room_for(wheels, 1, specials[int(lim["special_slots"])], lim) == 0, "special load-out is full")
	check(WheelOps.room_for(wheels, 1, specials[0], lim) > 0, "more copies of a carried special still fit")
	# Edits respect the limits: Laurel Seeds cannot push a wheel past the cap.
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	for w: Array in run.round.wheels:
		while w.size() < int(lim["type_cap"]):
			w.append(WheelOps.make_tile(run.new_uid(), "elysium"))
	check(not Effects.has_valid_targets(ContentDB.db().upgrade("laurel_seeds"), run.round.wheels), "laurel seeds blocked at the Elysium cap")

func test_underworld_reset() -> void:
	# Two Iron Patience ranks (15 + 30), one option unlock, and an
	# achievement reward that must survive a reset.
	var db := ContentDB.db()
	var opt := ""
	for id in db.unlock_order:
		if not (db.unlocks[id] as Dictionary).has("ranks"):
			opt = id
			break
	var owned: Array = ["difficulty_fated", "dom_capacity", "dom_capacity", opt]
	var plan := Dominion.refund_plan(owned)
	var expect := 15 + 30 + int(db.unlocks[opt]["cost"])
	check(int(plan["refund"]) == expect, "refund is what each rank cost (%d vs %d)" % [int(plan["refund"]), expect])
	check((plan["keep"] as Array) == ["difficulty_fated"], "achievement unlocks are kept")

func test_content_loads() -> void:
	var db := ContentDB.db()
	check(db.tile_order.size() >= 7, "tiles loaded")
	check(db.upgrade_order.size() >= 60, "upgrades loaded (%d)" % db.upgrade_order.size())
	for id in db.upgrade_order:
		var u := db.upgrade(id)
		check(Effects.KNOWN_KINDS.has(String(u["kind"])), "%s kind known" % id)
		check(u["slot"] == "structure" or String(u.get("family", "")) != "", "%s has a family" % id)
		check(ResourceLoader.exists(db.icon_path(String(u["icon"]))), "%s icon exists" % id)
	for cid in db.condition_order:
		for e: Dictionary in db.conditions[cid]["effects"]:
			check(Effects.KNOWN_KINDS.has(String(e["kind"])), "%s effect kind known" % cid)
	check((db.rules["rounds"] as Array).size() == 10, "10 standard rounds")

func test_grid_lines() -> void:
	check(Grid.lines(3, 1, []).size() == 1, "1 row = 1 line")
	check(Grid.lines(5, 3, []).size() == 3, "3 rows = 3 lines")
	check(Grid.lines(5, 1, ["descent", "serpent"]).size() == 1, "patterns need rows")
	check(Grid.lines(5, 2, ["descent", "serpent"]).size() == 3, "serpent needs 2 rows, descent 3")
	check(Grid.lines(10, 5, Array(Grid.PATTERN_ORDER)).size() == 5 + Grid.PATTERN_ORDER.size(), "5 rows + every pattern")
	for p in Grid.PATTERN_ORDER:
		for rows in range(3, 6):
			for cols in range(3, 11):
				var seen_change := false
				var first := Grid.pattern_row(p, 0, cols, rows)
				for c in cols:
					var r := Grid.pattern_row(p, c, cols, rows)
					check(r >= 0 and r < rows, "%s row in range (%d cols, %d rows)" % [p, cols, rows])
					if r != first:
						seen_change = true
				check(seen_change, "%s is not flat (%d cols, %d rows)" % [p, cols, rows])
	var serp: Dictionary = Grid.lines(4, 2, ["serpent"])[2]
	check((serp["cells"] as Array) == [Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 0), Vector2i(3, 1)], "serpent zig-zags")

func test_read_line() -> void:
	check(Grid.read_line(["elysium", "elysium", "elysium"]) == {"symbol": "elysium", "length": 3}, "plain line")
	check(Grid.read_line(["wild", "asphodel", "asphodel", "elysium"]) == {"symbol": "asphodel", "length": 3}, "leading wild joins the first symbol")
	check(Grid.read_line(["elysium", "wild", "elysium", "elysium"])["length"] == 4, "wild in the middle")
	check(Grid.read_line(["wild", "wild", "wild"]) == {"symbol": "elysium", "length": 3}, "all wilds pay as Elysium")
	check(Grid.read_line(["elysium", "void", "elysium"])["length"] == 1, "void breaks a line")
	check(Grid.read_line(["void", "elysium", "elysium"])["symbol"] == "", "lines start at the left")
	check(Grid.read_line(["key", "elysium"])["symbol"] == "", "keys break lines")

func test_scoring_basic() -> void:
	var run := make_run(11)
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	var ev := score_at(run, zeros(3))
	check(int(ev["wins"]) == 1 and int(ev["souls"]) == 13 and is_equal_approx(float(ev["mult"]), 1.0), "E x3: 10 + 3 glimmers (got %s)" % [ev["souls"]])
	check(int(ev["score"]) == 13, "score 13 (got %d)" % int(ev["score"]))
	check(int(ev["points"]) == 1, "an Elysium line pays 1 Soul Point")
	set_round_wheels(run, ["asphodel", "asphodel", "elysium"])
	ev = score_at(run, zeros(3))
	check(int(ev["wins"]) == 0 and int(ev["score"]) == 1, "no line: only the glimmer (got %d)" % int(ev["score"]))
	set_round_wheels(run, ["obol", "obol", "obol"])
	ev = score_at(run, zeros(3))
	check(int(ev["points"]) == 3 + 3, "Obol line 3 points + 3 visible obols (got %d)" % int(ev["points"]))

func test_long_lines_and_chorus() -> void:
	var run := make_run(12)
	set_round_wheels(run, ["elysium", "elysium", "elysium", "elysium", "elysium"])
	var ev := score_at(run, zeros(5))
	var f5 := float(ContentDB.db().rules["length_factor"][5])
	check(int(ev["souls"]) == int(10 * f5) + 5 and int(ev["score"]) == int(10 * f5) + 5, "E x5 pays the 5-length factor (got %d)" % int(ev["score"]))
	# Two rows: two lines, Chorus adds Mult per extra line.
	run.round.boons.append({"id": "glimpse_beyond", "targets": {}})
	ev = score_at(run, zeros(5))
	var chorus := float(ContentDB.db().rules["chorus_mult"])
	check(int(ev["wins"]) == 2 and is_equal_approx(float(ev["mult"]), 1.0 + chorus), "two lines -> Chorus")
	check(int(ev["score"]) == int((20 * f5 + 10) * (1.0 + chorus)), "(2 lines + 10 glimmers) x Mult (got %d)" % int(ev["score"]))

func test_tartarus() -> void:
	var run := make_run(13)
	set_round_wheels(run, ["tartarus", "tartarus", "tartarus"])
	var ev := score_at(run, zeros(3))
	check(int(ev["claims"]) == 6 and int(ev["score"]) == -6 and int(ev["wins"]) == 0, "Tartarus x3 claims 6")
	run.upgrades.append({"id": "cerberus_watch", "targets": {}})
	check(int(score_at(run, zeros(3))["score"]) == -3, "Cerberus halves the claim")
	run.upgrades.append({"id": "infernal_pact", "targets": {}})
	ev = score_at(run, zeros(3))
	check(int(ev["claims"]) == 0 and int(ev["wins"]) == 1 and int(ev["score"]) == 8, "Infernal Pact: Tartarus pays 8 (got %d)" % int(ev["score"]))
	run.upgrades.append({"id": "crown_of_ash", "targets": {}})
	run.upgrades.append({"id": "golden_laurels", "targets": {}})
	ev = score_at(run, zeros(3))
	check(int(ev["score"]) == 16, "Crown of Ash pays as Elysium with Laurel bonuses: 10 + 6 (got %d)" % int(ev["score"]))
	# Claims never push progress below zero.
	var r2 := make_run(14)
	set_round_wheels(r2, ["tartarus", "tartarus", "tartarus"])
	r2.round.souls = 2
	var c := spin_collect(r2)
	check(int(c["score"]) == -6 and r2.round.souls == 0, "progress floors at zero")

func test_scatter_and_effects() -> void:
	var run := make_run(15)
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	run.upgrades.append({"id": "golden_laurels", "targets": {}})
	run.upgrades.append({"id": "choir_of_heroes", "targets": {}})
	var ev := score_at(run, zeros(3))
	# laurels 6 + Golden Hymn duet 10 + Laurel Hymn tier 8; Choir +1 Mult
	check(int(ev["souls"]) == 10 + 6 + 10 + 8 + 3 and is_equal_approx(float(ev["mult"]), 2.0), "laurels + choir + duet + tier (got %d)" % int(ev["souls"]))
	check((ev["triggered"] as Array).has("Golden Laurels"), "triggered effects listed")
	run.upgrades.append({"id": "harmony_of_spheres", "targets": {}})
	check(is_equal_approx(float(score_at(run, zeros(3))["xmult"]), 1.0), "Harmony needs 3 lines")
	run.upgrades.append({"id": "lachesis_measure", "targets": {}})
	ev = score_at(run, zeros(3), {"held": 2})
	check(is_equal_approx(float(ev["mult"]), 2.0 + 4.0), "held wheels add Mult")
	var r2 := make_run(16)
	set_round_wheels(r2, ["elysium", "elysium", "asphodel"])
	check(int(score_at(r2, zeros(3))["wins"]) == 0, "E E A: no line")
	r2.upgrades.append({"id": "short_path", "targets": {}})
	ev = score_at(r2, zeros(3))
	check(int(ev["wins"]) == 1 and int(ev["souls"]) == 5 + 2, "Short Path: an Elysium pair pays half (got %d)" % int(ev["souls"]))
	# Obols as wilds.
	var r3 := make_run(17)
	set_round_wheels(r3, ["elysium", "obol", "elysium"])
	check(int(score_at(r3, zeros(3))["wins"]) == 0, "obol breaks a line")
	r3.upgrades.append({"id": "charons_favour", "targets": {}})
	ev = score_at(r3, zeros(3))
	check(int(ev["wins"]) == 1 and int(ev["points"]) >= 1, "Charon's Favour: obol acts as wild and still pays")

func test_combos() -> void:
	var db := ContentDB.db()
	var run := make_run(18)
	# 3 rows: a pillar on wheel 1 (asphodel), the rest mixed.
	set_round_wheels(run, [["asphodel", "asphodel", "asphodel", "void"], ["elysium", "void", "obol", "void"], ["tartarus", "void", "obol", "void"]])
	run.upgrades.append({"id": "wider_window", "targets": {}})
	run.upgrades.append({"id": "wider_window", "targets": {}})
	var ev := score_at(run, zeros(3))
	check((ev["combos"] as Array).is_empty(), "combos need to be owned")
	run.upgrades.append({"id": "combo_pillar", "targets": {}})
	ev = score_at(run, zeros(3))
	check((ev["combos"] as Array).size() == 1 and int(ev["souls"]) == 15 + 1, "Pillar pays +15 souls (got %d)" % int(ev["souls"]))
	check(is_equal_approx(float(ev["mult"]), 2.0), "Pillar adds +1 Mult")
	run.upgrades.append({"id": "combo_pillar", "targets": {}})
	ev = score_at(run, zeros(3))
	check(int(ev["souls"]) == 30 + 1 and is_equal_approx(float(ev["mult"]), 3.0), "level 2 doubles the bonus")
	# Ancient combos need the Underworld unlock.
	check(not RunFlow.eligible_upgrade(run, db.upgrade("combo_cross"), run.wheels, false), "ancient combos locked")
	var r2 := make_run(19, ["combos_ancient", "patterns_forbidden"])
	r2.upgrades.append({"id": "wider_window", "targets": {}})
	r2.upgrades.append({"id": "wider_window", "targets": {}})
	check(RunFlow.eligible_upgrade(r2, db.upgrade("combo_cross"), r2.wheels, false), "ancient combos unlocked")
	check(RunFlow.eligible_upgrade(r2, db.upgrade("line_chalice"), r2.wheels, false), "forbidden paylines unlocked")
	check(not RunFlow.eligible_upgrade(run, db.upgrade("line_chalice"), run.wheels, false), "forbidden paylines locked by default")
	set_round_wheels(r2, ["elysium", "elysium", "elysium"])
	r2.upgrades.append({"id": "combo_unanimous", "targets": {}})
	r2.upgrades.append({"id": "combo_corners", "targets": {}})
	ev = score_at(r2, zeros(3))
	check(is_equal_approx(float(ev["xmult"]), 2.0 * 1.5), "Unanimous x2 and Four Gates x1.5 (got %s)" % ev["xmult"])
	# Tartarus shapes only count when Tartarus pays.
	var r3 := make_run(20)
	set_round_wheels(r3, ["tartarus", "elysium", "void"])
	r3.upgrades.append({"id": "wider_window", "targets": {}})
	r3.upgrades.append({"id": "wider_window", "targets": {}})
	r3.upgrades.append({"id": "combo_pillar", "targets": {}})
	check((score_at(r3, zeros(3))["combos"] as Array).size() == 1, "an Elysium pillar still counts beside a Tartarus one")
	set_round_wheels(r3, ["tartarus", "void", "void"])
	check((score_at(r3, zeros(3))["combos"] as Array).is_empty(), "a Tartarus pillar does not pay while Tartarus claims")

func test_wager_restore() -> void:
	var run := make_run(91)
	var rs := run.round
	var base := SpinResolver.wager_odds(run)
	rs.stats["wagers_lost"] = 1
	check(SpinResolver.wager_odds(run) == base - 5, "a lost wager costs 5%")
	# A won wager at 45% (under 50%) gives 5% back; never past the start.
	var won := false
	for attempt in 200:
		rs.pending = {"score": 10, "wagers": 0, "wager_log": [], "ev": {"cursed": 0}}
		var before := SpinResolver.wager_odds(run)
		var r := SpinResolver.new(run).wager()
		if bool(r["won"]):
			won = true
			check(before < 50 or int(r["restored"]) == 0, "only bold wins restore")
			break
		rs.stats["wagers_lost"] = 1 + 0 * attempt
	check(won, "a wager was won")
	if base - 5 < 50:
		check(SpinResolver.wager_odds(run) == base, "a bold win restores the 5% lost")
	rs.counters["wager_restore"] = 50
	check(SpinResolver.wager_odds(run) == base, "restores never raise odds past the round's start")

func test_abyss_rewards() -> void:
	var db := ContentDB.db()
	# Relics: never in the Forge or boons, offered every 5 depths, cursed.
	var run := RunFlow.new_dive_run(77, "judgment", [] as Array[String])
	check(not Abyss.relic_ids().is_empty(), "Abyss relics exist")
	for id: String in Abyss.relic_ids():
		check(not RunFlow.eligible_upgrade(run, db.upgrade(id), run.wheels, false) and not RunFlow.eligible_upgrade(run, db.upgrade(id), run.wheels, true), "%s stays out of the Forge and boons" % id)
		check(not Loadout.poolable(id), "%s is not in tileset pools" % id)
	Abyss.maybe_offer(run, 4)
	check(Abyss.offer(run).is_empty(), "no relic before depth 5")
	Abyss.maybe_offer(run, 5)
	check(Abyss.offer(run).size() == 3, "three relics at depth 5")
	var pick := String(Abyss.offer(run)[0])
	var tiles_before := 0
	for w: Array in run.wheels:
		tiles_before += w.size()
	check(Abyss.choose(run, 0) == "" and run.owns(pick) and Abyss.offer(run).is_empty(), "a relic is taken")
	var tiles_after := 0
	for w: Array in run.wheels:
		tiles_after += w.size()
	check(tiles_after > tiles_before, "its curse (or its tiles) lands on the wheels")
	# Abyss tiles: one joins this depth's wheels.
	var count := 0
	for w: Array in run.round.wheels:
		for t: Dictionary in w:
			if db.tile(String(t["type"])).get("abyss", false):
				count += 1
	check(count >= 1, "the Deep gifts an Abyss tile each depth")
	# Vows: fewer spins, no wagers, bigger targets, dearer Forge.
	var plain := RunFlow.new_dive_run(78, "judgment", [] as Array[String])
	var vowed := RunFlow.new_dive_run(78, "judgment", [] as Array[String], {}, [], "", ["vow_haste", "vow_silence", "vow_hunger", "vow_poverty"])
	check(SpinResolver.spins_left(vowed) == SpinResolver.spins_left(plain) - 2, "Vow of Haste: 2 fewer spins")
	check(SpinResolver.wager_odds(vowed) == 0, "Vow of Silence: no wagers")
	check(vowed.round.target > plain.round.target, "Vow of Hunger: bigger targets")
	check(RunFlow.price(vowed, "golden_laurels") > RunFlow.price(plain, "golden_laurels"), "Vow of Poverty: dearer Forge")
	check(Abyss.shards_mult(vowed.vows) > 1.0, "vows raise shards")
	# Checkpoints: a Dive entering depth 11 is saved; later Dives may resume it.
	var prof := {}
	check(Abyss.checkpoints(prof) == [1], "only a fresh start at first")
	var dv := RunFlow.new_dive_run(79, "judgment", [] as Array[String])
	check(not Abyss.store_checkpoint(prof, dv), "depth 1 is not a checkpoint")
	while dv.plan.size() < 11:
		dv.plan.append(RunFlow.endless_round(dv, dv.plan.size()))
	RunFlow.start_round(dv, 10)
	dv.grace = 321
	dv.history = [{"outcome": "victory"}]
	check(Abyss.store_checkpoint(prof, dv) and Abyss.checkpoints(prof) == [1, 11], "depth 11 is saved")
	var back2 := Abyss.resume(prof, 11, ["vow_ruin"], 4242)
	check(back2 != null and back2.round.index == 10 and back2.round_title(10) == "The Abyss, depth 11", "a checkpoint resumes at its depth")
	check(back2.grace == 321 and back2.wheels.size() == dv.wheels.size(), "with the saved machine")
	check(back2.history.is_empty() and back2.vows == ["vow_ruin"] and int(back2.charges["start_depth"]) == 11, "a clean record and this Dive's vows")
	check(Abyss.resume(prof, 21, [], 1) == null, "no checkpoint that was never reached")
	# Shards: per depth, capped by what cosmetics are left to buy.
	var p2 := {}
	check(Abyss.shards_for(run, 4, p2) == 4, "a shard per depth")
	p2["shards"] = 100000
	check(Abyss.shards_for(run, 4, p2) == 0, "no shards once nothing is left to buy")
	check(not Abyss.buy_cosmetic({"shards": 0}, "crown_bone"), "cosmetics cost shards")
	var p3 := {"shards": 100}
	check(Abyss.buy_cosmetic(p3, "crown_bone") and Abyss.slot_on(p3, "crown") and int(p3["shards"]) == 75, "a bought cosmetic is equipped")
	Abyss.equip(p3, "", "crown")
	check(not Abyss.slot_on(p3, "crown"), "and can be taken off")
	# Legacy: none once every unlock is bought.
	var all: Array = []
	for id: String in db.unlocks:
		var def: Dictionary = db.unlocks[id]
		for k in (def["ranks"] as Array).size() if def.has("ranks") else 1:
			all.append(id)
	check(Dominion.legacy_room({"unlocked": all}) == 0, "no Legacy room with everything owned")
	check(Dominion.legacy_room({"unlocked": [], "legacy": 0}) > 0, "room while there is something to buy")
	var back := RunState.from_dict(str_to_var(var_to_str(vowed.to_dict())))
	check(back.vows == vowed.vows, "vows survive a save")

func test_dive_into_the_abyss() -> void:
	check(not RunFlow.dive_unlocked({}) and RunFlow.dive_unlocked({"wins": 1}), "the Dive opens after a standard win")
	var run := RunFlow.new_dive_run(55, "judgment", [] as Array[String])
	check(run.is_dive() and run.endless and run.round_title(0) == "The Abyss, depth 1", "a Dive starts in the Abyss")
	check(Scenery.backdrop_for(run).contains("abyss"), "the Abyss backdrop from the first depth")
	var table := ContentDB.db().round_count()
	run.plan.append(RunFlow.endless_round(run, table))
	check(String(run.plan[table]["name"]) == "The Abyss, depth %d" % (table + 1), "depths keep counting past the table")
	check(int(run.plan[table]["target"]) > int(run.plan[table - 1]["target"]), "and keep climbing")
	var back := RunState.from_dict(str_to_var(var_to_str(run.to_dict())))
	check(back.is_dive(), "a Dive survives a save")

func test_wild_shared_by_two_lines() -> void:
	var runs := Grid.read_runs(["asphodel", "asphodel", "wild", "elysium", "elysium", "elysium"])
	check(runs.size() == 2, "a Wild where a run breaks opens a second run")
	check(runs[0]["symbol"] == "asphodel" and int(runs[0]["length"]) == 3 and int(runs[0]["start"]) == 0, "Asphodel x3 through the Wild")
	check(runs[1]["symbol"] == "elysium" and int(runs[1]["length"]) == 4 and int(runs[1]["start"]) == 2, "Elysium x4 from the Wild")
	var plain := Grid.read_runs(["elysium", "elysium", "elysium", "asphodel"])
	check(plain.size() == 2 and int(plain[0]["length"]) == 3 and int(plain[1]["length"]) == 1, "runs are maximal; a lone tile is its own (unpaid) run")
	var mid := Grid.read_runs(["elysium", "wild", "elysium", "asphodel"])
	check(int(mid[0]["length"]) == 3 and int(mid[1]["start"]) == 3, "a Wild inside a run that breaks on a symbol is not shared")
	# Runs pay anywhere on the line, not only from the left.
	var anywhere := Grid.read_runs(["elysium", "obol", "elysium", "elysium", "elysium"])
	check(anywhere.size() == 3 and anywhere[2]["symbol"] == "elysium" and int(anywhere[2]["length"]) == 3 and int(anywhere[2]["start"]) == 2, "three Elysium after an Obol are a run")
	var gap := Grid.read_runs(["void", "asphodel", "asphodel", "asphodel", "void"])
	check(gap.size() == 1 and int(gap[0]["start"]) == 1 and int(gap[0]["length"]) == 3, "a run between Voids")
	var two := Grid.read_runs(["asphodel", "wild", "wild", "elysium", "elysium"])
	check(two.size() == 2 and int(two[1]["start"]) == 1 and int(two[1]["length"]) == 4, "several Wilds are shared")
	check(Grid.read_runs(["wild", "wild", "asphodel"]).size() == 1, "an all-Wild start is one run")
	# Scored: both runs pay on the one payline.
	var run := make_run(41)
	set_round_wheels(run, ["asphodel", "asphodel", "wild", "elysium", "elysium", "elysium"])
	var ev := score_at(run, zeros(6))
	var syms: Array = []
	for lw: Dictionary in ev["lines"]:
		syms.append(String(lw["symbol"]))
	check(syms.has("asphodel") and syms.has("elysium") and int(ev["wins"]) == 2, "both lines through the Wild pay")
	set_round_wheels(run, ["elysium", "obol", "elysium", "elysium", "elysium"])
	var ev2 := score_at(run, zeros(5))
	var ely_paid := false
	for lw: Dictionary in ev2["lines"]:
		if String(lw["symbol"]) == "elysium" and int(lw["length"]) == 3:
			ely_paid = true
	check(ely_paid, "a run of 3 Elysium pays away from the left edge")

func test_stacked_descriptions() -> void:
	var db := ContentDB.db()
	check(Effects.stacked_desc(db.upgrade("golden_laurels"), 1) == "Every winning Elysium line saves +6 souls.", "one copy reads as written")
	check(Effects.stacked_desc(db.upgrade("golden_laurels"), 2) == "Every winning Elysium line saves +12 souls.", "two copies show the total")
	check(Effects.stacked_desc(db.upgrade("golden_laurels"), 3).contains("+18 souls"), "three copies")
	check(Effects.stacked_desc(db.upgrade("thousand_lamps"), 2) == "+2 souls for every tile in a winning line.", "plural after 1")
	check(Effects.stacked_desc(db.upgrade("spare_change"), 3).contains("+3 more Soul Points"), "more Soul Points")
	check(Effects.stacked_desc(db.upgrade("golden_road"), 2) == "Every winning line of 4 or more tiles adds +4 Mult.", "thresholds stay")
	check(Effects.stacked_desc(db.upgrade("cerberus_watch"), 3).contains("100%"), "percentages cap at 100")
	check(Effects.stacked_desc(db.upgrade("infernal_bargain"), 2).begins_with("x1.69"), "xMult multiplies")
	check(Effects.stacked_desc(db.upgrade("combo_host"), 2).contains("Pays +20 souls and +4 Mult"), "combo levels")
	check(Effects.stacked_desc(db.upgrade("combo_corners"), 3).contains("Pays x2.5"), "combo xMult scales linearly")
	check(Effects.stacked_desc(db.upgrade("laurel_seeds"), 2) == String(db.upgrade("laurel_seeds")["desc"]), "edits are not totals")
	var run := make_run(31)
	check(Effects.copies_after_pick(run, "golden_laurels") == 1, "first pick")
	run.upgrades.append({"id": "golden_laurels", "targets": {}, "source": "forge"})
	run.round.boons.append({"id": "golden_laurels", "targets": {}})
	check(Effects.copies_after_pick(run, "golden_laurels") == 3, "owned copies and live boons count")

func test_hold_and_nudge() -> void:
	var run := make_run(21)
	set_round_wheels(run, [["elysium", "asphodel", "tartarus", "void"], ["elysium", "asphodel", "tartarus", "void"], ["elysium", "asphodel", "tartarus", "void"]])
	run.round.stops = [1, 2, 3]
	check(SpinResolver.holds_left(run) == 1 and SpinResolver.nudges_left(run) == 1, "base 1 hold, 1 nudge")
	check(not SpinResolver.new(run).spin([1])["ok"] and run.round.pending.is_empty(), "nothing can be held before the first spin")
	run.round.counters["pulls"] = 1
	check(not SpinResolver.new(run).spin([0, 1])["ok"], "cannot hold more than you have")
	var s := SpinResolver.new(run).spin([1])
	check(bool(s["ok"]) and int(run.round.stops[1]) == 2, "held wheel keeps its stop")
	check(SpinResolver.holds_left(run) == 0, "hold spent")
	check(not SpinResolver.new(run).spin([])["ok"], "cannot spin with a result pending")
	var before := int(run.round.stops[0])
	var n := SpinResolver.new(run).nudge(0, 1)
	check(bool(n["ok"]) and int(run.round.stops[0]) == (before + 1) % 4, "nudge moves one tile")
	check(bool((run.round.pending["ctx"] as Dictionary)["nudged"]), "nudge recorded in the spin context")
	check(not SpinResolver.new(run).nudge(0, 1)["ok"], "no nudges left")
	SpinResolver.new(run).collect()
	check(run.round.pending.is_empty() and run.round.spins_used == 1, "collected")
	run.upgrades.append({"id": "clothos_thread", "targets": {}})
	SpinResolver.new(run).spin([])
	run.round.pending["score"] = 5
	SpinResolver.new(run).wager()
	check(not SpinResolver.new(run).nudge(0, 1)["ok"], "a wagered result cannot be nudged")

func test_wager() -> void:
	var run := make_run(22)
	var wins := 0
	for i in 400:
		run.round.stats["wagers_lost"] = 0
		run.round.pending = {"score": 10, "wagers": 0, "wager_log": [], "ev": {}}
		var w := SpinResolver.new(run).wager()
		if bool(w["won"]):
			wins += 1
			check(int(w["score"]) == 20, "won wager doubles")
		else:
			check(int(w["score"]) == 0, "lost wager loses everything")
	check(wins > 160 and wins < 240, "wagers win about half the time (%d/400)" % wins)
	# Each loss this round costs 5% odds, down to 0, where wagers are refused.
	run.round.stats["wagers_lost"] = 0
	var base := SpinResolver.wager_odds(run)
	run.round.stats["wagers_lost"] = 2
	check(SpinResolver.wager_odds(run) == base - 10, "two losses cost 10% odds")
	run.round.stats["wagers_lost"] = 99
	run.round.pending = {"score": 10, "wagers": 0, "wager_log": [], "ev": {}}
	check(SpinResolver.wager_odds(run) == 0 and not SpinResolver.new(run).wager()["ok"], "odds bottom out at 0% and wagers are refused")
	run.round.stats["wagers_lost"] = 0
	run.upgrades.append({"id": "loaded_coin", "targets": {}})
	run.upgrades.append({"id": "triple_or_nothing", "targets": {}})
	run.upgrades.append({"id": "hedged_bet", "targets": {}})
	run.round.stats["wagers_lost"] = 0
	# However many odds upgrades are stacked, the Fates never promise more than 90%.
	var stacked := RunState.from_dict(run.to_dict().duplicate(true))
	for k in 12:
		stacked.upgrades.append({"id": "loaded_coin", "targets": {}})
	check(SpinResolver.wager_odds(stacked) == 90, "wager odds cap at 90%% (got %d)" % SpinResolver.wager_odds(stacked))
	check(SpinResolver.wager_odds(run) == 70 and SpinResolver.wager_multiplier(run) == 3, "odds (+10, +10 Gambler's Ruin duet) and multiplier")
	run.round.counters.erase("hedge_used")
	var hedged := false
	for i in 50:
		run.round.stats["wagers_lost"] = 0
		run.round.pending = {"score": 10, "wagers": 0, "wager_log": [], "ev": {}}
		var w2 := SpinResolver.new(run).wager()
		if not bool(w2["won"]):
			check(int(w2["score"]) == (5 if not hedged else 0), "hedge keeps half once")
			hedged = true
		else:
			check(int(w2["score"]) == 30, "triple or nothing")
	run.round.pending = {"score": 0, "wagers": 0, "wager_log": [], "ev": {}}
	check(not SpinResolver.new(run).wager()["ok"], "cannot wager nothing")

func test_collect_cards_and_round_end() -> void:
	var run := make_run(23)
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	run.round.target = 50
	var c := sc(run)   # 13
	check(int(c["cards"]) == 1 and run.round.cards_given == 1, "crossing 20% earns a card (13/50)")
	c = sc(run)        # 26
	check(int(c["cards"]) == 1 and run.round.cards_given == 2, "40%")
	run.round.souls = 49
	run.round.boons.clear()
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	c = sc(run)
	check(not run.round.finished and bool(run.round.counters.get("overtime", false)), "reaching the target with spins left enters Overtime")
	check(RunFlow.close_round(run) and run.round.finished and run.round.outcome == "victory", "closing the judgment wins the round")
	check(run.round.cards_given == 2 and int(c["cards"]) == 0, "the spin that clears the round earns no cards")
	var r3 := make_run(25)
	set_round_wheels(r3, ["elysium", "elysium", "elysium"])
	r3.round.target = 100
	r3.round.souls = 78
	c = sc(r3)
	check(int(c["cards"]) == 4 and r3.round.cards_given == 4 and not r3.round.finished, "one big spin can earn several cards (78 -> 91 crosses 80%)")
	var sum := RunFlow.complete_round(run)
	check(run.phase == P.ROUND_COMPLETE and (sum["rewards"] as Array).size() >= 2, "round reward + spare spins")
	# Defeat when spins run out.
	var r2 := make_run(24)
	set_round_wheels(r2, ["void", "void", "void"])
	for i in 20:
		if r2.round.finished:
			break
		spin_collect(r2)
	check(r2.round.finished and r2.round.outcome == "defeat" and r2.round.spins_used == r2.round.spins_total, "out of spins is defeat")
	RunFlow.complete_round(r2)
	check(r2.status == "defeat" and r2.phase == P.RUN_DEFEAT, "defeat ends the run")

func test_deterministic_seeds() -> void:
	var a := make_run(555)
	var b := make_run(555)
	for i in 6:
		var x := SpinResolver.new(a).spin([])
		var y := SpinResolver.new(b).spin([])
		check(var_to_str(x["pending"]["stops"]) == var_to_str(y["pending"]["stops"]), "same seed, same stops (spin %d)" % i)
		SpinResolver.new(a).collect()
		SpinResolver.new(b).collect()
		if a.round.finished:
			break

func test_save_load_consistency() -> void:
	var run := make_run(77)
	SpinResolver.new(run).spin([])
	var saved := var_to_str(run.to_dict())
	var loaded := RunState.from_dict(str_to_var(saved))
	check(loaded != null, "loads")
	check(var_to_str(loaded.to_dict()) == saved, "round-trips exactly")
	var c1 := SpinResolver.new(run).collect()
	var c2 := SpinResolver.new(loaded).collect()
	check(int(c1["score"]) == int(c2["score"]), "a pending result collects identically after reload")
	var s1 := SpinResolver.new(run).spin([])
	var s2 := SpinResolver.new(loaded).spin([])
	if bool(s1.get("ok", false)):
		check(var_to_str(s1["pending"]["stops"]) == var_to_str(s2["pending"]["stops"]), "RNG state survives save/load")

func test_boon_expiration() -> void:
	var run := make_run(31)
	run.round.boons.append({"id": "glimpse_beyond", "targets": {}})
	run.round.boons.append({"id": "fervour", "targets": {}})
	var def := ContentDB.db().upgrade("borrowed_wheel")
	Effects.apply_edit(def, {}, run.round.wheels, run.uid_source())
	check(SpinResolver.rows(run) == 2 and run.round.wheels.size() == 4, "boons change the round")
	run.round.finished = true
	run.round.outcome = "victory"
	RunFlow.complete_round(run)
	RunFlow.open_shop(run)
	RunFlow.leave_shop(run)
	check(SpinResolver.rows(run) == 1 and run.round.wheels.size() == 3 and run.round.boons.is_empty(), "boons expire with the round")

func test_shop_structure_and_purchase() -> void:
	var db := ContentDB.db()
	var run := make_run(41)
	run.round.finished = true
	run.round.outcome = "victory"
	RunFlow.complete_round(run)
	check(not RunFlow.eligible_upgrade(run, db.upgrade("new_wheel"), run.wheels, false), "a 4th wheel needs upgrades first")
	check(not RunFlow.eligible_upgrade(run, db.upgrade("line_descent"), run.wheels, false), "diagonals need 3 rows")
	check(RunFlow.eligible_upgrade(run, db.upgrade("wider_window"), run.wheels, false), "rows are buyable")
	for id in ["golden_laurels", "meadow_song", "steady_hand"]:
		run.upgrades.append({"id": id, "targets": {}, "source": "forge"})
	check(RunFlow.eligible_upgrade(run, db.upgrade("new_wheel"), run.wheels, false), "3 upgrades unlock the 4th wheel")
	RunFlow.open_shop(run)
	var offers: Array = run.shop["offers"]
	check(offers[0]["id"] == "new_wheel" and offers[0]["slot"] == "Structure", "an earned wheel is always offered")
	check(offers.size() == RunFlow.MIN_OFFERS, "a plain Forge shows 3 offers (got %d)" % offers.size())
	run.grace = 0
	check(RunFlow.purchase(run, 0, {}) != "" and run.wheels.size() == 3, "cannot buy without Soul Points")
	run.grace = 100
	var price := int(offers[0]["cost"])
	check(RunFlow.purchase(run, 0, {}) == "" and run.wheels.size() == 4 and run.grace == 100 - price, "wheel bought")
	check(RunFlow.price(run, "new_wheel") > price, "each wheel costs more")
	check(not RunFlow.eligible_upgrade(run, db.upgrade("new_wheel"), run.wheels, false), "the 5th wheel needs more upgrades")
	# Atomic edit purchase.
	run.shop["offers"] = [{"id": "laurel_seeds", "cost": 5, "sold": false, "slot": "Reel edit"}]
	var before := var_to_str(run.wheels)
	var g := run.grace
	check(RunFlow.purchase(run, 0, {"wheels": [9]}) != "" and run.grace == g and var_to_str(run.wheels) == before, "invalid target is atomic")
	check(RunFlow.purchase(run, 0, {"wheels": [1]}) == "" and run.grace == g - 5, "valid edit purchase")
	run.shop["rerolls"] = 0
	run.grace = 999
	check(not RunFlow.reroll_shop(run), "no rerolls without the Loaded Dice unlock")
	run.unlocked.append("dom_reroll")
	run.unlocked.append("dom_reroll")
	var rerolls := 0
	while RunFlow.reroll_shop(run):
		rerolls += 1
	check(rerolls == 2, "one reroll per Loaded Dice rank")
	RunFlow.leave_shop(run)
	check(run.phase == P.BRIEFING and run.round.index == 1 and run.round.wheels.size() == 4 and run.round.stops.size() == 4, "next round uses the new wheel")

func test_forge_size() -> void:
	var run := make_run(43)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	check(RunFlow.forge_slots(run, rng) == 3, "base Forge: 3 offers")
	run.upgrades.append({"id": "hephaestus_anvil", "targets": {}})
	check(RunFlow.forge_slots(run, rng) == 4, "Anvil: 4 offers")
	for i in 3:
		run.upgrades.append({"id": "hephaestus_anvil", "targets": {}})
	check(RunFlow.forge_slots(run, rng) == 5, "never more than 5")
	var r2 := make_run(44)
	r2.upgrades.append({"id": "fortunes_thread", "targets": {}})
	r2.upgrades.append({"id": "fortunes_thread", "targets": {}})
	var sizes := {}
	for i in 400:
		var n := RunFlow.forge_slots(r2, rng)
		sizes[n] = int(sizes.get(n, 0)) + 1
		check(n >= 3 and n <= 5, "fortune stays within 3-5")
	check(sizes.has(3) and sizes.has(4) and sizes.has(5), "50%% Fortune gives a mix of Forge sizes: %s" % [sizes])
	r2.round.finished = true
	r2.round.outcome = "victory"
	RunFlow.complete_round(r2)
	RunFlow.open_shop(r2)
	check((r2.shop["offers"] as Array).size() == int(r2.shop["slots"]), "offers match the rolled size")

func test_structure_limits() -> void:
	var db := ContentDB.db()
	var run := make_run(42)
	for i in 6:
		run.upgrades.append({"id": "wider_window", "targets": {}})
	check(SpinResolver.rows(run) == Grid.MAX_ROWS, "rows cap at 5")
	check(not RunFlow.eligible_upgrade(run, db.upgrade("wider_window"), run.wheels, false), "no 6th row")
	for i in 12:
		Effects.apply_edit(db.upgrade("new_wheel"), {}, run.wheels, run.uid_source())
	check(run.wheels.size() == Grid.MAX_WHEELS, "wheels cap at 10")
	check(not Effects.has_valid_targets(db.upgrade("new_wheel"), run.wheels), "no 11th wheel")
	run.round.wheels = WheelOps.copy_wheels(run.wheels)
	run.round.stops = []
	var res := SpinResolver.new(run).spin([])
	check(bool(res["ok"]) and (res["pending"]["ev"]["window"] as Array).size() == 10, "10 x 5 grid evaluates")
	check(SpinResolver.line_count(run) == 5, "5 rows -> 5 lines")

## Overtime pays an Overkill bonus; the Abyss keeps generating rounds.
func test_overtime_and_abyss() -> void:
	var run := make_run(31)
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	run.round.target = 10
	sc(run)
	check(bool(run.round.counters.get("overtime", false)) and not run.round.finished, "overtime begins")
	sc(run)   # keep judging past the target
	check(run.round.souls > run.round.target, "overtime souls keep counting")
	RunFlow.close_round(run)
	var summary := RunFlow.complete_round(run)
	var overkill := false
	for rw: Array in summary["rewards"]:
		if String(rw[0]).begins_with("Overkill"):
			overkill = true
	check(overkill, "souls past the target pay an Overkill bonus")
	# Spins running out in Overtime still win.
	var r2 := make_run(32)
	set_round_wheels(r2, ["elysium", "elysium", "elysium"])
	r2.round.target = 10
	r2.round.spins_total = 2
	sc(r2)
	sc(r2)
	check(r2.round.finished and r2.round.outcome == "victory", "running out of spins in Overtime is still a win")
	# The Abyss: an endless run extends its plan instead of ending.
	var r3 := make_run(33)
	r3.endless = true
	var n := r3.round_total()
	r3.round_index = n - 1
	RunFlow.start_round(r3, n - 1)
	r3.round.souls = r3.round.target
	r3.round.counters["closed"] = true
	SpinResolver.check_round_end(r3)
	RunFlow.complete_round(r3)
	check(r3.round_total() == n + 1 and r3.status == "active", "the Abyss adds a deeper round")
	check(int(r3.plan[n]["target"]) > int(r3.plan[n - 1]["target"]), "abyss targets keep climbing")

## Every point of a run has a background that exists.
func test_backdrops() -> void:
	var run := make_run(41)
	check(Scenery.backdrop_for(run) == Scenery.DEFAULT, "round 1 keeps the familiar hall")
	run.round.index = 8
	check(Scenery.backdrop_for(run).ends_with("standard_eclipse.png"), "late rounds move to the eclipse")
	run.round.index = ContentDB.db().round_count() + 4
	check(Scenery.backdrop_for(run).ends_with("abyss_02.png"), "deep Abyss rounds use the darkest scene")
	for id in ContentDB.db().chapter_order:
		var story := RunFlow.new_story_run(5, id, [] as Array[String])
		var path := Scenery.backdrop_for(story)
		check(path.contains(id) and ResourceLoader.exists(path), "chapter %s has its scene" % id)
		check(ResourceLoader.exists(String(ContentDB.db().chapter(id)["card"])), "chapter %s has its card" % id)
	for uid in ContentDB.db().upgrade_order:
		var ic := ContentDB.db().icon_path(String(ContentDB.db().upgrade(uid).get("icon", "")))
		check(ResourceLoader.exists(ic), "upgrade %s icon exists" % uid)

func test_tileset_building() -> void:
	var db := ContentDB.db()
	var fresh := {}
	var all := {"story": {"cleared": db.chapter_order.duplicate(), "best": {}}}
	# Every Engine preset is a legal tileset for a brand-new player.
	for eid in db.machine_order:
		if not db.machines[eid].has("tileset"):
			continue
		var d := Loadout.preset(eid)
		check(Loadout.problems(fresh, d, db.unlock_order).is_empty(), "%s preset is a valid starting tileset: %s" % [eid, Loadout.problems(fresh, d, db.unlock_order)])
	# Limits: size, caps, budget, locked tiles, special kinds, the pool.
	var d2 := Loadout.preset("judgment")
	d2["tiles"]["elysium"] = 30
	check(not Loadout.problems(fresh, d2).is_empty(), "a short tileset is refused")
	d2 = Loadout.preset("judgment")
	d2["tiles"]["asphodel"] = 0
	d2["tiles"]["elysium"] = 54
	check(Loadout.problems(fresh, d2).size() >= 2, "an all-Elysium tileset breaks the cap and the budget")
	d2 = Loadout.preset("judgment")
	d2["tiles"]["asphodel"] = 15
	d2["tiles"]["lantern"] = 3
	check(not Loadout.problems(fresh, d2).is_empty(), "special tiles start locked")
	check(Loadout.problems(all, d2).is_empty(), "clearing the Chronicle opens them: %s" % [Loadout.problems(all, d2)])
	d2["tiles"]["asphodel"] = 6
	for sp in ["fury", "mirror", "bough"]:
		d2["tiles"][sp] = 3
	check(not Loadout.problems(all, d2).is_empty(), "at most %d special kinds" % Loadout.special_limit())
	check(Loadout.budget(all) > Loadout.budget(fresh) and Loadout.cap(all, "wild") > Loadout.cap(fresh, "wild"), "chapters raise the budget and caps")
	check(not Loadout.upgrade_open(fresh, "ench_gild") and Loadout.upgrade_open(all, "ench_gild"), "Chronicle-gated upgrades")
	check(not Loadout.upgrade_open(fresh, "tile_lantern") and not Loadout.upgrade_open(fresh, "boon_lantern"), "tile purchases follow their tile")
	var d3 := Loadout.preset("judgment")
	var pool := Loadout.pool(fresh, d3)
	check(not pool.has("ench_gild") and pool.has("new_wheel"), "the pool holds open upgrades and Structure")
	# Undiscovered upgrades cannot be left out; taking one in a run discovers it.
	(d3["banned"] as Array).append("golden_laurels")
	check(Loadout.pool(fresh, d3).has("golden_laurels"), "an undiscovered upgrade stays in the pool")
	check(Loadout.discover(fresh, ["golden_laurels", "new_wheel", "golden_laurels"]) == ["golden_laurels"], "discovery records each poolable upgrade once")
	check(not Loadout.pool(fresh, d3).has("golden_laurels"), "a discovered upgrade can be left out")
	(d3["banned"] as Array).clear()
	Loadout.discover(fresh, pool)
	for id in pool:
		if Loadout.poolable(String(id)) and Loadout.pool_size(fresh, d3) > Loadout.min_pool(fresh):
			(d3["banned"] as Array).append(id)
	check(Loadout.pool_size(fresh, d3) == Loadout.min_pool(fresh), "the pool can shrink to its minimum")
	for id in Loadout.pool(fresh, d3):
		if Loadout.poolable(String(id)):
			(d3["banned"] as Array).append(id)
			break
	check(not Loadout.problems(fresh, d3).is_empty(), "a pool below the minimum is refused")
	# Dealing: proportions per wheel, bad tiles added, deterministic, saved.
	var tiles := {"elysium": 30, "asphodel": 20, "obol": 4, "wild": 2, "pomegranate": 3, "lantern": 1}
	var piles := Loadout.deal(tiles, 99)
	var tot := 0
	for p: Dictionary in piles:
		tot += Loadout.count(p)
		check(Loadout.count(p) == Loadout.size() / Grid.MAX_WHEELS, "every wheel's pile is the same size")
		check(int(p.get("elysium", 0)) == 3 and int(p.get("asphodel", 0)) == 2, "each pile carries the tileset's proportions")
	check(tot == Loadout.size(), "the whole tileset is dealt")
	check(var_to_str(piles) == var_to_str(Loadout.deal(tiles, 99)), "dealing is deterministic per seed")
	var empty: Array[String] = []
	var run := RunFlow.new_run(77, "judgment", "mortal", "none", empty, false, tiles, Loadout.pool(all, {}))
	check(run.wheels.size() == 3, "three starting wheels")
	var lanterns := 0
	for wi in run.wheels.size():
		var w: Array = run.wheels[wi]
		check(WheelOps.count_type(w, "tartarus") == 1, "the engine adds Tartarus to wheel %d" % wi)
		check(WheelOps.count_type(w, "void") == (1 if wi == 2 else 0), "a Void on every third wheel")
		lanterns += WheelOps.count_type(w, "lantern")
	var four := Effects.apply_edit(db.upgrade("new_wheel"), {}, run.wheels, run.uid_source(), RunFlow.next_wheel(run, db.upgrade("new_wheel"), run.wheels))
	check(four != "" and run.wheels.size() == 4 and WheelOps.count_type(run.wheels[3], "elysium") == 3, "a forged wheel is dealt from the tileset")
	run.round_index = 7
	check(int(Loadout.bad_for("judgment", 4, run.round_index)["tartarus"]) == 2, "late wheels carry more Tartarus")
	var back := RunState.from_dict(run.to_dict().duplicate(true))
	check(back.tileset == run.tileset and back.pool.size() == run.pool.size(), "tileset and pool survive a save")
	var narrow := RunFlow.new_run(78, "judgment", "mortal", "none", empty, false, {}, ["new_wheel", "golden_laurels"])
	check(not RunFlow.eligible_upgrade(narrow, db.upgrade("fervour"), narrow.wheels, true), "upgrades outside the pool are never offered")
	check(RunFlow.eligible_upgrade(narrow, db.upgrade("golden_laurels"), narrow.wheels, true), "pool upgrades are offered")

func test_machines_and_handles() -> void:
	var db := ContentDB.db()
	var fresh := {}
	var all := {"story": {"cleared": db.chapter_order.duplicate(), "best": {}}}
	check(db.machine_order.size() >= 20 and db.handle_order.size() >= 10, "at least 20 machines and 10 handles")
	var sigs := {}
	for id in db.machine_order:
		var m: Dictionary = db.machines[id]
		var sig := var_to_str([m.get("effects", []), m.get("upgrades", []), m.get("bad", {}), m.get("start_wheels", 3)])
		check(not sigs.has(sig), "machine %s is unlike every other" % id)
		sigs[sig] = true
		check(Loadout.machine_open(all, id, db.unlock_order), "machine %s can be unlocked" % id)
		for e: Dictionary in m.get("effects", []):
			check(Effects.KNOWN_KINDS.has(String(e["kind"])), "machine %s uses a known kind" % id)
		var run := RunFlow.new_run(id.hash(), id, "mortal", "none", [] as Array[String], false, {}, [], "bone")
		check(run.wheels.size() == int(m.get("start_wheels", 3)), "machine %s starts with its wheels" % id)
		var from_machine := 0
		for e: Dictionary in Effects.active_effects(run):
			if e["source"] == "machine":
				from_machine += 1
		check(from_machine == (m.get("effects", []) as Array).size(), "machine %s effects are active" % id)
		var sim := SpinResolver.new(run)
		check(bool(sim.spin([])["ok"]), "machine %s spins" % id)
	check(Loadout.machine_open(fresh, "judgment") and not Loadout.machine_open(fresh, "oracle"), "new machines come from the Chronicle")
	check(Loadout.handle_open(fresh, "bone") and not Loadout.handle_open(fresh, "oar"), "new handles come from the Chronicle")
	var hs := {}
	for id in db.handle_order:
		var h: Dictionary = db.handles[id]
		check(not hs.has(var_to_str(h["effects"])), "handle %s is unique" % id)
		hs[var_to_str(h["effects"])] = true
		check(Loadout.handle_open(all, id), "handle %s can be unlocked" % id)
	# Bone Lever fires on every 5th pull only.
	var r := RunFlow.new_run(5, "judgment", "mortal", "none", [] as Array[String], false, {}, [], "bone")
	r.round.spins_total = 20
	for k in 6:
		var n := Effects.pull_no(r)
		var fired := false
		for e: Dictionary in Effects.active_effects(r):
			fired = fired or e["source"] == "handle"
		check(fired == (n % 5 == 0), "Bone Lever on pull %d" % n)
		SpinResolver.new(r).spin([])
		SpinResolver.new(r).collect()
		if r.round.finished:
			break
	# Charon's Oar pays per pull; the Hourglass Crank's 6th pull is free.
	var o := RunFlow.new_run(6, "judgment", "mortal", "none", [] as Array[String], false, {}, [], "oar")
	var g0 := o.grace
	SpinResolver.new(o).spin([])
	check(o.grace == g0 + 1, "Charon's Oar pays a Soul Point per pull")
	var c := RunFlow.new_run(7, "judgment", "mortal", "none", [] as Array[String], false, {}, [], "crank")
	c.round.spins_total = 30
	c.round.target = 999999
	for k in 6:
		SpinResolver.new(c).spin([])
		SpinResolver.new(c).collect()
	check(c.round.spins_used == 5 and int(c.round.counters["pulls"]) == 6, "the 6th pull is free, once")
	SpinResolver.new(c).spin([])
	check(c.round.spins_used == 6, "the next pull costs a spin again")
	var tut := RunFlow.new_tutorial_run(3)
	var tsrc := false
	for e: Dictionary in Effects.active_effects(tut):
		tsrc = tsrc or e["source"] in ["machine", "handle"]
	check(not tsrc, "the tutorial ignores machine and handle")
	var back := RunState.from_dict(c.to_dict().duplicate(true))
	check(back.handle == "crank", "the handle survives a save")

func test_new_achievements() -> void:
	var db := ContentDB.db()
	var prof := {}
	var run := make_run(31)
	var pend := {"ev": {"wins": 0, "triggered": []}, "score": 0, "wager_log": [], "events": [{"type": "effect", "free": true, "text": ""}]}
	var got := Achievements.on_collect(prof, run, pend, {"exploded": [1], "infected": [2], "shattered": [3], "hourglass": false})
	for id in ["controlled_demolition", "patient_zero", "glass_heart", "time_thief"]:
		check(got.has(id), "%s on collect" % id)
	var w: Array = run.round.wheels[0]
	for i in 5:
		w[i]["ench"] = "gilded"
	for k in ["lantern", "fury", "mirror", "bough", "hourglass"]:
		WheelOps.add_tiles(run.round.wheels[1], k, 1, run.uid_source())
	got = Achievements.check_wheels(prof, run)
	for id in ["gilded_age", "curator", "hall_of_relics"]:
		check(got.has(id), "%s from the machine" % id)
	for k in ["bomb", "plague", "rot", "chains"]:
		WheelOps.add_tiles(run.round.wheels[2], k, 1, run.uid_source())
	run.status = "victory"
	run.machine = "oracle"
	run.pool = ["golden_laurels"]
	var summary := {"outcome": "victory", "holds": 1, "nudges": 0, "wagers_won": 6, "wagers_lost": 0, "rewards": [["Overkill +300%", 25]]}
	got = Achievements.on_round(prof, run, summary)
	for id in ["overkill", "walking_disaster", "high_roller", "minimalist", "off_the_path", "narrow_path"]:
		check(got.has(id), "%s on a round" % id)
	check(not got.has("machinist"), "one machine is not five")
	for m in ["judgment", "ferryman", "loom", "titan"]:
		run.machine = m
		got = Achievements.on_round(prof, run, summary)
	check(got.has("machinist"), "five machines cleared")
	check(Achievements.on_descend(prof, run).has("into_the_abyss"), "descending into the Abyss")
	var all := {"story": {"cleared": db.chapter_order.duplicate(), "best": {}}, "unlocked": db.unlock_order.duplicate()}
	got = Achievements.on_collection(all)
	check(got.has("master_of_engines") and got.has("every_lever"), "every machine and handle unlocked")
	check(Achievements.on_collection({}).is_empty(), "a new profile has not collected them")
	for a: String in db.achievement_order:
		check(ResourceLoader.exists(db.icon_path(String(db.achievements[a].get("icon", "")))), "achievement %s icon" % a)

func test_every_upgrade_applies() -> void:
	var db := ContentDB.db()
	var unl: Array[String] = []
	unl.assign(db.unlock_order)
	for id in db.upgrade_order:
		var run := make_run(id.hash(), unl)
		var def := db.upgrade(id)
		if String(def["kind"]) == "purge_hazards":
			WheelOps.add_tiles(run.round.wheels[0], "rot", 1, run.uid_source())   # something to purge
		var targets := Effects.auto_targets(def, run.round.wheels, run.meta_rng)
		if Effects.is_edit(def):
			var before := var_to_str(run.round.wheels)
			check(Effects.has_valid_targets(def, run.round.wheels), "%s has targets on the starting machine" % id)
			var summary := Effects.apply_edit(def, targets, run.round.wheels, run.uid_source())
			check(summary != "" and var_to_str(run.round.wheels) != before, "%s changes the wheels" % id)
		else:
			run.round.boons.append({"id": id, "targets": targets})
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		play_round_random(run, rng)
		check(run.round.finished, "%s: round completes" % id)

func test_condition_plans_compatible() -> void:
	var db := ContentDB.db()
	for s in 200:
		for diff in ["mortal", "fated"]:
			var run := RunFlow.new_run(s, "judgment", diff, "none", [])
			for i in run.plan.size():
				var conds: Array = run.plan[i]["conditions"]
				check(conds.size() >= 1, "every round has a condition")
				if i == 0:
					check(conds == ["still_waters"], "round one is mild")
				var groups := {}
				for c: Variant in conds:
					var def: Dictionary = db.conditions[c]
					check(i + 1 >= int(def["min_round"]) and i + 1 <= int(def["max_round"]), "%s allowed in round %d" % [c, i + 1])
					for g: Variant in def["groups"]:
						check(not groups.has(g), "no incompatible condition pair (%s)" % [conds])
						groups[g] = true
					if i < 3:
						check(def["tier"] == "mild", "early rounds use mild conditions")
			# Every round still has at least one spin after conditions.
			for i in run.plan.size():
				run.round_index = i
				RunFlow.start_round(run, i)
				check(SpinResolver.spins_total(run) >= 5, "round %d keeps enough spins" % (i + 1))

func test_chronicle_data_escalates() -> void:
	var db := ContentDB.db()
	check(db.chapter_order.size() >= 12, "at least 12 Chronicle chapters")
	var prev_total := 0
	var prev_peak := 0
	for id in db.chapter_order:
		var c := db.chapter(id)
		var waves := db.chapter_waves(id)
		check(waves.size() >= 3, "%s has at least 3 waves" % id)
		var total := Chronicle.total_souls(id)
		check(total > prev_total, "%s escalates in volume (%d > %d)" % [id, total, prev_total])
		var peak := 0
		var last := 0
		for w: Dictionary in waves:
			check(int(w["target"]) > last, "%s waves grow within the chapter" % id)
			last = int(w["target"])
			peak = maxi(peak, int(w["target"]))
			check(int(w["spins"]) >= 5, "%s waves have spins" % id)
			var groups := {}
			for cid: Variant in w["conditions"]:
				check(db.conditions.has(cid), "%s condition %s exists" % [id, cid])
				for g: Variant in db.conditions.get(cid, {}).get("groups", []):
					check(not groups.has(g), "%s wave conditions compatible" % id)
					groups[g] = true
		check(peak > prev_peak, "%s peak wave is larger than the last chapter's" % id)
		for uid: Variant in (c["kit"] as Dictionary).get("upgrades", []) + (c["kit"] as Dictionary).get("edits", []):
			check(db.upgrades.has(uid), "%s kit item %s exists" % [id, uid])
		check(String(c.get("summary", "")).length() > 20 and String(c.get("epilogue", "")).length() > 20, "%s has narration" % id)
		prev_total = total
		prev_peak = peak
	var late := RunFlow.new_story_run(7, "influenza", [])
	check(late.wheels.size() > 3 and SpinResolver.rows(late) > 1, "late chapters start with a bigger machine")

func test_story_chapter_flow() -> void:
	var db := ContentDB.db()
	var run := RunFlow.new_story_run(7, "deluge", [])
	check(run.is_story() and run.chapter == "deluge", "story run created")
	check(run.round_total() == db.chapter_waves("deluge").size(), "plan has one round per wave")
	check(run.round_title(0) == "First Rains", "wave names used as round titles")
	RunFlow.begin_play(run)
	for i in run.round_total():
		set_round_wheels(run, ["elysium", "elysium", "elysium", "elysium", "elysium"])
		var guard := 0
		while not run.round.finished and guard < 30:
			guard += 1
			spin_collect(run)
		RunFlow.complete_round(run)
		if run.phase == P.ROUND_COMPLETE:
			RunFlow.open_shop(run)
			RunFlow.leave_shop(run)
			RunFlow.begin_play(run)
			run.phase = P.READY
	check(run.status == "victory" and run.phase == P.RUN_VICTORY, "clearing every wave wins the chapter")
	check(RunFlow.legacy_for(run) >= int(db.chapter("deluge")["legacy"]), "chapter Legacy awarded")
	var prof := {"achievements": {}}
	check(Achievements.on_round(prof, run, run.history.back()).find("victor") < 0, "story victory is not a standard run win")

func test_story_progress_and_save() -> void:
	var prof := {}
	var order := ContentDB.db().chapter_order
	check(Chronicle.is_unlocked(prof, order[0]), "first chapter open")
	check(not Chronicle.is_unlocked(prof, order[1]), "second chapter locked")
	check(Chronicle.record_clear(prof, order[0], 12), "first clear recorded")
	check(not Chronicle.record_clear(prof, order[0], 20), "repeat clear not counted twice")
	check(Chronicle.best(prof, order[0]) == 20, "best score kept")
	check(Chronicle.is_unlocked(prof, order[1]), "clearing unlocks the next chapter")
	var got := Achievements.on_chapter(prof, Chronicle.cleared(prof))
	check(got.has("chronicler"), "Chronicler achievement")
	var run := RunFlow.new_story_run(9, "vesuvius", [])
	check(run.wheels.size() == 4, "Vesuvius kit forges a 4th wheel")
	var loaded := RunState.from_dict(str_to_var(var_to_str(run.to_dict())))
	check(loaded.is_story() and loaded.chapter == "vesuvius" and loaded.round_title(1) == run.round_title(1), "story run survives save/load")

func _ids(effs: Array) -> Array:
	var out: Array = []
	for e: Dictionary in effs:
		out.append(e["id"])
	return out

func test_resonance_tiers_and_duets() -> void:
	var db := ContentDB.db()
	var run := make_run(51)
	check(Resonance.counts(run).is_empty(), "fresh run has no family upgrades")
	run.upgrades.append({"id": "golden_laurels", "targets": {}})
	check(not _ids(Effects.active_effects(run)).has("res_laurel_1"), "one Laurel awakens nothing")
	run.upgrades.append({"id": "laurel_seeds", "targets": {"wheels": [0]}})
	check(_ids(Effects.active_effects(run)).has("res_laurel_1"), "two Laurels (a reel edit counts) awaken Hymn")
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	check(int(score_at(run, zeros(3))["souls"]) == 10 + 6 + 8 + 3, "Hymn adds +8 per Elysium line")
	run.round.boons.append({"id": "radiant_glimmer", "targets": {}})
	run.round.boons.append({"id": "fervour", "targets": {}})
	check(_ids(Effects.active_effects(run)).has("res_laurel_2"), "boons count while the round is live")
	run.upgrades.append({"id": "choir_of_heroes", "targets": {}})
	check(_ids(Effects.active_effects(run)).has("duet_golden_hymn"), "Golden Hymn duet forms")
	check(Resonance.card_hint(make_run(52), db.upgrade("golden_laurels")).contains("LAUREL 1/6"), "hint shows family progress")
	var r2 := make_run(53)
	r2.upgrades.append({"id": "golden_laurels", "targets": {}})
	check(Resonance.card_hint(r2, db.upgrade("choir_of_heroes")).contains("Golden Hymn"), "hint names the duet")

func test_capstones_scale() -> void:
	var run := make_run(61, ["relic_pool_resonance"])
	run.upgrades.append({"id": "hymn_of_the_fields", "targets": {}})
	run.upgrades.append({"id": "golden_laurels", "targets": {}})
	set_round_wheels(run, ["elysium", "elysium", "elysium"])
	# 2 Laurel: capstone +6, laurels +6, Hymn tier +8
	check(int(score_at(run, zeros(3))["souls"]) == 10 + 6 + 6 + 8 + 3, "capstone scales with the family")
	var r2 := make_run(62, ["relic_pool_resonance"])
	r2.upgrades.append({"id": "ferrymans_hoard", "targets": {}})
	r2.upgrades.append({"id": "spare_change", "targets": {}})
	check(Dominion.forge_discount(r2) == 20, "Ferry discounts stack (got %d)" % Dominion.forge_discount(r2))
	var r3 := make_run(63)
	check(not RunFlow.eligible_upgrade(r3, ContentDB.db().upgrade("hymn_of_the_fields"), r3.wheels, false), "capstones locked by default")

func test_dominion_ranks() -> void:
	var base := make_run(71)
	var u: Array[String] = ["dom_capacity", "dom_capacity", "dom_grace", "dom_fields", "dom_choice", "dom_attune", "dom_heirloom", "dom_heirloom", "dom_forge"]
	var run := make_run(71, u)
	check(SpinResolver.holds_left(run) == SpinResolver.holds_left(base) + 2 and SpinResolver.nudges_left(run) == SpinResolver.nudges_left(base) + 2, "Iron Patience: +holds and nudges")
	check(run.grace == base.grace + 5, "Hoarded Obols")
	for wi in run.wheels.size():
		check(WheelOps.count_type(run.wheels[wi], "elysium") == WheelOps.count_type(base.wheels[wi], "elysium") + 1, "Elysian Fields wheel %d" % wi)
	var heir: Array = []
	for x: Dictionary in run.upgrades:
		if x.get("source", "") == "heirloom":
			heir.append(String(ContentDB.db().upgrade(String(x["id"]))["family"]))
	check(heir.size() == 2 and heir[0] == heir[1], "two heirlooms from one family: %s" % [heir])
	check(Array(Resonance.thresholds(run)) == [1, 3, 5], "Attunement lowers thresholds")
	run.pending_boons = 1
	RunFlow.make_boon_offer(run)
	check(run.boon_offer.size() == 4, "Fourth Thread -> 4 boon choices")
	check(Dominion.next_cost(u, "dom_capacity") == 50 and Dominion.next_cost(u, "dom_choice") == -1, "next rank cost / maxed")
	var st := RunFlow.new_story_run(72, "deluge", u)
	check(st.grace == int(ContentDB.db().chapter("deluge")["kit"].get("grace", 0)) + 5, "story kit + Dominion")

func test_tutorial_script() -> void:
	var run := RunFlow.new_tutorial_run(5)
	RunFlow.begin_play(run)
	check(run.is_tutorial() and run.practice and run.round.target == 40, "tutorial run")
	var s := SpinResolver.new(run).spin([])
	check(int(s["pending"]["ev"]["wins"]) == 1 and int(s["pending"]["score"]) == 13, "lesson 1: E E E (got %s)" % s["pending"]["score"])
	var c := SpinResolver.new(run).collect()
	check(int(c["cards"]) == 1 and run.pending_boons == 1, "first card")
	run.phase = P.BOON_SELECTION
	RunFlow.make_boon_offer(run)
	check(run.boon_offer == ["fervour", "golden_laurels", "choir_of_heroes"], "scripted boon offer")
	for pick in 3:
		var r := RunState.from_dict(str_to_var(var_to_str(run.to_dict())))
		RunFlow.choose_boon(r, pick, {})
		s = SpinResolver.new(r).spin([])
		check(int(s["pending"]["score"]) == -6, "lesson 2: Tartarus claims 6")
		SpinResolver.new(r).collect()
		s = SpinResolver.new(r).spin([0])
		check(int(s["pending"]["ev"]["wins"]) == 0 and int(r.round.stops[0]) == 2, "lesson 3: held wild, near miss")
		var n := SpinResolver.new(r).nudge(2, 1)
		check(int(n["pending"]["ev"]["wins"]) == 1, "nudge up completes the line")
		var w := SpinResolver.new(r).wager()
		check(bool(w["won"]), "scripted wager wins")
		c = SpinResolver.new(r).collect()
		check(r.round.finished and r.round.outcome == "victory", "the lesson clears the round whichever boon (pick %d, souls %d)" % [pick, r.round.souls])
		RunFlow.complete_round(r)
		RunFlow.open_shop(r)
		check((r.shop["offers"] as Array)[0]["id"] == "wider_window", "scripted Forge")
