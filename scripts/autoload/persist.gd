extends Node
## Versioned persistence in user://.
##  settings.save  - player settings (shared by every save slot; "slot" = current)
##  profile.save   - slot 1: Legacy, unlocks, achievements, Chronicle, tilesets, history
##  run.save       - slot 1: the active run, written at stable decision boundaries
##  profile_N.save / run_N.save - save slots 2..SLOTS
## Files are written to a temp file and renamed, so a crash mid-write never
## destroys the previous save. Unreadable saves are moved aside (*.invalid)
## rather than silently overwritten.

const SAVE_VERSION := 1
# Automated smoke runs use separate files so they never touch real saves.
var _prefix := "smoke_" if OS.get_cmdline_user_args().has("--smoke") else ""
var SETTINGS_PATH := "user://%ssettings.save" % _prefix
var PROFILE_PATH := "user://%sprofile.save" % _prefix
var RUN_PATH := "user://%srun.save" % _prefix
const SLOTS := 5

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
	var fresh := not FileAccess.file_exists(SETTINGS_PATH)
	_maybe_test_slot.call_deferred()
	settings = _load_dict(SETTINGS_PATH, DEFAULT_SETTINGS)
	if fresh and OS.has_feature("mobile"):
		# Phones: the 1280x720 layout is a few inches tall, so text starts larger.
		settings["text_scale"] = 1.4
	_use_slot(clampi(int(settings.get("slot", 1)), 1, SLOTS))

## Time played on the thread in use (profile.playtime, seconds) ticks while
## the game runs; it is written with every profile save and on quit.
func _process(delta: float) -> void:
	if not profile.is_empty():
		profile["playtime"] = float(profile.get("playtime", 0.0)) + delta

func _notification(what: int) -> void:
	# Closing the window, or (mobile) the app going to the background, where it
	# may be killed without warning.
	if (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED) and not profile.is_empty():
		save_profile()

## "3h 12m" / "12m" / "under a minute".
static func playtime_text(seconds: float) -> String:
	var m := int(seconds / 60.0)
	if m < 1:
		return "under a minute"
	@warning_ignore("integer_division")
	return "%dh %02dm" % [m / 60, m % 60] if m >= 60 else "%dm" % m

## Overall progress (0..100): Chronicle chapters cleared and achievements earned.
static func progress_of(p: Dictionary) -> int:
	var db := ContentDB.db()
	var story: Dictionary = p.get("story", {})
	var ch := float((story.get("cleared", []) as Array).size()) / maxf(1.0, db.chapter_order.size())
	var ach := float((p.get("achievements", {}) as Dictionary).size()) / maxf(1.0, db.achievement_order.size())
	return clampi(int(round(100.0 * (ch + ach) * 0.5)), 0, 100)

# ------------------------------------------------------------ save slots ---

## Slot 1 keeps the original file names, so saves from before slots existed
## become slot 1.
## Debug builds (the editor, debug exports) get a testing thread in the last
## slot once: everything bought, every chapter cleared, every achievement,
## upgrade and cosmetic, plenty of Legacy and Shards. Never in release builds
## or smoke runs; severing it keeps it gone (settings.test_slot_made).
func _maybe_test_slot() -> void:
	if not OS.is_debug_build() or _prefix != "" or bool(settings.get("test_slot_made", false)):
		return
	settings["test_slot_made"] = true
	save_settings()
	if slot_exists(SLOTS) or current_slot() == SLOTS:
		return
	_write(profile_path(SLOTS), test_profile())

## A profile with everything unlocked (see _maybe_test_slot).
static func test_profile() -> Dictionary:
	var db := ContentDB.db()
	var p: Dictionary = DEFAULT_PROFILE.duplicate(true)
	p["name"] = "Testing: Everything Unlocked"
	var unl: Array = []
	for u: Dictionary in db.unlocks.values():
		var ranks: Array = u.get("ranks", [])
		for i in maxi(1, ranks.size()):
			unl.append(String(u["id"]))
	p["unlocked"] = unl
	var now := Time.get_unix_time_from_system()
	var got := {}
	for id: String in db.achievements:
		got[id] = now
	p["achievements"] = got
	var best := {}
	for ch: String in db.chapter_order:
		best[ch] = Chronicle.total_souls(ch)
	p["story"] = {"cleared": (db.chapter_order as Array).duplicate(), "best": best}
	p["discovered"] = (db.upgrade_order as Array).duplicate()
	var cosm: Array = []
	for c: Dictionary in Abyss.data()["cosmetics"]:
		cosm.append(String(c["id"]))
	p["cosmetics"] = cosm
	p["legacy"] = 9999
	p["legacy_total"] = 9999
	p["shards"] = 9999
	p["abyss_best"] = 30
	p["runs"] = 1
	p["wins"] = 1
	p["machines_won"] = (db.machines.keys() as Array).duplicate()
	p["played"] = int(now)
	return p

## Per-thread "seen it" flags (the How to Play offer, the Play the Odds
## tour): kept in the profile, so a new or severed thread offers them again.
const THREAD_FLAGS := ["tutorial_done", "tileset_tour_done", "tileset_tour_offered"]

func thread_flag(p_name: String) -> bool:
	return bool(profile.get(p_name, false))

func set_thread_flag(p_name: String, on: bool = true) -> void:
	profile[p_name] = on
	save_profile()

## Threads played before the flags moved here keep them (from the old
## shared settings), so nobody is offered the tutorial again; fresh threads
## start without them.
func _migrate_thread_flags() -> void:
	var played := int(profile.get("runs", 0)) > 0 or float(profile.get("playtime", 0.0)) > 60.0 \
		or int(profile.get("legacy_total", 0)) > 0 or not (profile.get("story", {}) as Dictionary).is_empty()
	if not played:
		return
	for f: String in THREAD_FLAGS:
		var legacy := f == "tileset_tour_done" and bool(settings.get("deck_tour_done", false))
		if not profile.has(f) and (bool(settings.get(f, false)) or legacy):
			profile[f] = true

func profile_path(n: int) -> String:
	return "user://%sprofile%s.save" % [_prefix, "" if n == 1 else "_%d" % n]

func run_path(n: int) -> String:
	return "user://%srun%s.save" % [_prefix, "" if n == 1 else "_%d" % n]

func current_slot() -> int:
	return clampi(int(settings.get("slot", 1)), 1, SLOTS)

func _use_slot(n: int) -> void:
	PROFILE_PATH = profile_path(n)
	RUN_PATH = run_path(n)
	profile = _load_dict(PROFILE_PATH, DEFAULT_PROFILE)
	if String(profile.get("name", "Save %d" % n)) == "Save %d" % n:
		profile["name"] = default_name(n)
	_migrate_thread_flags()

const ROMAN := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

## Saves are "Threads of Fate": slot n's default name is "Thread <roman n>"
## (old "Save n" defaults are renamed on load).
func default_name(n: int) -> String:
	return "Thread %s" % (ROMAN[n] if n < ROMAN.size() else str(n))

## The display name stored in a profile (old "Save n" defaults read as threads).
func _slot_name(p: Dictionary, n: int) -> String:
	var nm := String(p.get("name", ""))
	return default_name(n) if nm == "" or nm == "Save %d" % n else nm

func slot_exists(n: int) -> bool:
	return FileAccess.file_exists(profile_path(n))

## A slot's summary without switching to it ({} when empty).
func slot_info(n: int) -> Dictionary:
	if n == current_slot():
		return _info(profile, has_run(), n)
	if not slot_exists(n):
		return {}
	var data: Variant = _read(profile_path(n))
	if not (data is Dictionary):
		return {"name": default_name(n), "damaged": true}
	return _info((data as Dictionary).get("data", {}), FileAccess.file_exists(run_path(n)), n)

func _info(p: Dictionary, run: bool, n: int) -> Dictionary:
	var story: Dictionary = p.get("story", {})
	return {"name": _slot_name(p, n), "legacy": int(p.get("legacy", 0)), "runs": int(p.get("runs", 0)),
		"wins": int(p.get("wins", 0)), "chapters": (story.get("cleared", []) as Array).size(),
		"achievements": (p.get("achievements", {}) as Dictionary).size(), "played": int(p.get("played", 0)), "run": run,
		"tilesets": maxi(1, (p.get("tilesets", p.get("decks", [])) as Array).size()),
		"playtime": float(p.get("playtime", 0.0)), "progress": progress_of(p)}

## Switches to slot n (creating it when empty). The open run is dropped from
## memory; it stays saved in its own slot.
func switch_slot(n: int) -> void:
	n = clampi(n, 1, SLOTS)
	save_profile()
	settings["slot"] = n
	save_settings()
	_use_slot(n)
	if not slot_exists(n):
		save_profile()
	Game.run = null

func rename_slot(n: int, p_name: String) -> void:
	p_name = p_name.strip_edges().left(24)
	if p_name == "":
		return
	if n == current_slot():
		profile["name"] = p_name
		save_profile()
		return
	var data: Variant = _read(profile_path(n))
	if data is Dictionary:
		var p: Dictionary = (data as Dictionary).get("data", {})
		p["name"] = p_name
		_write(profile_path(n), p)

## Copies slot `from` (profile and run) into the empty slot `to`.
func copy_slot(from: int, to: int) -> bool:
	if from == to or slot_exists(to) or not slot_exists(from):
		return false
	if from == current_slot():
		save_profile()
	var data: Variant = _read(profile_path(from))
	if not (data is Dictionary):
		return false
	var p: Dictionary = ((data as Dictionary).get("data", {}) as Dictionary).duplicate(true)
	p["name"] = "%s (copy)" % _slot_name(p, from)
	_write(profile_path(to), p)
	if FileAccess.file_exists(run_path(from)):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(run_path(from)), ProjectSettings.globalize_path(run_path(to)))
	return true

## Deletes a slot that is not the one in use.
func delete_slot(n: int) -> bool:
	if n == current_slot() or not slot_exists(n):
		return false
	for path in [profile_path(n), run_path(n)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return true

## Severs a thread: deletes slot n, even the one in use. Severing the thread
## in use follows the first remaining thread, or (none left) a fresh Thread I.
func sever_slot(n: int) -> void:
	if n != current_slot():
		delete_slot(n)
		return
	for path in [profile_path(n), run_path(n)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.run = null
	var next := 1
	for k in range(1, SLOTS + 1):
		if slot_exists(k):
			next = k
			break
	settings["slot"] = next
	save_settings()
	_use_slot(next)
	if not slot_exists(next):
		save_profile()

func first_empty_slot() -> int:
	for n in range(1, SLOTS + 1):
		if not slot_exists(n):
			return n
	return -1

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
	profile["played"] = int(Time.get_unix_time_from_system())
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
