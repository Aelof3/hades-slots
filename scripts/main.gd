extends Control
## Root: swaps full-screen screens and shows global toasts/achievements.

const SCREENS := {
	"splash": "res://scripts/screens/splash_screen.gd",
	"menu": "res://scripts/screens/main_menu.gd",
	"setup": "res://scripts/screens/run_setup.gd",
	"game": "res://scripts/screens/gameplay.gd",
	"shop": "res://scripts/screens/forge.gd",
	"run_end": "res://scripts/screens/run_end.gd",
	"underworld": "res://scripts/screens/underworld.gd",
	"achievements": "res://scripts/screens/achievements_screen.gd",
	"codex": "res://scripts/screens/codex.gd",
	"settings": "res://scripts/screens/settings_screen.gd",
	"credits": "res://scripts/screens/credits.gd",
	"chronicle": "res://scripts/screens/chronicle_screen.gd",
	"tileset": "res://scripts/screens/tileset_screen.gd",
	"saves": "res://scripts/screens/saves_screen.gd",
	"cutscene": "res://scripts/screens/cutscene.gd",
}

var current: Control = null
var current_name := ""
var _toast_box: VBoxContainer
var _ach_queue: Array = []
var _ach_busy := false

func _ready() -> void:
	theme = UI.theme()
	_toast_box = VBoxContainer.new()
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.offset_left = -220
	_toast_box.offset_right = 220
	_toast_box.offset_top = 60
	_toast_box.custom_minimum_size = Vector2(440, 0)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_box)
	add_child(FocusAura.new())
	add_child(CursorManager.new())
	Game.toast.connect(show_toast)
	Game.achievements_unlocked.connect(_on_achievements)
	Prefs.changed.connect(_on_prefs_changed)
	for w in Persist.load_warnings:
		show_toast(w)
	var args := OS.get_cmdline_user_args()
	if args.has("--smoke"):
		var drv := "res://scripts/debug/smoke_driver.gd"
		if args.has("--fx-preview"):
			drv = "res://scripts/debug/fx_preview.gd"
		elif args.has("--sizzle"):
			drv = "res://scripts/debug/sizzle_reel.gd"
		elif args.has("--perf"):
			drv = "res://scripts/debug/perf_probe.gd"
		elif args.has("--wager-probe"):
			drv = "res://scripts/debug/wager_probe.gd"
		elif args.has("--screens"):
			drv = "res://scripts/debug/screen_preview.gd"
		var d: Node = load(drv).new()
		d.set("main", self)
		add_child(d)
	show_screen("splash")

func _on_prefs_changed() -> void:
	UI.rebuild_theme()
	theme = UI.theme()

func show_screen(name: String, args: Dictionary = {}) -> void:
	if current != null:
		current.queue_free()
		remove_child(current)
	var script: GDScript = load(SCREENS[name])
	current = script.new()
	current_name = name
	current.set("main", self)
	add_child(current)
	move_child(current, 0)
	current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if current.has_method("setup"):
		current.call("setup", args)
	ControlFeedback.reveal(current)

## Routes to the right screen for the current run phase.
func go_to_run() -> void:
	if Game.run == null:
		show_screen("menu")
		return
	match Game.phase():
		RunState.Phase.SHOP:
			show_screen("shop")
		RunState.Phase.RUN_DEFEAT, RunState.Phase.RUN_VICTORY:
			show_screen("run_end")
		_:
			show_screen("game")

func show_toast(text: String) -> void:
	var p := UI.skinned(UI.label(text, 15, UI.TEXT), "panel_square")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_child(p)
	var tw := create_tween()
	tw.tween_interval(2.8)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

func _on_achievements(ids: Array) -> void:
	_ach_queue.append_array(ids)
	if not _ach_busy:
		_next_achievement()

## Achievement showpiece: a banner slides down from the top, its icon spins
## up inside a gold burst, then the name, a line of flavour and the reward.
## Several unlocks play one after another.
func _next_achievement() -> void:
	if _ach_queue.is_empty():
		_ach_busy = false
		return
	_ach_busy = true
	var id := String(_ach_queue.pop_front())
	var def: Dictionary = ContentDB.db().achievements.get(id, {})
	var card := AchievementToast.new()
	add_child(card)
	card.setup(def)
	Sfx.play("jackpot", 1.15)
	await card.finished
	_next_achievement()
