@tool
class_name PrepStation
extends Node2D
## Countertop prep station (Batter Bowl, Sugar Bowl, Lumpia Wrapping Board).
## Drop a raw or cooked FriedItem here to apply that prep step.
## Origin = bottom-centre of the station.

enum Kind { BATTER_BOWL, SUGAR_BOWL, LUMPIA_BOARD }

@export var kind: Kind = Kind.BATTER_BOWL:
	set(value):
		kind = value
		queue_redraw()
@export var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
@export var unlock_day: int = 1
@export var size: Vector2 = Vector2(240, 110)

var hovered: bool = false:
	set(value):
		if hovered != value:
			hovered = value
			queue_redraw()


func _ready() -> void:
	add_to_group(&"prep_station")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	refresh()


func refresh() -> void:
	if not Engine.is_editor_hint():
		visible = FoodCatalog.current_day() >= unlock_day
	queue_redraw()


func is_unlocked() -> bool:
	if Engine.is_editor_hint():
		return true
	return FoodCatalog.current_day() >= unlock_day


func contains_point(global_point: Vector2) -> bool:
	if not visible:
		return false
	var p: Vector2 = to_local(global_point)
	return Rect2(-size.x * 0.5 - 16, -size.y - 70, size.x + 32, size.y + 80).has_point(p)


func get_title() -> String:
	match kind:
		Kind.BATTER_BOWL:
			return "Batter Bowl"
		Kind.SUGAR_BOWL:
			return "Sugar Bowl"
		Kind.LUMPIA_BOARD:
			return "Lumpia Board"
	return "Prep"


## Tries to apply this station's prep to `item`. Returns { "ok": bool, "message": String }.
func try_apply(item: FriedItem) -> Dictionary:
	if not is_unlocked():
		return { "ok": false, "message": "%s unlocks on Day %d!" % [get_title(), unlock_day] }
	match kind:
		Kind.BATTER_BOWL:
			if item.apply_batter():
				return { "ok": true, "message": "%s dipped in batter!" % item.food.display_name }
			if item.food.needs_fan_cut and not item.is_fan_cut:
				return { "ok": false, "message": "Cut %s into a fan with Scissors first!" % item.food.display_name }
			if item.has_batter:
				return { "ok": false, "message": "%s already has batter!" % item.food.display_name }
			return { "ok": false, "message": "%s doesn't need batter." % item.food.display_name }
		Kind.SUGAR_BOWL:
			if item.apply_sugar():
				return { "ok": true, "message": "%s coated with sugar!" % item.food.display_name }
			if item.has_sugar:
				return { "ok": false, "message": "%s already has sugar!" % item.food.display_name }
			if item.food.needs_sugar_after and item.doneness == FriedItem.Doneness.RAW:
				return { "ok": false, "message": "Fry %s first before coating with sugar!" % item.food.display_name }
			return { "ok": false, "message": "%s doesn't need sugar." % item.food.display_name }
		Kind.LUMPIA_BOARD:
			if item.apply_wrap():
				return { "ok": true, "message": "%s wrapped in lumpia wrapper!" % item.food.display_name }
			if item.food.needs_wrap and item.food.needs_sugar_before and not item.has_sugar:
				return { "ok": false, "message": "Coat %s with sugar first!" % item.food.display_name }
			if item.is_wrapped:
				return { "ok": false, "message": "%s is already wrapped!" % item.food.display_name }
			return { "ok": false, "message": "Only Turon gets wrapped here." }
	return { "ok": false, "message": "" }


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if hovered:
		draw_rect(Rect2(-w * 0.5 - 10, -h - 20, w + 20, h + 30), Color(1, 1, 1, 0.14))

	if texture:
		var tex_s: Vector2 = texture.get_size() * 4.0
		draw_texture_rect(texture, Rect2(-tex_s.x * 0.5, -tex_s.y, tex_s.x, tex_s.y), false)
	else:
		match kind:
			Kind.BATTER_BOWL:
				_draw_bowl(Color("d98a3c"), Color("f5b963"), w, h)
			Kind.SUGAR_BOWL:
				_draw_bowl(Color("d6c9b8"), Color("fff8eb"), w, h)
			Kind.LUMPIA_BOARD:
				# Wooden cutting/wrapping board + wrapper stack.
				draw_rect(Rect2(-w * 0.5, -h * 0.32, w, h * 0.32), Color("b88b58"))
				draw_rect(Rect2(-w * 0.45, -h * 0.28, w * 0.9, h * 0.22), Color("d4a772"))
				draw_rect(Rect2(-w * 0.28, -h * 0.46, w * 0.56, h * 0.18), Color("f5ebd6"))

	var font: Font = ThemeDB.fallback_font
	var pos := Vector2(-w * 0.5 - 30, 34)
	draw_string_outline(font, pos, get_title(), HORIZONTAL_ALIGNMENT_CENTER, w + 60, 52, 6, Color.BLACK)
	draw_string(font, pos, get_title(), HORIZONTAL_ALIGNMENT_CENTER, w + 60, 52, Color.WHITE)


func _draw_bowl(bowl_color: Color, fill_color: Color, w: float, h: float) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		var a: float = PI * float(i) / 16.0
		pts.append(Vector2(cos(a) * w * 0.5, -h * 0.72 + sin(a) * h * 0.65))
	draw_colored_polygon(pts, bowl_color)
	draw_rect(Rect2(-w * 0.44, -h * 0.74, w * 0.88, 18), fill_color)
	draw_line(Vector2(-w * 0.5, -h * 0.72), Vector2(w * 0.5, -h * 0.72), bowl_color.lightened(0.25), 6)
