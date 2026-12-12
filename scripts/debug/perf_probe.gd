extends Node
## Performance probe: frame-time, GPU time, draw calls and node counts per
## scene, plus an ablation pass that hides one subsystem at a time on the
## gameplay screen to show what each costs.
##   godot --path . -- --smoke --perf [--size=1280x720]
## Uncapped (vsync off, no FPS cap) so frame times are real.
var main: Node
var _vp: RID

func _ready() -> void:
	_run.call_deferred()

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

## Samples `seconds` of frames: mean/p95 CPU frame ms, mean GPU ms, draw calls.
func sample(label: String, seconds: float = 2.0) -> Dictionary:
	await wait(0.3)
	var frames: Array[float] = []
	var gpu := 0.0
	var draws := 0.0
	var proc := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < int(seconds * 1e6):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var n := maxf(1, frames.size())
	var sorted := frames.duplicate()
	sorted.sort()
	var mean := 0.0
	for f in frames:
		mean += f
	mean /= n
	var p95: float = sorted[int(sorted.size() * 0.95)] if not sorted.is_empty() else 0.0
	var worst := 0.0
	var worst_at := 0
	for i in frames.size():
		if frames[i] > worst:
			worst = frames[i]
			worst_at = i
	if worst > 50.0:
		print("PERF   !! hitch in '%s': %.0fms at frame %d of %d" % [label, worst, worst_at, frames.size()])
	var r := {"label": label, "fps": 1000.0 / maxf(mean, 0.001), "ms": mean, "p95": p95, "gpu": gpu / n, "proc": proc / n,
		"draws": draws / n, "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)}
	print("PERF %-28s fps %6.0f  frame %6.2fms  p95 %6.2fms  gpu %6.2fms  process %5.2fms  draws %6.0f  nodes %5d" % [
		label, r["fps"], r["ms"], r["p95"], r["gpu"], r["proc"], r["draws"], int(r["nodes"])])
	return r

func _run() -> void:
	Persist.settings["master"] = 0.1
	Persist.settings["tutorial_done"] = true
	Persist.settings["anim_speed"] = 1.0
	Prefs.apply_all()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	await wait(0.5)
	main.show_screen("menu")
	await wait(1.0)
	await sample("menu")
	var tb := Time.get_ticks_usec()
	main.show_screen("codex", {"back": "menu"})
	print("PERF build codex screen: %.1fms" % ((Time.get_ticks_usec() - tb) / 1000.0))
	await wait(0.5)
	tb = Time.get_ticks_usec()
	main.current.call("_open", "upgrades")
	print("PERF open codex upgrades page: %.1fms" % ((Time.get_ticks_usec() - tb) / 1000.0))
	await RenderingServer.frame_post_draw
	print("PERF   ...until drawn: %.1fms" % ((Time.get_ticks_usec() - tb) / 1000.0))
	for pg: String in ["rules", "tiles", "machines"]:
		tb = Time.get_ticks_usec()
		main.current.call("_open", pg)
		await RenderingServer.frame_post_draw
		print("PERF open codex %s until drawn: %.1fms" % [pg, (Time.get_ticks_usec() - tb) / 1000.0])
	main.show_screen("underworld", {"back": "menu"})
	await wait(0.3)
	tb = Time.get_ticks_usec()
	main.show_screen("tileset", {"back": "menu"})
	await RenderingServer.frame_post_draw
	print("PERF open play the odds until drawn: %.1fms" % ((Time.get_ticks_usec() - tb) / 1000.0))
	main.show_screen("codex", {"back": "menu"})
	await wait(0.3)
	main.current.call("_open", "upgrades")
	await sample("codex upgrades")
	main.show_screen("setup")
	await sample("setup")
	Game.new_run("judgment", "mortal", "none", 2024, true)
	main.go_to_run()
	await wait(0.8)
	Game.begin_round()
	main.current.call("_sync_phase")
	await wait(1.5)
	var g: Node = main.current
	var stage: Stage = g.get("stage")
	await sample("game idle 3x1")
	g.call("_on_spin_pressed")
	await sample("game spinning+reveal", 3.0)
	await wait(2.0)
	await sample("game result idle")
	# Ablation: hide one subsystem at a time on the idle gameplay screen.
	var parts := {
		"hades rig": stage.hades, "hand fire": stage.hand_fx, "portals": null, "soul stream": stage.stream,
		"ironworks": stage.iron, "foreground motes": stage.fore, "line overlay": stage.lines, "machine+reels": stage.machine,
		"hud": g.get("hud"), "background": stage.bg,
	}
	var base := await sample("ablation baseline")
	for k: String in parts:
		var nodes: Array = []
		if k == "portals":
			nodes = stage.portals.values()
		elif k == "machine+reels":
			nodes = [stage.machine, stage.reel_layer]
		else:
			nodes = [parts[k]]
		for nd: Variant in nodes:
			(nd as CanvasItem).visible = false
		var r := await sample("  without " + k, 1.5)
		print("PERF     -> %s saves %.2fms cpu, %.2fms gpu, %d draws" % [k, float(base["ms"]) - float(r["ms"]), float(base["gpu"]) - float(r["gpu"]), int(float(base["draws"]) - float(r["draws"]))])
		for nd: Variant in nodes:
			(nd as CanvasItem).visible = true
	# Big machine.
	var rr := Game.run.round
	# A real machine grows between rounds, never with a result pending.
	rr.pending = {}
	while rr.wheels.size() < 10:
		rr.wheels.append(rr.wheels[0].duplicate(true))
		rr.stops.append(0)
	Game.run.charges["perf_rows"] = 5
	for i in 4:
		Game.run.upgrades.append({"id": "wider_window", "targets": {}})
	g.call("_sync_machine")
	await wait(1.0)
	await sample("game idle 10x5")
	g.call("_on_spin_pressed")
	await sample("10x5 spinning+reveal", 4.0)
	# Boon modal and forge.
	await wait(3.0)
	get_tree().quit()
