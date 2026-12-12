extends SceneTree
## Bakes the carved "underworld" display font from the 6x6 glyph sheet
## assets/fonts/underworld-grid.png (A-Z, 0-9; 256 px cells) into a BMFont:
##   assets/fonts/underworld_font.png  (atlas)
##   assets/fonts/underworld_font.fnt  (Godot imports it as a FontFile)
## Glyphs become neutral shaded metal (greyscale, bevels and dark outline
## kept) so each label tints them with its own font colour. Lowercase letters
## are small capitals (the capitals at SMALL scale). Run:
##   godot --headless --path . -s tools/bake_underworld_font.gd

const SRC := "res://assets/fonts/underworld-grid.png"
## Two bakes: the full-size font for headings, and a small one (28 px caps,
## strokes firmed up) for text at 22 px and under, where shrinking the big
## glyphs ~10x averaged the thin strokes into see-through grey.
const BAKES := [
	[96, "underworld_font", false],
	[28, "underworld_font_small", true],
]
var OUT_PNG := ""
var OUT_FNT := ""
var FIRM := false
const ORDER := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
var CAP := 96            # cap height in the atlas (px)
const SMALL := 0.78      # small capitals for lowercase
const ATLAS_W := 2048
const NARROW := 0.86     # glyph width squeeze (the sheet's letters run wide)
const GAP := -0.02       # extra advance per glyph, in caps (negative = tighter)
## Kerning for the pairs that gape (amount in caps; negative pulls together).
const KERN := {
	"AV": -0.12, "VA": -0.12, "AW": -0.1, "WA": -0.1, "AY": -0.12, "YA": -0.12, "AT": -0.09, "TA": -0.09,
	"LT": -0.12, "LV": -0.12, "LW": -0.1, "LY": -0.12, "PA": -0.08, "FA": -0.08, "TO": -0.04, "OT": -0.04,
	"AO": -0.03, "OA": -0.03, "AC": -0.03, "AG": -0.03, "AQ": -0.03, "AU": -0.04, "UA": -0.04, "VO": -0.05,
	"OV": -0.05, "YO": -0.06, "OY": -0.06, "TT": -0.03, "RV": -0.05, "RY": -0.05, "RT": -0.04, "KO": -0.04,
	"LO": -0.03, "DA": -0.04, "AD": -0.0, "FO": -0.03, "PO": -0.02,
}

func _init() -> void:
	for b: Array in BAKES:
		CAP = int(b[0])
		OUT_PNG = "res://assets/fonts/%s.png" % b[1]
		OUT_FNT = "res://assets/fonts/%s.fnt" % b[1]
		FIRM = bool(b[2])
		if not _bake():
			quit(1)
			return
	quit()

func _bake() -> bool:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	if img == null:
		push_error("cannot load %s" % SRC)
		return false
	img.convert(Image.FORMAT_RGBA8)
	var cell := img.get_width() / 6
	# 1. Cut, harden alpha, find each glyph's box.
	var glyphs: Array = []   # {ch, img, top, bottom}
	for i in ORDER.length():
		var cx := (i % 6) * cell
		var cy := (i / 6) * cell
		var sub := img.get_region(Rect2i(cx, cy, cell, cell))
		var x0 := cell
		var y0 := cell
		var x1 := -1
		var y1 := -1
		for y in cell:
			for x in cell:
				var c := sub.get_pixel(x, y)
				if c.a < 0.5:
					sub.set_pixel(x, y, Color(0, 0, 0, 0))
					continue
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
		glyphs.append({"ch": ORDER[i], "img": sub, "box": Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1), "row": i / 6})
	# 2. Per row, the baseline is the median glyph bottom (Q and J may dip below).
	var base_of_row := {}
	for r in 6:
		var bottoms: Array = []
		for g: Dictionary in glyphs:
			if int(g["row"]) == r:
				bottoms.append((g["box"] as Rect2i).end.y)
		bottoms.sort()
		base_of_row[r] = int(bottoms[bottoms.size() / 2])
	# Cap height in source px: median glyph height measured to the baseline.
	var heights: Array = []
	for g: Dictionary in glyphs:
		heights.append(int(base_of_row[int(g["row"])]) - (g["box"] as Rect2i).position.y)
	heights.sort()
	var src_cap := float(heights[heights.size() / 2])
	var k := float(CAP) / src_cap
	# 3. Neutral metal: luminance stretched to full range, alpha kept.
	var lum_hi := 0.0
	for g: Dictionary in glyphs:
		var s: Image = g["img"]
		var b: Rect2i = g["box"]
		for y in range(b.position.y, b.end.y):
			for x in range(b.position.x, b.end.x):
				var c := s.get_pixel(x, y)
				if c.a > 0.5:
					lum_hi = maxf(lum_hi, c.get_luminance())
	var entries: Array = []   # {id, img, xoff, yoff, adv}
	for pass_small in [false, true]:
		var sc := k * (SMALL if pass_small else 1.0)
		for g: Dictionary in glyphs:
			var ch := String(g["ch"])
			if pass_small and not ch.is_valid_identifier() and not (ch >= "A" and ch <= "Z"):
				continue
			if pass_small and not (ch >= "A" and ch <= "Z"):
				continue
			var b: Rect2i = g["box"]
			var part := (g["img"] as Image).get_region(b)
			for y in part.get_height():
				for x in part.get_width():
					var c := part.get_pixel(x, y)
					if c.a > 0.0:
						# Bright metal: labels multiply it by their colour. Faces sit at
						# 0.8-1.0 (the bevels still shade them) and the carved outline and
						# deep accents at 0.62-0.78: "white and a darker white", so small
						# text (14 px buttons, where the edges are most of each letter)
						# reads bright instead of muddy grey, while big headings keep
						# their carved look (a lighter shade OF the label's colour).
						var l := clampf(c.get_luminance() / maxf(0.01, lum_hi), 0.0, 1.0)
						var m := 0.62 + l * 1.0 if l < 0.16 else 0.8 + 0.2 * pow((l - 0.16) / 0.84, 0.7)
						part.set_pixel(x, y, Color(m, m, m, c.a))
			var w := maxi(1, int(round(b.size.x * sc * NARROW)))
			var h := maxi(1, int(round(b.size.y * sc)))
			part.resize(w, h, Image.INTERPOLATE_LANCZOS)
			if FIRM:
				# Small glyphs: thin strokes come out of the resize half
				# transparent; firm their alpha so they stay solid on screen.
				for yy in part.get_height():
					for xx in part.get_width():
						var pc := part.get_pixel(xx, yy)
						pc.a = clampf((pc.a - 0.1) / 0.55, 0.0, 1.0)
						part.set_pixel(xx, yy, pc)
			var base_y := int(base_of_row[int(g["row"])])
			# yoff: from the line top (ascent = CAP * 1.12) to the glyph top.
			var top_from_base := (base_y - b.position.y) * sc
			var yoff := int(round(CAP * 1.13 - top_from_base))
			var id := ch.unicode_at(0) + (32 if pass_small else 0)
			entries.append({"id": id, "img": part, "xoff": 0, "yoff": yoff, "adv": w + int(round(CAP * GAP * (SMALL if pass_small else 1.0)))})
	# 4. Pack rows into the atlas.
	var pad := 4
	var x := pad
	var y := pad
	var row_h := 0
	for e: Dictionary in entries:
		var im: Image = e["img"]
		if x + im.get_width() + pad > ATLAS_W:
			x = pad
			y += row_h + pad
			row_h = 0
		e["x"] = x
		e["y"] = y
		x += im.get_width() + pad
		row_h = maxi(row_h, im.get_height())
	var atlas_h := 1
	while atlas_h < y + row_h + pad:
		atlas_h *= 2
	var atlas := Image.create(ATLAS_W, atlas_h, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for e: Dictionary in entries:
		atlas.blit_rect(e["img"], Rect2i(Vector2i.ZERO, (e["img"] as Image).get_size()), Vector2i(int(e["x"]), int(e["y"])))
	atlas.save_png(ProjectSettings.globalize_path(OUT_PNG))
	# 5. BMFont text file.
	# Cinzel's metrics: at font size N the capitals stand ~0.7 N tall and the
	# line is ~1.4 N, so swapping the font never changes any layout.
	var line_h := int(CAP * 1.43)
	var base := int(CAP * 1.13)
	var lines: Array = []
	lines.append('info face="Underworld" size=%d bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=0,0' % line_h)
	lines.append("common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0" % [line_h, base, ATLAS_W, atlas_h])
	lines.append('page id=0 file="%s"' % OUT_PNG.get_file())
	lines.append("chars count=%d" % (entries.size() + 1))
	lines.append("char id=32 x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 xadvance=%d page=0 chnl=15" % int(CAP * 0.36))
	for e: Dictionary in entries:
		var im: Image = e["img"]
		lines.append("char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15" % [
			int(e["id"]), int(e["x"]), int(e["y"]), im.get_width(), im.get_height(), int(e["xoff"]), int(e["yoff"]), int(e["adv"])])
	# Kerning: capitals with capitals, and the same pairs as small capitals.
	var kerns: Array = []
	for pair: String in KERN:
		var amt := float(KERN[pair])
		if is_zero_approx(amt):
			continue
		var a := pair.unicode_at(0)
		var b2 := pair.unicode_at(1)
		for combo in [[a, b2, 1.0], [a, b2 + 32, SMALL], [a + 32, b2 + 32, SMALL], [a + 32, b2, SMALL]]:
			kerns.append("kerning first=%d second=%d amount=%d" % [int(combo[0]), int(combo[1]), int(round(CAP * amt * float(combo[2])))])
	lines.append("kernings count=%d" % kerns.size())
	lines.append_array(kerns)
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT_FNT), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("baked %s: %d glyphs (cap %d px, atlas %dx%d)" % [OUT_FNT.get_file(), entries.size(), CAP, ATLAS_W, atlas_h])
	return true
