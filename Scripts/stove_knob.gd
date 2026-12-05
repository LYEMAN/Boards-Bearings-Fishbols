class_name StoveKnob
extends Control
## Rotary stove knob (0.0 = Off .. 1.0 = Max). Drag up/right or scroll wheel to adjust.

signal value_changed(new_value: float)

@export_range(0.0, 1.0) var value: float = 0.6:
	set(v):
		var clamped := clampf(v, 0.0, 1.0)
		if not is_equal_approx(value, clamped):
			value = clamped
			queue_redraw()
			value_changed.emit(value)

@export var drag_sensitivity: float = 0.006

var _dragging: bool = false
var _last_mouse: Vector2 = Vector2.ZERO


func _ready() -> void:
	custom_minimum_size = Vector2(54, 54)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Drag or scroll to adjust stove heat"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			_last_mouse = event.position
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			value += 0.08
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			value -= 0.08
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var delta: Vector2 = event.position - _last_mouse
		_last_mouse = event.position
		# Dragging up or right turns the knob up.
		value += (delta.x - delta.y) * drag_sensitivity
		accept_event()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.42
	var start_a: float = deg_to_rad(-225.0)
	var end_a: float = deg_to_rad(45.0)
	var cur_a: float = lerpf(start_a, end_a, value)

	# Outer tick arc (grey track + hot orange/red active arc)
	draw_arc(c, r + 4.0, start_a, end_a, 24, Color(1, 1, 1, 0.2), 3.0)
	if value > 0.01:
		var arc_col: Color = Color("4cc9f0").lerp(Color("ff4d29"), value)
		draw_arc(c, r + 4.0, start_a, cur_a, 24, arc_col, 3.5)

	# Knob body
	draw_circle(c, r, Color("2b2623"))
	draw_arc(c, r, 0, TAU, 24, Color("7a6d62"), 2.0)

	# Pointer line
	var tip: Vector2 = c + Vector2(cos(cur_a), sin(cur_a)) * (r - 4.0)
	draw_line(c, tip, Color("ffd166") if value > 0.01 else Color("888888"), 3.0)
	draw_circle(c, 4.0, Color("4a403a"))
