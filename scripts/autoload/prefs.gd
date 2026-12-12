extends Node
## Applies settings (audio buses, window, scaling) and owns the remappable
## input actions. Gameplay never reads animation settings: only presentation does.

signal changed

const ACTIONS := {
	"spin": {"label": "Spin (collects first)", "keys": [KEY_SPACE, KEY_ENTER]},
	"collect": {"label": "Collect", "keys": [KEY_E]},
	"wager": {"label": "Wager against the Fates", "keys": [KEY_W]},
	"inspect": {"label": "Inspect wheels", "keys": [KEY_I, KEY_TAB]},
	"codex": {"label": "Codex", "keys": [KEY_C]},
	"pause": {"label": "Pause / back", "keys": [KEY_ESCAPE]},
	"choose_1": {"label": "Choose card 1", "keys": [KEY_1, KEY_KP_1]},
	"choose_2": {"label": "Choose card 2", "keys": [KEY_2, KEY_KP_2]},
	"choose_3": {"label": "Choose card 3", "keys": [KEY_3, KEY_KP_3]},
}
const ACTION_ORDER := ["spin", "collect", "wager", "inspect", "codex", "pause", "choose_1", "choose_2", "choose_3"]

func _ready() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")
	apply_all()

func s(key: String) -> Variant:
	return Persist.settings.get(key, Persist.DEFAULT_SETTINGS.get(key))

func set_value(key: String, value: Variant) -> void:
	Persist.settings[key] = value
	Persist.save_settings()
	apply_all()

func apply_all() -> void:
	_set_bus("Master", float(s("master")))
	_set_bus("Music", float(s("music")))
	_set_bus("SFX", float(s("sfx")))
	if not DisplayServer.get_name().begins_with("headless"):
		var want_fs := OS.has_feature("mobile") or bool(s("fullscreen"))
		var mode := DisplayServer.window_get_mode()
		var is_fs := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if want_fs != is_fs:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED)
	# Every screen is laid out on a fixed 1280x720 canvas, so the content
	# scale stays 1 (a larger one cut screens off); Text size is the setting
	# for readability. Saves that changed it are put back.
	get_tree().root.content_scale_factor = 1.0
	if float(s("ui_scale")) != 1.0:
		Persist.settings["ui_scale"] = 1.0
		Persist.save_settings()
	if OS.has_feature("mobile"):
		# 120 Hz phones would draw every animation twice as often for little
		# gain; 60 fps keeps them cooler and saves battery.
		Engine.max_fps = 60
	_apply_bindings()
	changed.emit()

func _set_bus(p_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(p_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001)

func _apply_bindings() -> void:
	var custom: Dictionary = s("bindings")
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var keys: Array = ACTIONS[action]["keys"]
		if custom.has(action):
			keys = [int(custom[action])] + keys.slice(1)
		for k: Variant in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = int(k) as Key
			InputMap.action_add_event(action, ev)

func rebind(action: String, keycode: int) -> void:
	var b: Dictionary = (s("bindings") as Dictionary).duplicate()
	b[action] = keycode
	set_value("bindings", b)

func reset_bindings() -> void:
	set_value("bindings", {})

func key_label(action: String) -> String:
	var evs := InputMap.action_get_events(action)
	if evs.is_empty():
		return "-"
	var ev := evs[0] as InputEventKey
	return OS.get_keycode_string(ev.physical_keycode) if ev else "-"

## Presentation timing multiplier: lower = faster. Never used by simulation.
func anim_time(t: float) -> float:
	if bool(s("quick_resolve")):
		return t * 0.15
	return t / maxf(0.25, float(s("anim_speed")))
