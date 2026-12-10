extends SceneTree

# Read-only pixel inspection. Produces metadata, never changes generated pixels.
func _init() -> void:
	var root := "res://output/imagegen/remaining-assets/"
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(root + "manifest.json"))
	var report: Array = []
	for entry in manifest.assets:
		var img := Image.load_from_file(root + entry.id + ".png")
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width()
		var h := img.get_height()
		var data := img.get_data()
		var zeros := 0
		var strong := 0
		var rows: Array = []
		rows.resize(h)
		rows.fill(0)
		for y in h:
			for x in w:
				var alpha: int = data[(y * w + x) * 4 + 3]
				if alpha == 0: zeros += 1
				if alpha > 64:
					strong += 1
					rows[y] += 1
		var result := {"id": entry.id, "width": w, "height": h, "transparent_fraction": float(zeros) / (w*h), "strong_fraction": float(strong) / (w*h)}
		if entry.kind == "sheet":
			var ycuts := _cuts(rows, int(entry.rows))
			var regions: Array = []
			for r in int(entry.rows):
				var cols: Array = []
				cols.resize(w)
				cols.fill(0)
				for y in range(ycuts[r], ycuts[r+1]):
					for x in w:
						if data[(y*w+x)*4+3] > 64: cols[x] += 1
				var xcuts := _cuts(cols, int(entry.columns))
				for c in int(entry.columns):
					var left: int = xcuts[c+1]
					var right: int = xcuts[c]
					var top: int = ycuts[r+1]
					var bottom: int = ycuts[r]
					for yy in range(ycuts[r], ycuts[r+1]):
						for xx in range(xcuts[c], xcuts[c+1]):
							if data[(yy*w+xx)*4+3] > 64:
								left = mini(left,xx)
								right = maxi(right,xx)
								top = mini(top,yy)
								bottom = maxi(bottom,yy)
					regions.append({"id":entry.ids[r*int(entry.columns)+c],"rect":[xcuts[c],ycuts[r],xcuts[c+1]-xcuts[c],ycuts[r+1]-ycuts[r]],"content_rect":[left,top,right-left+1,bottom-top+1],"cut_alpha_count":cols[xcuts[c]] if xcuts[c] < w else 0})
			result.regions = regions
		report.append(result)
		print(entry.id, " ", w, "x", h, " transparent=", snappedf(result.transparent_fraction, 0.001))
	var output := FileAccess.open(root + "inspection.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(report, "  "))
	quit()

func _cuts(proj: Array, count: int) -> Array:
	var result: Array = [0]
	var size := proj.size()
	for i in range(1,count):
		var expected := float(size)*i/count
		var radius := float(size)/count*0.22
		var best := int(expected)
		var score := INF
		for p in range(maxi(1,int(expected-radius)), mini(size-1,int(expected+radius))):
			var s := float(proj[p])*1000.0 + absf(float(p)-expected)
			if s < score:
				score = s
				best = p
		result.append(best)
	result.append(size)
	return result
