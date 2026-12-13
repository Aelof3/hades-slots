class_name TipJar
extends Control
## The main menu's "Buy the dev a drink" dialog: a few words, then a card per drink (its name, a
## line about it, and its price in the player's own currency, from the App Store). Tapping one
## buys it through Tips; a thank-you (or what went wrong) shows underneath. Back / Esc closes it
## (it holds a UI.dim_overlay, so UI.close_top_modal treats it as a dialog).

var _status: Label
var _prices := {}     # product id -> its card's price label
var _first: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.dim_overlay())
	var v := UI.vbox(14)
	v.add_child(UI.heading("Buy the dev a drink", 30))
	var about := UI.label("Gambling Below Rock Bottom is free, with no ads and nothing locked away behind a price. If you've enjoyed your time judging souls, you can buy me a drink. Every one is a real thank-you, and it helps me keep making the game.", 16)
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size.x = 860
	v.add_child(about)
	v.add_child(UI.divider(600))
	var row := UI.hbox(20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for d: Dictionary in Tips.DRINKS:
		row.add_child(_card(d))
	v.add_child(row)
	_status = UI.label("", 16, UI.GOLD)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size.y = 26
	v.add_child(_status)
	var close := UI.button("Close", close_jar, 160)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(close)
	UI.center_in(self, UI.skinned(v, "modal_frame"))
	Tips.prices_changed.connect(_show_prices)
	Tips.thanked.connect(_on_thanked)
	Tips.failed.connect(_on_failed)
	Tips.open_store()
	_show_count()
	_first.grab_focus.call_deferred()


func close_jar() -> void:
	queue_free()


func _card(d: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Drink_" + str(d.name).replace(" ", "")
	b.custom_minimum_size = Vector2(296, 230)
	b.tooltip_text = "%s: %s" % [d.name, d.blurb]
	ControlFeedback.attach(b)
	var words := UI.vbox(6)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 14
	words.offset_right = -14
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(words)
	# One chalice per size of drink.
	var cups := UI.hbox(2)
	cups.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in int(d.cups):
		var cup := UI.icon_rect(UI.tex("res://assets/icons/extra/chalice.png"), 56)
		cup.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		cups.add_child(cup)
	words.add_child(cups)
	var title := UI.heading(str(d.name), 22)
	words.add_child(title)
	var blurb := UI.label(str(d.blurb), 15, UI.DIM)
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(blurb)
	var cost := UI.number(Tips.price(str(d.id)), 24, UI.GOLD, 5)
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_child(cost)
	for child in words.get_children():
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prices[d.id] = cost
	b.pressed.connect(_buy.bind(str(d.id)))
	if _first == null:
		_first = b
	return b


func _buy(id: String) -> void:
	if Tips.busy:
		return
	Sfx.play("ui")
	_status.text = "Opening the App Store..."
	Tips.buy(id)


func _show_prices() -> void:
	for id: String in _prices:
		(_prices[id] as Label).text = Tips.price(id)


func _show_count() -> void:
	var n := Tips.drinks()
	_status.text = "" if n == 0 else ("You've bought me a drink. Cheers!" if n == 1 else "You've bought me %d drinks. Cheers!" % n)


func _on_thanked(_id: String) -> void:
	Sfx.play("achievement")
	_status.text = "Thank you so much, cheers! It means a lot."


func _on_failed(message: String) -> void:
	_status.text = message
	if message == "":
		_show_count()
