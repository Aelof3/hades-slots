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
	profile["legacy"] = int(profile.get("legacy", 0)) + int(def.get("legacy", 0))
	var unlock := String(def.get("unlock", ""))
	if unlock != "":
		var ul: Array = profile.get("unlocked", [])
		if not ul.has(unlock):
			ul.append(unlock)
		profile["unlocked"] = ul
	return true

## Called after a result is collected. `pending` is the collected result.
static func on_collect(profile: Dictionary, run: RunState, pending: Dictionary) -> Array[String]:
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
	return out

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
	return out

## Called when a Chronicle chapter is cleared for the first time.
static func on_chapter(profile: Dictionary, cleared: Array) -> Array[String]:
	var out: Array[String] = []
	if cleared.size() >= 1 and grant(profile, "chronicler"):
		out.append("chronicler")
	if cleared.size() >= ContentDB.db().chapter_order.size() and grant(profile, "keeper_of_ages"):
		out.append("keeper_of_ages")
	return out
