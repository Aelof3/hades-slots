extends SceneTree
## Slices the screen asset sheets (assets/source/screens/*-sheet.png, equal
## grid cells, transparent background, see output/imagegen/ui-screen-sheets/
## asset-index.json) into assets/ui/screens/<sheet>/<name>.png, plus the title
## logo. Per cell: the largest opaque blob (and blobs touching it) is kept,
## generator haze and stray smudges are dropped, then it is cropped and
## downscaled to the game's pixel size.
## Run: godot --headless --path . -s tools/slice_screens.gd

const SHEETS := {
	"menu": {"file": "main-menu-sheet.png", "cols": 4, "rows": 4, "scale": 0.5, "names": [
		"primary_normal", "primary_hover", "primary_pressed", "primary_disabled",
		"secondary_normal", "secondary_hover", "secondary_pressed", "secondary_disabled",
		"previous_run_panel", "heading_plaque", "footer_button", "divider",
		"chronicle", "how_to_play", "underworld", "achievement"]},
	"setup": {"file": "setup-sheet.png", "cols": 5, "rows": 4, "scale": 0.5, "names": [
		"title_banner", "section_panel", "section_heading", "choice_selected", "choice_normal",
		"choice_disabled", "briefing_panel", "seed_field", "start_button", "back_button",
		"judgment_engine", "sealed_pact", "ferryman", "mourning", "infernal",
		"laurel", "crown", "eclipse", "padlock", "dice"]},
	"hud": {"file": "hud-sheet.png", "cols": 6, "rows": 4, "scale": 0.5, "names": [
		"status_rail", "objective_panel", "verdict_panel", "controls_tray", "verdict_heading", "result_plaque",
		"souls_counter", "multiplier_counter", "multiply", "progress_frame", "progress_fill", "milestone",
		"elysium_frame", "asphodel_frame", "tartarus_frame", "elysium_nameplate", "asphodel_nameplate", "tartarus_nameplate",
		"hold", "nudge", "wager", "spin_normal", "spin_hover", "spin_pressed"]},
}
const ALPHA_CUT := 0.35
## Per-piece scale (source px -> game px), matched to the design mockups.
const SCALE := {
	"primary_normal": 0.62, "primary_hover": 0.62, "primary_pressed": 0.62, "primary_disabled": 0.62,
	"secondary_normal": 0.5, "secondary_hover": 0.5, "secondary_pressed": 0.5, "secondary_disabled": 0.5,
	"footer_button": 0.46, "heading_plaque": 0.42, "divider": 0.5, "previous_run_panel": 0.5,
	"chronicle": 0.3, "how_to_play": 0.3, "underworld": 0.3, "achievement": 0.3,
	"title_banner": 0.56, "section_heading": 0.5, "section_panel": 0.5, "briefing_panel": 0.5,
	"choice_selected": 0.6, "choice_normal": 0.6, "choice_disabled": 0.6, "seed_field": 0.5,
	"start_button": 0.78, "back_button": 0.56,
	"judgment_engine": 0.85, "sealed_pact": 0.9, "ferryman": 0.32, "mourning": 0.32, "infernal": 0.32,
	"laurel": 0.42, "crown": 0.42, "eclipse": 0.42, "padlock": 0.24, "dice": 0.28,
	"status_rail": 0.65, "objective_panel": 0.5, "verdict_panel": 0.5, "controls_tray": 0.5,
	"verdict_heading": 0.48, "result_plaque": 0.68,
	"souls_counter": 0.56, "multiplier_counter": 0.56, "multiply": 0.45,
	"progress_frame": 0.6, "progress_fill": 0.6, "milestone": 0.36,
	"elysium_frame": 0.5, "asphodel_frame": 0.5, "tartarus_frame": 0.5,
	"elysium_nameplate": 0.46, "asphodel_nameplate": 0.46, "tartarus_nameplate": 0.46,
	"hold": 0.46, "nudge": 0.46, "wager": 0.46, "spin_normal": 0.78, "spin_hover": 0.78, "spin_pressed": 0.78,
}
## Pieces that become nine-patches: "bar" (wide: stretch the middle columns;
## ornaments at the ends survive, gems in the middle are flattened away) or
## "panel" (stretch both ways; mid-edge gems flattened away). Tiles (hold/
## nudge/wager) also get an "_icon" crop of their centre.
const BAR := ["primary_normal", "primary_hover", "primary_pressed", "primary_disabled",
	"secondary_normal", "secondary_hover", "secondary_pressed", "secondary_disabled", "footer_button", "heading_plaque",
	"title_banner", "section_heading", "seed_field", "start_button", "back_button",
	"status_rail", "verdict_heading", "result_plaque", "progress_frame", "progress_fill",
	"elysium_nameplate", "asphodel_nameplate", "tartarus_nameplate", "spin_normal", "spin_hover", "spin_pressed"]
const PANEL := ["previous_run_panel", "section_panel", "briefing_panel", "choice_selected", "choice_normal", "choice_disabled",
	"objective_panel", "verdict_panel", "controls_tray", "hold", "nudge", "wager"]
const TILES := ["hold", "nudge", "wager"]

## Bars whose end ornaments reach further in (fraction of the width).
const END_CAP := {"elysium_nameplate": 0.27, "asphodel_nameplate": 0.27, "tartarus_nameplate": 0.27,
	"spin_normal": 0.26, "spin_hover": 0.26, "spin_pressed": 0.26, "start_button": 0.2}

var margins := {}

## Symmetric pieces whose right end runs off the sheet cell: the right half is
## rebuilt as a mirror of the left.
const MIRROR := ["title_banner"]

func _mirror_left(img: Image) -> Image:
	var r := img.get_used_rect()
	var left := r.position.x
	var full := img.get_width() - left
	var h := img.get_height()
	var out := Image.create(full, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in full:
			out.set_pixel(x, y, img.get_pixel(left + (x if x < full / 2 else full - 1 - x), y))
	return out

func _init() -> void:
	var src := ProjectSettings.globalize_path("res://assets/source/screens/")
	var out := ProjectSettings.globalize_path("res://assets/ui/screens/")
	for key: String in SHEETS:
		var spec: Dictionary = SHEETS[key]
		var img := Image.load_from_file(src + String(spec["file"]))
		img.convert(Image.FORMAT_RGBA8)
		DirAccess.make_dir_recursive_absolute(out + key)
		var cw := img.get_width() / int(spec["cols"])
		var ch := img.get_height() / int(spec["rows"])
		var names: Array = spec["names"]
		for i in names.size():
			var cx := (i % int(spec["cols"])) * cw
			var cy := (i / int(spec["cols"])) * ch
			var cell := img.get_region(Rect2i(cx, cy, cw, ch))
			var piece := _extract(cell)
			var nm := String(names[i])
			piece = _scaled(piece, float(SCALE.get(nm, spec["scale"])))
			if MIRROR.has(nm):
				piece = _mirror_left(piece)
			piece.save_png(out + key + "/" + nm + ".png")
			if TILES.has(nm):
				var w := piece.get_width()
				var h := piece.get_height()
				piece.get_region(Rect2i(int(w * 0.2), int(h * 0.2), int(w * 0.6), int(h * 0.6))).save_png(out + key + "/" + nm + "_icon.png")
			if BAR.has(nm):
				var m := _flatten(piece, true, false, nm)
				piece.save_png(out + key + "/" + nm + "_flat.png")
				margins[key + "/" + nm] = m
			elif PANEL.has(nm):
				var m2 := _flatten(piece, true, true, nm)
				piece.save_png(out + key + "/" + nm + "_flat.png")
				margins[key + "/" + nm] = m2
	var logo := Image.load_from_file(src + "title-logo.png")
	logo.convert(Image.FORMAT_RGBA8)
	# The logo keeps every opaque part (its subtitle is a separate blob).
	_scaled(logo.get_region(logo.get_used_rect()), 900.0 / 1774.0).save_png(out + "title_logo.png")
	var f := FileAccess.open(out + "margins.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(margins, "\t"))
	f.close()
	print("sliced screen sheets")
	quit()

## Keeps the biggest opaque blob plus any blob overlapping its (grown) box.
func _extract(cell: Image, min_keep: float = 0.02) -> Image:
	var w := cell.get_width()
	var h := cell.get_height()
	var label := PackedInt32Array()
	label.resize(w * h)
	label.fill(-1)
	var blobs: Array = []   # {n, rect}
	for y in h:
		for x in w:
			if label[y * w + x] != -1 or cell.get_pixel(x, y).a < ALPHA_CUT:
				continue
			var id := blobs.size()
			var stack := [Vector2i(x, y)]
			label[y * w + x] = id
			var n := 0
			var r := Rect2i(x, y, 1, 1)
			while not stack.is_empty():
				var p: Vector2i = stack.pop_back()
				n += 1
				r = r.expand(p)
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := p + d
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
						continue
					var k := q.y * w + q.x
					if label[k] == -1 and cell.get_pixel(q.x, q.y).a >= ALPHA_CUT:
						label[k] = id
						stack.append(q)
			blobs.append({"n": n, "rect": Rect2i(r.position, r.size + Vector2i.ONE)})
	if blobs.is_empty():
		return cell
	var best := 0
	for i in blobs.size():
		if int(blobs[i]["n"]) > int(blobs[best]["n"]):
			best = i
	var main_rect: Rect2i = blobs[best]["rect"]
	var keep := {}
	var area := int(blobs[best]["n"])
	var box := main_rect.grow(6)
	for i in blobs.size():
		var br: Rect2i = blobs[i]["rect"]
		if i == best or (box.intersects(br) and int(blobs[i]["n"]) >= int(area * min_keep * 0.01) + 4):
			keep[i] = true
			main_rect = main_rect.merge(br)
	var crop := main_rect.grow(2).intersection(Rect2i(0, 0, w, h))
	var outi := Image.create(crop.size.x, crop.size.y, false, Image.FORMAT_RGBA8)
	for y in crop.size.y:
		for x in crop.size.x:
			var sx := crop.position.x + x
			var sy := crop.position.y + y
			var c := cell.get_pixel(sx, sy)
			var lab := label[sy * w + sx]
			if lab >= 0 and keep.has(lab):
				outi.set_pixel(x, y, c)
			elif lab < 0 and c.a > 0.08 and _near_kept(label, keep, w, h, sx, sy):
				outi.set_pixel(x, y, c)   # soft edge pixels next to kept blobs
			else:
				outi.set_pixel(x, y, Color(0, 0, 0, 0))
	return outi

func _near_kept(label: PackedInt32Array, keep: Dictionary, w: int, h: int, x: int, y: int) -> bool:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var qx := x + dx
			var qy := y + dy
			if qx >= 0 and qy >= 0 and qx < w and qy < h and keep.has(label[qy * w + qx]):
				return true
	return false

func _scaled(img: Image, scale: float) -> Image:
	var w := maxi(1, int(round(img.get_width() * scale)))
	var h := maxi(1, int(round(img.get_height() * scale)))
	img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	return img

## Replaces the middle columns (and rows, for panels) with a copy of a plain
## column/row just inside the end caps, so the piece stretches cleanly.
## Returns nine-patch margins [left, top, right, bottom].
func _flatten(img: Image, cols: bool, rows: bool, name: String = "") -> Array:
	var w := img.get_width()
	var h := img.get_height()
	var mx: int
	var my: int
	var sx: int
	var sy: int
	if rows:
		var m := clampi(int(minf(w, h) * 0.2), 6, 40)
		mx = m
		my = m
		# Sample between the border and the centre: past the bevel, before any
		# centre ornament.
		sx = int(w * 0.3)
		sy = int(h * 0.3)
	else:
		mx = maxi(clampi(int(h * 0.62), 6, int(w * 0.35)), int(w * float(END_CAP.get(name, 0.2))))
		my = int(h * 0.45)
		sx = mx
		sy = my
	if cols:
		for x in range(mx + 1, w - mx):
			for y in h:
				img.set_pixel(x, y, img.get_pixel(sx, y))
	if rows:
		for y in range(my + 1, h - my):
			for x in w:
				img.set_pixel(x, y, img.get_pixel(x, sy))
	return [mx + 1, my, mx + 1, my]
