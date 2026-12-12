class_name CutsceneFX
extends Control
## Animated atmosphere over a cutscene snapshot (like the Elysium / Asphodel /
## Tartarus portals): procedural, batched layers chosen per shot in
## data/cutscenes.json ("fx": [...]). Kinds:
##   rain, rain_light, lightning, lightning_far, mist, dust, godrays, bubbles,
##   souls, embers, smoke, fireglow, torchglow, flicker, ash, quake, water,
##   sparks, flash, snow, spray, gas, petals, redsky
## and post-processing kinds that rework the picture itself, all in one pass
## (shaders/cutscene_post.gdshader): heat, caustics, lens_rain, shockwave,
## firelight, smoke_drift, fever, ghost, grief, film, aberration, bloom,
## lightshafts (from the snapshot's brightest spot).
## `shake_target` (the cutscene stage) is jolted by quake / flash. Fades in with
## `appear()` and out with `vanish()`.

var kinds: Array = []
var shake_target: Control
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _parts: Dictionary = {}       # kind -> Array of particles
var _flash := 0.0                 # current full-screen flash
var _bolt := []                   # lightning polyline while it shows
var _bolt_t := 0.0
var _bolt_power := 1.0            # 0.25 (distant, short) .. 1 (near, reaching down)
var _next_strike := 1.5
var _shake := 0.0
var _home := Vector2.ZERO
var _calm := false
## Particle count multiplier (backdrops behind Hades run lighter).
var density := 1.0

const COUNTS := {"rain": 320, "rain_light": 150, "dust": 70, "bubbles": 45, "souls": 16, "embers": 120,
	"smoke": 16, "dusthaze": 12, "sandhaze": 22, "grit": 340, "ash": 150, "snow": 110, "spray": 70, "petals": 40, "sparks": 60, "mist": 12, "gas": 12, "water": 45}

## Post kinds -> their uniform in cutscene_post.gdshader.
const POST := {"heat": "heat", "caustics": "caustics", "lens_rain": "lens_rain", "shockwave": "shock",
	"firelight": "firelight", "smoke_drift": "smoke", "fever": "fever", "ghost": "ghost", "grief": "grief",
	"film": "film", "aberration": "aberr", "bloom": "bloom", "lightshafts": "rays", "godrays": "rays", "rainfall": "rainfall"}

var _post: ColorRect = null
var _next_shock := 0.6
var _aberr := 0.0

func setup(p_kinds: Array, seed_value: int, target: Control, picture: Texture2D = null) -> void:
	kinds = p_kinds
	shake_target = target
	_rng.seed = seed_value
	_calm = bool(Persist.settings.get("reduced_motion", false)) or bool(Persist.settings.get("reduced_flashes", false))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if shake_target != null:
		_home = shake_target.position
	if not fires.is_empty():
		var fe: Array = []
		# Embers scale with the fire: a big pyre throws plenty, a little
		# torch only the odd spark (size is the fire's third value).
		var amount := 0.0
		for f: Array in fires:
			var fs := float(f[2]) if f.size() > 2 else 1.0
			amount += 16.0 * fs * fs
		@warning_ignore("integer_division")
		for i in maxi(1, int(amount)) / (2 if _calm else 1):
			var d := _spawn("fire_embers", false)
			d["age"] = _rng.randf() * float(d["life"])
			fe.append(d)
		_parts["fire_embers"] = fe
	# A dust storm is sandy haze banks plus blowing grit; dust_heavy is three
	# times the floating motes.
	if kinds.has("duststorm"):
		kinds = kinds + ["sandhaze", "grit"]
	if kinds.has("dust_heavy") and not kinds.has("dust"):
		kinds = kinds + ["dust"]
	if kinds.has("gas_heavy") and not kinds.has("gas"):
		kinds = kinds + ["gas"]
	for k: String in kinds:
		if COUNTS.has(k):
			var arr: Array = []
			var mult := 3.0 if (k == "dust" and kinds.has("dust_heavy")) or (k == "gas" and kinds.has("gas_heavy")) else 1.0
			@warning_ignore("integer_division")
			for i in int(int(COUNTS[k]) * density * mult) / (2 if _calm else 1):
				arr.append(_spawn(k, true))
			_parts[k] = arr
	_next_strike = _rng.randf_range(0.8, 2.5)
	if kinds.has("lightning") and picture != null:
		_sky = _sky_line(picture)
	var post_kinds: Array = kinds.filter(func(k: String) -> bool: return POST.has(k))
	# Rainy shots also get rain streaks in the picture itself.
	var rainy := kinds.has("rain") or kinds.has("rain_light") or kinds.has("lens_rain")
	if rainy and not post_kinds.has("rainfall"):
		post_kinds.append("rainfall")
	if not post_kinds.is_empty():
		# One full-frame pass that reworks whatever is behind it (the snapshot
		# and the particles drawn so far), over the picture, under the captions.
		_post = ColorRect.new()
		_post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/cutscene_post.gdshader")
		for k: String in post_kinds:
			m.set_shader_parameter(String(POST[k]), 1.0)
		if (kinds.has("lightshafts") or kinds.has("godrays")) and picture != null:
			_ray_uv = sun_uv if sun_uv.x >= 0.0 else _brightest(picture)
			m.set_shader_parameter("rays", sun_strength)
			m.set_shader_parameter("ray_c", _ray_uv)
			m.set_shader_parameter("ray_r", _sun_r)
		_post.material = m
		add_child(_post)

var _sky: PackedFloat32Array = PackedFloat32Array()   # per column: where open sky ends (0..1 of height)
const SKY_COLS := 48
const SKY_ROWS := 27

## Where the open sky ends in each column of the picture: scanning down from
## the top, the first sharp edge (a hill, roof, figure, mast) marks it.
## Lightning only forms above this line.
func _sky_line(tex: Texture2D) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SKY_COLS)
	var img := tex.get_image()
	if img == null:
		out.fill(0.45)
		return out
	if img.is_compressed():
		img.decompress()
	img.resize(SKY_COLS, SKY_ROWS, Image.INTERPOLATE_BILINEAR)
	for x in SKY_COLS:
		var line := 0.6
		for y in range(1, int(SKY_ROWS * 0.6)):
			var l := img.get_pixel(x, y).get_luminance()
			var up := img.get_pixel(x, y - 1).get_luminance()
			var side := img.get_pixel(mini(x + 1, SKY_COLS - 1), y).get_luminance()
			if absf(l - up) + absf(l - side) > 0.16:
				line = float(y) / SKY_ROWS
				break
		out[x] = line
	# A little caution: take the lowest-reaching neighbour into account.
	var safe := PackedFloat32Array()
	safe.resize(SKY_COLS)
	for x in SKY_COLS:
		var m := out[x]
		for dx in [-1, 1]:
			m = minf(m, out[clampi(x + dx, 0, SKY_COLS - 1)])
		safe[x] = m
	return safe

func _sky_at(px: float, w: float) -> float:
	if _sky.is_empty():
		return 0.45
	return _sky[clampi(int(px / maxf(1.0, w) * SKY_COLS), 0, SKY_COLS - 1)]

## Where the light comes from: the brightest spot in the picture's upper part.
## Where the light comes from, in picture UV: the centre of the brightest
## blob (the whole sun disc, not its hottest rim) in the upper part.
func _brightest(tex: Texture2D) -> Vector2:
	var img := tex.get_image()
	if img == null:
		return Vector2(0.5, 0.2)
	if img.is_compressed():
		img.decompress()
	const W := 128
	const H := 72
	img.resize(W, H, Image.INTERPOLATE_BILINEAR)
	var best := -1.0
	var bx := 0
	var by := 0
	for y in int(H * 0.75):
		for x in W:
			var l := img.get_pixel(x, y).get_luminance()
			if l > best:
				best = l
				bx = x
				by = y
	# Weighted centre of the bright pixels around the hottest one.
	var sum := Vector2.ZERO
	var wsum := 0.0
	var r := 14
	for y in range(maxi(0, by - r), mini(H, by + r + 1)):
		for x in range(maxi(0, bx - r), mini(W, bx + r + 1)):
			var l := img.get_pixel(x, y).get_luminance()
			if l >= best - 0.1:
				var w := l - (best - 0.1)
				sum += Vector2(x + 0.5, y + 0.5) * w
				wsum += w
	var c := sum / wsum if wsum > 0.0 else Vector2(bx + 0.5, by + 0.5)
	# The disc's size: the bright area as a circle, in picture heights.
	var area := 0
	for y in range(maxi(0, by - r), mini(H, by + r + 1)):
		for x in range(maxi(0, bx - r), mini(W, bx + r + 1)):
			if img.get_pixel(x, y).get_luminance() >= best - 0.1:
				area += 1
	_sun_r = clampf(sqrt(float(area) / PI) / H, 0.012, 0.12)
	return Vector2(c.x / W, c.y / H)

var _ray_uv := Vector2(-1, -1)
## Per-shot anchors in picture UV (data/cutscenes.json): `focus` is where
## shockwaves start (else the picture's brightest spot); `fires` get a
## flickering glow and rising embers (braziers, torches, pyres).
var focus_points: Array = []
## The light source for sunbeams, in picture UV (data "sun"), when the
## brightest spot is not it (a white facade, say). Else it is detected.
var sun_uv := Vector2(-1, -1)
var sun_strength := 1.0
var _sun_r := 0.03          # the light source's radius, in picture heights
var fires: Array = []
## Lamps and lanterns: the same flickering light, but no embers.
var lamps: Array = []
## The picture the light source sits in (set by the cutscene): the shafts
## follow its crop, Ken Burns zoom and drift every frame.
var ray_picture: TextureRect = null

func _ray_screen() -> Vector2:
	if ray_picture == null or _ray_uv.x < 0.0:
		return _ray_uv
	return _pic_local(_ray_uv) / size

## Picture UV -> this layer's local pixels, through the picture's crop
## (KEEP_ASPECT_COVERED), flip and Ken Burns transform.
## Where a shockwave starts: the shot's focus (data), else its light source,
## else somewhere central; in this layer's 0..1 coordinates.
func _shock_centre() -> Vector2:
	if not focus_points.is_empty():
		var f: Array = focus_points[_rng.randi() % focus_points.size()]
		return _pic_local(Vector2(float(f[0]), float(f[1]))) / _vs()
	if _ray_uv.x >= 0.0:
		return _pic_local(_ray_uv) / _vs()
	return Vector2(_rng.randf_range(0.4, 0.6), _rng.randf_range(0.35, 0.5))

## A fire to spawn an ember from, as [position, size]: bigger fires (third
## value, default 1) throw more (weighted by size squared).
func _fire_pick() -> Array:
	var total := 0.0
	for f: Array in fires:
		var s := float(f[2]) if f.size() > 2 else 1.0
		total += s * s
	var pick := _rng.randf() * total
	var chosen: Array = fires[fires.size() - 1]
	for f: Array in fires:
		var s := float(f[2]) if f.size() > 2 else 1.0
		pick -= s * s
		if pick <= 0.0:
			chosen = f
			break
	return [_pic_local(Vector2(float(chosen[0]), float(chosen[1]))), float(chosen[2]) if chosen.size() > 2 else 1.0]

func _pic_local(uv0: Vector2) -> Vector2:
	var pic := ray_picture
	if pic == null or not is_instance_valid(pic) or pic.texture == null:
		return uv0 * _vs()
	var ts := Vector2(pic.texture.get_size())
	var sz := pic.size
	var k := maxf(sz.x / ts.x, sz.y / ts.y)   # STRETCH_KEEP_ASPECT_COVERED
	var uv := uv0
	if pic.flip_h:
		uv.x = 1.0 - uv.x
	var local := (sz - ts * k) * 0.5 + uv * ts * k
	var world := pic.get_global_transform() * local
	return get_global_transform().affine_inverse() * world



func appear(t: float) -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, t)

func vanish(t: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, t)
	tw.tween_callback(queue_free)
	kinds = kinds.filter(func(k: String) -> bool: return k != "quake")

func _exit_tree() -> void:
	if shake_target != null and is_instance_valid(shake_target):
		shake_target.position = _home

func _vs() -> Vector2:
	if size.x > 1.0:
		return size
	return get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)

# ------------------------------------------------------------ particles ---

func _spawn(k: String, anywhere: bool) -> Dictionary:
	var vs := _vs()
	var p := Vector2(_rng.randf() * vs.x, _rng.randf() * vs.y)
	var d := {"p": p, "ph": _rng.randf() * TAU, "s": _rng.randf_range(0.6, 1.4)}
	match k:
		"rain", "rain_light":
			d["v"] = Vector2(-140, 1250) * _rng.randf_range(0.8, 1.2)
			if not anywhere: d["p"] = Vector2(_rng.randf() * (vs.x + 200), -30)
		"dust":
			d["v"] = Vector2(_rng.randf_range(-6, 10), _rng.randf_range(-6, 6))
		"bubbles":
			d["v"] = Vector2(0, -_rng.randf_range(30, 80))
			if not anywhere: d["p"] = Vector2(_rng.randf() * vs.x, vs.y + 10)
		"souls":
			d["v"] = Vector2(_rng.randf_range(-12, 12), -_rng.randf_range(18, 40))
			if not anywhere: d["p"] = Vector2(_rng.randf() * vs.x, vs.y + 20)
		"fire_embers":
			var pick := _fire_pick()
			var fs: float = pick[1]
			d["p"] = (pick[0] as Vector2) + Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-6, 4)) * fs
			d["v"] = Vector2(_rng.randf_range(-12, 12), -_rng.randf_range(35, 80)) * (0.5 + 0.5 * fs)
			d["life"] = _rng.randf_range(0.9, 2.2) * (0.5 + 0.5 * fs)
			d["s"] = _rng.randf_range(0.5, 0.9) * clampf(fs, 0.35, 1.3)
		"embers", "sparks":
			var up := 1.0 if k == "embers" else 2.6
			d["v"] = Vector2(_rng.randf_range(-20, 20), -_rng.randf_range(40, 110) * up)
			d["life"] = _rng.randf_range(1.5, 4.0) / up
			if not anywhere: d["p"] = Vector2(_rng.randf() * vs.x, vs.y * _rng.randf_range(0.35, 1.0))
		"smoke":
			d["v"] = Vector2(_rng.randf_range(4, 16), -_rng.randf_range(8, 20))
			d["r"] = _rng.randf_range(90, 220)
		"ash", "snow":
			d["v"] = Vector2(_rng.randf_range(-15, 15) + (12.0 if k == "ash" else 0.0), _rng.randf_range(25, 60) * (0.7 if k == "snow" else 1.0))
			if not anywhere: d["p"] = Vector2(_rng.randf() * vs.x, -10)
		"spray":
			d["v"] = Vector2(_rng.randf_range(-260, 260), -_rng.randf_range(80, 320))
			d["life"] = _rng.randf_range(0.6, 1.4)
			if not anywhere: d["p"] = Vector2(_rng.randf() * vs.x, vs.y * _rng.randf_range(0.6, 0.95))
		"petals":
			d["v"] = Vector2(_rng.randf_range(10, 40), _rng.randf_range(30, 60))
			if not anywhere: d["p"] = Vector2(_rng.randf() * vs.x - 60, -10)
		"sandhaze", "dusthaze":
			d["p"] = Vector2(_rng.randf() * vs.x if anywhere else -340.0, vs.y * _rng.randf_range(0.25, 0.95))
			d["v"] = Vector2(_rng.randf_range(45, 95), _rng.randf_range(-4, 4)) * (0.3 if k == "dusthaze" else 1.0)
			d["r"] = _rng.randf_range(180, 360)
		"grit":
			d["p"] = Vector2(_rng.randf() * vs.x if anywhere else -20.0, _rng.randf() * vs.y)
			d["v"] = Vector2(_rng.randf_range(170, 360), _rng.randf_range(-18, 18))
		"mist", "gas":
			d["p"] = Vector2(_rng.randf() * vs.x, vs.y * _rng.randf_range(0.55, 0.95))
			d["v"] = Vector2(_rng.randf_range(8, 22) * (1.0 if _rng.randf() < 0.5 else -1.0), 0)
			d["r"] = _rng.randf_range(200, 380)
		"water":
			d["p"] = Vector2(_rng.randf() * vs.x, vs.y * _rng.randf_range(0.55, 0.9))
			d["v"] = Vector2.ZERO
	d["age"] = 0.0 if not anywhere else _rng.randf() * 3.0
	return d

func _process(delta: float) -> void:
	_t += delta
	var vs := _vs()
	for k: String in _parts:
		var arr: Array = _parts[k]
		for i in arr.size():
			var d: Dictionary = arr[i]
			d["age"] = float(d["age"]) + delta
			var v: Vector2 = d["v"]
			if k in ["dust", "souls", "petals", "ash", "snow"]:
				v.x += sin(_t * 0.8 + float(d["ph"])) * 6.0 * delta
			if k == "spray":
				v.y += 520.0 * delta
				d["v"] = v
			d["p"] = (d["p"] as Vector2) + v * delta
			var p: Vector2 = d["p"]
			var dead := p.y > vs.y + 40 or p.y < -60 or p.x < -320 or p.x > vs.x + 320
			if d.has("life") and float(d["age"]) > float(d["life"]):
				dead = true
			if k in ["mist", "gas"] and (p.x < -340 or p.x > vs.x + 340):
				d["v"] = -v
				dead = false
			if dead and not (k in ["mist", "gas", "water", "dust"]):
				arr[i] = _spawn(k, false)
			elif dead and k == "dust":
				arr[i] = _spawn(k, true)
	# Lightning, flashes and quakes.
	if not _calm and (kinds.has("lightning") or kinds.has("lightning_far") or kinds.has("flash")):
		_next_strike -= delta
		if _next_strike <= 0.0:
			_strike()
	if _post != null:
		var m := _post.material as ShaderMaterial
		# Follows the layer's fade (a screen-reading rect ignores modulate).
		m.set_shader_parameter("fade", modulate.a * (0.5 if _calm else 1.0))
		m.set_shader_parameter("clock", _t)
		if ray_picture != null and _ray_uv.x >= 0.0:
			m.set_shader_parameter("ray_c", _ray_screen())
			var edge := _pic_local(_ray_uv + Vector2(0.0, _sun_r))
			m.set_shader_parameter("ray_r", (edge - _pic_local(_ray_uv)).length() / maxf(1.0, size.y))
		m.set_shader_parameter("aspect", vs.x / maxf(1.0, vs.y))
		m.set_shader_parameter("grief_t", clampf(_t / 9.0, 0.0, 1.0))
		if kinds.has("shockwave") and not _calm:
			_next_shock -= delta
			if _next_shock <= 0.0:
				m.set_shader_parameter("shock_t", _t)
				m.set_shader_parameter("shock_c", _shock_centre())
				_next_shock = _rng.randf_range(3.4, 5.5)
				_aberr = 0.45
				_shake = maxf(_shake, 0.3)
		if kinds.has("aberration"):
			_aberr = maxf(0.0, _aberr - delta * 1.6)
			m.set_shader_parameter("aberr", (0.0 if _calm else 0.12 + 0.9 * maxf(_aberr, _shake)))
	_flash = maxf(0.0, _flash - delta * 2.6)
	_bolt_t = maxf(0.0, _bolt_t - delta)
	if shake_target != null and is_instance_valid(shake_target):
		if kinds.has("quake") and not _calm:
			_shake = maxf(_shake, 0.35 + 0.65 * maxf(0.0, sin(_t * 0.9)) * (0.5 + 0.5 * sin(_t * 7.3)))
		_shake = maxf(0.0, _shake - delta * 1.8)
		var j := Vector2(sin(_t * 41.0), cos(_t * 37.0)) * 7.0 * _shake
		shake_target.position = _home + j if j.length() > 0.01 else shake_target.position
	queue_redraw()

func _strike() -> void:
	var vs := _vs()
	var far := kinds.has("lightning_far") and not kinds.has("lightning")
	if kinds.has("flash") and not kinds.has("lightning") and not kinds.has("lightning_far"):
		_flash = 0.9
		_shake = 1.0
		_aberr = 1.0
		_next_strike = _rng.randf_range(2.5, 4.5)
		return
	_flash = 0.22 if far else 0.55
	_next_strike = _rng.randf_range(2.0, 5.0)
	if far:
		return
	# A forked bolt in the open sky: it starts over the deepest sky and stops
	# short of the first thing below it (hills, buildings, people), never
	# lower than 45% of the frame.
	var x := _rng.randf_range(vs.x * 0.15, vs.x * 0.85)
	if not _sky.is_empty():
		var best := -1.0
		for k in 6:
			var cx := _rng.randf_range(vs.x * 0.1, vs.x * 0.9)
			if _sky_at(cx, vs.x) > best:
				best = _sky_at(cx, vs.x)
				x = cx
		if best < 0.12:
			return   # no open sky to strike in: just the flash
	var pts := PackedVector2Array([Vector2(x, -10)])
	var y := 0.0
	while true:
		var ny := y + _rng.randf_range(30, 70)
		var nx := x + _rng.randf_range(-45, 45)
		var floor_y := minf(_sky_at(nx, vs.x) - 0.04, 0.45) * vs.y
		if ny > floor_y:
			break
		x = nx
		y = ny
		pts.append(Vector2(x, y))
	if pts.size() < 3:
		return
	# Short bolts read as far away: dimmer, thinner and a weaker flash.
	_bolt_power = clampf(y / (vs.y * 0.45), 0.25, 1.0)
	_flash *= 0.35 + 0.65 * _bolt_power
	_bolt = [pts]
	_bolt_t = 0.22

# ------------------------------------------------------------ drawing ---

func _draw() -> void:
	var vs := _vs()
	for k: String in kinds:
		match k:
			"godrays": pass   # drawn by the post pass (rays from the picture's light)
			"fireglow", "torchglow", "redsky", "flicker": _draw_glow(k, vs)
	# Soft layers first (glows), then streaks and points, so draws batch.
	for k: String in ["mist", "gas", "smoke", "sandhaze", "dusthaze"]:
		if _parts.has(k):
			for d: Dictionary in _parts[k]:
				var c := Color(0.66, 0.6, 0.8, 0.11) if k == "mist" else (Color(0.62, 0.72, 0.22, 0.2) if k == "gas" else (Color(0.8, 0.64, 0.44, 0.3) if k == "sandhaze" else (Color(0.82, 0.7, 0.55, 0.16) if k == "dusthaze" else Color(0.07, 0.05, 0.09, 0.24))))
				var r := float(d["r"]) * (1.0 + 0.08 * sin(_t * 0.6 + float(d["ph"])))
				SoulArt.glow(self, d["p"], r, c)
	if _parts.has("souls"):
		var souls: Array = []
		for d: Dictionary in _parts["souls"]:
			souls.append([d["p"], d["v"], 5.0 * float(d["s"]), Color("#d9c8ff"), _t + float(d["ph"]), 0.55])
		SoulArt.draw_souls(self, souls)
	# Fires (braziers, torches) and lamps: a flickering pool of light at each
	# (lamps a steadier, yellower flame).
	var lights: Array = fires + lamps
	for fi in lights.size():
		var f: Array = lights[fi]
		var lamp := fi >= fires.size()
		var at := _pic_local(Vector2(float(f[0]), float(f[1])))
		var fl := (0.86 + 0.09 * sin(_t * 6.0 + fi * 2.1) + 0.05 * sin(_t * 17.0 + fi * 1.3)) if lamp \
			else (0.78 + 0.14 * sin(_t * 9.0 + fi * 2.1) + 0.08 * sin(_t * 23.0 + fi * 1.3))
		var r := vs.y * 0.075 * (float(f[2]) if f.size() > 2 else 1.0)
		var outer := Color(1.0, 0.6, 0.25, 0.2 * fl) if lamp else Color(1.0, 0.45, 0.15, 0.22 * fl)
		var inner := Color(1.0, 0.85, 0.5, 0.36 * fl) if lamp else Color(1.0, 0.75, 0.4, 0.38 * fl)
		SoulArt.glow(self, at, r * 1.6 * fl, outer)
		SoulArt.glow(self, at, r * 0.6 * fl, inner)
	for k: String in ["embers", "sparks", "fire_embers"]:
		if _parts.has(k):
			for d: Dictionary in _parts[k]:
				var life := float(d.get("life", 3.0))
				var a := clampf(float(d["age"]) * 3.0, 0.0, 1.0) * clampf(1.0 - float(d["age"]) / life, 0.0, 1.0)
				var c := Color(1.0, 0.9, 0.6, a) if k == "sparks" else Color(1.0, 0.55 + 0.3 * sin(float(d["ph"])), 0.2, 0.85 * a)
				SoulArt.glow(self, d["p"], (7.0 if k == "sparks" else 11.0) * float(d["s"]), Color(c, c.a * 0.65))
				draw_rect(Rect2(d["p"], Vector2(3, 3) * float(d["s"])), c)
	if _parts.has("grit"):
		for d: Dictionary in _parts["grit"]:
			var v: Vector2 = d["v"]
			draw_line(d["p"], (d["p"] as Vector2) - v * 0.018, Color(0.92, 0.8, 0.62, 0.45 * float(d["s"])), 1.0)
	if _parts.has("dust"):
		for d: Dictionary in _parts["dust"]:
			var tw := 0.5 + 0.5 * sin(_t * 1.7 + float(d["ph"]))
			# A visible mote with a soft halo catching the light.
			SoulArt.glow(self, d["p"], 5.0 * float(d["s"]), Color(1.0, 0.9, 0.72, 0.12 * tw))
			draw_rect(Rect2(d["p"], Vector2(2.2, 2.2) * float(d["s"])), Color(1.0, 0.92, 0.75, 0.42 * tw))
	if _parts.has("bubbles"):
		for d: Dictionary in _parts["bubbles"]:
			draw_arc(d["p"], 2.5 + 3.0 * float(d["s"]), 0, TAU, 10, Color(0.75, 0.9, 1.0, 0.45), 1.0)
	for k: String in ["ash", "snow"]:
		if _parts.has(k):
			for d: Dictionary in _parts[k]:
				var c := Color(0.6, 0.57, 0.62, 0.8) if k == "ash" else Color(0.95, 0.97, 1.0, 0.85)
				draw_rect(Rect2(d["p"], Vector2(3.0, 3.0) * float(d["s"])), c)
	if _parts.has("petals"):
		for d: Dictionary in _parts["petals"]:
			var p: Vector2 = d["p"]
			# A tumbling petal: its width flips as it turns.
			var w := 7.0 * absf(sin(_t * 2.0 + float(d["ph"]))) + 1.5
			draw_rect(Rect2(p, Vector2(w, 6) * float(d["s"])), Color(0.86, 0.12, 0.14, 0.9))
	if _parts.has("spray"):
		for d: Dictionary in _parts["spray"]:
			var a := clampf(1.0 - float(d["age"]) / float(d["life"]), 0.0, 1.0)
			draw_rect(Rect2(d["p"], Vector2(2.5, 2.5)), Color(0.85, 0.93, 1.0, 0.7 * a))
	if _parts.has("water"):
		for d: Dictionary in _parts["water"]:
			var a := 0.5 + 0.5 * sin(_t * 2.2 + float(d["ph"]) * 3.0)
			var p: Vector2 = d["p"]
			draw_line(p, p + Vector2(10 + 10 * float(d["s"]), 0), Color(0.85, 0.9, 1.0, 0.28 * a), 1.0)
	for k: String in ["rain", "rain_light"]:
		if _parts.has(k):
			var lines := PackedVector2Array()
			var cols := PackedColorArray()
			for d: Dictionary in _parts[k]:
				var p: Vector2 = d["p"]
				var v: Vector2 = d["v"]
				lines.append(p)
				lines.append(p + v * 0.022)
				# One colour per segment (two would make Godot drop the call).
				cols.append(Color(0.75, 0.8, 0.95, 0.11 if k == "rain" else 0.07))
			draw_multiline_colors(lines, cols, 1.0)
	if _bolt_t > 0.0 and not _bolt.is_empty():
		var pts: PackedVector2Array = _bolt[0]
		var a := _bolt_t / 0.22 * (0.3 + 0.7 * _bolt_power)
		var w := 0.45 + 0.55 * _bolt_power
		draw_polyline(pts, Color(0.75, 0.8, 1.0, 0.35 * a), 6.0 * w, true)
		draw_polyline(pts, Color(1, 1, 1, 0.95 * a), maxf(1.0, 2.0 * w), true)
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.92, 0.94, 1.0, _flash * 0.35))

func _draw_rays(vs: Vector2) -> void:
	# Soft shafts of light slanting down from the upper left.
	for i in 6:
		var x := vs.x * (0.05 + 0.17 * i) + sin(_t * 0.15 + i) * 30.0
		var w := 50.0 + 40.0 * sin(i * 1.7)
		var a := 0.045 + 0.025 * sin(_t * 0.5 + i * 1.3)
		var poly := PackedVector2Array([Vector2(x, -10), Vector2(x + w, -10), Vector2(x + w + vs.y * 0.45, vs.y * 0.85), Vector2(x + vs.y * 0.45 - w * 0.6, vs.y * 0.85)])
		draw_colored_polygon(poly, Color(1.0, 0.92, 0.7, a))

func _draw_glow(k: String, vs: Vector2) -> void:
	var f := 0.75 + 0.15 * sin(_t * 9.0) + 0.1 * sin(_t * 23.0 + 1.3)
	match k:
		"fireglow":
			SoulArt.glow(self, Vector2(vs.x * 0.5, vs.y * 1.05), vs.x * 0.75, Color(1.0, 0.42, 0.12, 0.22 * f))
		"torchglow":
			for i in 4:
				SoulArt.glow(self, Vector2(vs.x * (0.15 + 0.23 * i), vs.y * (0.55 + 0.08 * sin(i * 2.0))), 120.0, Color(1.0, 0.6, 0.25, 0.14 * f))
		"flicker":
			draw_rect(Rect2(Vector2.ZERO, vs), Color(1.0, 0.7, 0.35, 0.05 * f))
		"redsky":
			SoulArt.glow(self, Vector2(vs.x * 0.5, vs.y * 0.1), vs.x * 0.8, Color(1.0, 0.25, 0.15, 0.16 + 0.04 * sin(_t * 0.7)))
