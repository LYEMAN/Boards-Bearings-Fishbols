@tool
class_name WokKnob
extends Node2D
## Interactive rotary knob placed over the stove_wok.png knob in wok.tscn.
## Rotates stove_knob_arrow.png around the knob centre as you drag or scroll over it.

signal value_changed(new_value: float)

const ARROW_TEX: Texture2D = preload("res://Assets/STALL/stove_knob_arrow.png")

@export_range(0.0, 1.0) var value: float = 0.6:
	set(v):
		var clamped := clampf(v, 0.0, 1.0)
		if not is_equal_approx(value, clamped):
			value = clamped
			_update_arrow()
			value_changed.emit(value)

@export var hit_radius: float = 65.0:
	set(v):
		hit_radius = v
		queue_redraw()
@export var show_hitbox: bool = false:
	set(v):
		show_hitbox = v
		queue_redraw()
@export var drag_sensitivity: float = 0.006
## Angle (degrees) at value = 0.0 and value = 1.0 (0 = pointing straight up).
@export var min_angle_deg: float = -135.0
@export var max_angle_deg: float = 135.0

var _arrow: Sprite2D
var _dragging: bool = false
var _last_mouse: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group(&"wok_knob")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arrow = Sprite2D.new()
	_arrow.texture = ARROW_TEX
	_arrow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arrow.scale = Vector2(4, 4)
	# Bottom-centre of the 3x11 sprite is the pivot at the knob's centre.
	_arrow.centered = false
	_arrow.offset = Vector2(-1.5, -11.0)
	add_child(_arrow)
	_update_arrow()


func _update_arrow() -> void:
	if _arrow:
		_arrow.rotation = deg_to_rad(lerpf(min_angle_deg, max_angle_deg, value))


func contains_point(global_point: Vector2) -> bool:
	return global_position.distance_to(global_point) <= hit_radius


func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var mouse: Vector2 = get_global_mouse_position()
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and contains_point(mouse):
				_dragging = true
				_last_mouse = mouse
				get_viewport().set_input_as_handled()
			elif not event.pressed and _dragging:
				_dragging = false
				get_viewport().set_input_as_handled()
		elif event.pressed and contains_point(mouse) and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			value += 0.08
			get_viewport().set_input_as_handled()
		elif event.pressed and contains_point(mouse) and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			value -= 0.08
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var mouse: Vector2 = get_global_mouse_position()
		var delta: Vector2 = mouse - _last_mouse
		_last_mouse = mouse
		value += (delta.x - delta.y) * drag_sensitivity
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if Engine.is_editor_hint() or show_hitbox:
		draw_circle(Vector2.ZERO, hit_radius, Color(0.2, 0.85, 1.0, 0.22))
		draw_arc(Vector2.ZERO, hit_radius, 0, TAU, 32, Color(0.2, 0.85, 1.0, 0.9), 3.0)
