@tool
class_name PrepBoard
extends Node2D
## A flat 2D prep board on the counter where food sits still (no gravity/physics)
## while the player cuts, dips, wraps, or skewers it.
## Origin = bottom-centre of the board.

@export var texture: Texture2D = preload("res://Assets/STALL/prep_station.png"):
	set(value):
		texture = value
		queue_redraw()
@export var size: Vector2 = Vector2(772, 144):
	set(value):
		size = value
		queue_redraw()
@export var columns: int = 4
@export var padding: Vector2 = Vector2(60, 20)

var items: Array[FriedItem] = []


func _ready() -> void:
	add_to_group(&"prep_board")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func contains_point(global_point: Vector2) -> bool:
	var p: Vector2 = to_local(global_point)
	return Rect2(-size.x * 0.5 - 16, -size.y - 30, size.x + 32, size.y + 46).has_point(p)


func place_item(item: FriedItem) -> void:
	if item not in items:
		items.append(item)
		var on_exit := _on_item_exiting.bind(item)
		if not item.tree_exiting.is_connected(on_exit):
			item.tree_exiting.connect(on_exit)
	item.set_on_board(true)
	_layout()


func remove_item(item: FriedItem) -> void:
	if item not in items:
		return
	items.erase(item)
	var on_exit := _on_item_exiting.bind(item)
	if item.tree_exiting.is_connected(on_exit):
		item.tree_exiting.disconnect(on_exit)
	item.set_on_board(false)
	_layout()


func _on_item_exiting(item: FriedItem) -> void:
	items.erase(item)
	_layout()


func _layout() -> void:
	var cols: int = maxi(columns, 1)
	var usable_w: float = size.x - padding.x * 2.0
	var cell_w: float = usable_w / float(cols)
	var cell_h: float = 72.0
	for i in items.size():
		var item: FriedItem = items[i]
		if not is_instance_valid(item):
			continue
		var col: int = i % cols
		var row: int = i / cols
		var local_pos := Vector2(
			-size.x * 0.5 + padding.x + (col + 0.5) * cell_w,
			-size.y + padding.y + (row + 0.5) * cell_h
		)
		item.global_rotation = 0.0
		item.global_position = to_global(local_pos)
		PhysicsServer2D.body_set_state(item.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, item.global_transform)


func _draw() -> void:
	var r := Rect2(-size.x * 0.5, -size.y, size.x, size.y)
	if texture:
		draw_texture_rect(texture, r, false)
	else:
		draw_rect(r.grow(8), Color("6b4a2b"))
		draw_rect(r, Color("cfa572"))
		draw_rect(r.grow(-6), Color("deb887"))
	var font: Font = ThemeDB.fallback_font
	var pos := Vector2(-size.x * 0.5, 34)
	draw_string_outline(font, pos, "Prep Board", HORIZONTAL_ALIGNMENT_CENTER, size.x, 52, 6, Color.BLACK)
	draw_string(font, pos, "Prep Board", HORIZONTAL_ALIGNMENT_CENTER, size.x, 52, Color.WHITE)
