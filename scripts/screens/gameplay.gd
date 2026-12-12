extends Control
## Main gameplay screen. Reads state from Game, sends actions to Game and
## animates the results. It never decides an outcome itself.
##
## Flow: click wheels to HOLD them -> SPIN -> reels land one after another,
## winning lines trace across the grid while Souls x Mult counts up and the
## total slams -> NUDGE a wheel, WAGER with Hades (double or nothing) or
## COLLECT (pressing SPIN again collects first) -> the soul bar fills, a boon
## card at every 20%, the round ends at 100% or when the spins run out.

const P := RunState.Phase
## Mult is a reward: a regal violet (red reads as danger).
const MULT_COLOR := Color("#c58cff")
const SYM_COLORS := {
	"elysium": Color("#f4c95d"), "asphodel": Color("#b79cf2"), "tartarus": Color("#e0473f"),
	"obol": Color("#e0b04a"), "wild": Color("#c58cff"),
}

var main: Node
var stage: Stage
var hud: Control
var held: Array = []
var _busy := false
var _overlay: Control = null
var _outcome_played := ""
var _shown_pending := -1     # spin number whose pending result is on screen

# HUD widgets
var _round_lbl: Label
var _spins_lbl: Label
var _grace_lbl: Label
var _score_lbl: Label
var _bar: SoulBar
var _info: RichTextLabel
var _effects_row: HFlowContainer
var _souls_lbl: Label
var _mult_lbl: Label
var _souls_gauge: VerdictGauge
var _sigil: Control
var _wager_freeze: Dictionary = {}   # pre-wager odds/score shown while the coin flies
var _mult_gauge: VerdictGauge
var _x_lbl: Label
var _total_lbl: Label
var _breakdown: RichTextLabel
var _spin_btn: Button
var _collect_btn: Button
var _wager_btn: Button
var _agency: RichTextLabel
var _chips: Dictionary = {}     # sidebar stat chips: id -> Label
var _round_title: Label
var _tags: VBoxContainer
var _nudge_btns: Array = []   # [up, down] per wheel
var _info_panel: PanelContainer
var _agency_panel: PanelContainer
var _verdict_panel: PanelContainer
var _coach: Coach = null

func setup(_args: Dictionary) -> void:
	if not Touch.swiped.is_connected(_on_swipe):
		Touch.swiped.connect(_on_swipe)
	stage = Stage.new()
	add_child(stage)
	stage.set_backdrop(Scenery.backdrop_for(Game.run), 0.0)
	# Clicking the cabinet's lever is the same as pressing SPIN.
	stage.machine.lever_clicked.connect(func() -> void:
		if _spin_btn != null and not _spin_btn.disabled and _spin_btn.visible:
			_on_spin_pressed())
	hud = Control.new()
	hud.size = Stage.DESIGN
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.canvas.add_child(hud)
	stage.raise_hand_fx()
	_build_top_bar()
	_build_info_panel()
	_build_score_panel()
	_build_buttons()
	stage.resized.connect(_fit_edges)
	_fit_edges.call_deferred()
	Game.state_changed.connect(_on_state_changed)
	Sfx.track(Sfx.run_track(Game.run))
	if Game.run == null:
		main.show_screen("menu")
		return
	_sync_machine()
	_refresh()
	if not rs().pending.is_empty():
		_reveal_static(rs().pending)
	_sync_phase()

func _exit_tree() -> void:
	if Game.state_changed.is_connected(_on_state_changed):
		Game.state_changed.disconnect(_on_state_changed)

func _on_state_changed() -> void:
	if not is_inside_tree() or _busy:
		return
	_refresh()

func run() -> RunState:
	return Game.run

func rs() -> RoundState:
	return Game.run.round

func T(sec: float) -> float:
	return Prefs.anim_time(sec)

func _wait(sec: float) -> void:
	await get_tree().create_timer(T(sec)).timeout

# ------------------------------------------------------------- building ---

## A HUD panel framed with a gameplay-hud sheet piece (or the plain panel).
func _panel_at(content: Control, pos: Vector2, sz: Vector2, piece: String = "") -> PanelContainer:
	var p: PanelContainer
	if piece != "":
		p = PanelContainer.new()
		p.add_theme_stylebox_override("panel", UI.sbox(piece, Color.WHITE, Vector4(4, 4, 4, 4)))
		p.add_child(content)
	else:
		p = UI.panel(content, Color(UI.PANEL, 0.8))
	p.position = pos
	p.size = sz
	p.custom_minimum_size = Vector2(sz.x, sz.y)
	hud.add_child(p)
	return p

func _tip(l: Control, text: String) -> void:
	l.tooltip_text = text
	l.mouse_filter = Control.MOUSE_FILTER_PASS

func _build_top_bar() -> void:
	var h := UI.hbox(8 if Touch.enabled else 14)
	h.alignment = BoxContainer.ALIGNMENT_BEGIN
	var lead := Control.new()
	lead.custom_minimum_size = Vector2(18, 0)
	h.add_child(lead)
	_round_lbl = _rail_label(UI.GOLD)
	h.add_child(_round_lbl)
	h.add_child(_rail_star())
	_spins_lbl = _rail_label(Color("#8fe9ff"))
	_tip(_spins_lbl, "Spins left this round. Reach the soul target before they run out.")
	h.add_child(_spins_lbl)
	h.add_child(_rail_star())
	_grace_lbl = _rail_label(Color("#ffe08a"))
	_tip(_grace_lbl, "Soul Points: earned by delivering souls (winning lines, Obols, round rewards). Spend them in the Forge between rounds.")
	h.add_child(_grace_lbl)
	h.add_child(_rail_star())
	_score_lbl = _rail_label(Color("#e8dcff"))
	_tip(_score_lbl, "Total souls saved this run.")
	h.add_child(_score_lbl)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	h.add_child(UI.icon_button("btn_info", func() -> void: _open_inspector(-1), "Inspect wheels, lines and payouts [%s]" % Prefs.key_label("inspect"), 52 if Touch.enabled else 32))
	h.add_child(UI.icon_button("btn_settings", _open_pause, "Menu, settings and codex [%s]" % Prefs.key_label("pause"), 52 if Touch.enabled else 32))
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(10, 0)
	h.add_child(tail)
	if Touch.enabled:
		for l in [_round_lbl, _spins_lbl, _grace_lbl, _score_lbl]:
			l.clip_text = true
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_round_lbl.size_flags_stretch_ratio = 1.2
		_grace_lbl.size_flags_stretch_ratio = 1.25
	var p := _panel_at(h, Vector2(4, 2), Vector2(1272, 44), "hud/status_rail")
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	_rail = p
	_bar = SoulBar.new()
	_bar.position = Vector2(300, 64 if Touch.enabled else 50)
	_bar.size = Vector2(694, 40)
	hud.add_child(_bar)

const SIDE_W := 248.0

func _rail_label(color: Color) -> Label:
	var l := UI.label("", 18, color, true)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.01, 0.08, 0.95))
	return l

func _rail_star() -> Label:
	return UI.label("\u2726", 14, Color(UI.GOLD, 0.85))

## A small rounded stat pill: icon + value (tooltip explains it).
func _chip(id: String, icon: Texture2D, tip: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.darkened(0.78), 0.9)
	sb.border_color = Color(color, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 5
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	var h := UI.hbox(4)
	h.add_child(UI.icon_rect(icon, 18))
	var l := UI.number("", 15, color.lightened(0.3), 4)
	h.add_child(l)
	p.add_child(h)
	_tip(p, tip)
	_chips[id] = l
	return p

## A sidebar tool tile (hud/hold, nudge, wager): icon, caption, count.
func _tool_tile(id: String, caption: String, piece: String, tip: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.sbox(piece, Color.WHITE, Vector4(-2, -2, -2, -2)))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var ic := UI.icon_rect(UI.stex(piece + "_icon"), 26)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var cap := UI.label(caption, 12, Color("#e8dcff"), true)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Three tiles share the column: captions stop growing past 1.2x text so
	# the tray stays inside the sidebar (the counts still scale).
	cap.add_theme_font_size_override("font_size", mini(UI.fs(12), 14))
	v.add_child(cap)
	var l := UI.number("", 20, color.lightened(0.3), 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	for c in v.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	p.custom_minimum_size = Vector2(72, 78)
	_tip(p, tip)
	_chips[id] = l
	return p

func _build_info_panel() -> void:
	var v := UI.vbox(5)
	_info = UI.rich("", 12)   # story chapter line (hidden when empty)
	_info.custom_minimum_size = Vector2(SIDE_W - 20, 0)
	v.add_child(_info)
	_round_title = UI.label("", 14, UI.GOLD, true)
	_round_title.add_theme_font_size_override("font_size", UI.fs_cap(14, 1.2))
	_round_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_title.add_theme_constant_override("outline_size", 5)
	_round_title.add_theme_color_override("font_outline_color", Color(0.04, 0.01, 0.08, 0.95))
	_round_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_round_title.custom_minimum_size = Vector2(SIDE_W - 20, 0)
	v.add_child(_round_title)
	var chips := HFlowContainer.new()
	chips.alignment = FlowContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 4)
	chips.add_child(_chip("wheels", UI.tex("res://assets/icons/extra/eclipse.png"), "Wheels on the machine (up to 10).", UI.VIOLET))
	chips.add_child(_chip("rows", UI.tex("res://assets/icons/extra/lantern.png"), "Visible rows (up to 5). Every row is a payline.", UI.CYAN))
	chips.add_child(_chip("lines", UI.tex("res://assets/icons/extra/serpent.png"), "Paylines in play.", UI.GOLD))
	v.add_child(chips)
	_tags = UI.vbox(3)
	v.add_child(_tags)
	_effects_row = HFlowContainer.new()
	_effects_row.add_theme_constant_override("h_separation", 2)
	_effects_row.add_theme_constant_override("v_separation", 2)
	v.add_child(_effects_row)
	var content: Control = v
	if Touch.enabled:
		# Long condition lists and stacks of upgrades must not displace the verdict.
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(SIDE_W - 12, 184)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(v)
		content = sc
	_info_panel = _panel_at(content, Vector2(8, 54), Vector2(SIDE_W, 0), "hud/objective_panel")

## A compact one-line tag (condition / objective), full text on hover.
func _tag(text: String, tip: String, color: Color) -> Control:
	var l := UI.rich("[center][color=%s]%s[/color][/center]" % [color.to_html(false), text], 14)
	# The sidebar is a fixed column: its lines grow only so far with the text size.
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		l.add_theme_font_size_override(k, UI.fs_cap(14, 1.2))
	l.custom_minimum_size = Vector2(SIDE_W - 20, 0)
	_tip(l, tip)
	return l

func _process(_delta: float) -> void:
	if _sigil != null:
		_sigil.queue_redraw()

## The x between Souls and Mult: the sheet's gold cross over a pulsing glow
## that grows with the Mult.
func _times_sigil() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(24, 121)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var x_tex := UI.stex("hud/multiply")
	c.draw.connect(func() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		var ctr := Vector2(c.size.x * 0.5, c.size.y * 0.5)
		var heat := 0.0 if _mult_gauge == null else clampf(_mult_gauge.level, 0.0, 1.0)
		SoulArt.glow(c, ctr, 16.0 + 6.0 * heat + 2.0 * sin(t * 3.0), Color(UI.GOLD, 0.3 + 0.2 * heat))
		var sz := 22.0
		c.draw_texture_rect(x_tex, Rect2(ctr - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false))
	_sigil = c
	return c

## The total on the gold result plaque.
func _total_plate(lbl: Label) -> Control:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", UI.sbox("hud/result_plaque", Color.WHITE, Vector4(0, -6, 0, -6)))
	c.custom_minimum_size = Vector2(SIDE_W - 20, 46)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	c.add_child(lbl)
	return c

func _build_score_panel() -> void:
	var v := UI.vbox(4)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UI.sbox("hud/verdict_heading", Color.WHITE, Vector4(14, -4, 14, -4)))
	head.add_child(UI.heading("The Verdict", 16, UI.GOLD))
	head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	head.custom_minimum_size = Vector2(178, 32)
	v.add_child(head)
	_verdict_head = head
	var row := UI.hbox(2)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_souls_gauge = VerdictGauge.new().setup("SOULS", UI.CYAN, null, UI.stex("hud/souls_counter"))
	_souls_lbl = _souls_gauge.value
	_tip(_souls_gauge, "Souls: line pays, glimmers and bonuses (minus Tartarus claims).")
	row.add_child(_souls_gauge)
	row.add_child(_times_sigil())
	_mult_gauge = VerdictGauge.new().setup("MULT", MULT_COLOR, null, UI.stex("hud/multiplier_counter"))
	_mult_lbl = _mult_gauge.value
	_mult_lbl.text = "1"
	_tip(_mult_gauge, "Mult: 1 + Chorus (each extra winning line) + upgrades.")
	row.add_child(_mult_gauge)
	v.add_child(row)
	_x_lbl = UI.label("", 16, UI.GOLD, true)
	_x_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_x_lbl)
	_total_lbl = UI.number("-", 30, UI.GOLD, 8)
	_total_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_total_plate(_total_lbl))
	_breakdown = UI.rich(UI.tap("[color=#9d90bd]Spin the wheels. After a spin, click a wheel to hold it.[/color]"), 14)
	_breakdown.fit_content = false
	_breakdown.clip_contents = true
	_breakdown.scroll_active = true
	_breakdown.scroll_following = true
	_breakdown.custom_minimum_size = Vector2(SIDE_W - 20, 96)
	_breakdown.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_breakdown)
	_verdict_panel = _panel_at(v, Vector2(8, 0), Vector2(SIDE_W, 0), "hud/verdict_panel")
	# Tools: pills for holds, nudges and wager odds, plus a one-line hint.
	var tv := UI.vbox(6)
	var th := UI.hbox(5)
	th.add_child(_tool_tile("holds", "HOLDS", "hud/hold", UI.tap("Holds left this round: click a wheel before spinning to keep it in place."), UI.CYAN))
	th.add_child(_tool_tile("nudges", "NUDGES", "hud/nudge", "Nudges left this round: after a spin, shift a wheel one tile.", UI.CYAN))
	th.add_child(_tool_tile("wager", "WAGER", "hud/wager", "Wager odds: double or nothing against the Fates. Each wager lost this round lowers them by 5%, down to 0%; a win made at under 50% gives 5% back.", UI.GOLD))
	tv.add_child(th)
	_agency = UI.rich("", 15)
	_agency.custom_minimum_size = Vector2(SIDE_W - 20, 0)
	tv.add_child(_agency)
	_agency.add_theme_font_size_override("normal_font_size", UI.fs(15))
	_agency_panel = _panel_at(tv, Vector2(8, 0), Vector2(SIDE_W, 0), "hud/objective_panel")
	_stack_side.call_deferred()
	# Re-stack whenever the objective or tools change height (text, tags).
	for p: PanelContainer in [_info_panel, _agency_panel]:
		p.minimum_size_changed.connect(_queue_stack)

func _build_buttons() -> void:
	_spin_btn = Button.new()
	_spin_btn.text = "SPIN"
	ControlFeedback.attach(_spin_btn)
	UI.use_display(_spin_btn)
	_spin_btn.add_theme_font_size_override("font_size", UI.fs_cap(30))
	_spin_btn.add_theme_stylebox_override("normal", UI.sbox("hud/spin_normal"))
	_spin_btn.add_theme_stylebox_override("hover", UI.sbox("hud/spin_hover"))
	_spin_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_spin_btn.add_theme_stylebox_override("pressed", UI.sbox("hud/spin_pressed"))
	_spin_btn.add_theme_stylebox_override("hover_pressed", UI.sbox("hud/spin_pressed"))
	_spin_btn.add_theme_stylebox_override("disabled", UI.sbox("hud/spin_pressed", Color(0.6, 0.55, 0.65)))
	_spin_btn.add_theme_color_override("font_color", Color("#f4e6ff"))
	_spin_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_spin_btn.add_theme_color_override("font_focus_color", Color.WHITE)
	_spin_btn.add_theme_color_override("font_disabled_color", Color("#8d82a8"))
	_spin_btn.add_theme_constant_override("outline_size", 7)
	_spin_btn.add_theme_color_override("font_outline_color", Color(0.12, 0.0, 0.06, 0.95))
	_spin_btn.position = Vector2(500, 640)
	_spin_btn.size = Vector2(300, 62)
	# Larger text makes the plate taller: keep its bottom edge where it sits.
	_spin_btn.resized.connect(func() -> void:
		_spin_btn.position.y = 702.0 + _slack.y - _spin_btn.size.y
		_spin_btn.position.x = 650.0 - _spin_btn.size.x * 0.5)
	_spin_btn.pressed.connect(_on_spin_pressed)
	hud.add_child(_spin_btn)
	_wager_btn = UI.button("WAGER", _on_wager_pressed)
	_wager_btn.position = Vector2(300, 650)
	_wager_btn.size = Vector2(192, 44)
	_side_button(_wager_btn, UI.GOLD)
	hud.add_child(_wager_btn)
	_collect_btn = UI.button("COLLECT", _on_collect_pressed)
	_collect_btn.position = Vector2(808, 650)
	_collect_btn.size = Vector2(192, 44)
	_side_button(_collect_btn, Color("#8fe9ff"))
	hud.add_child(_collect_btn)
	if Touch.enabled:
		_spin_btn.size.y = 76
		for btn: Button in [_wager_btn, _collect_btn]:
			btn.position.y = 630
			btn.size.y = 72

var _rail: PanelContainer
## Room (design px) between the 1280x720 canvas and the screen's top (x) and
## bottom (y) edges: taller screens such as 4:3 iPads have it to spare.
var _slack := Vector2.ZERO

## Pins the status rail and sidebar to the top of the screen and the spin
## plates to the bottom, so taller screens uncramp the HUD; Hades, the
## machine and the gates stay centred with the canvas.
func _fit_edges() -> void:
	if stage == null or stage.canvas == null:
		return
	var top := maxf(0.0, stage.canvas.position.y)
	_slack = Vector2(top, maxf(0.0, stage.size.y - top - Stage.DESIGN.y))
	_rail.position.y = 2.0 - _slack.x
	# The soul bar rides just under the rail, not over Hades' head.
	# Its plaque's top lines up with the sidebar's top edge (_stack_side), so
	# both sit the same distance under the rail.
	_bar.position.y = (73.0 if Touch.enabled else 50.0) - _slack.x
	_spin_btn.position.y = 702.0 + _slack.y - _spin_btn.size.y
	for btn: Button in [_wager_btn, _collect_btn]:
		btn.position.y = (630.0 if Touch.enabled else 650.0) + _slack.y
	_queue_stack()

## The big plate's label: its size (growing a little with the text size),
## shrunk if needed to stay between the plate's end ornaments.
func _fit_spin(base: int) -> void:
	_spin_btn.set_meta("fit_base", UI.fs_cap(base))
	# The room inside the plate's padding (its end gems), not the plate width,
	# so the plate never grows past its 300 px slot between Wager and Collect.
	var sb := _spin_btn.get_theme_stylebox("normal")
	var pad := sb.get_content_margin(SIDE_LEFT) + sb.get_content_margin(SIDE_RIGHT) if sb != null else 64.0
	UI.fit_width(_spin_btn, 300.0 - pad - 28.0)
	_spin_btn.size.x = 300.0

## Wager / Collect: the menu's secondary plates with coloured engraved text.
func _side_button(b: Button, color: Color) -> void:
	UI.skin_button(b, "menu/secondary")
	b.add_theme_stylebox_override("focus", UI.sbox("menu/secondary_hover"))
	b.add_theme_font_override("font", UI.title_font())
	b.add_theme_font_size_override("font_size", UI.fs(15))
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", color.lightened(0.4))
	b.add_theme_color_override("font_focus_color", color.lightened(0.4))
	b.add_theme_constant_override("outline_size", 5)
	b.add_theme_color_override("font_outline_color", Color(0.04, 0.01, 0.08, 0.95))

## Nudge arrows above and below every reel.
func _build_nudges() -> void:
	for pair: Array in _nudge_btns:
		for b: Button in pair:
			b.queue_free()
	_nudge_btns.clear()
	for i in stage.reels.size():
		var reel := stage.reels[i]
		var px := int(clampf(reel.size.x * 0.42, 18, 26))
		if Touch.enabled:
			px = mini(46, int(reel.size.x))
		# The arrow is the direction the wheel turns: down rolls the tiles down
		# (the tile above slides in), up rolls them up (the tile below slides in).
		var up := UI.icon_button("btn_up", _on_nudge.bind(i, 1), "Nudge wheel %d up (the tile below rolls into view)" % (i + 1), px)
		var dn := UI.icon_button("btn_down", _on_nudge.bind(i, -1), "Nudge wheel %d down (the tile above rolls into view)" % (i + 1), px)
		up.position = reel.position + Vector2(reel.size.x * 0.5 - px * 0.5, -px - 2)
		dn.position = reel.position + Vector2(reel.size.x * 0.5 - px * 0.5, reel.size.y + 2)
		stage.world.add_child(up)
		stage.world.add_child(dn)
		_nudge_btns.append([up, dn])

# --------------------------------------------------------------- machine ---

## Rebuilds the cabinet for the round's wheels and rows and shows the stops.
func _sync_machine() -> void:
	if Game.run == null or rs() == null:
		return
	var r := rs()
	var rows := SpinResolver.rows(run())
	var before := stage.layout_key
	stage.set_wheels(r.wheels, rows)
	for i in stage.reels.size():
		var reel := stage.reels[i]
		if not reel.has_meta("wired"):
			reel.set_meta("wired", true)
			reel.clicked.connect(_toggle_hold)
			reel.inspect.connect(func(w: int) -> void: _open_inspector(w))
		if i < r.stops.size():
			reel.set_index(int(r.stops[i]))
		reel.held = held.has(i)
	if before != stage.layout_key or _nudge_btns.size() != stage.reels.size():
		_build_nudges()
		if before != "":
			stage.lines.show_lines(Grid.lines(r.wheels.size(), rows, SpinResolver.patterns(run())), 3.0)

func _toggle_hold(i: int) -> void:
	if _busy or _overlay != null or Game.phase() != P.READY or rs().finished:
		return
	if not _coach_allows("hold:%d" % i):
		return
	if held.has(i):
		held.erase(i)
		Sfx.play("release")
	elif not SpinResolver.can_hold_yet(run()):
		main.show_toast("Spin first: a hold keeps a wheel from your last spin.")
		Sfx.play("deny")
		return
	elif SpinResolver.chained_wheels(run()).has(i):
		main.show_toast("Chains of Tartarus bind that wheel: it cannot be held.")
		Sfx.play("chains")
		return
	else:
		if held.size() >= SpinResolver.holds_left(run()):
			main.show_toast("No holds left this round." if SpinResolver.holds_left(run()) == 0 else "You can hold %d wheel(s) this round." % SpinResolver.holds_left(run()))
			Sfx.play("deny")
			return
		if held.size() + 1 >= rs().wheels.size():
			main.show_toast("At least one wheel must spin.")
			Sfx.play("deny")
			return
		held.append(i)
		Sfx.play("hold")
		stage.reel_impact(i, UI.CYAN, false)
		var r := stage.reels[i]
		stage.cast("orb", r.position + r.size * 0.5, UI.CYAN, 2, 0.4)
		@warning_ignore("integer_division")
		stage.cam_kick(0.012, -0.6 if i < stage.reels.size() / 2 else 0.6)
	for k in stage.reels.size():
		stage.reels[k].held = held.has(k)
	_refresh_buttons()

# -------------------------------------------------------------- refresh ---

func _refresh() -> void:
	if Game.run == null or rs() == null:
		return
	var r := run()
	var rnd := rs()
	var db := ContentDB.db()
	stage.set_backdrop(Scenery.backdrop_for(r))
	var title := "WAVE" if r.is_story() else "ROUND"
	_round_lbl.text = "%s %s / %s" % [title, str(rnd.index + 1), str(r.round_total())]
	if r.is_dive():
		var best := int(Persist.profile.get("abyss_best", 0))
		_round_lbl.text = "DEPTH %d%s" % [rnd.index + 1, ("  ·  BEST %d" % best) if best > 0 else ""]
	if r.is_dive():
		pass
	elif r.endless and rnd.index >= ContentDB.db().round_count():
		_round_lbl.text = "THE ABYSS \u00b7 DEPTH %d" % (rnd.index - ContentDB.db().round_count() + 1)
	elif r.endless:
		_round_lbl.text += "  \u00b7 ENDLESS"
	_spins_lbl.text = "SPINS %d / %d" % [SpinResolver.spins_left(r), SpinResolver.spins_total(r)]
	_grace_lbl.text = "SOUL POINTS %d" % r.grace
	_score_lbl.text = "SAVED %s" % UI.big(r.score)
	if Touch.enabled:
		_grace_lbl.text = "POINTS %s" % UI.short(r.grace)
		_score_lbl.text = "SAVED %s" % UI.short(r.score)
		if r.is_dive():
			_round_lbl.text = "DEPTH %d" % (rnd.index + 1)
		for l: Label in [_round_lbl, _spins_lbl, _grace_lbl, _score_lbl]:
			if l.size.x > 1:
				UI.fit_width(l, l.size.x)
	var pend := int(rnd.pending.get("score", 0)) if not rnd.pending.is_empty() else 0
	_bar.set_state(rnd.souls, rnd.target, rnd.cards_given, pend)
	(stage.portals["elysium"] as Portal).set_count(rnd.souls, rnd.target)
	(stage.portals["asphodel"] as Portal).set_count(int(rnd.stats.get("asphodel_souls", 0)))
	(stage.portals["tartarus"] as Portal).set_count(int(rnd.stats.get("claimed", 0)))
	stage.stream.intensity = clampf(float(SpinResolver.spins_left(r)) / maxf(1.0, SpinResolver.spins_total(r)), 0.1, 1.0)
	_info.text = "[color=#7fe6ff]%s[/color]" % db.chapter(r.chapter).get("title", "") if r.is_story() else ""
	_info.visible = r.is_story()
	# Diamonds frame the title only when it fits on one line with them; a
	# wrapping title drops them rather than leave one stranded on a line.
	var plain := r.round_title(rnd.index).to_upper()
	var framed := "\u2726\u00a0%s\u00a0\u2726" % plain
	var tf := _round_title.get_theme_font("font")
	var tsize := _round_title.get_theme_font_size("font_size")
	_round_title.text = framed if tf.get_string_size(framed, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize).x <= _round_title.custom_minimum_size.x else plain
	(_chips["wheels"] as Label).text = str(rnd.wheels.size())
	(_chips["rows"] as Label).text = str(SpinResolver.rows(r))
	(_chips["lines"] as Label).text = str(SpinResolver.line_count(r))
	for ch2 in _tags.get_children():
		ch2.queue_free()
	for cid in rnd.conditions:
		var cd: Dictionary = db.conditions[cid]
		if cid == "still_waters":
			continue
		var mark := ""
		if String(cd["desc"]).contains("marked"):
			mark = " - wheel %d" % (int(rnd.cond_params.get("marked_wheel", 0)) + 1)
		_tags.add_child(_tag("%s[b]%s[/b]%s" % [UI.condition_img(String(cid), 22), cd["name"], mark], "%s\n%s" % [cd["desc"], cd["decision"]], UI.CYAN))
	var o := rnd.objective
	if not o.is_empty():
		var st: String = {"active": "[color=#b79cf2]Goal[/color]", "done": "[color=#8be38b]Done[/color]", "failed": "[color=#e0473f]Missed[/color]"}[String(o["status"])]
		_tags.add_child(_tag("%s  %s  [color=#ffe08a]+%d[/color]" % [st, o["desc"], int(o["reward"])], "Optional objective: %s (+%d Soul Points)" % [o["desc"], int(o["reward"])], Color("#c8bde6")))
	_stack_side.call_deferred()
	for ch in _effects_row.get_children():
		ch.queue_free()
	for e: Dictionary in Effects.active_effects(r):
		if e["source"] == "condition" or e["source"] == "resonance":
			continue
		var def := db.upgrade(String(e["id"]))
		if def.is_empty():
			continue
		var ic := UI.icon_rect(UI.upgrade_tex(def), 24)
		ic.tooltip_text = "%s (%s)\n%s" % [def["name"], "this round" if e["source"] == "boon" else "this run", def["desc"]]
		ic.mouse_filter = Control.MOUSE_FILTER_PASS
		_effects_row.add_child(ic)
	_refresh_buttons()
	_update_music()

## Two spins or fewer from the end with the target out of reach: the
## running-out-of-time song takes over until the rnd resolves.
func _update_music() -> void:
	var rnd := rs()
	if rnd.finished or Game.phase() != P.READY:
		return
	var urgent := SpinResolver.spins_left(run()) <= 2 and rnd.souls < rnd.target
	if urgent and Sfx.current_track() == "gameplay":
		Sfx.track("urgent")
	elif not urgent and Sfx.current_track() == "urgent":
		Sfx.track(Sfx.run_track(Game.run))

func _refresh_buttons() -> void:
	if Game.run == null or rs() == null:
		return
	var r := run()
	var rnd := rs()
	var pending := not rnd.pending.is_empty()
	var can_act := Game.phase() == P.READY and not _busy and not rnd.finished and _overlay == null
	var left := SpinResolver.spins_left(r)
	if pending:
		# Only promise a spin when one will follow: collecting can end the
		# rnd (target reached) or stop for a boon card.
		var spins_after := left > 0 and not _collect_interrupts(rnd)
		_spin_btn.text = "COLLECT & SPIN" if spins_after else "COLLECT"
		_fit_spin(22 if spins_after else 28)
	else:
		# OVERTIME SPIN only once the player chose "Keep spinning".
		var kept := bool(rnd.counters.get("overtime_kept", false))
		_spin_btn.text = "OVERTIME SPIN" if kept else "SPIN"
		_fit_spin(24 if kept else 30)
	_spin_btn.tooltip_text = "Spin the wheels [%s]. A pending result is collected first." % Prefs.key_label("spin")
	_spin_btn.disabled = not can_act or (not pending and left <= 0)
	var score := int(rnd.pending.get("score", 0)) if pending else 0
	# While the coin is in the air the buttons keep showing the pre-wager
	# odds and amount, so nothing gives the result away early.
	if not _wager_freeze.is_empty():
		score = int(_wager_freeze["score"])
	var overtime_idle := not pending and bool(rnd.counters.get("overtime", false))
	_collect_btn.visible = pending or overtime_idle
	_collect_btn.disabled = not can_act
	_collect_btn.text = "COLLECT  +%s" % UI.big(score) if score >= 0 else "ACCEPT  %s" % UI.big(score)
	_collect_btn.tooltip_text = "Bank this result [%s]." % Prefs.key_label("collect")
	if overtime_idle:
		_collect_btn.text = "CLOSE THE JUDGMENT"
		_collect_btn.tooltip_text = "The round is won. End it now (spare spins still pay), or keep spinning in Overtime for an Overkill bonus."
	_wager_btn.visible = pending and score > 0
	var odds := SpinResolver.wager_odds(r) if _wager_freeze.is_empty() else int(_wager_freeze["odds"])
	_wager_btn.disabled = not can_act or odds <= 0
	_wager_btn.text = "WAGER  x%d  (%d%%)" % [SpinResolver.wager_multiplier(r), odds] if odds > 0 else "THE FATES REFUSE"
	if Touch.enabled:
		_wager_btn.text = "WAGER x%d\n%d%%" % [SpinResolver.wager_multiplier(r), odds] if odds > 0 else "NO WAGER"
		if overtime_idle:
			_collect_btn.text = "CLOSE THE\nJUDGMENT"
		elif pending:
			_collect_btn.text = "COLLECT\n+%s" % UI.short(score) if score >= 0 else "ACCEPT\n%s" % UI.short(score)
	# The side plates keep their 192 px slots either side of the big plate.
	for sb2: Button in [_wager_btn, _collect_btn]:
		UI.fit_width(sb2, 192.0 - 30.0)
		sb2.size.x = 192.0
	_wager_btn.tooltip_text = ("Double or nothing against the Fates [%s]: win and the result is multiplied, lose and it is gone. Every lost wager this round lowers the odds by 5%%." % Prefs.key_label("wager")) if odds > 0 else "You have lost too often: the Fates take no more wagers this round."
	var can_nudge := pending and can_act and SpinResolver.nudges_left(r) > 0 and int(rnd.pending.get("wagers", 0)) == 0
	var chained: Array = (rnd.pending.get("ev", {}) as Dictionary).get("chained", []) if pending else []
	for pi in _nudge_btns.size():
		for b: Button in _nudge_btns[pi]:
			b.visible = can_nudge and not chained.has(pi)
	var holds := SpinResolver.holds_left(r)
	for i in stage.reels.size():
		stage.reels[i].hold_hint = can_act and holds > held.size()
	_coach_update()
	if _chips.has("holds"):
		(_chips["holds"] as Label).text = "%d" % (holds - held.size())
		(_chips["nudges"] as Label).text = "%d" % SpinResolver.nudges_left(r)
		(_chips["wager"] as Label).text = "%d%%" % odds
	_agency.text = "[color=#9d90bd]%s[/color]" % UI.tap("Nudge, wager, or collect." if pending else ("Click a wheel to hold it." if holds > 0 and SpinResolver.can_hold_yet(run()) else "Spin the wheels."))

## True when banking the pending result stops play: the rnd's target is
## reached, or a boon card is earned (mirrors SpinResolver.collect).
func _collect_interrupts(rnd: RoundState) -> bool:
	if rnd.target <= 0:
		return false
	var after := maxi(0, rnd.souls + int(rnd.pending.get("score", 0)))
	if bool(rnd.counters.get("overtime", false)):
		return false   # already in Overtime: spins simply continue
	if after >= rnd.target:
		return true
	var steps := int(ContentDB.db().rules["card_steps"])
	@warning_ignore("integer_division")
	var crossed := mini(steps - 1, (after * steps) / rnd.target)
	return crossed > rnd.cards_given

var _stack_queued := false
var _verdict_head: Control

func _queue_stack() -> void:
	if not _stack_queued:
		_stack_queued = true
		(func() -> void:
			_stack_queued = false
			_stack_side()).call_deferred()

## Stacks the three sidebar panels tightly under one another.
func _stack_side() -> void:
	if _info_panel == null or _verdict_panel == null or _agency_panel == null:
		return
	# The objective sits under the status rail, the tools tray at the bottom,
	# and the Verdict fills the column between them (as in the HUD design).
	var top := (76.0 if Touch.enabled else 50.0) - _slack.x
	var bottom := 708.0 - _slack.x
	for p: PanelContainer in [_info_panel, _agency_panel]:
		p.size = Vector2(SIDE_W, 0)
		p.size = Vector2(SIDE_W, p.get_combined_minimum_size().y)
	_info_panel.position = Vector2(8, top)
	var vy := top + _info_panel.size.y + 8.0
	# The Verdict takes exactly the room between the two panels: the score
	# log has no minimum height and fills (and scrolls in) whatever is left.
	# Sizing from the log's own minimum used stale container sizes, so the
	# panel could grow under the tools tray.
	_breakdown.custom_minimum_size.y = 0.0
	if _verdict_head != null:
		_verdict_head.visible = not Touch.enabled
	var lh := float(UI.fs(14)) * 1.35
	var fixed := _verdict_fixed_height()
	# Tall screens: the tools tray drops into the spare height below (never
	# past the bottom edge) until the score log has room for two lines.
	var short := vy + fixed + 2.0 * lh + 8.0 + _agency_panel.size.y - bottom
	bottom = minf(bottom + maxf(0.0, short), 708.0 + _slack.y)
	_agency_panel.position = Vector2(8, bottom - _agency_panel.size.y)
	var room := _agency_panel.position.y - 8.0 - vy
	if _verdict_head != null and _verdict_head.visible and fixed > room:
		_verdict_head.visible = false
		fixed = _verdict_fixed_height()
	_breakdown.visible = room - fixed >= lh
	_verdict_panel.position = Vector2(8, vy)
	_verdict_panel.size = Vector2(SIDE_W, maxf(room, 0.0))

## The Verdict panel's height without its score log: frame padding plus the
## visible rows (heading, gauges, x line, total plate) and their separations,
## summed directly so it never depends on a stale container minimum.
func _verdict_fixed_height() -> float:
	var box := _verdict_panel.get_child(0) as VBoxContainer
	var sb := _verdict_panel.get_theme_stylebox("panel")
	var hgt := sb.get_minimum_size().y if sb != null else 0.0
	var shown := 0
	for c in box.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible or ctl == _breakdown:
			continue
		hgt += ctl.get_combined_minimum_size().y
		shown += 1
	return hgt + box.get_theme_constant("separation") * shown

func _set_souls(v: int, pop: bool = true) -> void:
	_souls_lbl.text = UI.big(v)
	_souls_lbl.add_theme_color_override("font_color", Color.WHITE if v >= 0 else UI.CRIMSON)
	_souls_gauge.level = clampf(log(maxf(1.0, absf(v))) / log(10.0) / 4.0, 0.0, 1.0)
	if pop:
		_pop(_souls_lbl, 1.18)
		_souls_gauge.kindle(0.6)

func _set_mult(v: float, pop: bool = true) -> void:
	_mult_lbl.text = _fmt_mult(v)
	_mult_gauge.level = clampf((v - 1.0) / 8.0, 0.0, 1.0)
	if pop:
		_pop(_mult_lbl, 1.22)
		_mult_gauge.kindle(0.8)

func _fmt_mult(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, round(v)) else "%.1f" % v

func _set_total(v: int, big: bool = false) -> void:
	_total_lbl.text = UI.big(v) if v != 0 else "0"
	_total_lbl.add_theme_color_override("font_color", UI.GOLD if v > 0 else (UI.CRIMSON if v < 0 else UI.DIM))
	_pop(_total_lbl, 1.45 if big else 1.2)

func _pop(c: Control, s: float) -> void:
	if bool(Prefs.s("reduced_motion")):
		return
	c.pivot_offset = c.size * 0.5
	var tw := create_tween()
	c.scale = Vector2.ONE * s
	tw.tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _clear_score() -> void:
	_souls_lbl.text = "0"
	_souls_lbl.add_theme_color_override("font_color", Color.WHITE)
	_mult_lbl.text = "1"
	_souls_gauge.level = 0.0
	_mult_gauge.level = 0.0
	_x_lbl.text = ""
	_total_lbl.text = "-"
	_total_lbl.add_theme_color_override("font_color", UI.DIM)

func _breakdown_text(ev: Dictionary, p: Dictionary) -> String:
	var out: PackedStringArray = []
	for b: Array in ev["breakdown"]:
		match String(b[1]):
			"souls": out.append("%s  [color=#7fe6ff]+%s[/color]" % [b[0], UI.big(int(b[2]))])
			"claim": out.append("[color=#e0473f]%s  %s claimed[/color]" % [b[0], UI.big(int(b[2]))])
			"mult": out.append("%s  [color=#d9a8ff]+%s Mult[/color]" % [b[0], _fmt_mult(float(b[2]))])
			"x": out.append("[color=#f4c95d]%s  x%s[/color]" % [b[0], _fmt_mult(float(b[2]))])
	if int(ev["wins"]) == 0 and int(ev["claims"]) == 0:
		out.append("[color=#9d90bd]No line.[/color]")
	for w: Dictionary in p.get("wager_log", []):
		out.append("[color=#f4c95d]Wager won![/color]" if bool(w["won"]) else "[color=#e0473f]Wager lost.[/color]")
	return "\n".join(out)

# ----------------------------------------------------------------- phase ---

func _sync_phase() -> void:
	if Game.run == null:
		return
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
		_overlay = null
	match Game.phase():
		P.BRIEFING:
			_show_briefing()
		P.BOON_SELECTION:
			_show_boons()
		P.ROUND_COMPLETE:
			_play_outcome("win")
		P.RUN_DEFEAT:
			_play_outcome("loss")
		P.RUN_VICTORY:
			_play_outcome("run_win")
		P.SHOP:
			main.show_screen("shop")
			return
		_:
			_spin_btn.grab_focus.call_deferred()
	_refresh()

## Hades performs the round win / loss sequence before the results panel.
func _play_outcome(kind: String) -> void:
	if _outcome_played == kind:
		_show_outcome_panel(kind)
		return
	_outcome_played = kind
	Sfx.track("round_failed" if kind == "loss" else "round_won")
	stage.finale(kind != "loss")
	# Close on Hades' face for his verdict, then pull back for the results.
	stage.cam_to(Stage.HADES_POS + Vector2(768, 200) * Stage.HADES_SCALE, 1.32, -2.0 if kind == "loss" else 1.5, 0.0, 1.3)
	match kind:
		"win": stage.hades.round_won()
		"run_win": stage.hades.run_won()
		"loss": stage.hades.round_lost()
	if kind == "loss":
		stage.hades.engulf_in(Color("#a3121a"), Color("#ff2a2a"))
	else:
		stage.hades.engulf_in(Color("#3a7bff"), Color("#9fe8ff"))
	# A won round is the round-complete music alone, no extra fanfare.
	if kind == "loss":
		Sfx.play("fail")
	_busy = true
	_refresh_buttons()
	await get_tree().create_timer(T(3.2 if kind != "win" else 2.6)).timeout
	_busy = false
	if not is_inside_tree() or Game.run == null:
		return
	_show_outcome_panel(kind)

func _show_outcome_panel(kind: String) -> void:
	stage.cam_reset(0.8)
	if kind == "win":
		_show_round_victory()
	else:
		_show_run_over()

func _set_overlay(o: Control) -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = o
	add_child(o)
	_refresh_buttons()

func _clear_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null
	_refresh_buttons()

var _gonged: RoundState = null   # the round whose briefing already rang the gong

func _show_briefing() -> void:
	stage.hades.rest()
	Sfx.track(Sfx.run_track(Game.run))
	if _gonged != rs():
		_gonged = rs()
		Sfx.play("gong", randf_range(0.95, 1.05))
	_outcome_played = ""
	held.clear()
	stage.lines.clear()
	_clear_score()
	_sync_machine()
	var db := ContentDB.db()
	var rnd := rs()
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(8)
	v.custom_minimum_size = Vector2(640, 0)
	var story := run().is_story()
	if story:
		var ch := db.chapter(run().chapter)
		v.add_child(UI.label("%s  -  %s, %s" % [String(ch["title"]).to_upper(), ch["era"], ch["place"]], 15, UI.CYAN, true))
		if rnd.index == 0:
			var intro := UI.rich("[i]%s[/i]" % ch["summary"], 15)
			intro.custom_minimum_size.x = 620
			v.add_child(intro)
		v.add_child(UI.banner("WAVE %s - %s" % [str(rnd.index + 1), run().round_title(rnd.index).to_upper()], 22))
		var wt := UI.rich("[color=#c8bde6]%s[/color]" % String((run().plan[rnd.index] as Dictionary).get("text", "")), 15)
		wt.custom_minimum_size.x = 620
		v.add_child(wt)
	else:
		v.add_child(UI.banner(("THE ABYSS - DEPTH %d" % (rnd.index + 1)) if run().is_dive() else "ROUND %s - %s" % [str(rnd.index + 1), run().round_title(rnd.index).to_upper()], 22))
	v.add_child(UI.divider())
	v.add_child(UI.rich("Souls to save: [color=#f4c95d][b]%s[/b][/color]      Spins: [color=#7fe6ff][b]%d[/b][/color]\n[color=#9d90bd]Every 20%% of the target earns a boon card for this round.[/color]" % [UI.big(rnd.target), SpinResolver.spins_total(run())], 18))
	for cid in rnd.conditions:
		var cd: Dictionary = db.conditions[cid]
		var wnote := ""
		if String(cd["desc"]).contains("marked"):
			wnote = " Marked wheel: %d." % (int(rnd.cond_params.get("marked_wheel", 0)) + 1)
		v.add_child(UI.rich("%sCondition: [b]%s[/b]\n[color=#c8bde6]%s%s[/color]\n[color=#9d90bd]%s[/color]" % [UI.condition_img(String(cid), 34), cd["name"], cd["desc"], wnote, cd["decision"]], 15))
	if not rnd.objective.is_empty():
		v.add_child(UI.rich("Optional objective: [color=#b79cf2]%s[/color] (+%d Soul Points)" % [rnd.objective["desc"], int(rnd.objective["reward"])], 15))
	if run().pending_boons > 0:
		v.add_child(UI.label("A deferred boon awaits you at the start of this round.", 14, UI.CYAN))
	if rnd.index == 0 and not story:
		v.add_child(UI.rich(UI.tap("[color=#9d90bd]Lines of 3+ matching symbols in a row pay, anywhere along a payline. Click a wheel to [color=#7fe6ff]hold[/color] it; after a spin, [color=#7fe6ff]nudge[/color] a wheel with its arrows, [color=#f4c95d]wager[/color] the result against the Fates, or collect it.[/color]"), 13))
	var h := UI.hbox(10)
	var go := UI.button("Enter the wave" if story else "Enter the round", func() -> void:
		_clear_overlay()
		Game.begin_round()
		_sync_phase(), 240)
	h.add_child(go)
	h.add_child(UI.button("Inspect wheels", func() -> void: _open_inspector(-1), 200))
	v.add_child(h)
	UI.center_in(o, UI.panel(v, Color("#1b1230", 0.97), UI.GOLD.darkened(0.3)))
	_set_overlay(o)
	go.grab_focus.call_deferred()

func _show_boons() -> void:
	if run().boon_offer.is_empty():
		RunFlow.make_boon_offer(run())
	if run().boon_offer.is_empty():
		Game.run.pending_boons = 0
		Game.run.phase = P.READY
		return
	# The world pauses behind the modal: show the true destination counts.
	for k: String in stage.portals:
		(stage.portals[k] as Portal).release()
	var m := BoonModal.new()
	_set_overlay(m)
	m.open(run())
	_coach_update.call_deferred()
	m.chosen.connect(func(i: int, t: Dictionary) -> void:
		var def := ContentDB.db().upgrade(String(run().boon_offer[i]))
		var err := Game.choose_boon(i, t)
		if err != "":
			main.show_toast(err)
			return
		_coach_did("boon")
		_breakdown.append_text("\n[color=#b79cf2]Boon: %s[/color]" % def["name"])
		stage.effect_hit("BOON: %s" % String(def["name"]).to_upper(), UI.rarity_color(String(def["rarity"])), 0)
		stage.cast("spiral", stage.machine_center(), UI.rarity_color(String(def["rarity"])), -1, 1.2)
		stage.cam_kick(0.03, 1.2)
		Sfx.play("upgrade")
		_sync_machine()
		_sync_phase())

func _show_round_victory() -> void:
	var s: Dictionary = Game.last_summary if not Game.last_summary.is_empty() else (run().history.back() if not run().history.is_empty() else {})
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(6)
	v.custom_minimum_size = Vector2(620, 0)
	v.add_child(UI.banner("WAVE JUDGED" if run().is_story() else "PROCESSION SAVED", 28))
	v.add_child(UI.divider())
	var lines: PackedStringArray = [
		"Souls saved: [color=#f4c95d][b]%s[/b][/color] / %s in %d spin%s" % [UI.big(int(s.get("souls", 0))), UI.big(int(s.get("target", 0))), int(s.get("spins", 0)), "" if int(s.get("spins", 0)) == 1 else "s"],
		"Best spin: [color=#f4c95d]%s[/color]   Lines won: %d (most at once %d, longest %d)" % [UI.big(int(s.get("best_spin", 0))), int(s.get("lines", 0)), int(s.get("max_lines", 0)), int(s.get("longest", 0))],
		"Holds %d   Nudges %d   Wagers won %d / lost %d   Claimed by Tartarus %s" % [int(s.get("holds", 0)), int(s.get("nudges", 0)), int(s.get("wagers_won", 0)), int(s.get("wagers_lost", 0)), UI.big(int(s.get("claimed", 0)))],
	]
	var rw: PackedStringArray = []
	for r: Array in s.get("rewards", []):
		rw.append("%s +%d" % [r[0], int(r[1])])
	if not rw.is_empty():
		lines.append("[color=#ffe08a]Soul Points: %s[/color]" % ", ".join(rw))
	var top: Array = s.get("top_effects", [])
	if not top.is_empty():
		lines.append("Most active effects: %s" % ", ".join(PackedStringArray(top)))
	var expiring_boons: Array = s.get("expiring", [])
	if not expiring_boons.is_empty():
		lines.append("[color=#b79cf2]Boons now expiring: %s[/color]" % ", ".join(PackedStringArray(expiring_boons)))
	v.add_child(UI.rich("\n".join(lines), 15))
	var next_idx := run().round_index
	if next_idx < run().plan.size():
		var nxt: Dictionary = run().plan[next_idx]
		var names: PackedStringArray = []
		for cid: Variant in nxt["conditions"]:
			names.append(String(ContentDB.db().conditions[cid]["name"]))
		v.add_child(UI.rich("[color=#7fe6ff]Next: %s %s, %s - %s souls in %d spins. Condition: %s[/color]" % ["Wave" if run().is_story() else ("Depth" if run().is_dive() else "Round"), str(next_idx + 1), run().round_title(next_idx), UI.big(int(nxt["target"])), int(nxt["spins"]), ", ".join(names)], 14))
	var go := UI.button("Enter the Forge of Judgment", func() -> void:
		Game.enter_forge()
		main.show_screen("shop"), 320)
	v.add_child(go)
	UI.center_in(o, UI.panel(v, Color("#1b1230", 0.97), UI.GOLD.darkened(0.2)))
	_set_overlay(o)
	go.grab_focus.call_deferred()

func _show_run_over() -> void:
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(8)
	var won := Game.phase() == P.RUN_VICTORY
	v.add_child(UI.banner("FINAL JUDGMENT PASSED" if won else "THE QUOTA WAS NOT MET", 26, UI.GOLD if won else UI.CRIMSON))
	v.add_child(UI.divider())
	var s: Dictionary = run().history.back() if not run().history.is_empty() else {}
	v.add_child(UI.label("Saved %s / %s souls" % [UI.big(int(s.get("souls", 0))), UI.big(int(s.get("target", 0)))], 18))
	var go := UI.button("View the judgment", func() -> void: main.show_screen("run_end"), 260)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(go)
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	_set_overlay(o)
	go.grab_focus.call_deferred()

# ------------------------------------------------------------------ spin ---

func _can_act() -> bool:
	return Game.phase() == P.READY and not _busy and _overlay == null and not _pause_open() and not rs().finished

func _on_spin_pressed() -> void:
	if not _can_act() or not _coach_allows("spin"):
		return
	if not rs().pending.is_empty():
		var go_on := await _do_collect()
		if not go_on or SpinResolver.spins_left(run()) <= 0:
			return
	_do_spin()

func _on_collect_pressed() -> void:
	if not _can_act() or not _coach_allows("collect"):
		return
	if rs().pending.is_empty():
		if bool(rs().counters.get("overtime", false)) and Game.close_round():
			Sfx.play("commit")
			_sync_phase()
		return
	_do_collect()

func _on_wager_pressed() -> void:
	if not _can_act() or rs().pending.is_empty() or int(rs().pending["score"]) <= 0 or not _coach_allows("wager"):
		return
	if SpinResolver.wager_odds(run()) <= 0:
		Game.toast.emit("The Fates take no more wagers this round.")
		return
	_do_wager()

## Touch gestures (Touch.swiped): a vertical swipe on a wheel after a spin
## nudges it (up = the up arrow, down = the down arrow); a downward swipe
## anywhere else on the machine pulls the lever (spin, collecting first).
func _on_swipe(start: Vector2, delta: Vector2) -> void:
	if not is_inside_tree() or _pause_open() or _overlay != null or _busy or stage == null:
		return
	if absf(delta.y) < absf(delta.x) * 1.2:
		return
	for i in stage.reels.size():
		var r: Control = stage.reels[i]
		if r.get_global_rect().has_point(start) and not rs().pending.is_empty() and SpinResolver.nudges_left(run()) > 0:
			Touch.swipe_used = true
			_on_nudge(i, 1 if delta.y < 0.0 else -1)
			return
	var m := stage.machine
	var area := Rect2(m.global_position, m.size * m.get_global_transform().get_scale())
	if delta.y > 0.0 and area.grow(30).has_point(start):
		Touch.swipe_used = true
		_on_spin_pressed()

func _on_nudge(i: int, dir: int) -> void:
	if not _can_act() or rs().pending.is_empty() or not _coach_allows("nudge:%d:%d" % [i, dir]):
		return
	_do_nudge(i, dir)

func _do_spin() -> void:
	var hold := held.duplicate()
	stage.set_wheels(rs().wheels, SpinResolver.rows(run()))
	var res := Game.spin(hold)
	if res.is_empty():
		return
	held.clear()
	await _present_spin(res["pending"])

## Reels needing a tease: the reel that could extend a line already running
## from the left (two or more matching cells in every column before it).
func _tease_columns(ev: Dictionary, spinning: Array) -> Array:
	var out: Array = []
	var cats: Array = ev["cats"]
	var cols := cats.size()
	for L: Dictionary in Grid.lines(cols, int(ev["rows"]), SpinResolver.patterns(run())):
		var cells: Array = L["cells"]
		for c in range(2, cols):
			if out.has(c) or not spinning.has(c):
				continue
			var lc: Array = []
			for k in c:
				var cell: Vector2i = cells[k]
				lc.append((cats[cell.x] as Array)[cell.y])
			var rd := Grid.read_line(lc)
			if int(rd["length"]) == c and String(rd["symbol"]) != "tartarus":
				out.append(c)
				break
	out.sort()
	return out.slice(0, 2)

func _spin_reels(stops: Array, hold: Array, ev: Dictionary, drama: bool) -> void:
	var spinning: Array = []
	for i in stage.reels.size():
		if not hold.has(i):
			spinning.append(i)
	var teases := _tease_columns(ev, spinning) if drama else []
	var pending := [0]
	var n := maxi(1, spinning.size() - 1)
	var extra := 0.0
	var k := 0
	for i in spinning:
		var reel := stage.reels[i]
		var top_type := String(Grid.tile_at(rs().wheels, stops, i, 0)["type"])
		var tease := teases.has(i)
		var hot := top_type in ["elysium", "wild"]
		var delay := T(0.06 * k)
		var dur := T((0.85 + 1.45 * float(k) / n) if drama else 0.55 + 0.12 * k) + extra
		if tease:
			extra += T(1.1)
			dur += T(1.1)
			_tension_at(delay + dur - T(1.6), i)
		pending[0] += 1
		reel.stopped.connect(func() -> void:
			pending[0] -= 1
			if tease:
				stage.tension(false)
				stage.cam_kick(0.035, 1.6 if reel.wheel_index % 2 == 0 else -1.6)
				stage.cam_to(stage.machine_center(), 1.06, 0.0, 0.0, 0.45)
			else:
				stage.cam_kick(0.007, 0.0)
			Sfx.play("slam" if tease else "stop", (0.85 + minf(reel.wheel_index, 6) * 0.08) * (1.08 if hot else 1.0))
			stage.reel_impact(reel.wheel_index, SYM_COLORS.get(top_type, UI.VIOLET), hot and tease), CONNECT_ONE_SHOT)
		reel.spin_drama(int(stops[i]), dur, 2 + mini(k, 4) + (2 if tease else 0), delay, tease)
		k += 1
	Sfx.reel_start(1.0 if drama else 1.15)
	var guard := 0.0
	var left: int = pending[0]
	while pending[0] > 0 and guard < 16.0:
		await get_tree().process_frame
		guard += get_process_delta_time()
		if pending[0] != left:
			left = pending[0]
			# Fewer wheels turning: the whir thins and slows towards the last stop.
			Sfx.reel_start(lerpf(0.82, 1.0 if drama else 1.15, float(left) / maxf(1.0, k)))
	Sfx.reel_stop()

func _tension_at(delay: float, reel_i: int) -> void:
	await get_tree().create_timer(maxf(0.05, delay)).timeout
	if is_inside_tree() and reel_i < stage.reels.size() and stage.reels[reel_i].is_spinning():
		stage.tension(true)
		var r := stage.reels[reel_i]
		var side := -1.0 if reel_i % 2 == 0 else 1.0
		# Tight, tilted close-up on the reel that could complete the line.
		stage.cam_to(r.position + r.size * 0.5, 1.24, 2.4 * side, 0.035 * side, 1.0)

func _present_spin(p: Dictionary) -> void:
	_busy = true
	_refresh_buttons()
	stage.lines.clear()
	_clear_score()
	_breakdown.text = "[b]Spin %d[/b]%s" % [int(p["spin_no"]), "  (holding %d)" % (p["held"] as Array).size() if not (p["held"] as Array).is_empty() else ""]
	for reel in stage.reels:
		reel.held = false
		reel.win_rows = []
	stage.charge(int(p["spin_no"]))
	stage.cast("bolt", stage.lever_point(), UI.VIOLET, 0, 0.3)
	# Lever pull: the view jolts back, then pushes in on the machine.
	stage.cam_kick(-0.025, -0.8)
	stage.cam_to(stage.machine_center(), 1.06, 0.0, 0.0, 0.9)
	stage.flow.send("intake", 3, T(0.6))
	for ev: Dictionary in p["events"]:
		if String(ev["type"]) == "reroll":
			await _spin_reels(ev["first"], p["held"], p["ev"], false)
			stage.effect_hit(String(ev["text"]).to_upper(), UI.CYAN, 0)
			await _wait(0.35)
	await _spin_reels(p["stops"], p["held"], p["ev"], true)
	var idx := 0
	for ev2: Dictionary in p["events"]:
		if String(ev2["type"]) == "effect":
			stage.effect_hit(String(ev2["text"]).to_upper(), UI.VIOLET, idx)
			idx += 1
	await _reveal(p, true)
	_busy = false
	Game.presentation_done()
	_refresh()

## Traces winning lines one by one while the score panel counts up, then
## slams the total. `full` = the first reveal after a spin (bigger drama).
func _reveal(p: Dictionary, full: bool) -> void:
	_shown_pending = int(p["spin_no"])
	var ev: Dictionary = p["ev"]
	var souls := 0
	var mult := 1.0
	var winners: Array = []
	var step := 0.26 if full else 0.1
	_set_mult(1.0, false)
	var i := 0
	for lw: Dictionary in ev["lines"]:
		var claim := int(lw["claim"]) > 0
		var col: Color = UI.CRIMSON if claim else SYM_COLORS.get(String(lw["paid_as"]), UI.GOLD)
		stage.lines.trace(lw["cells"], col, 0.0, T(0.24 if full else 0.12))
		if full:
			var mid := Vector2.ZERO
			for cell: Vector2i in lw["cells"]:
				mid += stage.lines.cell_center(cell.x, cell.y)
			mid /= maxf(1.0, (lw["cells"] as Array).size())
			stage.cam_to(mid, 1.1, (0.9 if i % 2 == 0 else -0.9) * (-2.5 if claim else 1.0), 0.0, 0.3)
		for cell: Vector2i in lw["cells"]:
			if cell.x < stage.reels.size():
				stage.reels[cell.x].mark_win(col, [cell.y])
			if not claim:
				winners.append(cell)
		var last: Vector2i = (lw["cells"] as Array).back()
		var at := stage.lines.cell_center(last.x, last.y) + Vector2(34, -10)
		if claim:
			souls -= int(lw["claim"])
			stage.impact.caption("-%s" % UI.big(int(lw["claim"])), at, UI.CRIMSON)
			Sfx.play("tartarus", 1.0)
			stage.shake(3.0)
		else:
			souls += int(lw["souls"])
			mult += float(lw["mult"])
			stage.impact.caption("+%s" % UI.big(int(lw["souls"])), at, col)
			Sfx.play("trigger", 1.0 + minf(i, 8) * 0.09)
			stage.impact.burst(at, col, 0.5)
		_set_souls(souls)
		_set_mult(mult)
		i += 1
		await _wait(step)
	# Combos: the shape lights up, then its bonus lands.
	var combo_names := {}
	for cb: Dictionary in ev.get("combos", []):
		combo_names[String(cb["name"])] = true
		for cell: Vector2i in cb["cells"]:
			if cell.x < stage.reels.size():
				stage.reels[cell.x].mark_win(UI.CYAN, [cell.y])
			stage.impact.burst(stage.lines.cell_center(cell.x, cell.y), UI.CYAN, 0.45)
		var cmid := Vector2.ZERO
		for cell2: Vector2i in cb["cells"]:
			cmid += stage.lines.cell_center(cell2.x, cell2.y)
		cmid /= maxf(1.0, (cb["cells"] as Array).size())
		stage.cam_to(cmid, 1.2, 1.4, 0.02, 0.3)
		stage.cam_kick(0.03, -1.0)
		souls += int(cb["souls"])
		mult += float(cb["mult"])
		_set_souls(souls)
		_set_mult(mult)
		var bits: PackedStringArray = []
		if int(cb["souls"]) > 0:
			bits.append("+%s SOULS" % UI.big(int(cb["souls"])))
		if float(cb["mult"]) > 0.0:
			bits.append("+%s MULT" % _fmt_mult(float(cb["mult"])))
		if float(cb["x"]) != 1.0:
			bits.append("x%s" % _fmt_mult(float(cb["x"])))
		stage.impact.caption("COMBO: %s" % String(cb["name"]).to_upper(), stage.machine_center() - Vector2(0, 90), UI.CYAN, true)
		stage.effect_hit("  ".join(bits), UI.CYAN, i)
		Sfx.play("combo")
		if full:
			stage.punch(0.015)
		i += 1
		await _wait(step * 1.6)
	# Glimmers, Chorus and every other bonus, in the resolver's order.
	for b: Array in ev["breakdown"]:
		if combo_names.has(String(b[0])):
			continue
		var kind := String(b[1])
		if kind == "souls" and String(b[0]) == "Glimmers":
			souls += int(b[2])
			_set_souls(souls)
			await _wait(step * 0.5)
		elif kind == "mult" and not String(b[0]).begins_with("  "):
			mult += float(b[2])
			_set_mult(mult)
			if full:
				stage.effect_hit("%s  +%s MULT" % [String(b[0]).to_upper(), _fmt_mult(float(b[2]))], MULT_COLOR, i)
				Sfx.play("trigger", 1.2 + minf(i, 8) * 0.07)
			i += 1
			await _wait(step * 0.7)
	_set_souls(int(ev["souls"]) - int(ev["claims"]))
	_set_mult(float(ev["mult"]))
	var xm := float(ev["xmult"])
	if xm != 1.0:
		for b2: Array in ev["breakdown"]:
			if String(b2[1]) == "x" and not combo_names.has(String(b2[0])):
				_x_lbl.text = "x%s  %s" % [_fmt_mult(float(b2[2])), b2[0]]
				_pop(_x_lbl, 1.5)
				if full:
					stage.punch(0.02)
					Sfx.play("slam", 1.1)
				await _wait(step * 1.2)
		_x_lbl.text = "x%s" % _fmt_mult(xm)
	var score := int(p["score"])
	if full:
		await _wait(0.12)
	_set_total(score, full)
	_breakdown.text = _breakdown_text(ev, p)
	_bar.set_state(rs().souls, rs().target, rs().cards_given, score)
	var compat := {"ev": {}}
	if score > 0:
		var tier := _tier(score, int(ev["wins"]))
		if full:
			stage.slam(tier, winners)
			stage.cam_to(stage.machine_center(), [1.0, 1.05, 1.1, 1.16][tier], [0.0, 0.0, 1.2, -1.8][tier], 0.0, 0.3)
			stage.cam_kick([0.0, 0.03, 0.05, 0.08][tier], [0.0, 0.5, -1.5, 2.5][tier])
			if tier >= 2:
				stage.cast("beam", stage.machine_center(), UI.GOLD, -1, 0.5 + 0.2 * tier)
			stage.impact.number(score, "SOULS", stage.machine_center() - Vector2(0, 40), UI.GOLD, tier >= 2)
			if tier >= 3:
				stage.impact.caption(["", "", "A GLORIOUS HARVEST", "PARADISE OPENS"][tier], stage.machine_center() - Vector2(0, 110), UI.GOLD, true)
				Sfx.play("jackpot")
		compat = {"ev": {"e_pct": 100} if tier >= 3 else {"e": 2 if tier == 2 else 1}, "saved": 6 if tier >= 3 else 1}
	elif score < 0:
		if full:
			stage.damnation(-score)
			stage.cam_to(stage.machine_center(), 1.1, -3.0, -0.05, 0.25)
			stage.cam_kick(0.04, 3.5)
			stage.cast("fire", stage.machine_center(), UI.CRIMSON, -1, 0.7)
		compat = {"ev": {"t": 3, "a": 0, "rest": "tartarus"}}
	else:
		Sfx.play("stop", 0.7)
	if full:
		stage.hades.react(compat)
		await _wait(0.5 if score > 0 else 0.35)
	# Ease back to the neutral view before the player acts.
	stage.cam_reset(0.7)

func _tier(score: int, wins: int) -> int:
	var ratio := float(score) / maxf(1.0, rs().target)
	if ratio >= 0.5 or wins >= 5:
		return 3
	if ratio >= 0.2 or wins >= 3:
		return 2
	return 1

## Re-shows a pending result without animation (after a reload).
func _reveal_static(p: Dictionary) -> void:
	var ev: Dictionary = p["ev"]
	for lw: Dictionary in ev["lines"]:
		var col: Color = UI.CRIMSON if int(lw["claim"]) > 0 else SYM_COLORS.get(String(lw["paid_as"]), UI.GOLD)
		stage.lines.trace(lw["cells"], col, 0.0, 0.05)
		for cell: Vector2i in lw["cells"]:
			if cell.x < stage.reels.size():
				stage.reels[cell.x].mark_win(col, [cell.y])
	_set_souls(int(ev["souls"]) - int(ev["claims"]), false)
	_set_mult(float(ev["mult"]), false)
	_x_lbl.text = "x%s" % _fmt_mult(float(ev["xmult"])) if float(ev["xmult"]) != 1.0 else ""
	_set_total(int(p["score"]))
	_breakdown.text = _breakdown_text(ev, p)

func _do_nudge(i: int, dir: int) -> void:
	var before := int(rs().pending["score"])
	var res := Game.nudge(i, dir)
	if res.is_empty():
		return
	_busy = true
	_refresh_buttons()
	var p: Dictionary = res["pending"]
	stage.lines.clear()
	for reel in stage.reels:
		reel.win_rows = []
	var reel := stage.reels[i]
	stage.cast("bolt", reel.position + reel.size * 0.5, UI.CYAN, 2, 0.22)
	var target := int(p["stops"][i])
	var tw := create_tween()
	var n := reel.tiles.size()
	var from := reel.offset
	var to := from + float(dir)
	Sfx.play("nudge", randf_range(0.95, 1.1))
	tw.tween_property(reel, "offset", to, T(0.28)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	reel.set_index(target if n > 0 else 0)
	Sfx.play("stop", 1.1)
	stage.reel_impact(i, UI.CYAN, false)
	var after := int(p["score"])
	await _reveal(p, after > before)
	if after > before:
		stage.impact.caption("NUDGED  +%s" % UI.big(after - before), stage.machine_center() - Vector2(0, 80), UI.CYAN, true)
	_busy = false
	_refresh()

## Hades flips Charon's coin: double (or triple) or nothing.
func _do_wager() -> void:
	var before := int(rs().pending["score"])
	_wager_freeze = {"odds": SpinResolver.wager_odds(run()), "score": before}
	var res := Game.wager()
	if res.is_empty():
		_wager_freeze = {}
		return
	_busy = true
	_refresh_buttons()
	var won := bool(res["won"])
	var coin := SpinningCoin.new()
	coin.face = UI.tile_tex("obol")
	coin.radius = 66.0
	coin.size = Vector2(240, 260)
	coin.pivot_offset = coin.size * 0.5
	coin.position = stage.machine_center() - coin.size * 0.5 - Vector2(0, 30)
	stage.world.add_child(coin)
	stage.cam_to(coin.position + coin.size * 0.5, 1.3, 2.0, 0.0, 0.8)
	stage.tension(true)
	stage.cast("spiral", coin.position + coin.size * 0.5, UI.GOLD, 1, 1.1)
	stage.impact.caption("WAGER: %s SOULS" % UI.big(before), stage.machine_center() - Vector2(0, 140), UI.GOLD, true)
	# A real toss: it spins edge over edge (ticking each time it passes
	# edge-on), slows, and lands heads for a win, tails for a loss.
	Sfx.play("flip")
	var ticks := [0]
	coin.half_turn.connect(func() -> void:
		ticks[0] += 1
		Sfx.play("tick", 0.9 + minf(ticks[0], 14) * 0.05))
	var tw := coin.toss(won, 4, T(1.7))
	await tw.finished
	stage.tension(false)
	_wager_freeze = {}
	_refresh_buttons()
	var score := int(res["score"])
	if won:
		coin.modulate = Color(1.3, 1.2, 0.8)
		coin.glow = 1.0
		# A spray of small obols bursts out from behind the big coin.
		var spray := CoinBurst.new()
		spray.position = coin.position + coin.size * 0.5
		stage.world.add_child(spray)
		stage.world.move_child(spray, coin.get_index())
		spray.burst(28 if bool(Persist.settings.get("reduced_motion", false)) else 48, 1.25 if score >= rs().target * 0.3 else 1.0)
		Sfx.play("coin")
		stage.slam(3 if score >= rs().target * 0.3 else 2, [])
		stage.cast("beam", stage.machine_center(), UI.GOLD, -1, 0.8)
		stage.cam_kick(0.09, -2.0)
		stage.impact.caption("THE FATES YIELD  x%d" % int(res["x"]), stage.machine_center() - Vector2(0, 110), UI.GOLD, true)
		if int(res.get("restored", 0)) > 0:
			stage.impact.caption("A BOLD WIN: +%d%% WAGER ODDS BACK" % int(res["restored"]), stage.machine_center() - Vector2(0, 70), UI.CYAN, false)
		Sfx.play("jackpot")
		stage.hades.react({"ev": {"e_pct": 100}, "saved": 6})
	else:
		coin.modulate = Color(1.0, 0.3, 0.3)
		stage.damnation(before - score)
		stage.cast("fire", stage.machine_center(), UI.CRIMSON, -1, 0.7)
		stage.cam_kick(0.06, 4.5)
		stage.impact.caption("THE FATES DENY YOU" if not bool(res["hedged"]) else "HEDGED: HALF KEPT", stage.machine_center() - Vector2(0, 110), UI.CRIMSON, true)
		stage.hades.react({"ev": {"t": 3, "a": 0, "rest": "tartarus"}})
		Sfx.play("laugh")
	_set_total(score, true)
	_breakdown.text = _breakdown_text(rs().pending["ev"], rs().pending)
	_bar.set_state(rs().souls, rs().target, rs().cards_given, score)
	var fade := create_tween()
	fade.tween_interval(T(0.6))
	fade.tween_property(coin, "modulate:a", 0.0, T(0.4))
	fade.tween_callback(coin.queue_free)
	await _wait(0.5)
	if int(res.get("cursed_wheel", -1)) >= 0:
		var cw := int(res["cursed_wheel"])
		_resync_reels()
		stage.reel_impact(cw, Color("#8fe07a"), true)
		stage.impact.caption("A CURSED COIN FALLS", stage.machine_center() - Vector2(0, 110), Color("#8fe07a"), true)
		Sfx.play("cursed")
		Sfx.play("laugh", 1.2)
		await _wait(0.5)
	stage.cam_reset(0.7)
	_busy = false
	_refresh()

## Banks the pending result. Returns true when play continues (no boon
## selection or round end interrupted it).
func _do_collect() -> bool:
	var p: Dictionary = rs().pending.duplicate(true)
	var asph_before := int(rs().stats.get("asphodel_souls", 0))
	var claimed_before := int(rs().stats.get("claimed", 0))
	# Destination counters wait for the souls to arrive (released below or
	# when the last soul lands).
	for k: String in stage.portals:
		(stage.portals[k] as Portal).hold()
	var was_overtime := bool(rs().counters.get("overtime", false))
	var res := Game.collect()
	if res.is_empty():
		for k: String in stage.portals:
			(stage.portals[k] as Portal).release()
		return false
	var entered_overtime := not was_overtime and rs() != null and bool(rs().counters.get("overtime", false))
	if entered_overtime:
		_announce_overtime.call_deferred()
	_busy = true
	_refresh_buttons()
	var score := int(res["score"])
	if score != 0:
		stage.cast("orb", _bar.position + Vector2(_bar.size.x * clampf(float(rs().souls) / maxf(1.0, rs().target), 0.05, 0.95), _bar.size.y * 0.5), UI.GOLD if score > 0 else UI.CRIMSON, 2, 0.5)
	# Send exactly the souls that went to each destination.
	var asph := maxi(0, int(rs().stats.get("asphodel_souls", 0)) - asph_before)
	var amounts := {
		"elysium": maxi(0, rs().souls - int(res["before"]) - asph),
		"asphodel": asph,
		"tartarus": maxi(0, int(rs().stats.get("claimed", 0)) - claimed_before),
	}
	var routes := {"elysium": 0, "asphodel": 1, "tartarus": 2}
	for dest: String in amounts:
		var n := int(amounts[dest])
		if n > 0 and stage.flow.send(dest, 0, T(1.1), n) > 0:
			stage.iron.glow[routes[dest]] = 1.0
		else:
			(stage.portals[dest] as Portal).release()
	if score > 0:
		Sfx.play("elysium", 1.0)
	elif score < 0:
		Sfx.play("tartarus")
	if int(res["points"]) > 0:
		Sfx.play("coin")
		stage.impact.number(int(res["points"]), "SOUL POINTS", Vector2(420, 70), Color("#ffe08a"), false)
	_bar.set_state(rs().souls, rs().target, rs().cards_given, 0)
	stage.cam_kick(-0.015 if score >= 0 else 0.02, 0.0)
	if int(res["cards"]) > 0:
		Sfx.play("upgrade")
		stage.impact.caption("BOON EARNED" if int(res["cards"]) == 1 else "%d BOONS EARNED" % int(res["cards"]), Vector2(646, 112), UI.GOLD, true)
	await _present_tile_effects(res.get("tiles", {}), p)
	stage.lines.clear()
	for reel in stage.reels:
		reel.win_rows = []
	_clear_score()
	_shown_pending = -1
	await _wait(0.45 if int(res["cards"]) == 0 and not bool(res["finished"]) else 0.8)
	_busy = false
	_refresh()
	if Game.phase() != P.READY or rs().finished:
		_sync_phase()
		return false
	if entered_overtime:
		_ask_overtime()
		return false   # the player chooses before anything else spins
	return true

## The target is met with spins to spare: the round is won, and the player
## may keep judging for an Overkill bonus or close it.
func _announce_overtime() -> void:
	# Silent: the round-complete music carries the moment.
	stage.slam(2, [], false)
	stage.impact.caption("TARGET REACHED", stage.machine_center() - Vector2(0, 120), UI.GOLD, true)

## Asks whether to close the won round now or keep spinning in Overtime.
func _ask_overtime() -> void:
	var rules: Dictionary = ContentDB.db().rules
	var left := SpinResolver.spins_left(run())
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.custom_minimum_size = Vector2(560, 0)
	v.add_child(UI.banner("THE TARGET IS MET", 24))
	v.add_child(UI.divider())
	var t := UI.rich("The round is won with [color=#7fe6ff][b]%d spin%s[/b][/color] to spare.\n[color=#c8bde6][b]Close the Judgment[/b] now and every spare spin pays Soul Points.\n[b]Keep spinning[/b] in Overtime: souls past the target pay an Overkill bonus (+%d Soul Points per 100%% over, up to %d), but each spin used no longer pays as spare. You can close at any time.[/color]" % [left, "" if left == 1 else "s", int(rules.get("overkill_per_100", 10)), int(rules.get("overkill_cap", 25))], 16)
	t.custom_minimum_size.x = 540
	v.add_child(t)
	var h := UI.hbox(10)
	var close := UI.button("Close the Judgment", func() -> void:
		_clear_overlay()
		if Game.close_round():
			Sfx.play("commit")
		_sync_phase(), 250)
	h.add_child(close)
	h.add_child(UI.button("Keep spinning", func() -> void:
		_clear_overlay()
		stage.impact.caption("OVERTIME", stage.machine_center() - Vector2(0, 120), UI.GOLD, true)
		Sfx.play("horn")
		Game.keep_overtime()
		_refresh()
		_spin_btn.grab_focus.call_deferred(), 250))
	v.add_child(h)
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	_set_overlay(o)
	close.grab_focus.call_deferred()

## Shows what the banked result's tiles did: Soul Bombs exploding, Plague
## spreading, Cracked tiles shattering, the Hourglass giving a spin back.
func _present_tile_effects(fx: Dictionary, p: Dictionary) -> void:
	if fx.is_empty():
		return
	var stops: Array = p.get("stops", rs().stops)
	var R := SpinResolver.rows(run())
	var spots := {}   # uid -> cell centre (before the wheels change)
	var win := Grid.window(rs().wheels, stops, R)
	for c in win.size():
		for r in R:
			spots[int((win[c] as Array)[r]["uid"])] = stage.lines.cell_center(c, r)
	var any := false
	for uid: int in fx.get("exploded", []):
		var at: Vector2 = spots.get(uid, stage.machine_center())
		stage.impact.burst(at, Color(1, 0.5, 0.15), 2.2)
		stage.impact.ring_at(at, Color(1, 0.45, 0.1), 90)
		stage.shake(9.0)
		stage.cam_kick(0.05, 3.0)
		Sfx.play("bomb", randf_range(0.95, 1.05))
		stage.impact.caption("SOUL BOMB!", at - Vector2(0, 50), Color(1, 0.6, 0.2), true)
		any = true
	if not (fx.get("infected", []) as Array).is_empty():
		stage.impact.caption("THE PLAGUE SPREADS", stage.machine_center() - Vector2(0, 90), Color("#8fe07a"), true)
		Sfx.play("plague")
		any = true
	for uid2: int in fx.get("shattered", []):
		var at2: Vector2 = spots.get(uid2, stage.machine_center())
		stage.impact.burst(at2, Color("#e8dcff"), 1.4)
		stage.impact.caption("SHATTERED", at2 - Vector2(0, 40), Color("#e8dcff"))
		Sfx.play("shatter", randf_range(0.95, 1.1))
		any = true
	if bool(fx.get("hourglass", false)):
		stage.impact.caption("THE HOURGLASS TURNS: +1 SPIN", stage.machine_center() - Vector2(0, 130), UI.CYAN, true)
		stage.cast("spiral", stage.machine_center(), UI.CYAN, 2, 0.8)
		Sfx.play("hourglass")
		any = true
	_resync_reels()
	if any:
		await _wait(0.6)

## Re-reads the round's wheels into the reels after tiles changed.
func _resync_reels() -> void:
	for i in mini(stage.reels.size(), rs().wheels.size()):
		stage.reels[i].set_tiles(rs().wheels[i])
		if i < rs().stops.size():
			stage.reels[i].set_index(int(rs().stops[i]))

# -------------------------------------------------------------- overlays ---

func _open_inspector(wheel: int) -> void:
	if _busy:
		return
	var ins := Inspector.new()
	add_child(ins)
	ins.open(run(), wheel)
	ins.closed.connect(func() -> void:
		if _overlay != null and is_instance_valid(_overlay):
			var f := _overlay.find_next_valid_focus()
			if f:
				f.grab_focus()
		else:
			_spin_btn.grab_focus())

func _open_pause() -> void:
	if _busy:
		return
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(UI.dim_overlay())
	var v := UI.vbox(8)
	v.add_child(UI.banner("PAUSED", 24))
	v.add_child(UI.divider())
	var resume := UI.button("Resume", func() -> void:
		o.queue_free()
		_refresh_buttons(), 280)
	resume.icon = UI.ui_tex("btn_play")
	v.add_child(resume)
	v.add_child(UI.button("Inspect wheels", func() -> void: _open_inspector(-1), 280))
	v.add_child(UI.button("Codex", func() -> void: main.show_screen("codex", {"back": "game"}), 280))
	v.add_child(UI.button("Settings", func() -> void: main.show_screen("settings", {"back": "game"}), 280))
	v.add_child(UI.button("Save and return to menu", func() -> void: main.show_screen("menu"), 280))
	v.add_child(UI.button("Abandon run", func() -> void:
		Game.abandon_run()
		main.show_screen("menu"), 280))
	var info := UI.label("Seed %d  |  %s  |  %s" % [run().seed_value, ContentDB.db().machines[run().machine]["name"], ContentDB.db().difficulties[run().difficulty]["name"]], 13, UI.DIM)
	v.add_child(info)
	if run().practice:
		v.add_child(UI.label("Practice run: no Legacy or achievements.", 13, UI.CYAN))
	UI.center_in(o, UI.skinned(v, "modal_frame"))
	add_child(o)
	resume.grab_focus.call_deferred()
	set_meta("pause_overlay", o)

func _pause_open() -> bool:
	return has_meta("pause_overlay") and is_instance_valid(get_meta("pause_overlay"))

func _unhandled_input(event: InputEvent) -> void:
	if Game.run == null:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _pause_open():
			(get_meta("pause_overlay") as Control).queue_free()
			remove_meta("pause_overlay")
			_refresh_buttons()
		elif _overlay == null:
			_open_pause()
		return
	if _pause_open() or _overlay != null or _busy:
		return
	if event.is_action_pressed("spin"):
		get_viewport().set_input_as_handled()
		_on_spin_pressed()
	elif event.is_action_pressed("collect"):
		get_viewport().set_input_as_handled()
		_on_collect_pressed()
	elif event.is_action_pressed("wager"):
		get_viewport().set_input_as_handled()
		_on_wager_pressed()
	elif event.is_action_pressed("inspect"):
		get_viewport().set_input_as_handled()
		_open_inspector(-1)
	elif event.is_action_pressed("codex"):
		main.show_screen("codex", {"back": "game"})

# ----------------------------------------------------------- the lesson ---
# The hands-on tutorial (a "tutorial" run, see RunFlow.new_tutorial_run): one
# short prompt at a time; only the action it asks for is allowed. The step is
# stored in run.charges["tut_step"] so a reload resumes the lesson. The "forge" steps
# run in the Forge (forge.gd).

const LESSON := [
	{"do": "next", "at": "", "say": "My lord Hades! Bored of judging the dead the old way, you had this machine built. Now every soul's fate is a gamble. Let me show you how it works."},
	{"do": "next", "at": "bar", "say": "Fill this bar, my lord: save [color=#f4c95d]40 souls[/color] before your spins run out."},
	{"do": "next", "at": "elysium", "say": "Every soul you judge goes to one of three destinations. [color=#f4c95d]ELYSIUM[/color] is paradise: the best fate. Elysium lines pay the most souls and fill your bar fastest."},
	{"do": "next", "at": "asphodel", "say": "[color=#b79cf2]ASPHODEL[/color] is the grey meadow: neither reward nor punishment. Asphodel lines are common but save only a few souls."},
	{"do": "next", "at": "tartarus", "say": "[color=#e0473f]TARTARUS[/color] is the pit. Its lines save no one: they [b]take souls back[/b] out of your bar. Avoid them... until the Abyss makes them pay."},
	{"do": "spin", "at": "spin", "say": "Pull your lever, my lord: press [b]SPIN[/b]."},
	{"do": "next", "at": "machine", "say": "Three [color=#f4c95d]Elysium[/color] in a row on a payline: a winning line! Runs pay wherever they sit, and one line can hold several."},
	{"do": "collect", "at": "collect", "say": "Those souls are not saved yet. Press [b]COLLECT[/b] to bank them."},
	{"do": "boon", "at": "", "say": "You passed 20% of the bar: a [color=#f4c95d]boon card[/color]! Pick one. It powers you up for this round."},
	{"do": "spin", "at": "spin", "say": "Spin again."},
	{"do": "next", "at": "machine", "say": "[color=#e0473f]Tartarus![/color] A burning line CLAIMS souls back out of your bar."},
	{"do": "collect", "at": "collect", "say": "Ouch. Accept it and move on."},
	{"do": "hold:0", "at": "reel0", "say": "Wheel 1 shows a [color=#c58cff]WILD[/color]: it stands in for any symbol. Click wheel 1 to [color=#7fe6ff]HOLD[/color] it."},
	{"do": "spin", "at": "spin", "say": "Now spin. The held wheel stays put."},
	{"do": "nudge:2:1", "at": "nudge2", "say": "So close: only two in a row. The laurel you need sits just below wheel 3. Press its arrow to [color=#7fe6ff]NUDGE[/color] it up."},
	{"do": "wager", "at": "wager", "say": "A line! Feeling lucky? [color=#f4c95d]WAGER[/color] it against the Fates: double or nothing."},
	{"do": "collect", "at": "collect", "say": "The Fates yield: doubled! Collect it to clear the round."},
	{"do": "forge", "at": "", "say": ""},
	{"do": "forge", "at": "", "say": ""},
	{"do": "spin", "at": "spin", "say": "Your Wider Window shows [b]two rows[/b] now: two paylines. Spin!"},
	{"do": "next", "at": "verdict", "say": "Two lines at once! Every extra winning line raises the [color=#d9a8ff]MULT[/color]. Grow the machine and the scores explode."},
	{"do": "next", "at": "bar", "say": "When you reach the target with spins to spare, you choose: [b]Close the Judgment[/b] (every spare spin pays Soul Points) or keep spinning in [color=#f4c95d]OVERTIME[/color], where souls past the target pay an Overkill bonus."},
	{"do": "next", "at": "machine", "say": "Not every tile is a symbol. [color=#8fe9ff]Special tiles[/color] (a Lantern, a Fury, an Hourglass...) bend the rules, and [color=#e0473f]hazards[/color] (Soul Bombs, Plague, Chains...) arrive with harsher rounds. The Codex lists them all."},
	{"do": "next", "at": "", "say": "That is the game, my lord. Rows, wheels, combos and families wait in the Forge. One last thing before you judge for real: [b]your loadout[/b]. Come, let us play the odds."},
]

func _coach_step() -> int:
	return int(run().charges.get("tut_step", 0)) if Game.run != null and run().is_tutorial() else LESSON.size()

func _coach_expect() -> String:
	var st := _coach_step()
	return String(LESSON[st]["do"]) if st < LESSON.size() else ""

## Whether the lesson allows `action` right now (always true outside it).
func _coach_allows(action: String) -> bool:
	var want := _coach_expect()
	if want == "" :
		return true
	if want == action:
		_coach_did(action)
		return true
	if _coach != null:
		_coach.nope()
	return false

func _coach_did(action: String) -> void:
	if _coach_expect() == action:
		run().charges["tut_step"] = _coach_step() + 1
		if _coach_step() >= LESSON.size():
			Persist.set_thread_flag("tutorial_done")
		if _coach != null:
			_coach.hide_task()

func _coach_target(at: String) -> Callable:
	match at:
		"bar": return func() -> Rect2: return _bar.get_global_rect()
		"spin": return func() -> Rect2: return _spin_btn.get_global_rect()
		"collect": return func() -> Rect2: return _collect_btn.get_global_rect()
		"wager": return func() -> Rect2: return _wager_btn.get_global_rect()
		"machine": return func() -> Rect2: return stage.machine.get_global_rect()
		"verdict": return func() -> Rect2: return _verdict_panel.get_global_rect()
		"elysium", "asphodel", "tartarus": return func() -> Rect2: return (stage.portals[at] as Portal).get_global_rect()
		"reel0": return func() -> Rect2: return stage.reels[0].get_global_rect() if not stage.reels.is_empty() else Rect2()
		"nudge2": return func() -> Rect2: return (_nudge_btns[2][0] as Button).get_global_rect() if _nudge_btns.size() > 2 else Rect2()
	return Callable()

## Shows the current prompt when the screen is ready for it.
func _coach_update() -> void:
	if Game.run == null or not run().is_tutorial() or _coach_step() >= LESSON.size():
		if _coach != null:
			_coach.hide_task()
		return
	if _coach == null:
		_coach = Coach.new()
		add_child(_coach)
		_coach.next_pressed.connect(func() -> void:
			_coach_did("next")
			_refresh_buttons()
			# The lesson ends in Play the Odds, with its own guided tour.
			if Game.run != null and run().is_tutorial() and _coach_step() >= LESSON.size():
				main.show_screen("tileset", {"tour": true, "back": "menu"}))
	var step: Dictionary = LESSON[_coach_step()]
	var want := String(step["do"])
	var is_ready := not _busy and not _pause_open()
	if want == "boon":
		is_ready = is_ready and _overlay is BoonModal
	else:
		is_ready = is_ready and _overlay == null and Game.phase() == P.READY and want != "forge"
	if not is_ready:
		_coach.hide_task()
		return
	if _coach.is_showing() and _coach.get_meta("step", -1) == _coach_step():
		return
	_coach.set_meta("step", _coach_step())
	_coach.show_task(String(step["say"]), _coach_target(String(step["at"])), want == "next")
	move_child(_coach, get_child_count() - 1)
