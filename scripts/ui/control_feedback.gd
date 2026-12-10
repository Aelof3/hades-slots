class_name ControlFeedback
extends Node
## Adds tactile feedback without moving container-managed layout rectangles.
var button: Button
var tween: Tween
var hovered := false
var focused := false

static func attach(target: Button) -> void:
	var feedback := ControlFeedback.new()
	feedback.button = target
	target.add_child(feedback)

func _ready() -> void:
	button.mouse_entered.connect(func() -> void:
		hovered = true
		if not button.disabled: Sfx.play("card_hover" if button.has_meta("card") else "hover")
		_update())
	button.mouse_exited.connect(func() -> void: hovered = false; _update())
	button.focus_entered.connect(func() -> void: focused = true; _update())
	button.focus_exited.connect(func() -> void: focused = false; _update())
	button.button_down.connect(func() -> void: _animate(0.965, 0.08))
	button.button_up.connect(_update)
	button.resized.connect(func() -> void: button.pivot_offset = button.size * 0.5)
	button.pivot_offset = button.size * 0.5

func _update() -> void:
	_animate(1.025 if (hovered or focused) and not button.disabled else 1.0, 0.18)

func _animate(target: float, duration: float) -> void:
	if tween: tween.kill()
	if bool(Prefs.s("reduced_motion")):
		button.scale = Vector2.ONE
		return
	tween = create_tween()
	tween.tween_property(button, "scale", Vector2.ONE * target, Prefs.anim_time(duration)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func reveal(target: Control, delay: float = 0.0) -> void:
	target.modulate.a = 0.0
	var tw := target.create_tween()
	tw.tween_interval(Prefs.anim_time(delay))
	tw.tween_property(target, "modulate:a", 1.0, Prefs.anim_time(0.22))
