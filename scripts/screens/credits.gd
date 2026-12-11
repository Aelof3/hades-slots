extends ScreenBase

func setup(_args: Dictionary) -> void:
	build("Credits", 800, "Those who built the Underworld's newest game of chance.")
	for line in [
		[UI.GAME_NAME, "A roguelike where you, Hades, gamble with the souls of the dead. Not a gambling game: no real money, nothing to buy."],
		["Design", "Built from the project's design documents (flow.md, upgrades.md, claude_prompt.md)."],
		["Art", "Generated pixel-art layers and symbol sheets supplied with the project (output/imagegen)."],
		["Procedural art", "Souls, portals, pipes and chutes are drawn in code as replaceable placeholders."],
		["Audio", "All sound effects and the ambient drone are synthesised at runtime."],
		["Engine", "Godot Engine 4 (MIT licence). godotengine.org"],
	]:
		body.add_child(UI.label(String(line[0]), 20, UI.GOLD, true))
		var l := UI.label(String(line[1]), 15)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
