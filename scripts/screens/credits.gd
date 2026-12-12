extends ScreenBase

func setup(_args: Dictionary) -> void:
	build("Credits", 800, "Those who built the Underworld's newest game of chance.")
	for line in [
		[UI.GAME_NAME, "A roguelike where you, Hades, gamble with the souls of the dead. Not a gambling game: no real money, nothing to buy."],
		["Project lead", "Richard Folea: vision, design, direction and every playtest."],
		["Development", "Claude, by Anthropic: code, systems, effects and balance."],
		["Image generation", "ChatGPT, by OpenAI: the art, from the machines and Hades to the Chronicle's cutscenes."],
		["Music", "Gemini, by Google: the soundtrack."],
		["Fonts", "Cinzel and Crimson Pro (SIL Open Font License)."],
		["Engine", "Godot Engine 4 (MIT licence). godotengine.org"],
	]:
		var h := UI.label(String(line[0]), 20, UI.GOLD, true)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(h)
		var l := UI.label(String(line[1]), 15)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
