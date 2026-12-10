extends Node
## Isolated presentation regression tour: --smoke --fx-preview
var main: Node
var failures: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func snap(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/hades-fx-" + name + ".png")

func _run() -> void:
	Persist.settings["master"] = 0.1
	Persist.settings["anim_speed"] = 1.0
	Prefs.apply_all()
	Game.new_run("judgment", "mortal", "none", 2024, true)
	main.show_screen("game")
	Game.begin_round()
	main.current.call("_sync_phase")
	await wait(0.4)
	var stage: Stage = main.current.stage
	stage.charge(12)
	await wait(0.15)
	await snap("charge")
	await wait(0.7)
	var result := {"saved": 12, "refunded": 3, "grace": 18, "rescued_t": 3, "effects_triggered": ["a", "b", "c", "d", "e"],
		"ev": {"e_pct": 100, "e": 3, "t": 0, "a": 0, "rest": "asphodel", "wild_used": true,
		"symbols": ["elysium", "wild", "elysium"], "label": "Full Salvation"}}
	stage.hades.react(result)
	stage.slam(3, [])
	stage.flow.send("elysium", 6, 2.0)
	stage.flow.send("asphodel", 3, 2.0)
	stage.flow.send("tartarus", 3, 2.0)
	stage.effect_hit("MERCIFUL HAND - 3 SOULS RESCUED", UI.CYAN, 1)
	await wait(0.18)
	await snap("salvation")
	await wait(0.6)
	await snap("souls")
	await wait(0.85)
	await snap("destinations")
	while stage.flow.busy():
		await get_tree().process_frame
	for route in stage.flow.destinations:
		if stage.flow._point(route, 1.0).distance_to(stage.flow.destinations[route]) > 0.1:
			failures.append("route endpoint mismatch: " + route)
	# Stress bounded emission and accessibility paths.
	for i in 100:
		stage.impact.burst(Vector2(640, 360), UI.GOLD, 3)
	if stage.impact.particles.size() > ImpactFX.MAX_PARTICLES:
		failures.append("particle cap exceeded")
	Persist.settings["reduced_motion"] = true
	Persist.settings["reduced_flashes"] = true
	stage.slam(3, [])
	await wait(3)
	if not stage.impact.captions.is_empty():
		failures.append("floating numbers failed to expire")
	if not stage.impact.particles.is_empty() or not stage.impact.rings.is_empty():
		failures.append("effects failed to expire")
	Persist.settings["reduced_motion"] = false
	Persist.settings["reduced_flashes"] = false
	stage.finale(true)
	await wait(0.2)
	await snap("victory")
	print("FX PREVIEW OK" if failures.is_empty() else str(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
