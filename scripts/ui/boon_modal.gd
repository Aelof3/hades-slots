class_name BoonModal
extends Control
## "Choose your Boon": exactly three cards, keyboard 1/2/3, gameplay dimmed
## and paused behind it. Tile-editing boons open TargetPicker with wheel previews.

signal chosen(index: int, targets: Dictionary)

var run: RunState
var _cards: Array[Button] = []
var _picker: TargetPicker = null
var _choosing := false

## compact: smaller icon and spacing, no targeting note (Forge cards); the
## card grows to fit its content either way.
static func make_card(def: Dictionary, key_label: String, scope: String, width: int = 290, hint: String = "", compact: bool = false, copies: int = 1) -> Button:
	var b := Button.new()
	b.set_meta("card", true)
	ControlFeedback.attach(b)
	b.custom_minimum_size = Vector2(width, 370)
	var rc := UI.rarity_color(String(def["rarity"]))
	b.add_theme_stylebox_override("normal", UI.skin("card_frame_plain"))
	b.add_theme_stylebox_override("hover", UI.skin("card_frame_plain", UI.HOVER_MOD))
	b.add_theme_stylebox_override("pressed", UI.skin("card_frame_plain", UI.PRESS_MOD))
	b.add_theme_stylebox_override("hover_pressed", UI.skin("card_frame_plain", UI.PRESS_MOD))
	b.add_theme_stylebox_override("disabled", UI.skin("card_frame_plain", Color(0.55, 0.52, 0.6)))
	# No focus box: the selected card's aura flares up instead (CardAura).
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var aura := CardAura.attach(b, String(def["rarity"]))
	# Family cards: the family's border over one of 20 subtle patterns
	# (CardFace) instead of the plain frame and crest.
	var face_on := CardFace.has_face(def)
	if face_on:
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			b.add_theme_stylebox_override(st, empty)
		var face := CardFace.new()
		face.setup(def)
		b.add_child(face)
		aura.frame_inset = width * CardFace.FRAME_INSET
		# Methods on the face, not lambdas: a deferred call to a freed object
		# is dropped quietly, while a lambda whose captured card was freed
		# (picking a card frees them all, then mouse_exited fires) crashes.
		var lit := face.light.bind(b)
		b.mouse_entered.connect(lit, CONNECT_DEFERRED)
		b.mouse_exited.connect(lit, CONNECT_DEFERRED)
		b.focus_entered.connect(lit)
		b.focus_exited.connect(lit)
		b.button_down.connect(face.press_look)
		b.button_up.connect(lit)
		b.ready.connect(lit)
	# Crest gem on the card's top edge, tinted by rarity (drawn separately so it
	# never stretches). Plain cards only: family faces carry their own emblem
	# (creating it unconditionally orphaned one TextureRect per family card).
	if not face_on:
		var crest := TextureRect.new()
		crest.texture = UI.ui_tex("card_crest")
		crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crest.modulate = Color.WHITE.lerp(rc, 0.55)
		crest.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		crest.offset_left = -crest.texture.get_width() / 2.0
		crest.offset_right = crest.texture.get_width() / 2.0
		crest.offset_top = 0
		crest.offset_bottom = crest.texture.get_height()
		b.add_child(crest)
	var v := UI.vbox(3 if compact else 6)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ins: Array = CardFace.insets(width) if face_on else [18.0, 36.0, 16.0]
	v.offset_left = float(ins[0])
	v.offset_right = -float(ins[0])
	v.offset_top = float(ins[1])
	v.offset_bottom = -float(ins[2])
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rar := UI.label(String(def["rarity"]).to_upper(), 13, rc, true)
	rar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(rar)
	var ic := UI.icon_rect(UI.upgrade_tex(def), (56 if face_on else 64) if compact else (76 if face_on else 88))
	v.add_child(ic)
	v.set_meta("icon", ic)
	var nm := UI.label(String(def["name"]).to_upper(), 16 if compact else 18, Color("#f0e6ff"), true)
	UI.use_display(nm)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(nm)
	v.set_meta("name", nm)
	v.add_child(UI.divider(int(width * 0.6)))
	if hint != "":
		# Combination progress: family resonance count and duets this would complete.
		var hl := UI.rich("[center]%s[/center]" % hint, 12)
		v.add_child(hl)
	var desc := UI.rich("[center]%s[/center]" % UI.upgrade_desc(def, scope, copies), 14 if width >= 200 and String(def.get("desc", "")).length() < 140 else 12)
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(desc)
	v.set_meta("desc", desc)
	if Effects.needs_targets(def) and not compact:
		var tl := UI.label("Choose targets after selecting", 12, UI.CYAN)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tl)
	if key_label != "":
		var k := UI.label(key_label, 18, UI.GOLD, true)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(k)
	for c in v.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	# Grow to fit once the text has wrapped at the card's real width.
	v.resized.connect(func() -> void: _fit_card.call_deferred(b, v, width))
	return b

## Fits the card's content inside its frame once the text has wrapped at the
## real width: first shrink the description font, then the icon, then the
## name; only if it still does not fit does the card grow taller.
static func _fit_card(b: Button, v: VBoxContainer, width: int) -> void:
	if not is_instance_valid(b) or not b.is_inside_tree():
		return
	var inner := float(width) + v.offset_right - v.offset_left
	if v.size.x < inner * 0.9:
		return
	for c in v.get_children():
		if c is RichTextLabel and (c as Control).size.x < v.size.x * 0.9:
			return
	# Names never break inside a word: shrink until the longest word fits.
	var nm0: Label = v.get_meta("name", null)
	if nm0 != null and not v.has_meta("name_fitted"):
		v.set_meta("name_fitted", true)
		var longest := ""
		for wd in nm0.text.split(" "):
			if wd.length() > longest.length():
				longest = wd
		var f := nm0.get_theme_font("font")
		var nsz := nm0.get_theme_font_size("font_size")
		while nsz > 10 and f.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, nsz).x > inner - 4.0:
			nsz -= 1
		nm0.add_theme_font_size_override("font_size", nsz)
	var room := b.size.y - v.offset_top + v.offset_bottom
	var need := v.get_combined_minimum_size().y
	if need > room + 0.5 and not Touch.enabled:
		var desc: RichTextLabel = v.get_meta("desc", null)
		var ic: Control = v.get_meta("icon", null)
		var nm: Label = v.get_meta("name", null)
		var dfs := desc.get_theme_font_size("normal_font_size") if desc != null else 0
		if desc != null and dfs > mini(UI.fs(11), 15):
			for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
				desc.add_theme_font_size_override(k, dfs - 1)
			_fit_card.call_deferred(b, v, width)
			return
		if ic != null and ic.custom_minimum_size.y > 44:
			ic.custom_minimum_size = ic.custom_minimum_size - Vector2(6, 6)
			_fit_card.call_deferred(b, v, width)
			return
		var nfs := nm.get_theme_font_size("font_size") if nm != null else 0
		if nm != null and nfs > mini(UI.fs(13), 17):
			nm.add_theme_font_size_override("font_size", nfs - 1)
			_fit_card.call_deferred(b, v, width)
			return
	# Last resort: grow (cards of a fixed height keep it where set).
	if not b.has_meta("base_h"):
		b.set_meta("base_h", b.custom_minimum_size.y)
	var h := maxf(float(b.get_meta("base_h")), need + v.offset_top - v.offset_bottom)
	if absf(h - b.custom_minimum_size.y) > 0.5:
		b.custom_minimum_size.y = h

func open(p_run: RunState) -> void:
	run = p_run
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	var t := UI.label("CHOOSE YOUR BOON", 40, Color("#ead8ff"), true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var pct := 0
	if run.round != null and run.round.target > 0:
		pct = mini(100, int(100.0 * run.round.souls / run.round.target))
	var sub := UI.label("%d%% of the souls saved  -  choose 1 boon for this round" % pct, 16, UI.DIM, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(UI.divider(560))
	var row := UI.hbox(24 if run.boon_offer.size() <= 3 else 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var db := ContentDB.db()
	for i in run.boon_offer.size():
		var def := db.upgrade(String(run.boon_offer[i]))
		# Wider with larger text (phones) so the text need not shrink.
		var grow := maxf(1.0, 0.55 + 0.45 * UI.text_scale())
		var cw := int((290 if run.boon_offer.size() <= 3 else 250) * grow)
		if Touch.enabled:
			cw = mini(int((size.x - 96.0) / run.boon_offer.size()), 400)
		var card := make_card(def, "" if Touch.enabled else "[ %d ]" % (i + 1), "boon", cw, Resonance.card_hint(run, def), false, Effects.copies_after_pick(run, String(def["id"])))
		card.custom_minimum_size.y = roundf(370.0 * grow)
		card.pressed.connect(_pick.bind(i))
		row.add_child(card)
		ControlFeedback.reveal(card, 0.12 * i)
		_cards.append(card)
	v.add_child(row)
	v.add_child(UI.banner("Boons last for this round", 15, UI.DIM))
	if run.pending_boons > 1:
		var more := UI.label("%d boons waiting" % run.pending_boons, 14, UI.CYAN)
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(more)
	UI.center_in(self, v)
	if not _cards.is_empty():
		_cards[0].grab_focus.call_deferred()
	Sfx.play("pack")

func _pick(i: int) -> void:
	if _picker != null or _choosing or i >= run.boon_offer.size():
		return
	Sfx.play("card", 1.2)
	var def := ContentDB.db().upgrade(String(run.boon_offer[i]))
	if Effects.needs_targets(def):
		_picker = TargetPicker.new()
		add_child(_picker)
		_picker.open(def, run.round.wheels)
		_picker.done.connect(func(t: Dictionary) -> void:
			_picker = null
			_choose(i, t))
		_picker.cancelled.connect(func() -> void:
			_picker = null
			_cards[i].grab_focus())
	else:
		_choose(i, {})

## The chosen card takes centre stage before the choice is applied.
func _choose(i: int, targets: Dictionary) -> void:
	_choosing = true
	var def := ContentDB.db().upgrade(String(run.boon_offer[i]))
	await UI.showcase_card(_cards[i], self, UI.rarity_color(String(def["rarity"])), _cards)
	_choosing = false
	chosen.emit(i, targets)

func _unhandled_input(event: InputEvent) -> void:
	if _picker != null:
		return
	for i in 3:
		if event.is_action_pressed("choose_%d" % (i + 1)):
			get_viewport().set_input_as_handled()
			_pick(i)
			return
	# The modal swallows other gameplay input while open.
	if event is InputEventKey and event.pressed:
		if event.is_action("spin") or event.is_action("collect") or event.is_action("wager"):
			get_viewport().set_input_as_handled()
