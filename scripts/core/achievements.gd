class_name Achievements
extends RefCounted
## Achievement checks driven by gameplay events. Operates on the profile
## Dictionary; each achievement is granted (and rewarded) at most once.
## Practice runs never grant achievements.

static func grant(profile: Dictionary, id: String) -> bool:
	var got: Dictionary = profile.get("achievements", {})
	if got.has(id):
		return false
	var def: Dictionary = ContentDB.db().achievements.get(id, {})
	if def.is_empty():
		return false
	got[id] = Time.get_unix_time_from_system()
	profile["achievements"] = got
	profile["legacy"] = int(profile.get("legacy", 0)) + mini(int(def.get("legacy", 0)), Dominion.legacy_room(profile))
	var unlock := String(def.get("unlock", ""))
	if unlock != "":
		var ul: Array = profile.get("unlocked", [])
		if not ul.has(unlock):
			ul.append(unlock)
		profile["unlocked"] = ul
	return true

## Called after a result is collected. `pending` is the collected result,
## `fx` what its tiles did (SpinResolver.collect()["tiles"]).
static func on_collect(profile: Dictionary, run: RunState, pending: Dictionary, fx: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	if run.practice or pending.is_empty():
		return out
	var ev: Dictionary = pending["ev"]
	var wins := int(ev["wins"])
	if wins > 0 and grant(profile, "first_light"):
		out.append("first_light")
	if wins >= 3 and grant(profile, "open_the_gates"):
		out.append("open_the_gates")
	if int(pending["score"]) >= 1000 and grant(profile, "grand_salvation"):
		out.append("grand_salvation")
	if (ev["triggered"] as Array).size() >= 5 and grant(profile, "chain_reaction"):
		out.append("chain_reaction")
	var streak := 0
	for w: Dictionary in pending.get("wager_log", []):
		streak = streak + 1 if bool(w["won"]) else 0
	if streak >= 3 and grant(profile, "hand_extended"):
		out.append("hand_extended")
	_try(profile, out, "controlled_demolition", not (fx.get("exploded", []) as Array).is_empty())
	_try(profile, out, "patient_zero", not (fx.get("infected", []) as Array).is_empty())
	_try(profile, out, "glass_heart", not (fx.get("shattered", []) as Array).is_empty())
	var free := bool(fx.get("hourglass", false))
	for e: Dictionary in pending.get("events", []):
		free = free or bool(e.get("free", false))
	_try(profile, out, "time_thief", free)
	out.append_array(check_wheels(profile, run))
	return out

static func check_wheels(profile: Dictionary, run: RunState) -> Array[String]:
	var out: Array[String] = []
	if run.practice:
		return out
	for w: Array in run.current_wheels():
		if WheelOps.count_type(w, "elysium") >= int(ContentDB.db().rules.get("type_cap", 8)) and grant(profile, "loaded_with_hope"):
			out.append("loaded_with_hope")
			break
	if run.wheels.size() >= Grid.MAX_WHEELS and grant(profile, "all_ten"):
		out.append("all_ten")
	var ench := 0
	for w: Array in run.current_wheels():
		for t: Dictionary in w:
			if String(t.get("ench", "")) != "":
				ench += 1
	_try(profile, out, "gilded_age", ench >= 5)
	var kinds := WheelOps.special_types(run.current_wheels()).size()
	_try(profile, out, "curator", kinds >= 3)
	_try(profile, out, "hall_of_relics", kinds >= 5)
	return out

static func _try(profile: Dictionary, out: Array[String], id: String, cond: bool) -> void:
	if cond and grant(profile, id):
		out.append(id)

static func hazard_count(wheels: Array) -> int:
	var n := 0
	for w: Array in wheels:
		for t: Dictionary in w:
			if ContentDB.db().is_hazard(String(t["type"])):
				n += 1
	return n

static func on_round(profile: Dictionary, run: RunState, summary: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if run.practice or summary["outcome"] != "victory":
		return out
	if grant(profile, "better_shore"):
		out.append("better_shore")
	if int(summary["holds"]) + int(summary["nudges"]) + int(summary["wagers_won"]) + int(summary["wagers_lost"]) == 0 and grant(profile, "patient_god"):
		out.append("patient_god")
	if run.status == "victory" and not run.is_story() and grant(profile, "victor"):
		out.append("victor")
	for r: Array in summary.get("rewards", []):
		_try(profile, out, "overkill", String(r[0]).begins_with("Overkill") and int(r[1]) >= int(ContentDB.db().rules.get("overkill_cap", 25)))
	if run.endless and not run.is_story():
		_try(profile, out, "bottomless", run.history.size() - ContentDB.db().round_count() >= 5)
	_try(profile, out, "walking_disaster", hazard_count(run.current_wheels()) >= 4)
	_try(profile, out, "high_roller", int(summary["wagers_won"]) >= 6)
	# Machine bases a round has been cleared on (kept in the profile).
	var used: Array = profile.get("machines_cleared", [])
	if not used.has(run.machine) and not run.is_tutorial():
		used.append(run.machine)
		profile["machines_cleared"] = used
	_try(profile, out, "machinist", used.size() >= 5)
	if run.status == "victory" and not run.is_story():
		_try(profile, out, "minimalist", run.wheels.size() <= 3 and int(run.charges.get("max_wheels", 3)) <= 3)
		_try(profile, out, "off_the_path", run.machine != "judgment")
		var pool := 0
		for id: Variant in run.pool:
			if Loadout.poolable(String(id)):
				pool += 1
		_try(profile, out, "narrow_path", not run.pool.is_empty() and pool <= 45)
	return out

## Called when the run descends into the Abyss.
static func on_descend(profile: Dictionary, run: RunState) -> Array[String]:
	var out: Array[String] = []
	if not run.practice:
		_try(profile, out, "into_the_abyss", true)
	return out

## Collections: every machine base or every handle unlocked.
static func on_collection(profile: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var db := ContentDB.db()
	var unl: Array = profile.get("unlocked", [])
	var machines := true
	for id in db.machine_order:
		machines = machines and Loadout.machine_open(profile, id, unl)
	var handles := true
	for id in db.handle_order:
		handles = handles and Loadout.handle_open(profile, id)
	_try(profile, out, "master_of_engines", machines)
	_try(profile, out, "every_lever", handles)
	return out

## Called when a Chronicle chapter is cleared for the first time.
static func on_chapter(profile: Dictionary, cleared: Array) -> Array[String]:
	var out: Array[String] = []
	if cleared.size() >= 1 and grant(profile, "chronicler"):
		out.append("chronicler")
	if cleared.size() >= ContentDB.db().chapter_order.size() and grant(profile, "keeper_of_ages"):
		out.append("keeper_of_ages")
	out.append_array(on_collection(profile))
	return out
