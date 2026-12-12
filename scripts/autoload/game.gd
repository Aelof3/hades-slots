extends Node
## Owns the active RunState and the explicit phase machine. Every gameplay
## action goes through here so phases gate input (no double spins, no
## conflicting modals) and the run autosaves at stable decision boundaries.
##
## Spins are resolved and saved in their settled state BEFORE presentation;
## the UI then animates the stored result. Reloading mid-animation resumes
## from the settled state, so a spin is never resolved twice.

signal state_changed
signal achievements_unlocked(ids: Array)
signal toast(text: String)

const P := RunState.Phase

var run: RunState = null
var presenting := false
var last_result: Dictionary = {}
var last_summary: Dictionary = {}
var run_end_info: Dictionary = {}

func phase() -> int:
	return run.phase if run != null else P.MENU

func phase_name() -> String:
	return RunState.PHASE_NAMES[phase()]

# ----------------------------------------------------------------- runs ---

func new_run(machine: String, difficulty: String, pact: String, seed_value: int = -1, practice: bool = false, endless: bool = false) -> void:
	if seed_value < 0:
		var r := RandomNumberGenerator.new()
		r.randomize()
		seed_value = r.randi() % 1000000000
	var ld := loadout(machine)
	run = RunFlow.new_run(seed_value, String(ld["machine"]), difficulty, pact, Persist.unlocked(), practice, ld["tiles"], ld["pool"], String(ld["handle"]))
	run.endless = endless
	presenting = false
	last_result = {}
	run_end_info = {}
	Persist.profile["runs"] = int(Persist.profile.get("runs", 0)) + (0 if practice else 1)
	Persist.save_profile()
	_save()
	state_changed.emit()

## Dive into the Abyss with the selected tileset (see RunFlow.new_dive_run).
func new_dive(start: int = 1, vows: Array = []) -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	var ld := loadout("judgment")
	var sd := r.randi() % 1000000000
	run = Abyss.resume(Persist.profile, start, vows, sd) if start > 1 else null
	if run == null:
		run = RunFlow.new_dive_run(sd, String(ld["machine"]), Persist.unlocked(), ld["tiles"], ld["pool"], String(ld["handle"]), vows)
	presenting = false
	last_result = {}
	run_end_info = {}
	Persist.profile["runs"] = int(Persist.profile.get("runs", 0)) + 1
	Persist.save_profile()
	_save()
	state_changed.emit()

func continue_run() -> bool:
	var loaded := Persist.load_run()
	if loaded == null:
		return false
	run = loaded
	presenting = false
	last_result = {}
	# A round that settled as finished before the app closed completes now.
	if run.round != null and run.phase in [P.READY, P.PRESENTING, P.RESOLVING]:
		SpinResolver.check_round_end(run)
	if run.round != null and run.round.finished and run.phase in [P.READY, P.BOON_SELECTION, P.PRESENTING, P.RESOLVING]:
		_complete_round()
	if run.phase in [P.RESOLVING, P.PRESENTING]:
		run.phase = P.READY
	state_changed.emit()
	return true

func abandon_run() -> void:
	if run != null and run.status == "active" and not run.practice:
		_record_run_end("abandoned")
	run = null
	Persist.clear_run()
	state_changed.emit()

func has_continue() -> bool:
	return Persist.has_run()

func _save() -> void:
	if run == null:
		return
	if run.status != "active":
		Persist.clear_run()
		return
	Persist.save_run(run)

# ---------------------------------------------------------------- round ---

func begin_round() -> void:
	if phase() != P.BRIEFING:
		return
	RunFlow.begin_play(run)
	_save()
	state_changed.emit()

## Spins the wheels (held wheels stay). The result stays PENDING until it is
## collected, so the player can nudge or wager first. Returns the pending
## result (or {} when input is not allowed now).
func spin(held: Array) -> Dictionary:
	if phase() != P.READY or presenting or run.round.finished or not run.round.pending.is_empty():
		return {}
	var result := SpinResolver.new(run).spin(held)
	if not bool(result.get("ok", false)):
		toast.emit(String(result.get("error", "The wheels will not turn.")))
		return {}
	last_result = result
	presenting = true
	_save()
	return result

func nudge(wheel: int, dir: int) -> Dictionary:
	if phase() != P.READY or presenting:
		return {}
	var result := SpinResolver.new(run).nudge(wheel, dir)
	if not bool(result.get("ok", false)):
		toast.emit(String(result.get("error", "")))
		return {}
	_save()
	return result

func wager() -> Dictionary:
	if phase() != P.READY or presenting:
		return {}
	var result := SpinResolver.new(run).wager()
	if not bool(result.get("ok", false)):
		toast.emit(String(result.get("error", "")))
		return {}
	_save()
	return result

## Banks the pending result: souls fill the bar, Soul Points are paid, boon
## cards are earned at every 20% and the round may end.
func collect() -> Dictionary:
	if phase() != P.READY or presenting or run.round.pending.is_empty():
		return {}
	var pending: Dictionary = run.round.pending.duplicate(true)
	var result := SpinResolver.new(run).collect()
	if not bool(result.get("ok", false)):
		return {}
	result["pending"] = pending
	var got := Achievements.on_collect(Persist.profile, run, pending, result.get("tiles", {}))
	if run.round.finished:
		_complete_round()
	elif run.pending_boons > 0:
		RunFlow.make_boon_offer(run)
		run.phase = P.BOON_SELECTION
	_save()
	if not got.is_empty():
		Persist.save_profile()
		achievements_unlocked.emit(got)
	return result

## Overtime: ends the round now (the target is already met).
## The player chose to keep spinning in Overtime (shown as OVERTIME SPIN).
func keep_overtime() -> void:
	if run != null and run.round != null:
		run.round.counters["overtime_kept"] = true
		_save()

func close_round() -> bool:
	if phase() != P.READY or presenting or run == null:
		return false
	if not RunFlow.close_round(run):
		return false
	_complete_round()
	_save()
	state_changed.emit()
	return true

## After winning the final round: keep descending into the Abyss.
func descend() -> bool:
	if run == null or phase() != P.RUN_VICTORY or run.is_story() or run.is_tutorial():
		return false
	run.endless = true
	run.status = "active"
	run.plan.append(RunFlow.endless_round(run, run.round_index))
	run.phase = P.ROUND_COMPLETE
	var got := Achievements.on_descend(Persist.profile, run)
	_save()
	if not got.is_empty():
		Persist.save_profile()
		achievements_unlocked.emit(got)
	state_changed.emit()
	return true

func presentation_done() -> void:
	presenting = false
	state_changed.emit()

func choose_boon(idx: int, targets: Dictionary) -> String:
	if phase() != P.BOON_SELECTION:
		return "No boon selection is open."
	var before := _resonance_names()
	var err := RunFlow.choose_boon(run, idx, targets)
	if err == "":
		_announce_resonance(before)
		_discover()
		var got := Achievements.check_wheels(Persist.profile, run)
		if not got.is_empty():
			Persist.save_profile()
			achievements_unlocked.emit(got)
		_save()
		state_changed.emit()
	return err

## Upgrades taken in a run (boons and Forge buys, not kits or machine relics)
## become discovered: from then on a tileset may leave them out of its pool.
func _discover() -> void:
	if run == null or run.is_tutorial():
		return
	var ids: Array = []
	for u: Dictionary in run.upgrades:
		if String(u.get("source", "forge")) == "forge":
			ids.append(String(u["id"]))
	if run.round != null:
		for b: Dictionary in run.round.boons:
			ids.append(String(b["id"]))
	if not Loadout.discover(Persist.profile, ids).is_empty():
		Persist.save_profile()

func _complete_round() -> void:
	last_summary = RunFlow.complete_round(run)
	var got := Achievements.on_round(Persist.profile, run, last_summary)
	if run.status != "active":
		_record_run_end(run.status)
	if not got.is_empty():
		Persist.save_profile()
		achievements_unlocked.emit(got)

func _record_run_end(status: String) -> void:
	var legacy := RunFlow.legacy_for(run) if status != "abandoned" else 0
	# Legacy nothing is left to buy with is not earned (Dominion.legacy_room).
	legacy = mini(legacy, Dominion.legacy_room(Persist.profile))
	var prof := Persist.profile
	var before_unlocks: Array = (prof.get("unlocked", []) as Array).duplicate()
	if not run.practice:
		run.legacy_awarded = legacy
		prof["legacy"] = int(prof.get("legacy", 0)) + legacy
		prof["legacy_total"] = int(prof.get("legacy_total", 0)) + legacy
		prof["best_score"] = maxi(int(prof.get("best_score", 0)), run.score)
		if status == "victory" and not run.is_story():
			prof["wins"] = int(prof.get("wins", 0)) + 1
			var mw: Array = prof.get("machines_won", [])
			if not mw.has(run.machine):
				mw.append(run.machine)
			prof["machines_won"] = mw
		if run.is_dive():
			var cleared := _rounds_cleared()
			var reached := int(run.charges.get("start_depth", 1)) - 1 + cleared
			prof["abyss_best"] = maxi(int(prof.get("abyss_best", 0)), reached)
			var shards := Abyss.shards_for(run, cleared, prof)
			prof["shards"] = int(prof.get("shards", 0)) + shards
			run.charges["shards_awarded"] = shards
		var hist: Array = prof.get("history", [])
		hist.push_front({
			"status": status, "mode": run.mode, "chapter": run.chapter, "machine": run.machine, "difficulty": run.difficulty, "seed": run.seed_value,
			"rounds_cleared": _rounds_cleared(), "score": run.score, "best_spin": run.best_spin,
			"legacy": legacy, "time": Time.get_datetime_string_from_system(),
		})
		if hist.size() > 30:
			hist.resize(30)
		prof["history"] = hist
	var new_unlocks: Array = []
	for u: Variant in prof.get("unlocked", []):
		if not before_unlocks.has(u):
			new_unlocks.append(u)
	run_end_info = {"legacy": legacy, "new_unlocks": new_unlocks}
	if run.is_story() and status == "victory" and not run.practice:
		var first := Chronicle.record_clear(prof, run.chapter, run.score)
		run_end_info["first_clear"] = first
		var got := Achievements.on_chapter(prof, Chronicle.cleared(prof))
		if not got.is_empty():
			achievements_unlocked.emit(got)
	Persist.save_profile()
	Persist.clear_run()

func _rounds_cleared() -> int:
	var c := 0
	for h: Dictionary in run.history:
		if h["outcome"] == "victory":
			c += 1
	return c

# ----------------------------------------------------------------- shop ---

func enter_forge() -> void:
	if phase() != P.ROUND_COMPLETE:
		return
	RunFlow.open_shop(run)
	_save()
	state_changed.emit()

func purchase(idx: int, targets: Dictionary) -> String:
	if phase() != P.SHOP:
		return "The Forge is closed."
	var before := _resonance_names()
	var err := RunFlow.purchase(run, idx, targets)
	if err == "":
		_announce_resonance(before)
		_discover()
		var got := Achievements.check_wheels(Persist.profile, run)
		if not got.is_empty():
			Persist.save_profile()
			achievements_unlocked.emit(got)
		_save()
		state_changed.emit()
	return err

## Takes Abyss relic `i` of the offer in the Forge (-1 declines it).
func choose_abyss_relic(i: int) -> String:
	if run == null:
		return "No run."
	var before := _resonance_names()
	var err := Abyss.choose(run, i)
	if err == "":
		_announce_resonance(before)
		_save()
		state_changed.emit()
	return err

func reroll_shop() -> bool:
	if phase() != P.SHOP:
		return false
	var ok := RunFlow.reroll_shop(run)
	if ok:
		_save()
		state_changed.emit()
	return ok

func leave_forge() -> void:
	if phase() != P.SHOP:
		return
	RunFlow.leave_shop(run)
	if Abyss.store_checkpoint(Persist.profile, run):
		Persist.save_profile()
		toast.emit("Checkpoint saved: later Dives may resume from depth %d." % Abyss.depth(run))
	_save()
	state_changed.emit()

# -------------------------------------------------------------- helpers ---

## Names of awakened resonance tiers and duets (for "awakened" toasts).
func _resonance_names() -> Array:
	var out: Array = []
	if run == null:
		return out
	for e: Dictionary in Resonance.effects(run, Resonance.counts(run)):
		if not out.has(e["name"]):
			out.append(e["name"])
	return out

func _announce_resonance(before: Array) -> void:
	for n: Variant in _resonance_names():
		if not before.has(n):
			toast.emit("Resonance awakened - %s" % n)

func practice_retry() -> void:
	if run == null:
		return
	if run.is_story():
		new_story(run.chapter, run.seed_value, true)
		return
	new_run(run.machine, run.difficulty, run.pact, run.seed_value, true)

## Starts the hands-on tutorial run (practice: no Legacy or records).
func new_tutorial() -> void:
	run = RunFlow.new_tutorial_run(4242)
	presenting = false
	last_result = {}
	run_end_info = {}
	_save()
	state_changed.emit()

## What a new run is built from: the selected tileset when it is playable
## (its machine, handle, tiles and pool); otherwise `fallback`'s preset tiles
## on that machine with the default handle and every open upgrade.
func loadout(fallback: String) -> Dictionary:
	var tileset := Loadout.selected(Persist.profile)
	if Loadout.problems(Persist.profile, tileset, Persist.unlocked()).is_empty():
		return {"machine": String(tileset["engine"]), "handle": Loadout.handle_of(tileset), "tiles": tileset["tiles"], "pool": Loadout.pool(Persist.profile, tileset)}
	var m := fallback if Loadout.machine_open(Persist.profile, fallback, Persist.unlocked()) else "judgment"
	return {"machine": m, "handle": Loadout.DEFAULT_HANDLE, "tiles": {}, "pool": Loadout.pool(Persist.profile, {})}

## Starts a Chronicle chapter (story mode).
func new_story(chapter_id: String, seed_value: int = -1, practice: bool = false) -> void:
	if seed_value < 0:
		var r := RandomNumberGenerator.new()
		r.randomize()
		seed_value = r.randi() % 1000000000
	var ld := loadout("judgment")
	run = RunFlow.new_story_run(seed_value, chapter_id, Persist.unlocked(), practice, ld["tiles"], ld["pool"], String(ld["machine"]), String(ld["handle"]))
	presenting = false
	last_result = {}
	run_end_info = {}
	_save()
	state_changed.emit()
