@tool
class_name ServingContainer
extends Node2D
## Serving package on the counter (Plastic Cup or Small Paper Bag).
## Drop finished food here to pack it for orders.
## Origin = bottom-centre of the container.

signal contents_changed

enum Kind { PLASTIC_CUP, PAPER_BAG, SKEWER }

@export var kind: Kind = Kind.PLASTIC_CUP:
	set(value):
		kind = value
		queue_redraw()
@export var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
@export var size: Vector2 = Vector2(180, 170)

var hovered: bool = false:
	set(value):
		if hovered != value:
			hovered = value
			queue_redraw()

var selected: bool = false:
	set(value):
		if selected != value:
			selected = value
			queue_redraw()

## Stored entries: { "food_id": StringName, "quality": float, "burnt": bool, "raw": bool }
var stored: Array[Dictionary] = []


func _ready() -> void:
	add_to_group(&"serving_container")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func contains_point(global_point: Vector2) -> bool:
	var p: Vector2 = to_local(global_point)
	return Rect2(-size.x * 0.5 - 20, -size.y - 70, size.x + 40, size.y + 80).has_point(p)


func get_title() -> String:
	match kind:
		Kind.PLASTIC_CUP:
			return "Plastic Cup"
		Kind.PAPER_BAG:
			return "Small Paper Bag"
		Kind.SKEWER:
			return "Skewers"
	return "Container"


func expected_serve_type() -> FoodData.ServeContainer:
	match kind:
		Kind.PLASTIC_CUP:
			return FoodData.ServeContainer.PLASTIC_CUP
		Kind.PAPER_BAG:
			return FoodData.ServeContainer.PAPER_BAG
		Kind.SKEWER:
			return FoodData.ServeContainer.SKEWER
	return FoodData.ServeContainer.PLASTIC_CUP


func accepts_food(food: FoodData) -> bool:
	return food != null and food.serve_in == expected_serve_type()


## Attempts to pack `item` into this container. Returns { "ok": bool, "message": String }.
func try_add_item(item: FriedItem) -> Dictionary:
	if not accepts_food(item.food):
		var right_place := "a Plastic Cup" if item.food.serve_in == FoodData.ServeContainer.PLASTIC_CUP else ("a Small Paper Bag" if item.food.serve_in == FoodData.ServeContainer.PAPER_BAG else "a Skewer")
		return { "ok": false, "message": "%s goes in %s!" % [item.food.display_name, right_place] }
	if not item.is_ready_to_serve():
		return { "ok": false, "message": item.missing_serve_reason() }

	stored.append({
		"food_id": item.food.id,
		"quality": item.get_quality(),
		"burnt": item.doneness == FriedItem.Doneness.BURNT,
		"raw": item.get_quality() < 0.6,
	})
	item.queue_free()
	contents_changed.emit()
	queue_redraw()
	return { "ok": true, "message": "%s packed in %s!" % [item.food.display_name, get_title()] }


## Number of order units of `food_id` packed in this container.
func count(food_id: StringName) -> int:
	return raw_piece_count(food_id)


func raw_piece_count(food_id: StringName) -> int:
	var n: int = 0
	for entry in stored:
		if entry["food_id"] == food_id:
			n += 1
	return n


## Removes `qty` order units of `food_id` (best quality first) and returns their entries.
func take_entries(food_id: StringName, qty: int) -> Array[Dictionary]:
	var matching: Array[Dictionary] = []
	for entry in stored:
		if entry["food_id"] == food_id:
			matching.append(entry)
	if matching.size() < qty:
		return []
	matching.sort_custom(func(a: Dictionary, b: Dictionary): return float(a["quality"]) > float(b["quality"]))
	var taken: Array[Dictionary] = matching.slice(0, qty)
	for entry in taken:
		stored.erase(entry)
	contents_changed.emit()
	queue_redraw()
	return taken


func clear_all() -> void:
	stored.clear()
	contents_changed.emit()
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if kind == Kind.SKEWER and selected:
		var sel_rect := Rect2(-w * 0.5 - 10, -h - 20, w + 20, h + 30)
		draw_rect(sel_rect, Color(1.0, 0.85, 0.35, 0.28))
		draw_rect(sel_rect, Color("ffd166"), false, 4.0)
	elif hovered:
		draw_rect(Rect2(-w * 0.5 - 10, -h - 20, w + 20, h + 30), Color(1, 1, 1, 0.14))

	if texture:
		var tex_s: Vector2 = texture.get_size() * 4.0
		draw_texture_rect(texture, Rect2(-tex_s.x * 0.5, -tex_s.y, tex_s.x, tex_s.y), false)
	elif kind == Kind.PLASTIC_CUP:
		var cup := PackedVector2Array([
			Vector2(-w * 0.42, -h), Vector2(w * 0.42, -h),
			Vector2(w * 0.3, 0), Vector2(-w * 0.3, 0),
		])
		draw_colored_polygon(cup, Color(0.85, 0.94, 1.0, 0.55))
		draw_polyline(cup + PackedVector2Array([cup[0]]), Color(0.65, 0.8, 0.95), 4)
		draw_rect(Rect2(-w * 0.46, -h - 10, w * 0.92, 12), Color(0.9, 0.97, 1.0, 0.85))
	elif kind == Kind.PAPER_BAG:
		# Small brown paper bag.
		var bag := PackedVector2Array([
			Vector2(-w * 0.44, -h), Vector2(w * 0.44, -h),
			Vector2(w * 0.48, 0), Vector2(-w * 0.48, 0),
		])
		draw_colored_polygon(bag, Color("c49a6c"))
		draw_line(Vector2(-w * 0.44, -h), Vector2(w * 0.44, -h), Color("9b744b"), 6)
	else:
		# Bamboo skewer stand / holder.
		draw_rect(Rect2(-w * 0.4, -h * 0.45, w * 0.8, h * 0.45), Color("8c5e35"))
		draw_rect(Rect2(-w * 0.44, -h * 0.5, w * 0.88, 12), Color("a87444"))
		for x_off in [-26.0, 0.0, 26.0]:
			draw_line(Vector2(x_off, -h * 0.45), Vector2(x_off * 1.3, -h * 0.95), Color("d9b578"), 6)

	var font: Font = ThemeDB.fallback_font
	if not stored.is_empty():
		var badge := "%d" % stored.size()
		draw_circle(Vector2(w * 0.32, -h + 10), 22, Color("2b9348"))
		draw_string(font, Vector2(w * 0.32 - 20, -h + 19), badge, HORIZONTAL_ALIGNMENT_CENTER, 40, 26, Color.WHITE)

	var pos := Vector2(-w * 0.5 - 30, 34)
	draw_string_outline(font, pos, get_title(), HORIZONTAL_ALIGNMENT_CENTER, w + 60, 24, 6, Color.BLACK)
	draw_string(font, pos, get_title(), HORIZONTAL_ALIGNMENT_CENTER, w + 60, 24, Color.WHITE)

	if kind == Kind.SKEWER:
		var badge_size := Vector2(38, 38)
		var badge_pos := Vector2(-badge_size.x * 0.5, -h - 32)
		var badge_rect := Rect2(badge_pos, badge_size)
		draw_rect(badge_rect, Color("ffd166") if selected else Color(0.1, 0.08, 0.06, 0.9))
		draw_rect(badge_rect, Color.BLACK if selected else Color("ffd166"), false, 2.0)
		draw_string(font, badge_pos + Vector2(0, 28), "3", HORIZONTAL_ALIGNMENT_CENTER, badge_size.x, 24, Color.BLACK if selected else Color.WHITE)
