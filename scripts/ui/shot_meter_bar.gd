class_name ShotMeterBar
extends Control
## Custom-drawn vertical 2K-style shot timing meter with glowing green sweet-spot window.

var progress: float = 0.0
var ideal_norm: float = 0.65
var green_half_norm: float = 0.055
var is_three: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(26.0, 128.0)
	size = Vector2(26.0, 128.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func update_meter(
	is_active: bool,
	new_progress: float,
	new_ideal: float,
	new_green_half: float,
	three_pt: bool
) -> void:
	visible = is_active
	progress = clampf(new_progress, 0.0, 1.0)
	ideal_norm = clampf(new_ideal, 0.1, 0.95)
	green_half_norm = clampf(new_green_half, 0.02, 0.25)
	is_three = three_pt
	if visible:
		queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var pad: float = 3.0
	var inner_w: float = w - pad * 2.0
	var inner_h: float = h - pad * 2.0

	# Outer dark backing frame
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.05, 0.07, 0.11, 0.88), true)
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.95, 0.96, 1.0, 0.45), false, 1.5)

	# Green sweet-spot zone (drawn from bottom = 0.0 upward to top = 1.0)
	var green_bot: float = clampf(ideal_norm - green_half_norm, 0.0, 1.0)
	var green_top: float = clampf(ideal_norm + green_half_norm, 0.0, 1.0)
	var gy_top: float = pad + inner_h * (1.0 - green_top)
	var gy_bot: float = pad + inner_h * (1.0 - green_bot)
	draw_rect(
		Rect2(Vector2(pad, gy_top), Vector2(inner_w, maxf(gy_bot - gy_top, 4.0))),
		Color(0.16, 0.92, 0.42, 0.42),
		true
	)

	# Live rising fill bar
	var in_green: bool = absf(progress - ideal_norm) <= green_half_norm
	var is_late: bool = progress > (ideal_norm + green_half_norm)
	var fill_color: Color = Color(0.24, 0.78, 1.0, 0.95)
	if in_green:
		fill_color = Color(0.16, 0.98, 0.44, 1.0)
	elif is_late:
		fill_color = Color(0.98, 0.32, 0.24, 0.95)

	var fill_h: float = inner_h * progress
	var fill_y: float = pad + (inner_h - fill_h)
	draw_rect(Rect2(Vector2(pad, fill_y), Vector2(inner_w, fill_h)), fill_color, true)

	# Ideal peak white target tick line
	var ideal_y: float = pad + inner_h * (1.0 - ideal_norm)
	draw_line(Vector2(-3.0, ideal_y), Vector2(w + 3.0, ideal_y), Color(1.0, 1.0, 1.0, 0.98), 2.5)

	# Optional gold highlight cap when shooting from 3PT range
	if is_three:
		draw_rect(Rect2(Vector2(0.0, -7.0), Vector2(w, 4.0)), Color(0.98, 0.78, 0.16, 0.95), true)
