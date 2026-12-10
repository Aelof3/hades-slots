extends SceneTree
## Bakes assets/ui/raw/*.png (from slice_ui.gd) into game-ready UI textures in
## assets/ui/: hard alpha (removes the generator's pink fringe), nearest-neighbour
## downscale to the UI's pixel size, and de-ornamented variants for nine-patches
## whose centre ornaments must not stretch.

const DEFAULT_SCALE := 1.0 / 3.0
const SCALES := {
	"grabber": 0.22, "grabber_hi": 0.22,
	"toggle_off": 0.28, "toggle_on": 0.28, "toggle_disabled": 0.28,
	"check_off": 0.24, "check_on": 0.24, "check_mixed": 0.24, "check_disabled": 0.24,
	"radio_off": 0.24, "radio_on": 0.24, "radio_disabled": 0.24,
	"icon_minus": 0.22, "icon_plus": 0.22, "icon_close": 0.22, "icon_check": 0.22,
}
const ICON_BUTTONS := ["btn_sound", "btn_mute", "btn_music", "btn_music_off", "btn_headphones", "btn_settings",
	"btn_up", "btn_down", "btn_left", "btn_right", "btn_play", "btn_pause", "btn_stop", "btn_restart", "btn_fullscreen", "btn_info"]

var raw := ""
var out := ""

func _init() -> void:
	raw = ProjectSettings.globalize_path("res://assets/ui/raw/")
	out = ProjectSettings.globalize_path("res://assets/ui/")
	var d := DirAccess.open(raw)
	for f in d.get_files():
		if not f.ends_with(".png"):
			continue
		var name := f.get_basename()
		var img := _load(name)
		var sc: float = SCALES.get(name, 0.26 if ICON_BUTTONS.has(name) else DEFAULT_SCALE)
		_save(img, name, sc)
	# De-ornamented variants
	var track := _load("slider_track")
	_flatten_columns(track, 0.5, 18, 0.3)
	_save(track, "slider_track_plain", DEFAULT_SCALE)
	var card := _load("card_frame")
	var crest := card.get_region(Rect2i(card.get_width() / 2 - 40, 0, 80, 95))
	_save(crest, "card_crest", DEFAULT_SCALE)
	_flatten_columns(card, 0.5, 44, 0.27, 0, 100)
	_save(card, "card_frame_plain", DEFAULT_SCALE)
	var modal := _load("frame_ornate")
	var filled := Image.create(modal.get_width(), modal.get_height(), false, Image.FORMAT_RGBA8)
	filled.fill(Color(0, 0, 0, 0))
	filled.fill_rect(Rect2i(26, 26, modal.get_width() - 52, modal.get_height() - 52), Color("#140d26"))
	filled.blend_rect(modal, Rect2i(Vector2i.ZERO, modal.get_size()), Vector2i.ZERO)
	_save(filled, "modal_frame", DEFAULT_SCALE)
	var div := _load("divider")
	var w := div.get_width()
	_save(div.get_region(Rect2i(0, 0, 40, div.get_height())), "divider_cap_l", DEFAULT_SCALE)
	_save(div.get_region(Rect2i(w - 40, 0, 40, div.get_height())), "divider_cap_r", DEFAULT_SCALE)
	_save(div.get_region(Rect2i(w / 2 - 24, 0, 48, div.get_height())), "divider_gem", DEFAULT_SCALE)
	_save(div.get_region(Rect2i(60, 0, 6, div.get_height())), "divider_line", DEFAULT_SCALE)
	print("baked UI textures")
	quit()

func _load(name: String) -> Image:
	var img := Image.load_from_file(raw + name + ".png")
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.55:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif c.a < 1.0:
				c.a = 1.0
				img.set_pixel(x, y, c)
	return img

func _save(img: Image, name: String, sc: float) -> void:
	var copy := img.duplicate() as Image
	var w := maxi(1, int(round(copy.get_width() * sc)))
	var h := maxi(1, int(round(copy.get_height() * sc)))
	copy.resize(w, h, Image.INTERPOLATE_NEAREST)
	copy.save_png(out + name + ".png")

## Replaces a band of columns centred at `center_frac` (half-width `half`) with
## a copy of the clean column at `src_frac`, rows [y0, y1) (y1 = -1: all).
func _flatten_columns(img: Image, center_frac: float, half: int, src_frac: float, y0: int = 0, y1: int = -1) -> void:
	var cx := int(img.get_width() * center_frac)
	var sx := int(img.get_width() * src_frac)
	var yend := img.get_height() if y1 < 0 else y1
	for x in range(cx - half, cx + half + 1):
		for y in range(y0, yend):
			img.set_pixel(x, y, img.get_pixel(sx, y))
