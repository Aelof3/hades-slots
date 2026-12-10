extends Node
## Debug: plays wagers through the real gameplay screen and logs the button.
##   godot --path . -- --smoke --wager-probe
var main: Node

func _ready() -> void:
	_run.call_deferred()

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _run() -> void:
	Persist.settings["master"] = 0.1
	Persist.settings["tutorial_done"] = true
	Persist.settings["anim_speed"] = 3.0
	Prefs.apply_all()
	for seed_v in [11, 12, 13, 14, 15, 16]:
		Game.new_run("judgment", "mortal", "none", seed_v, true)
		main.go_to_run()
		await wait(0.5)
		Game.begin_round()
		main.current.call("_sync_phase")
		await wait(0.5)
		var g: Node = main.current
		for sp in 4:
			g.call("_on_spin_pressed")
			await _idle(g)
			for k in 3:
				var btn: Button = g.get("_wager_btn")
				if not btn.visible or btn.disabled:
					break
				var before := btn.text
				var lost0 := int(Game.run.round.stats["wagers_lost"])
				var won0 := int(Game.run.round.stats["wagers_won"])
				g.call("_on_wager_pressed")
				await wait(0.12)
				var mid := "%s | %s | chip %s | bar %d | total %s" % [btn.text, (g.get("_collect_btn") as Button).text, (g.get("_chips")["wager"] as Label).text, int(g.get("_bar").pending), (g.get("_total_lbl") as Label).text]
				print("PROBE mid-flip: ", mid)
				await _idle(g)
				var won := int(Game.run.round.stats["wagers_won"]) > won0
				print("PROBE seed %d: %s -> %s  [%s]  lost %d->%d" % [seed_v, before, btn.text, "WON" if won else "LOST", lost0, int(Game.run.round.stats["wagers_lost"])])
			if g.get("_collect_btn").visible:
				g.call("_on_collect_pressed")
				await _idle(g)
			if Game.run.round == null or Game.run.round.finished or Game.phase() != RunState.Phase.READY:
				break
	get_tree().quit()

func _idle(g: Node) -> void:
	await wait(0.3)
	var n := 0
	while g.get("_busy") and n < 200:
		await wait(0.1)
		n += 1
	await wait(0.2)
