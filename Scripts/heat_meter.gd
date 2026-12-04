@tool
class_name HeatMeter
extends Node2D
## Oil heat indicator sized to fit inside the transparent bar on stove_wok.png.
## Origin = top-left of the bar. Placed behind WokBack (z_index = -3) so the stove's border frames it.

@export var oil_node: Node2D
@export var stove_top: CanvasItem
@export var size: Vector2 = Vector2(828, 58):
	set(v):
		size = v
		queue_redraw()
@export var max_heat: float = 1.7
@export var high_heat_threshold: float = 1.25
@export var cold_color: Color = Color.WHITE
@export var hot_color: Color = Color(2.5, 0.1, 0.05)

var _ratio: float = 0.0
var _bar: ProgressBar  # kept for compatibility; drawn cleanly in _draw()


func _ready() -> void:
	if oil_node == null:
		oil_node = get_parent().get_node_or_null("oil")
	if stove_top == null:
		stove_top = get_parent().get_node_or_null("StoveTop") as CanvasItem

	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.visible = false
	add_child(_bar)


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or oil_node == null:
		return
	var temp: float = float(oil_node.heat)
	_ratio = clampf(temp / maxf(max_heat, 0.01), 0.0, 1.0)
	_bar.value = _ratio
	if stove_top:
		stove_top.modulate = cold_color.lerp(hot_color, _ratio)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.08, 0.07, 0.9))
	var fill_w: float = size.x * (_ratio if not Engine.is_editor_hint() else 0.5)
	if fill_w > 0.0:
		var bar_col: Color = Color(0.0, 0.282, 0.511, 1.0).lerp(Color(1.0, 0.28, 0.1), _ratio if not Engine.is_editor_hint() else 0.5)
		draw_rect(Rect2(Vector2.ZERO, Vector2(fill_w, size.y)), bar_col)
