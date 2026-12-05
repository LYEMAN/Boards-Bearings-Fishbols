class_name KitchenInput
extends Node2D
## Mouse controls for the cooking station.
##   Tools (1 = Scooper, 2 = Scissors, 3 = Skewer):
##     Scooper:
##       Click ingredient container -> Fishball/Tempura drop into wok; others spawn on Prep Board
##       Drag board food to prep    -> applies prep (or ignores wrong prep) & teleports back to board
##       Click ready food on board  -> teleports above the wok to drop into oil
##       Drag empty space in wok    -> stir & scoop 1 cooked piece onto scooper until placed on Board/Cup/Bag/Skewers/Trash
##       Right-click a piece        -> flip it
##     Scissors:
##       Click raw Pinaypay on board  -> cut into a fan shape
##       Click cooked Tempura         -> cut into 3 pieces on the board
##     Skewer:
##       Click cooked Banana Cue (x2) or Kamote Cue (x3) -> skewer onto a skewer

signal item_spawned(item: FriedItem)
signal tool_changed(tool: Tool)
signal action_feedback(message: String, ok: bool)

enum Tool { SCOOPER, SCISSORS, SKEWER }
const TOOL_NAMES := ["Scooper", "Scissors", "Skewer"]

const FRIED_ITEM_SCENE: PackedScene = preload("res://Scenes/fried_item.tscn")
const SCISSORS_CURSOR_TEX: Texture2D = preload("res://Assets/STALL/scissors.png")
const SKEWER_CURSOR_TEX: Texture2D = preload("res://Assets/FOOD/skewer.png")

@export var item_parent: Node2D
@export var trash: TrashBin
@export var stirrer: Stirrer
@export var oil: Node2D
@export var prep_board: PrepBoard
@export var skewer_stand: ServingContainer
## How close (world px) the mouse has to be to grab a piece.
@export var pick_radius: float = 20.0

var active_tool: Tool = Tool.SCOOPER
var held: FriedItem = null
var hovered: FriedItem = null
## Pieces currently skewered on the skewer in hand (for Banana Cue x2 / Kamote Cue x3).
var skewer_buffer: Array[FriedItem] = []
var skewer_food: FoodData = null
var _held_from_board: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _font: Font
var _cursor_layer: CanvasLayer
var _cursor_sprite: Sprite2D
var _hiding_os_cursor: bool = false


func _ready() -> void:
	_font = ThemeDB.fallback_font
	z_index = 50  # draw hover info above everything in the world
	if item_parent == null:
		item_parent = get_parent()
	if stirrer and not stirrer.item_stuck.is_connected(_on_stirrer_item_stuck):
		stirrer.item_stuck.connect(_on_stirrer_item_stuck)
	_cursor_layer = CanvasLayer.new()
	_cursor_layer.layer = 15
	add_child(_cursor_layer)
	_cursor_sprite = Sprite2D.new()
	_cursor_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cursor_sprite.visible = false
	_cursor_layer.add_child(_cursor_sprite)
	visibility_changed.connect(_on_visibility_changed)
	_update_tool_cursor()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		if held != null:
			_release_held()
		if stirrer and stirrer.active:
			for it in stirrer.release_all_stuck():
				if prep_board:
					prep_board.place_item(it)
			stirrer.stop()
	_update_tool_cursor()


func _exit_tree() -> void:
	if _hiding_os_cursor:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_hiding_os_cursor = false


func _on_stirrer_item_stuck(item: FriedItem) -> void:
	if is_instance_valid(item) and item.is_on_board and prep_board:
		prep_board.remove_item(item)


func set_tool(new_tool: Tool) -> void:
	if active_tool == new_tool:
		_update_tool_cursor()
		return
	if held:
		_release_held()
	if stirrer and stirrer.active:
		stirrer.stop()
	# Return any half-finished skewer pieces if switching away from Skewer.
	if active_tool == Tool.SKEWER and not skewer_buffer.is_empty():
		_cancel_skewer()
	active_tool = new_tool
	for ts in get_tree().get_nodes_in_group(&"tool_spot"):
		if ts is ToolSpot:
			ts.selected = ts.tool == active_tool
	if skewer_stand:
		skewer_stand.selected = active_tool == Tool.SKEWER
	_update_tool_cursor()
	tool_changed.emit(active_tool)
	queue_redraw()


func _update_tool_cursor() -> void:
	if _cursor_sprite == null:
		return
	var is_paused: bool = get_tree() != null and get_tree().paused
	var show_tool_cursor: bool = is_visible_in_tree() and not is_paused and (active_tool == Tool.SCISSORS or active_tool == Tool.SKEWER)
	if show_tool_cursor:
		if active_tool == Tool.SCISSORS:
			_cursor_sprite.texture = SCISSORS_CURSOR_TEX
			_cursor_sprite.scale = Vector2(0.75, 0.75)
			_cursor_sprite.rotation = 45.0
			_cursor_sprite.offset = Vector2(7, 15)
		else:
			_cursor_sprite.texture = SKEWER_CURSOR_TEX
			_cursor_sprite.scale = Vector2(1.5, 0.8)
			_cursor_sprite.rotation = -0.35
			_cursor_sprite.offset = Vector2(0, 44)
		_cursor_sprite.position = get_viewport().get_mouse_position()
		_cursor_sprite.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		_hiding_os_cursor = true
	else:
		_cursor_sprite.visible = false
		if _hiding_os_cursor:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_hiding_os_cursor = false


func spawn_food(food: FoodData, at: Vector2) -> FriedItem:
	var item: FriedItem = FRIED_ITEM_SCENE.instantiate()
	item.food = food
	item_parent.add_child(item)
	item.global_position = at
	item_spawned.emit(item)
	return item


func _random_wok_drop_pos() -> Vector2:
	if oil:
		var x: float = randf_range(oil.water_size.x * 0.2, oil.water_size.x * 0.8)
		return oil.to_global(Vector2(x, -140.0))
	return Vector2(randf_range(250.0, 850.0), 0.0)


func _needs_pre_cook_prep(food: FoodData) -> bool:
	return food.needs_fan_cut or food.needs_batter or food.needs_sugar_before or food.needs_wrap


## Clicking a container: direct-fry foods drop above the wok; prep foods spawn still on the Prep Board.
func spawn_from_container(food: FoodData) -> FriedItem:
	if active_tool != Tool.SCOOPER:
		set_tool(Tool.SCOOPER)
	if not _needs_pre_cook_prep(food) or prep_board == null:
		return spawn_food(food, _random_wok_drop_pos())
	var item := spawn_food(food, prep_board.global_position)
	prep_board.place_item(item)
	return item


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed:
		var mouse: Vector2 = get_global_mouse_position()
		if event.button_index == MOUSE_BUTTON_LEFT:
			# If cooked item(s) are already stuck on the scooper, clicking tries to place them.
			if stirrer and stirrer.active and stirrer.has_stuck_items():
				_try_place_scooped(mouse)
				get_viewport().set_input_as_handled()
				return

			# 1. Clickable tools hung on the table (Scooper / Scissors) or SkewerStand (Skewer)
			var tool_spot := _tool_spot_at(mouse)
			if tool_spot:
				set_tool(tool_spot.tool)
				action_feedback.emit("%s selected!" % TOOL_NAMES[tool_spot.tool], true)
				get_viewport().set_input_as_handled()
				return

			var item := _item_at(mouse)
			var serve_click := _serving_container_at(mouse)
			if serve_click and serve_click.kind == ServingContainer.Kind.SKEWER and item == null:
				set_tool(Tool.SKEWER)
				action_feedback.emit("Skewer selected! Click cooked Banana/Kamote Cue to skewer.", true)
				get_viewport().set_input_as_handled()
				return

			match active_tool:
				Tool.SCOOPER:
					var container := _container_at(mouse)
					if item and item.is_on_board:
						if item.ready_to_cook:
							_send_to_wok(item)
						elif item.is_ready_to_serve() and item.food.skewer_count <= 0 and stirrer:
							stirrer.start(mouse)
						else:
							_grab(item)
					elif container:
						if container.is_unlocked():
							spawn_from_container(container.food)
						else:
							container.shake()
					elif stirrer:
						stirrer.start(mouse)
				Tool.SCISSORS:
					if item:
						_use_scissors(item)
					else:
						action_feedback.emit("Click raw Pinaypay or cooked Tempura with Scissors.", false)
				Tool.SKEWER:
					if item:
						_use_skewer(item)
					else:
						action_feedback.emit("Click cooked Banana Cue or Kamote Cue with Skewer.", false)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var item := _item_at(mouse)
			if active_tool == Tool.SKEWER and not skewer_buffer.is_empty():
				_cancel_skewer()
				get_viewport().set_input_as_handled()
			elif item:
				item.flip()
				get_viewport().set_input_as_handled()


func _use_scissors(item: FriedItem) -> void:
	# 1. Raw Pinaypay -> fan cut
	if item.food.needs_fan_cut:
		if item.apply_fan_cut():
			action_feedback.emit("Cut %s into a fan! Now dip in Batter." % item.food.display_name, true)
		elif item.is_fan_cut:
			action_feedback.emit("%s is already fan-cut." % item.food.display_name, false)
		else:
			action_feedback.emit("Cut %s while it's raw!" % item.food.display_name, false)
		return

	# 2. Cooked Tempura -> cut in place into a clump of 3 pieces (single entity)
	if item.food.cut_pieces_after_cook > 1:
		if item.is_cut_piece:
			action_feedback.emit("Tempura is already cut!", false)
			return
		if item.doneness == FriedItem.Doneness.RAW:
			action_feedback.emit("Fry Tempura before cutting it!", false)
			return
		item.make_cut_piece()
		action_feedback.emit("Cut Tempura into %d pieces! Drag it into the Plastic Cup." % item.food.cut_pieces_after_cook, true)
		return

	action_feedback.emit("%s doesn't need to be cut." % item.food.display_name, false)


func _use_skewer(item: FriedItem) -> void:
	if not item.visible or item in skewer_buffer:
		return
	if item.food.skewer_count <= 0:
		action_feedback.emit("%s isn't served on a skewer." % item.food.display_name, false)
		return
	if item.is_skewered:
		action_feedback.emit("Already skewered!", false)
		return
	if item.doneness == FriedItem.Doneness.RAW:
		action_feedback.emit("Fry %s before skewering!" % item.food.display_name, false)
		return
	if skewer_food != null and skewer_food != item.food:
		action_feedback.emit("Finish or right-click to cancel your %s skewer first!" % skewer_food.display_name, false)
		return

	if item.is_on_board and prep_board:
		prep_board.remove_item(item)
	item.set_plated(true)
	item.collision.set_deferred("disabled", true)
	item.collision_layer = 0
	item.collision_mask = 0
	item.visible = false
	skewer_food = item.food
	skewer_buffer.append(item)

	var need: int = skewer_food.skewer_count
	if skewer_buffer.size() < need:
		action_feedback.emit("Skewered %d / %d %s" % [skewer_buffer.size(), need, skewer_food.display_name], true)
		return

	# Complete skewer: combine into one skewered FriedItem with averaged progress.
	var sum_a: float = 0.0
	var sum_b: float = 0.0
	var max_burn_mult: float = 1.0
	for p in skewer_buffer:
		sum_a += p.side_progress[FriedItem.SIDE_A]
		sum_b += p.side_progress[FriedItem.SIDE_B]
		max_burn_mult = maxf(max_burn_mult, p._last_burn_mult)
		p.queue_free()
	var finished := spawn_food(skewer_food, get_global_mouse_position())
	finished._last_burn_mult = max_burn_mult
	finished.side_progress[FriedItem.SIDE_A] = sum_a / float(need)
	finished.side_progress[FriedItem.SIDE_B] = sum_b / float(need)
	finished.make_skewered()
	skewer_buffer.clear()
	skewer_food = null
	if skewer_stand:
		var res := skewer_stand.try_add_item(finished)
		action_feedback.emit(res["message"], res["ok"])
	else:
		action_feedback.emit("Skewered %d %s!" % [need, finished.food.display_name], true)


func _cancel_skewer() -> void:
	for p in skewer_buffer:
		if is_instance_valid(p):
			p.collision.set_deferred("disabled", false)
			p.collision_layer = 2
			p.collision_mask = 1 | 2 | 4
			p.visible = true
			if prep_board:
				prep_board.place_item(p)
			else:
				p.set_plated(false)
				p.global_position = get_global_mouse_position() + Vector2(randf_range(-20, 20), 0)
	skewer_buffer.clear()
	skewer_food = null


func _container_at(pos: Vector2) -> IngredientContainer:
	for c in get_tree().get_nodes_in_group(&"ingredient_container"):
		if c is IngredientContainer and c.is_visible_in_tree() and c.contains_point(pos):
			return c
	return null


func _prep_at(pos: Vector2) -> PrepStation:
	for s in get_tree().get_nodes_in_group(&"prep_station"):
		if s is PrepStation and s.is_visible_in_tree() and s.contains_point(pos):
			return s
	return null


func _serving_container_at(pos: Vector2) -> ServingContainer:
	for sc in get_tree().get_nodes_in_group(&"serving_container"):
		if sc is ServingContainer and sc.is_visible_in_tree() and sc.contains_point(pos):
			return sc
	return null


func _tool_spot_at(pos: Vector2) -> ToolSpot:
	for ts in get_tree().get_nodes_in_group(&"tool_spot"):
		if ts is ToolSpot and ts.is_visible_in_tree() and ts.contains_point(pos):
			return ts
	return null


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_1 or event.keycode == KEY_KP_1:
			set_tool(Tool.SCOOPER)
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_2 or event.keycode == KEY_KP_2:
			set_tool(Tool.SCISSORS)
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_3 or event.keycode == KEY_KP_3:
			set_tool(Tool.SKEWER)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		if _cursor_sprite and _cursor_sprite.visible:
			_cursor_sprite.position = get_viewport().get_mouse_position()
		var mouse: Vector2 = get_global_mouse_position()
		if held and is_instance_valid(held):
			held.hold_target = mouse
			if held.collision_layer == 0:
				held.global_position = mouse
		if stirrer and stirrer.active:
			stirrer.target = mouse
	elif event is InputEventMouseButton and event.pressed == false and event.button_index == MOUSE_BUTTON_LEFT:
		if held:
			_release_held()
		elif stirrer and stirrer.active:
			if stirrer.has_stuck_items():
				_try_place_scooped(get_global_mouse_position())
			else:
				stirrer.stop()


func _physics_process(_delta: float) -> void:
	var mouse: Vector2 = get_global_mouse_position()
	if held and not is_instance_valid(held):
		held = null
		_held_from_board = false
	if held:
		held.hold_target = mouse
	if stirrer and stirrer.active:
		stirrer.target = mouse

	var active_item: FriedItem = held if held else (stirrer.get_primary_stuck() if (stirrer and stirrer.has_stuck_items()) else null)
	var new_hover: FriedItem = active_item if active_item else _item_at(mouse)
	if new_hover != hovered:
		hovered = new_hover

	var hover_container: IngredientContainer = null if (active_item or new_hover) else _container_at(mouse)
	for c in get_tree().get_nodes_in_group(&"ingredient_container"):
		c.hovered = c == hover_container

	var hover_prep: PrepStation = _prep_at(mouse) if active_item else null
	for s in get_tree().get_nodes_in_group(&"prep_station"):
		s.hovered = s == hover_prep

	var hover_serve: ServingContainer = _serving_container_at(mouse) if active_item else null
	for sc in get_tree().get_nodes_in_group(&"serving_container"):
		sc.hovered = sc == hover_serve
		sc.selected = sc.kind == ServingContainer.Kind.SKEWER and active_tool == Tool.SKEWER

	var hover_tool: ToolSpot = _tool_spot_at(mouse) if not active_item else null
	for ts in get_tree().get_nodes_in_group(&"tool_spot"):
		ts.hovered = ts == hover_tool
		ts.selected = ts.tool == active_tool

	queue_redraw()


func _send_to_wok(item: FriedItem) -> void:
	if item.is_on_board and prep_board:
		prep_board.remove_item(item)
	item.release()
	item.global_position = _random_wok_drop_pos()
	item.linear_velocity = Vector2.ZERO
	item.angular_velocity = 0.0
	PhysicsServer2D.body_set_state(item.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, item.global_transform)


func _grab(item: FriedItem) -> void:
	_held_from_board = item.is_on_board
	_drag_start_pos = get_global_mouse_position()
	if item.is_on_board and prep_board:
		prep_board.remove_item(item)
	held = item
	item.hold_target = _drag_start_pos
	item.hold(not _held_from_board)


func _release_held() -> void:
	var item := held
	var from_board := _held_from_board
	held = null
	_held_from_board = false
	if not is_instance_valid(item):
		return

	item.release()
	var mouse: Vector2 = get_global_mouse_position()
	var was_click: bool = from_board and mouse.distance_to(_drag_start_pos) < 10.0

	if was_click:
		if item.doneness == FriedItem.Doneness.RAW:
			if item.ready_to_cook:
				_send_to_wok(item)
				return
			action_feedback.emit(item.missing_prep_reason(), false)
		if prep_board:
			prep_board.place_item(item)
		return

	if from_board:
		if trash and trash.contains_point(mouse):
			item.queue_free()
			return
		var prep := _prep_at(mouse)
		if prep:
			var res := prep.try_apply(item)
			action_feedback.emit(res["message"], res["ok"])
			if prep_board:
				prep_board.place_item(item)
			return
		var serve := _serving_container_at(mouse)
		if serve:
			var res := serve.try_add_item(item)
			action_feedback.emit(res["message"], res["ok"])
			if not res["ok"] and prep_board:
				prep_board.place_item(item)
			return
		# Wrong/empty drop from board -> teleport back to the board.
		if prep_board:
			prep_board.place_item(item)
		return

	if trash and trash.contains_point(mouse):
		item.queue_free()
		return
	if prep_board and prep_board.contains_point(mouse):
		prep_board.place_item(item)
		return
	var serve := _serving_container_at(mouse)
	if serve:
		var res := serve.try_add_item(item)
		action_feedback.emit(res["message"], res["ok"])


## Scooped cooked food can ONLY leave the scooper onto the Prep Board, a Serving Container, or Trash.
func _try_place_scooped(mouse: Vector2) -> void:
	if not stirrer.has_stuck_items():
		stirrer.stop()
		return

	if trash and trash.contains_point(mouse):
		for it in stirrer.release_all_stuck():
			it.queue_free()
		stirrer.stop()
		return

	if prep_board and prep_board.contains_point(mouse):
		for it in stirrer.release_all_stuck():
			prep_board.place_item(it)
		stirrer.stop()
		return

	var serve := _serving_container_at(mouse)
	if serve:
		var any_ok := false
		var last_msg := ""
		for it in stirrer.stuck_items.duplicate():
			var res := serve.try_add_item(it)
			last_msg = res["message"]
			if res["ok"]:
				any_ok = true
				stirrer.stuck_items.erase(it)
		action_feedback.emit(last_msg, any_ok)
		if not stirrer.has_stuck_items():
			stirrer.stop()
		return

	action_feedback.emit("Place cooked food on the Prep Board, Plastic Cup, Paper Bag, or Trash!", false)


func _item_at(pos: Vector2) -> FriedItem:
	var shape := CircleShape2D.new()
	shape.radius = pick_radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, pos)
	query.collision_mask = 2
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var best: FriedItem = null
	var best_dist: float = INF
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var body = hit.collider
		if body is FriedItem and body.visible and not body.is_queued_for_deletion() and body not in skewer_buffer:
			var d: float = body.global_position.distance_squared_to(pos)
			if d < best_dist:
				best_dist = d
				best = body
	return best


func _draw() -> void:
	# Show active skewer count near cursor when holding Skewer.
	if active_tool == Tool.SKEWER and skewer_food != null and not skewer_buffer.is_empty():
		var m: Vector2 = get_local_mouse_position()
		var s_txt := "Skewer: %d / %d %s" % [skewer_buffer.size(), skewer_food.skewer_count, skewer_food.display_name]
		draw_string_outline(_font, m + Vector2(-120, -40), s_txt, HORIZONTAL_ALIGNMENT_CENTER, 240, 52, 6, Color.BLACK)
		draw_string(_font, m + Vector2(-120, -40), s_txt, HORIZONTAL_ALIGNMENT_CENTER, 240, 52, Color("ffd166"))

	if hovered == null or not is_instance_valid(hovered):
		return
	# Doneness readout above the hovered piece: one bar per side + a label.
	var item := hovered
	var item_pos: Vector2 = to_local(item.global_position)
	var top: Vector2 = item_pos - Vector2(0, item.food.size.y * 0.5 + 70)
	var bar_w: float = 120.0
	for side in 2:
		var p: float = item.side_progress[side]
		var y: float = top.y + side * 22
		var r := Rect2(top.x - bar_w * 0.5, y, bar_w, 16)
		draw_rect(r.grow(3), Color(0, 0, 0, 0.6))
		# Golden window highlighted in green.
		var burn_t: float = item.get_burn_time()
		var g: float = item.food.cook_time_golden / burn_t
		draw_rect(Rect2(r.position.x + r.size.x * g, y, r.size.x * (1.0 - g) * 0.6, 16), Color(0.2, 0.7, 0.3, 0.6))
		var fill: float = clampf(p / burn_t, 0.0, 1.0)
		draw_rect(Rect2(r.position, Vector2(r.size.x * fill, 16)), item.get_side_color(side))
	var text := "%s - %s" % [item.food.display_name, item.get_doneness_label()]
	var text_pos: Vector2 = top + Vector2(-bar_w * 1.5, -14)
	draw_string_outline(_font, text_pos, text, HORIZONTAL_ALIGNMENT_CENTER, bar_w * 3, 60, 8, Color.BLACK)
	draw_string(_font, text_pos, text, HORIZONTAL_ALIGNMENT_CENTER, bar_w * 3, 60)
	draw_arc(item_pos, item.food.size.x * 0.5 + 10, 0, TAU, 32, Color(1, 1, 1, 0.7), 3)
