class_name Stirrer
extends AnimatableBody2D
## A skimmer (salok) that follows the mouse and scoops cooked food out of the wok.
## Upgradable via Bigger Scooper to grow larger and hold more cooked pieces at once.

signal item_stuck(item: FriedItem)
signal item_released(item: FriedItem)

const SCOOPER_TEX: Texture2D = preload("res://Assets/STALL/scooper.png")

@export var radius: float = 26.0
## Extra reach beyond `radius` for catching a piece of food onto the skimmer.
@export var stick_margin: float = 8.0
## Maximum cooked pieces this scooper can hold at once (1 + bigger_scooper level).
@export var max_capacity: int = 1

var active: bool = false
var target: Vector2 = Vector2.ZERO:
	set(value):
		target = value
		if active:
			_sync_positions()
var stuck_items: Array[FriedItem] = []
var _shape: CollisionShape2D


func _ready() -> void:
	sync_to_physics = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Scooper has no physics collision so it never knocks food around in the wok.
	collision_layer = 0
	collision_mask = 0
	_shape = CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	_shape.shape = circle
	_shape.disabled = true
	add_child(_shape)
	visible = false


func has_stuck_items() -> bool:
	_prune_invalid()
	return not stuck_items.is_empty()


func get_primary_stuck() -> FriedItem:
	_prune_invalid()
	return stuck_items[0] if not stuck_items.is_empty() else null


func start(at: Vector2) -> void:
	active = true
	target = at
	global_position = at
	visible = true


func stop() -> Array[FriedItem]:
	active = false
	visible = false
	return release_all_stuck()


func release_item(item: FriedItem) -> void:
	stuck_items.erase(item)
	if is_instance_valid(item):
		item.release()
		item_released.emit(item)


func release_all_stuck() -> Array[FriedItem]:
	_prune_invalid()
	var released: Array[FriedItem] = stuck_items.duplicate()
	stuck_items.clear()
	for item in released:
		item.release()
		item_released.emit(item)
	return released


func _prune_invalid() -> void:
	for i in range(stuck_items.size() - 1, -1, -1):
		if not is_instance_valid(stuck_items[i]):
			stuck_items.remove_at(i)


func _process(_delta: float) -> void:
	if active:
		_sync_positions()


func _sync_positions() -> void:
	global_position = target
	_prune_invalid()
	for i in stuck_items.size():
		var offset := Vector2.ZERO
		if i > 0:
			var angle: float = TAU * float(i - 1) / float(maxi(stuck_items.size() - 1, 1))
			offset = Vector2(cos(angle), sin(angle)) * minf(radius * 0.55, 22.0)
		var pos := global_position + offset
		stuck_items[i].hold_target = pos
		if stuck_items[i].collision_layer == 0:
			stuck_items[i].global_position = pos


func _physics_process(_delta: float) -> void:
	if not active:
		return
	_sync_positions()

	if stuck_items.size() < max_capacity:
		for candidate in _find_items_to_stick(max_capacity - stuck_items.size()):
			_stick(candidate)


func _stick(item: FriedItem) -> void:
	if item in stuck_items or stuck_items.size() >= max_capacity:
		return
	stuck_items.append(item)
	item.hold(false)
	item.hold_target = global_position
	item_stuck.emit(item)


func _find_items_to_stick(limit: int) -> Array[FriedItem]:
	var shape := CircleShape2D.new()
	shape.radius = radius + stick_margin
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 2
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var hits: Array[FriedItem] = []
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var body = hit.collider
		if not (body is FriedItem) or body.is_queued_for_deletion() or body.is_held or body in stuck_items:
			continue
		var can_scoop_wok: bool = not body.is_plated and not body.is_on_board and body.doneness != FriedItem.Doneness.RAW
		var can_scoop_board: bool = body.is_on_board and body.is_ready_to_serve() and body.food.skewer_count <= 0
		if can_scoop_wok or can_scoop_board:
			hits.append(body)
	hits.sort_custom(func(a: FriedItem, b: FriedItem): return a.global_position.distance_squared_to(global_position) < b.global_position.distance_squared_to(global_position))
	if hits.size() > limit:
		return hits.slice(0, limit)
	return hits


func _draw() -> void:
	if SCOOPER_TEX:
		var tex_s: Vector2 = SCOOPER_TEX.get_size() * 4.0
		# Align the skimmer basket near (0, 0) so the handle extends up-right.
		draw_texture_rect(SCOOPER_TEX, Rect2(-tex_s.x * 0.5, -tex_s.y + radius * 1.4, tex_s.x, tex_s.y), false)
	else:
		draw_line(Vector2(radius * 0.6, -radius * 0.6), Vector2(radius * 4.0, -radius * 7.0), Color("c8a165"), 10)
		draw_circle(Vector2.ZERO, radius, Color(0.75, 0.75, 0.75, 0.55))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color("9a9a9a"), 4)
