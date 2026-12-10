class_name GhostFlames
extends Control
## Turbulent surface fire fed by the actual cabinet silhouette and reel rims.
## One coherent palette prevents overlapping upgrades from producing rainbow rows.
const FIRE_SHADER = preload("res://shaders/clinging_fire.gdshader")
const PAD := 60
const MASK_SIZE := 622
static var _mask: ImageTexture
var _surface: ColorRect
var _material: ShaderMaterial
var _age := 0.0
var _duration := 0.0
var _clock := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = FIRE_SHADER
	_material.set_shader_parameter("fuel_mask", _fuel())
	_surface = ColorRect.new()
	_surface.position = Stage.MACHINE_POS - Vector2(PAD, PAD)
	_surface.size = Vector2(MASK_SIZE, MASK_SIZE)
	_surface.color = Color.WHITE
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.material = _material
	add_child(_surface)
	clear()

static func _fuel() -> ImageTexture:
	if _mask: return _mask
	var source := UI.tex("res://assets/source/slot-machine.png").get_image()
	source.resize(502, 502, Image.INTERPOLATE_NEAREST)
	var img := Image.create(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	# A soft, uneven fuel bed follows alpha edges: outer contour, crown,
	# lever, spires, feet, and the inside edges of all three reel openings.
	for y in range(2, 500):
		for x in range(2, 500):
			var a := source.get_pixel(x,y).a
			if a < 0.5: continue
			var edge := 0.0
			for offset in [Vector2i(-2,0),Vector2i(2,0),Vector2i(0,-2),Vector2i(0,2)]:
				edge = maxf(edge, a-source.get_pixel(x+offset.x,y+offset.y).a)
			if edge < 0.25: continue
			var uneven := 0.68 + 0.32 * (sin(x*0.21+y*0.13)*0.5+0.5)
			for dy in range(-5,6):
				for dx in range(-5,6):
					var value := maxf(0.0,1.0-Vector2(dx,dy).length()/6.0)*uneven
					var px := x+PAD+dx
					var py := y+PAD+dy
					if value > img.get_pixel(px,py).r: img.set_pixel(px,py,Color(value,value,value,1))
	_mask = ImageTexture.create_from_image(img)
	return _mask

func clear() -> void:
	_duration = 0.0
	_age = 0.0
	if _surface: _surface.visible = false

func _process(delta: float) -> void:
	_clock += delta
	if _duration <= 0.0: return
	_age += delta
	if _age >= _duration:
		clear()
		return
	var f := _age/_duration
	var envelope := minf(1.0,f*6.0)*minf(1.0,(1.0-f)*4.0)
	_material.set_shader_parameter("strength",envelope)
	_material.set_shader_parameter("clock",_clock)
	_material.set_shader_parameter("motion",0.15 if bool(Prefs.s("reduced_motion")) else 1.0)
	_material.set_shader_parameter("brightness",0.5 if bool(Prefs.s("reduced_flashes")) else 1.0)

func for_result(result: Dictionary, _reels: Array, _anchors: Dictionary) -> void:
	var ev: Dictionary = result.get("ev",{})
	var color := Color("#66558d")
	var core := Color("#b5a4c9")
	if int(ev.get("e_pct",0)) > 0:
		color = Color("#a66f32")
		core = Color("#e6c28a")
	elif String(ev.get("rest","")) == "tartarus" or int(ev.get("t",0)) >= 3:
		color = Color("#a63222")
		core = Color("#db9858")
	if bool(ev.get("wild_used",false)):
		color = color.lerp(Color("#75578f"),0.35)
	_age = 0.0
	_duration = Prefs.anim_time(2.8)
	_material.set_shader_parameter("flame_color",color)
	_material.set_shader_parameter("core_color",core)
	_material.set_shader_parameter("strength",0.0)
	_surface.visible = true
