extends SceneTree
## Slices the gothic UI/control sheets into tight per-element crops by alpha
## projection (sheets are not on a perfect grid). Output: assets/ui/raw/<name>.png

const UI_NAMES := [
	"panel", "card_frame", "banner", "panel_square",
	"btn_normal", "btn_hover", "btn_danger", "btn_disabled",
	"icon_minus", "icon_plus", "icon_close", "icon_check",
	"field", "bar_fill", "frame_ornate", "divider",
]
const CONTROL_NAMES := [
	"slider_track", "slider_fill", "grabber", "grabber_hi", "vslider_track", "vslider_fill",
	"toggle_off", "toggle_on", "toggle_disabled", "radio_off", "radio_on", "radio_disabled",
	"check_off", "check_on", "check_mixed", "check_disabled", "dropdown", "dropdown_open",
	"btn_sound", "btn_mute", "btn_music", "btn_music_off", "btn_headphones", "btn_settings",
	"btn_up", "btn_down", "btn_left", "btn_right", "scroll_track", "scroll_grabber",
	"btn_play", "btn_pause", "btn_stop", "btn_restart", "btn_fullscreen", "btn_info",
]

func _init() -> void:
	var base := ProjectSettings.globalize_path("res://")
	_split(base + "assets/source/gothic-ui-sheet.png", base + "assets/ui/raw/", UI_NAMES, 4)
	_split(base + "assets/source/gothic-controls-sheet.png", base + "assets/ui/raw/", CONTROL_NAMES, 6)
	quit()

func _runs(proj: Array, thresh: int, min_gap: int) -> Array:
	var runs: Array = []
	var start := -1
	var gap := 0
	for i in proj.size():
		if proj[i] > thresh:
			if start < 0:
				start = i
			gap = 0
		elif start >= 0:
			gap += 1
			if gap >= min_gap:
				runs.append(Vector2i(start, i - gap))
				start = -1
				gap = 0
	if start >= 0:
		runs.append(Vector2i(start, proj.size() - 1))
	return runs

func _split(path: String, out_dir: String, names: Array, per_row: int) -> void:
	var img := Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var rows: Array = []
	rows.resize(h)
	rows.fill(0)
	for y in h:
		var c := 0
		for x in w:
			if img.get_pixel(x, y).a > 0.3:
				c += 1
		rows[y] = c
	var row_runs := _runs(rows, 2, 20)
	print(path.get_file(), " rows=", row_runs.size(), " ", row_runs)
	var idx := 0
	for rr: Vector2i in row_runs:
		var cols: Array = []
		cols.resize(w)
		cols.fill(0)
		for x in w:
			var c := 0
			for y in range(rr.x, rr.y + 1):
				if img.get_pixel(x, y).a > 0.3:
					c += 1
			cols[x] = c
		var col_runs := _runs(cols, 1, 10)
		if col_runs.size() != per_row:
			print("  WARNING row ", rr, " has ", col_runs.size(), " elements, expected ", per_row, ": ", col_runs)
		for cr: Vector2i in col_runs:
			var top: int = rr.y
			var bottom: int = rr.x
			for y in range(rr.x, rr.y + 1):
				for x in range(cr.x, cr.y + 1):
					if img.get_pixel(x, y).a > 0.3:
						top = mini(top, y)
						bottom = maxi(bottom, y)
						break
			var rect := Rect2i(cr.x, top, cr.y - cr.x + 1, bottom - top + 1)
			var name: String = names[idx] if idx < names.size() else "extra_%d" % idx
			img.get_region(rect).save_png(out_dir + name + ".png")
			print("  ", name, " ", rect)
			idx += 1
