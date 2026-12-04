@tool
class_name TrashBin
extends Node2D
## Drop burnt or unwanted food here to throw it away. Origin = bottom-centre.

@export var texture: Texture2D = preload("res://Assets/STALL/trashbin.png"):
	set(value):
		texture = value
		queue_redraw()
@export var size: Vector2 = Vector2(424, 132)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func contains_point(global_point: Vector2) -> bool:
	var p: Vector2 = to_local(global_point)
	return Rect2(-size.x * 0.5 - 20, -size.y - 80, size.x + 40, size.y + 80).has_point(p)


func _draw() -> void:
	if texture:
		var tex_s: Vector2 = texture.get_size() * 4.0
		draw_texture_rect(texture, Rect2(-tex_s.x * 0.5, -tex_s.y, tex_s.x, tex_s.y), false)
	else:
		var body := PackedVector2Array([
			Vector2(-size.x * 0.5, -size.y), Vector2(size.x * 0.5, -size.y),
			Vector2(size.x * 0.4, 0), Vector2(-size.x * 0.4, 0),
		])
		draw_colored_polygon(body, Color("5c6770"))
		draw_rect(Rect2(-size.x * 0.5 - 10, -size.y - 18, size.x + 20, 18), Color("3d454c"))
