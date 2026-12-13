extends Control
## Giant Hades behind the dormant machine; the menu and a last-run panel.

var main: Node
var _stage: Stage
var _confirm: Control = null
var _place_plaque := Callable()

func _process(_delta: float) -> void:
	if _place_plaque.is_valid():
		_place_plaque.call()

func setup(_args: Dictionary) -> void:
	UI.warm_icons.call_deferred()
	_stage = Stage.new()
	add_child(_stage)
	_stage.stream.intensity = 0.15
	_stage.set_eye_glow.call_deferred(0.2)
	var demo: Array = []
	for comp: Dictionary in ContentDB.db().machines["judgment"]["wheels"]:
		demo.append(RunFlow.build_wheel(comp, func() -> int: return randi()))
	_stage.set_wheels(demo)
	# The lever works on the menu too, just for the joy of pulling it.
	_stage.machine.lever_clicked.connect(func() -> void:
		_stage.machine.pull()
		Sfx.play("charge"))
	for r in _stage.reels:
		r.set_index(r.wheel_index * 3)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.0, 0.06, 0.45)
	Touch.full_bleed(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	# Left column (main-menu-design-1.png): logo, tagline, BEGIN RUN, a 2x3
	# grid of icon buttons, then Credits * Quit.
	var col := Control.new()
	col.position = Vector2(36, 14)
	col.size = Vector2(520, 690)
	add_child(col)
	var logo := UI.title_logo(452)
	logo.position = Vector2(34, 0)
	col.add_child(logo)
	var tag := UI.label("You are Hades. Judging the dead got boring, so you made it a game.", 17, Color("#d8cdee"))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.position = Vector2(0, 224)
	tag.size = Vector2(520, 24)
	tag.visible = false   # hidden for now
	col.add_child(tag)
	var first: Button = null
	var cont: Button = null
	var grid_btns: Array[Button] = []
	var y := 244.0
	if Game.has_continue():
		first = _primary("Continue", _continue)
		cont = first
		first.position = Vector2(26, y)
		col.add_child(first)
		y += 78
	var begin := _primary("Begin Run", _begin) if first == null else _secondary("Begin New Run", "", _begin)
	begin.position = Vector2(26, y)
	if first != null:
		begin.custom_minimum_size = Vector2(468, 46)
		begin.size = begin.custom_minimum_size
	col.add_child(begin)
	if first == null:
		first = begin
	y += begin.size.y + 22
	# Dive into the Abyss: endless from the first round, once a standard run
	# has been won. Beside Begin New Run when a run can be continued.
	var dive: Button = null
	if RunFlow.dive_unlocked(Persist.profile):
		dive = _secondary("Dive into the Abyss", "", _dive)
		var best := int(Persist.profile.get("abyss_best", 0))
		dive.tooltip_text = "An endless run from the first round: how deep can you go?%s" % ("  Best depth: %d." % best if best > 0 else "")
		dive.add_theme_color_override("font_color", Color("#c9a8ff"))
		col.add_child(dive)
		if cont != null:
			begin.custom_minimum_size = Vector2(230, 46)
			begin.size = begin.custom_minimum_size
			dive.custom_minimum_size = Vector2(230, 46)
			dive.size = dive.custom_minimum_size
			dive.position = Vector2(26 + 238, begin.position.y)
		else:
			dive.custom_minimum_size = Vector2(468, 46)
			dive.size = dive.custom_minimum_size
			dive.position = Vector2(26, y - 14)
			y += 46 + 8
	var grid := [
		["The Chronicle", "menu/chronicle", func() -> void: main.show_screen("chronicle"), "Story mode: judge the dead of history's great catastrophes, age by age."],
		["Play the Odds", "@res://assets/icons/tiles/elysium.png", func() -> void: main.show_screen("tileset"), "Try out builds: machine, handle, tiles and the upgrades the Fates may offer."],
		["How to Play", "menu/how_to_play", _how_to_play, "A guided practice run that explains everything as it happens."],
		["The Underworld", "menu/underworld", func() -> void: main.show_screen("underworld"), "Spend Legacy on permanent unlocks and Dominion ranks."],
		["Codex", "@res://assets/icons/extra/grimoire.png", func() -> void: main.show_screen("codex", {"back": "menu"}), "Every tile, upgrade, condition and rule."],
		["Achievements", "menu/achievement", func() -> void: main.show_screen("achievements"), ""],
		["Settings", "@gear", func() -> void: main.show_screen("settings", {"back": "menu"}), ""],
		["Threads of Fate", "@res://assets/icons/extra/soulgem.png", func() -> void: main.show_screen("saves"), "Following: %s. Each thread is a separate save with its own progress and tilesets." % Persist.profile.get("name", Persist.default_name(1))],
	]
	for i in grid.size():
		var g: Array = grid[i]
		var b := _secondary(String(g[0]), String(g[1]), g[2])
		b.tooltip_text = String(g[3])
		@warning_ignore("integer_division")
		b.position = Vector2(4 + (i % 2) * 268, y + (i / 2) * 60)
		col.add_child(b)
		grid_btns.append(b)
	@warning_ignore("integer_division")
	y += ((grid.size() + 1) / 2) * 60 + 16
	var foot := UI.hbox(14)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.position = Vector2(0, y)
	foot.size = Vector2(520, 38)
	var credits := _footer("Credits", func() -> void: main.show_screen("credits"))
	foot.add_child(credits)
	var star := UI.label("\u2726", 18, UI.GOLD)
	foot.add_child(star)
	var quit: Button
	if Tips.available:
		# Where the App Store takes tips (iOS), the drink button takes Quit's place:
		# iOS apps don't quit themselves.
		quit = _footer("Buy the dev a drink", _open_tip_jar)
		quit.tooltip_text = "Leave the developer a tip: a drink, bought through the App Store."
	else:
		quit = _footer("Quit", func() -> void:
			Persist.save_profile()
			get_tree().quit())
		# iOS apps do not quit themselves (App Store guidelines).
		quit.visible = not OS.has_feature("ios")
	foot.add_child(quit)
	_wire_nav.call_deferred(cont, begin, grid_btns, credits, quit, dive)
	col.add_child(foot)
	first.grab_focus.call_deferred()

	# Previous judgment: a framed panel with a gold plaque on its top edge.
	var last := UI.vbox(3)
	var hist: Array = Persist.profile.get("history", [])
	if hist.is_empty():
		last.add_child(UI.label("No runs yet. The souls are waiting.", 17))
	else:
		var h: Dictionary = hist[0]
		var mname: String = ContentDB.db().machines.get(h["machine"], {}).get("name", h["machine"])
		if String(h.get("mode", "standard")) == "story":
			mname = "Chronicle: " + String(ContentDB.db().chapter(String(h.get("chapter", ""))).get("title", "?"))
		last.add_child(UI.label("%s - %s" % [String(h["status"]).capitalize(), mname], 16))
		last.add_child(UI.label("Rounds cleared %d   Souls saved %s" % [int(h["rounds_cleared"]), UI.big(int(h["score"]))], 15, UI.DIM))
		last.add_child(UI.label("Best spin %s   Legacy +%d" % [UI.big(int(h["best_spin"])), int(h["legacy"])], 15, UI.DIM))
	last.add_child(UI.label("Legacy available: %d" % int(Persist.profile.get("legacy", 0)), 17, UI.CYAN))
	last.add_child(UI.label("Thread: %s" % Persist.profile.get("name", Persist.default_name(1)), 15, UI.DIM))
	var lp := PanelContainer.new()
	lp.add_theme_stylebox_override("panel", UI.sbox("menu/previous_run_panel", Color.WHITE, Vector4(14, 22, 14, 10)))
	lp.add_child(last)
	add_child(lp)
	lp.anchor_left = 1.0
	lp.anchor_right = 1.0
	lp.anchor_top = 1.0
	lp.anchor_bottom = 1.0
	lp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	lp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lp.offset_right = -22
	lp.offset_bottom = -40
	lp.offset_left = -330
	lp.offset_top = -40
	# The plaque straddles the panel's top edge (a sibling, not a child, so the
	# panel's layout does not stretch it).
	var plaque := PanelContainer.new()
	plaque.add_theme_stylebox_override("panel", UI.sbox("menu/heading_plaque", Color.WHITE, Vector4(12, -4, 12, -4)))
	plaque.add_child(UI.heading("Previous Judgment", 15))
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plaque)
	var place := func() -> void:
		plaque.size = plaque.get_combined_minimum_size()
		plaque.position = lp.position + Vector2((lp.size.x - plaque.size.x) * 0.5, -plaque.size.y * 0.5)
	_place_plaque = place
	if Touch.enabled:
		# Separate primary actions from the library so every row has a full tap area.
		col.size = Vector2(1240, 690)
		col.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
		logo.position = Vector2(24, 0)
		var row := 235
		for action: Button in [cont, begin, dive]:
			if action == null:
				continue
			action.custom_minimum_size = Vector2(480, 76)
			action.size = action.custom_minimum_size
			action.position = Vector2(12, row)
			row += 84
		for i in grid_btns.size():
			var btn := grid_btns[i]
			btn.custom_minimum_size = Vector2(338, 84)
			btn.size = btn.custom_minimum_size
			btn.position = Vector2(536 + (i % 2) * 354, 120 + floori(i / 2.0) * 96)
			for child in btn.get_children():
				if child is TextureRect:
					child.position.y = 27
		foot.position = Vector2(712, 536)
		foot.size = Vector2(348, 72)
		star.visible = quit.visible
		for button in [credits, quit]:
			button.custom_minimum_size = Vector2(148, 68)
		if Tips.available:
			quit.custom_minimum_size.x = 300
		# Tuck the panel under the last action button instead of pinning it
		# to the screen's bottom edge (far away on tall 4:3 iPads).
		lp.set_anchors_preset(Control.PRESET_TOP_LEFT)
		lp.custom_minimum_size.x = 480
		var actions: Array[Button] = []
		for a: Button in [cont, begin, dive]:
			if a != null:
				actions.append(a)
		_place_plaque = func() -> void:
			# Start from the centred column; it may slide down at the end.
			col.position.y = floorf((size.y - col.size.y) * 0.5)
			# Credits / Quit: bottom centre of the screen.
			foot.size = foot.get_combined_minimum_size()
			foot.global_position = Vector2(global_position.x + (size.x - foot.size.x) * 0.5, global_position.y + size.y - foot.size.y - 14.0)
			var limit := foot.global_position.y - col.global_position.y - 12.0   # col coordinates
			lp.size = Vector2(480, 0)
			var gap := plaque.get_combined_minimum_size().y * 0.5 + 14.0
			# Left column: action buttons, then the panel. On short screens the
			# buttons give up height so the column ends above Credits / Quit.
			var n := actions.size()
			var ah := 76.0
			var need := 235.0 + n * (ah + 8.0) - 8.0 + gap + lp.size.y
			if need > limit:
				ah = maxf(58.0, ah - (need - limit) / maxf(1.0, n))
			var ay := 235.0
			for a: Button in actions:
				a.custom_minimum_size = Vector2(480, ah)
				a.size = a.custom_minimum_size
				a.position = Vector2(12, ay)
				ay += ah + 8.0
			var lp_top := ay - 8.0 + gap
			# Bottoms flush: the grid's buttons grow (then spread) so its last
			# row ends where the panel ends; a shorter panel drops to the grid.
			var rows := ceili(grid_btns.size() / 2.0)
			var grid_top := 120.0
			var want := minf(lp_top + lp.size.y, limit)
			var bh := clampf((want - grid_top - (rows - 1) * 12.0) / rows, 84.0, 104.0)
			var step := maxf(bh + 8.0, (want - grid_top - bh) / maxf(1.0, rows - 1))
			for gi in grid_btns.size():
				var gb := grid_btns[gi]
				gb.custom_minimum_size.y = bh
				gb.size.y = bh
				gb.position.y = grid_top + floori(gi / 2.0) * step
				for child in gb.get_children():
					if child is TextureRect:
						child.position.y = (bh - (child as TextureRect).size.y) * 0.5
			var grid_bottom := grid_top + (rows - 1) * step + bh
			lp_top = maxf(lp_top, grid_bottom - lp.size.y)
			# Tall screens (iPads): slide the whole block down so it ends one
			# button gap above Credits / Quit, clearing Hades' head and shoulders.
			var foot_top := foot.global_position.y
			var bottom := maxf(grid_bottom, lp_top + lp.size.y)
			var shift := maxf(0.0, foot_top - (step - bh) - (col.global_position.y + bottom))
			col.position.y += floorf(shift)
			foot.global_position.y = foot_top
			lp.global_position = col.global_position + Vector2(12, lp_top)
			place.call()
		for line in last.get_children():
			line.clip_text = true
			line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			line.tooltip_text = line.text
	Sfx.track("menu")

## Arrow keys move through the layout as it looks: up/down between rows,
## left/right between the two grid columns (and Credits / Quit), wrapping
## from the bottom back to the top.
func _wire_nav(cont: Button, begin: Button, grid: Array[Button], credits: Button, quit: Button, dive: Button = null) -> void:
	var rows: Array = []
	if cont != null:
		rows.append([cont])
	if dive != null and cont != null:
		rows.append([begin, dive])
	else:
		rows.append([begin])
		if dive != null:
			rows.append([dive])
	for i in range(0, grid.size(), 2):
		rows.append(grid.slice(i, i + 2))
	rows.append([credits, quit])
	for r in rows.size():
		var row: Array = rows[r]
		var above: Array = rows[(r - 1 + rows.size()) % rows.size()]
		var below: Array = rows[(r + 1) % rows.size()]
		for c in row.size():
			var b: Button = row[c]
			var up: Button = above[mini(c, above.size() - 1)]
			var dn: Button = below[mini(c, below.size() - 1)]
			b.focus_neighbor_top = b.get_path_to(up)
			b.focus_neighbor_bottom = b.get_path_to(dn)
			b.focus_previous = b.get_path_to(up)
			b.focus_next = b.get_path_to(dn)
			var left: Button = row[(c - 1 + row.size()) % row.size()]
			var right: Button = row[(c + 1) % row.size()]
			b.focus_neighbor_left = b.get_path_to(left)
			b.focus_neighbor_right = b.get_path_to(right)

func _style_text(b: Button, p_size: int, color: Color) -> void:
	b.add_theme_font_size_override("font_size", UI.fs_cap(p_size))
	UI.use_display(b)   # after the size: small text gets the small bake
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", UI.GOLD)
	b.add_theme_constant_override("outline_size", 6)
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.09, 0.95))

## The big gold-framed button (BEGIN RUN / CONTINUE).
func _primary(text: String, cb: Callable) -> Button:
	var b := UI.button(text.to_upper(), cb)
	UI.skin_button(b, "menu/primary")
	b.add_theme_stylebox_override("focus", UI.sbox("menu/primary_hover"))
	_style_text(b, 32, Color("#efe4ff"))
	b.size = Vector2(468, 70)
	b.custom_minimum_size = b.size
	return b

## Grid button with an icon on the left. icon: a sheet piece, "@res://..." or "@gear".
func _secondary(text: String, icon: String, cb: Callable) -> Button:
	var b := UI.button(text.to_upper(), cb)
	UI.skin_button(b, "menu/secondary", true, Vector4(44, 0, 8, 0) if icon != "" else Vector4(8, 0, 8, 0))
	b.add_theme_stylebox_override("focus", UI.sbox("menu/secondary_hover"))
	_style_text(b, 17, Color("#e6dcf5"))
	var t: Texture2D = null
	if icon == "@gear":
		t = UI.ui_tex("btn_settings")
	elif icon.begins_with("@"):
		t = UI.tex(icon.substr(1))
	elif icon != "":
		t = UI.stex(icon)
	if t != null:
		var ir := UI.icon_rect(t, 30)
		ir.position = Vector2(18, 9)
		ir.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ir)
	b.add_theme_constant_override("h_separation", 12)
	# Every button is the same width: the text never widens the plate, and a
	# label too long for it (THE UNDERWORLD at large text sizes) gets a smaller
	# font once the button is in the tree (text scale applies there).
	b.clip_text = true
	b.size = Vector2(250, 48)
	b.custom_minimum_size = b.size
	# A method, not a lambda: the deferred call is dropped if the menu (and
	# the button) are freed first, e.g. on a screen change.
	b.ready.connect(_fit_button.bind(b))
	b.resized.connect(_fit_button.bind(b), CONNECT_DEFERRED)
	return b

## Shrinks a menu button's text until it fits its width.
func _fit_button(b: Button) -> void:
	if not is_instance_valid(b) or not b.is_inside_tree() or b.custom_minimum_size.x == float(b.get_meta("fit_w", -1.0)):
		return
	var w := b.custom_minimum_size.x
	b.set_meta("fit_w", w)
	b.clip_text = false
	var fs := UI.fs(17)
	b.add_theme_font_size_override("font_size", fs)
	while fs > 11 and b.get_combined_minimum_size().x > w:
		fs -= 1
		b.add_theme_font_size_override("font_size", fs)
	b.clip_text = true
	b.size.x = w

func _footer(text: String, cb: Callable) -> Button:
	var b := UI.button(text.to_upper(), cb)
	b.add_theme_stylebox_override("hover", UI.sbox("menu/footer_button", Color(1.25, 1.18, 1.35)))
	b.add_theme_stylebox_override("pressed", UI.sbox("menu/footer_button", Color(1.3, 1.15, 0.85)))
	b.add_theme_stylebox_override("hover_pressed", UI.sbox("menu/footer_button", Color(1.3, 1.15, 0.85)))
	b.add_theme_stylebox_override("normal", UI.sbox("menu/footer_button"))
	b.add_theme_stylebox_override("disabled", UI.sbox("menu/footer_button", Color(0.6, 0.6, 0.6)))
	b.add_theme_stylebox_override("focus", UI.sbox("menu/footer_button", Color(1.25, 1.18, 1.35)))
	_style_text(b, 14, Color("#e6dcf5"))
	b.custom_minimum_size = Vector2(132, 36)
	return b

## The hands-on tutorial: a scripted practice run where Hades teaches each
## feature by having the player use it.
func _how_to_play() -> void:
	if Game.has_continue():
		main.show_toast("Finish or abandon your current run first (Begin Run).")
		return
	Game.new_tutorial()
	main.go_to_run()

func _continue() -> void:
	if Game.continue_run():
		main.go_to_run()
	else:
		main.show_toast("The saved run could not be restored.")
		main.show_screen("menu")

func _dive() -> void:
	_descent()

## The Descent: choose where to start (a fresh dive, or a checkpoint every 10
## depths) and which Descent vows to take (each raises the Abyss Shards).
func _descent() -> void:
	_confirm = Control.new()
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_confirm)
	_confirm.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.custom_minimum_size = Vector2(720, 0)
	v.add_child(UI.banner("THE DESCENT", 22))
	var best := int(Persist.profile.get("abyss_best", 0))
	var shard_row := UI.hbox(6)
	shard_row.alignment = BoxContainer.ALIGNMENT_CENTER
	shard_row.add_child(UI.icon_rect(UI.tex("res://assets/icons/currency/abyss_shard.png"), 24))
	shard_row.add_child(UI.label("Best depth %d   ·   Abyss Shards %d" % [best, int(Persist.profile.get("shards", 0))], 15, Color("#c9a8ff"), true))
	v.add_child(shard_row)
	v.add_child(UI.label("START AT", 15, UI.GOLD, true))
	var starts := UI.hbox(8)
	var start := [1]
	var group := ButtonGroup.new()
	var first: Button = null
	for d: int in Abyss.checkpoints(Persist.profile):
		var b := UI.button("Fresh start" if d == 1 else "Depth %d" % d, func() -> void: start[0] = d, 150)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = d == 1
		b.tooltip_text = "Begin at depth 1 with your tileset." if d == 1 else "Begin at depth %d with a checkpoint kit: Soul Points, wheels, rows and relics." % d
		starts.add_child(b)
		if first == null:
			first = b
	v.add_child(starts)
	if Abyss.checkpoints(Persist.profile).size() == 1:
		v.add_child(UI.label("Clear depth 10 to open a checkpoint at depth 11.", 13, UI.DIM))
	v.add_child(UI.label("DESCENT VOWS", 15, UI.GOLD, true))
	var vows: Array = []
	var bonus := UI.label("", 14, Color("#8fe9ff"))
	var paint := func() -> void:
		bonus.text = "Abyss Shards x%.2f" % Abyss.shards_mult(vows)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	for vw: Dictionary in Abyss.data()["vows"]:
		var cb := CheckBox.new()
		cb.text = "%s  (+%d%% shards)" % [vw["name"], int(vw["shards_pct"])]
		cb.tooltip_text = String(vw["desc"])
		cb.add_theme_font_size_override("font_size", UI.fs(14))
		var vid := String(vw["id"])
		cb.toggled.connect(func(on: bool) -> void:
			if on:
				vows.append(vid)
			else:
				vows.erase(vid)
			paint.call())
		var cell := UI.vbox(0)
		var vow_row := UI.hbox(6)
		vow_row.add_child(UI.icon_rect(UI.tex(ContentDB.db().icon_path(String(vw["icon"]))), 28))
		vow_row.add_child(cb)
		cell.add_child(vow_row)
		var d2 := UI.label(String(vw["desc"]), 12, UI.DIM)
		d2.custom_minimum_size = Vector2(340, 0)
		d2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(d2)
		grid.add_child(cell)
	v.add_child(grid)
	paint.call()
	v.add_child(bonus)
	var h := UI.hbox(10)
	h.add_child(UI.button("Not yet", func() -> void: _confirm.queue_free(), 180))
	if Game.has_continue():
		v.add_child(UI.label("A run is in progress: descending abandons it without Legacy.", 13, Color("#ff8a7a")))
	var go := UI.button("Descend", func() -> void:
		if Game.has_continue():
			Game.continue_run()
			Game.abandon_run()
		Game.new_dive(int(start[0]), vows)
		main.go_to_run(), 200)
	h.add_child(go)
	v.add_child(h)
	UI.center_in(_confirm, UI.skinned(v, "modal_frame"))
	go.grab_focus.call_deferred()

func _begin() -> void:
	if Game.has_continue():
		_ask_abandon()
	elif not Persist.thread_flag("tutorial_done"):
		_ask_tutorial()
	else:
		main.show_screen("setup")

## "Buy the dev a drink": the tip jar (iOS, or --tipjar).
func _open_tip_jar() -> void:
	_confirm = TipJar.new()
	add_child(_confirm)

## First run: offer the hands-on tutorial.
func _ask_tutorial() -> void:
	_confirm = Control.new()
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_confirm)
	_confirm.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.label("New to your own machine, Lord Hades?", 22, UI.GOLD, true))
	v.add_child(UI.label("Charon will walk you through one short round of your new game, hands on.", 15))
	var h := UI.hbox(10)
	var yes := UI.button("Teach me", func() -> void:
		_confirm.queue_free()
		_how_to_play(), 200)
	h.add_child(yes)
	h.add_child(UI.button("I know the way", func() -> void:
		Persist.set_thread_flag("tutorial_done")
		_confirm.queue_free()
		main.show_screen("setup"), 220))
	v.add_child(h)
	UI.center_in(_confirm, UI.skinned(v, "modal_frame"))
	yes.grab_focus.call_deferred()

func _ask_abandon() -> void:
	_confirm = Control.new()
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_confirm)
	_confirm.add_child(UI.dim_overlay())
	var v := UI.vbox(10)
	v.add_child(UI.label("Abandon the current run?", 22, UI.GOLD, true))
	v.add_child(UI.label("A run is in progress. Starting another ends it without Legacy.", 15))
	var h := UI.hbox(10)
	var keep := UI.button("Keep my run", func() -> void: _confirm.queue_free(), 200)
	h.add_child(keep)
	h.add_child(UI.button("Abandon and begin", func() -> void:
		Game.continue_run()
		Game.abandon_run()
		main.show_screen("setup"), 220))
	v.add_child(h)
	UI.center_in(_confirm, UI.skinned(v, "modal_frame"))
	keep.grab_focus.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and _confirm != null and is_instance_valid(_confirm):
		_confirm.queue_free()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") and OS.has_feature("android"):
		# Back at the root leaves the app, as Android players expect.
		get_viewport().set_input_as_handled()
		Persist.save_profile()
		get_tree().quit()
