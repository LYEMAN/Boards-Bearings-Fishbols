@tool
class_name ToolSpot
extends Node2D
## A clickable tool hung on the stall (Scooper or Scissors).
## Clicking it selects that tool in KitchenInput. Origin = centre of the sprite.

@export var tool: KitchenInput.Tool = KitchenInput.Tool.SCOOPER
@export var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
@export var size: Vector2 = Vector2(140, 280)

var selected: bool = false:
	set(value):
		if selected != value:
			selected = value
			queue_redraw()

var hovered: bool = false:
	set(value):
		if hovered != value:
			hovered = value
			queue_redraw()


func _ready() -> void:
	add_to_group(&"tool_spot")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func contains_point(global_point: Vector2) -> bool:
	var p: Vector2 = to_local(global_point)
	return Rect2(-size * 0.5, size).has_point(p)


func _draw() -> void:
	var r := Rect2(-size * 0.5, size)
	if selected:
		draw_rect(r.grow(8), Color(1.0, 0.85, 0.35, 0.28))
		draw_rect(r.grow(8), Color("ffd166"), false, 4.0)
	elif hovered:
		draw_rect(r.grow(6), Color(1, 1, 1, 0.16))

	if texture:
		var tex_s: Vector2 = texture.get_size() * 4.0
		var tint := Color(1, 1, 1, 0.45) if selected else Color.WHITE
		draw_texture_rect(texture, Rect2(-tex_s * 0.5, tex_s), false, tint)

	var key_text := str(int(tool) + 1)
	var badge_size := Vector2(38, 38)
	var badge_pos := Vector2(-badge_size.x * 0.5, size.y * 0.5 - badge_size.y - 6)
	var badge_rect := Rect2(badge_pos, badge_size)
	draw_rect(badge_rect, Color("ffd166") if selected else Color(0.1, 0.08, 0.06, 0.9))
	draw_rect(badge_rect, Color.BLACK if selected else Color("ffd166"), false, 2.0)
	var font: Font = ThemeDB.fallback_font
	draw_string(font, badge_pos + Vector2(0, 28), key_text, HORIZONTAL_ALIGNMENT_CENTER, badge_size.x, 24, Color.BLACK if selected else Color.WHITE)
