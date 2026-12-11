extends Node
## Versioned persistence in user://.
##  settings.save  - player settings
##  profile.save   - Legacy, unlocks, achievements, run history
##  run.save       - the active run, written at stable decision boundaries
## Files are written to a temp file and renamed, so a crash mid-write never
## destroys the previous save. Unreadable saves are moved aside (*.invalid)
## rather than silently overwritten.

const SAVE_VERSION := 1
# Automated smoke runs use separate files so they never touch real saves.
var _prefix := "smoke_" if OS.get_cmdline_user_args().has("--smoke") else ""
var SETTINGS_PATH := "user://%ssettings.save" % _prefix
var PROFILE_PATH := "user://%sprofile.save" % _prefix
var RUN_PATH := "user://%srun.save" % _prefix

var settings: Dictionary = {}
var profile: Dictionary = {}
var load_warnings: Array[String] = []

const DEFAULT_SETTINGS := {
	"master": 0.8, "music": 0.6, "sfx": 0.8,
	"fullscreen": false, "ui_scale": 1.0, "text_scale": 1.0,
	"reduced_motion": false, "reduced_flashes": false, "screen_shake": true,
	"anim_speed": 1.0, "reel_sound": "gears", "quick_resolve": false, "symbol_labels": true,
	"confirm_large": true, "show_odds": true, "first_launch_done": false, "cosmetic_gold_crown": true,
	"bindings": {}, "tutorial_done": false,
}

const DEFAULT_PROFILE := {
	"legacy": 0, "legacy_total": 0, "unlocked": [], "achievements": {}, "history": [],
	"runs": 0, "wins": 0, "best_score": 0, "machines_won": [],
}

func _ready() -> void:
	settings = _load_dict(SETTINGS_PATH, DEFAULT_SETTINGS)
	profile = _load_dict(PROFILE_PATH, DEFAULT_PROFILE)

func _load_dict(path: String, defaults: Dictionary) -> Dictionary:
	var out: Dictionary = defaults.duplicate(true)
	if not FileAccess.file_exists(path):
		return out
	var data: Variant = _read(path)
	if not (data is Dictionary) or int((data as Dictionary).get("version", -1)) != SAVE_VERSION:
		_quarantine(path)
		return out
	var payload: Dictionary = (data as Dictionary).get("data", {})
	for k: String in payload:
		out[k] = payload[k]
	return out

func _read(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	if text.strip_edges().is_empty():
		return null
	return str_to_var(text)

func _write(path: String, payload: Variant) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Persist: cannot write %s" % tmp)
		return false
	f.store_string(var_to_str({"version": SAVE_VERSION, "data": payload}))
	f.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	return err == OK

func _quarantine(path: String) -> void:
	var bad := path + ".invalid"
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bad))
	load_warnings.append("A damaged save (%s) was set aside as %s." % [path.get_file(), bad.get_file()])
	push_warning("Persist: quarantined unreadable save %s" % path)

func save_settings() -> void:
	_write(SETTINGS_PATH, settings)

func save_profile() -> void:
	_write(PROFILE_PATH, profile)

func has_run() -> bool:
	if not FileAccess.file_exists(RUN_PATH):
		return false
	# A run saved by an older game version (before a rules change) cannot be
	# resumed: retire it quietly instead of warning on every launch.
	var data: Variant = _read(RUN_PATH)
	if data is Dictionary and int((data as Dictionary).get("version", -1)) == SAVE_VERSION:
		var inner: Variant = (data as Dictionary).get("data", {})
		if inner is Dictionary and int((inner as Dictionary).get("version", -1)) < RunState.VERSION:
			print("Persist: discarded a run saved by an older version of the game.")
			clear_run()
			return false
	return true

func save_run(run: RunState) -> void:
	if run == null:
		return
	_write(RUN_PATH, run.to_dict())

func load_run() -> RunState:
	if not has_run():
		return null
	var data: Variant = _read(RUN_PATH)
	if not (data is Dictionary) or int((data as Dictionary).get("version", -1)) != SAVE_VERSION:
		_quarantine(RUN_PATH)
		return null
	var run := RunState.from_dict((data as Dictionary).get("data", {}))
	if run == null:
		_quarantine(RUN_PATH)
	return run

func clear_run() -> void:
	if has_run():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUN_PATH))

func unlocked() -> Array[String]:
	var out: Array[String] = []
	out.assign(profile.get("unlocked", []))
	return out

func is_unlocked(id: String) -> bool:
	return id == "" or (profile.get("unlocked", []) as Array).has(id)

func rank(id: String) -> int:
	return Dominion.rank(profile.get("unlocked", []), id)

## Atomic permanent purchase (one rank at a time for ranked unlocks).
func buy_unlock(id: String) -> bool:
	var cost := Dominion.next_cost(profile.get("unlocked", []), id)
	if cost < 0 or int(profile["legacy"]) < cost:
		return false
	profile["legacy"] = int(profile["legacy"]) - cost
	(profile["unlocked"] as Array).append(id)
	var got := Achievements.on_collection(profile)
	save_profile()
	if not got.is_empty():
		Game.achievements_unlocked.emit(got)
	return true

## Legacy that resetting would refund (everything bought in the Underworld).
func refundable_legacy() -> int:
	return int(Dominion.refund_plan(profile.get("unlocked", []))["refund"])

## Refunds every Underworld purchase (each rank at the price it cost) and
## removes it. Unlocks earned through achievements are kept. Returns the
## Legacy refunded.
func reset_unlocks() -> int:
	var plan := Dominion.refund_plan(profile.get("unlocked", []))
	profile["unlocked"] = plan["keep"]
	profile["legacy"] = int(profile.get("legacy", 0)) + int(plan["refund"])
	save_profile()
	return int(plan["refund"])
