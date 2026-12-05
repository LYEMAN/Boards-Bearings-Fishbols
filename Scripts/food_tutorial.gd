class_name FoodTutorial
extends CanvasLayer
## Guided trial tutorial shown at the start of Days 2, 4, 5, and 7 when new foods unlock.
## Pauses DayTimer and OrderManager until completed or skipped.

signal finished

var _day: int = 2
var _cooking: Node2D
var _kitchen: KitchenInput
var _shelf: IngredientShelf
var _board: PrepBoard
var _cup: ServingContainer
var _bag: ServingContainer
var _skewers: ServingContainer
var _batter: PrepStation
var _sugar: PrepStation
var _lumpia_board: PrepStation
var _camera: Camera2D
var _day_timer: Timer

var _step_index: int = 0
var _steps: Array[Dictionary] = []
var _tracked_item: FriedItem = null
var _tracked_items: Array[FriedItem] = []
var _flipped_once: bool = false
var _time: float = 0.0

var _banner: PanelContainer
var _title_label: Label
var _body_label: Label
var _action_button: Button
var _skip_button: Button
var _pointer: Node2D


func start(day: int, cooking_node: Node2D, day_timer: Timer) -> void:
	_day = day
	_cooking = cooking_node
	_day_timer = day_timer
	_kitchen = _cooking.get_node_or_null("KitchenInput") as KitchenInput
	_shelf = _cooking.get_node_or_null("IngredientShelf") as IngredientShelf
	_board = _cooking.get_node_or_null("PrepBoard") as PrepBoard
	_cup = _cooking.get_node_or_null("PlasticCup") as ServingContainer
	_bag = _cooking.get_node_or_null("PaperBag") as ServingContainer
	_skewers = _cooking.get_node_or_null("SkewerStand") as ServingContainer
	_batter = _cooking.get_node_or_null("BatterBowl") as PrepStation
	_sugar = _cooking.get_node_or_null("SugarBowl") as PrepStation
	_lumpia_board = _cooking.get_node_or_null("LumpiaBoard") as PrepStation
	_camera = _cooking.get_node_or_null("Camera2D") as Camera2D

	if _kitchen == null or _shelf == null or _board == null:
		queue_free()
		finished.emit()
		return

	_steps = _build_steps_for_day(_day)
	if _steps.is_empty():
		queue_free()
		finished.emit()
		return

	var om := get_tree().root.get_node_or_null("OrderManager")
	if om:
		om.paused = true
	if _day_timer:
		_day_timer.paused = true

	_kitchen.item_spawned.connect(_on_item_spawned)
	_build_ui()
	_apply_step(0)


func _build_steps_for_day(day: int) -> Array[Dictionary]:
	match day:
		2:
			return [
				{ "id": &"spawn_tempura", "title": "New food unlocked! Tempura has been added to your shelf!", "body": "Click the Tempura container on the shelf to drop one into the wok.", "target": "container:tempura" },
				{ "id": &"cook_flip", "title": "Step 2: Fry & Flip Tempura", "body": "Wait for the bottom side to brown, then right-click the Tempura to flip it so both sides cook evenly.", "target": "item" },
				{ "id": &"to_board", "title": "Step 3: Move to Prep Board", "body": "Left-drag in the wok with the Scooper to pick up the cooked Tempura, then drop it onto the Prep Board.", "target": "board" },
				{ "id": &"cut_tempura", "title": "Step 4: Cut Tempura", "body": "Click the Scissors on the table (or press 2) and click the cooked Tempura on the Prep Board to cut it into pieces.", "target": "board" },
				{ "id": &"pack_cup", "title": "Step 5: Pack into Plastic Cup", "body": "Click the Scooper on the table (or press 1) and drag the cut Tempura into the Plastic Cup!", "target": "cup" },
				{ "id": &"done", "title": "Tempura Ready!", "body": "Great job! Day 2 is starting now.", "target": "none" },
			]
		4:
			return [
				{ "id": &"spawn_turon", "title": "New food unlocked! Turon has been added to your shelf!", "body": "The Sugar Bowl and Lumpia Board are now open! Click the Turon container to place a banana on the Prep Board.", "target": "container:turon" },
				{ "id": &"turon_sugar", "title": "Step 2: Coat with Sugar", "body": "Drag the Turon from the Prep Board onto the Sugar Bowl.", "target": "sugar" },
				{ "id": &"turon_wrap", "title": "Step 3: Wrap in Lumpia Wrapper", "body": "Drag the sugar-coated Turon onto the Lumpia Board to wrap it.", "target": "lumpia" },
				{ "id": &"turon_drop", "title": "Step 4: Fry Turon", "body": "Click the wrapped Turon on the Prep Board to drop it into the wok!", "target": "board" },
				{ "id": &"turon_cook", "title": "Step 5: Wait Until Golden", "body": "Let the Turon fry until golden (no flipping needed!).", "target": "item" },
				{ "id": &"turon_bag", "title": "Step 6: Pack in Small Paper Bag", "body": "Scoop the cooked Turon from the wok and drop it into the Small Paper Bag!", "target": "bag" },
				{ "id": &"done", "title": "Turon Ready!", "body": "Great job! Day 4 is starting now.", "target": "none" },
			]
		5:
			return [
				{ "id": &"spawn_banana_cue_2", "title": "New foods unlocked! Banana Cue & Kamote Cue!", "body": "Click the Banana Cue container twice to place 2 bananas on the Prep Board.", "target": "container:banana_cue" },
				{ "id": &"bc_sugar_2", "title": "Step 2: Coat Both with Sugar", "body": "Drag both Banana Cues onto the Sugar Bowl to coat them with sugar.", "target": "sugar" },
				{ "id": &"bc_drop_2", "title": "Step 3: Drop Both in Wok", "body": "Click both sugar-coated Banana Cues on the Prep Board to drop them into the wok!", "target": "board" },
				{ "id": &"bc_cook_2", "title": "Step 4: Fry Until Golden", "body": "Wait for both Banana Cues to turn golden (no flipping needed!).", "target": "item" },
				{ "id": &"bc_to_board_2", "title": "Step 5: Scoop to Prep Board", "body": "Scoop both cooked Banana Cues out of the wok and place them on the Prep Board.", "target": "board" },
				{ "id": &"bc_skewer", "title": "Step 6: Skewer 2 Banana Cues", "body": "Click the Skewers on the counter (or press 3) and click both cooked Banana Cues to skewer 2 onto a skewer!", "target": "board" },
				{ "id": &"kamote_tip", "title": "Kamote Cue Also Unlocked!", "body": "Kamote Cue works the exact same way (Coat with Sugar -> Fry), except you skewer 3 pieces onto a skewer!", "target": "container:kamote_cue", "button": "Start Day 5" },
			]
		7:
			return [
				{ "id": &"spawn_pinaypay", "title": "New food unlocked! Pinaypay has been added to your shelf!", "body": "Click the Pinaypay container to place a banana on the Prep Board.", "target": "container:pinaypay" },
				{ "id": &"pp_cut", "title": "Step 2: Cut into Fan Shape", "body": "Click the Scissors on the table (or press 2) and click Pinaypay on the Prep Board to cut it into a fan.", "target": "board" },
				{ "id": &"pp_batter", "title": "Step 3: Dip in Batter", "body": "Click the Scooper on the table (or press 1) and drag the fan-cut Pinaypay onto the Batter Bowl.", "target": "batter" },
				{ "id": &"pp_drop", "title": "Step 4: Fry Pinaypay", "body": "Click the battered Pinaypay on the Prep Board to drop it into the wok!", "target": "board" },
				{ "id": &"pp_cook_flip", "title": "Step 5: Fry & Flip Pinaypay", "body": "Wait for one side to brown, then right-click to flip Pinaypay until both sides are golden.", "target": "item" },
				{ "id": &"pp_to_board", "title": "Step 6: Scoop to Prep Board", "body": "Scoop the cooked Pinaypay out of the wok onto the Prep Board.", "target": "board" },
				{ "id": &"pp_sugar", "title": "Step 7: Coat Cooked Pinaypay with Sugar", "body": "Drag the cooked Pinaypay onto the Sugar Bowl to coat it with sugar.", "target": "sugar" },
				{ "id": &"pp_bag", "title": "Step 8: Pack in Small Paper Bag", "body": "Drag the sugared Pinaypay into the Small Paper Bag!", "target": "bag" },
				{ "id": &"done", "title": "Pinaypay Ready!", "body": "You've mastered all 7 street foods! Day 7 is starting now.", "target": "none" },
			]
	return []


func _build_ui() -> void:
	layer = 15

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_banner = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.09, 0.07, 0.92)
	style.set_corner_radius_all(0)
	style.set_border_width_all(2)
	style.border_color = Color("ffd166")
	style.set_content_margin_all(14)
	_banner.add_theme_stylebox_override("panel", style)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 56
	_banner.custom_minimum_size = Vector2(560, 0)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(_banner)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	_banner.add_child(hbox)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 36)
	_title_label.add_theme_color_override("font_color", Color("ffd166"))
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_label)

	_body_label = Label.new()
	_body_label.add_theme_font_size_override("font_size", 30)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_body_label)

	_action_button = Button.new()
	_action_button.custom_minimum_size = Vector2(110, 36)
	_action_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action_button.focus_mode = Control.FOCUS_NONE
	_action_button.visible = false
	_action_button.pressed.connect(_finish)
	hbox.add_child(_action_button)

	_skip_button = Button.new()
	_skip_button.text = "Skip"
	_skip_button.custom_minimum_size = Vector2(72, 36)
	_skip_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.pressed.connect(_finish)
	hbox.add_child(_skip_button)

	_pointer = _PointerArrow.new()
	root.add_child(_pointer)


func _current_step_id() -> StringName:
	if _step_index >= 0 and _step_index < _steps.size():
		return _steps[_step_index]["id"]
	return &""


func _apply_step(idx: int) -> void:
	_step_index = idx
	if _step_index >= _steps.size():
		_finish()
		return
	var s: Dictionary = _steps[_step_index]
	_title_label.text = s["title"]
	_body_label.text = s["body"]

	var btn_text: String = s.get("button", "")
	_action_button.visible = not btn_text.is_empty()
	_action_button.text = btn_text
	_skip_button.visible = btn_text.is_empty() and s["id"] != &"done"

	if s["id"] == &"done":
		_pointer.visible = false
		var tw := create_tween()
		tw.tween_interval(1.6)
		tw.tween_callback(_finish)


func _on_item_spawned(item: FriedItem) -> void:
	var sid := _current_step_id()
	if sid == &"spawn_tempura" and item.food and item.food.id == &"tempura":
		_tracked_item = item
		_apply_step(_step_index + 1)
	elif sid == &"spawn_turon" and item.food and item.food.id == &"turon":
		_tracked_item = item
		_apply_step(_step_index + 1)
	elif sid == &"spawn_pinaypay" and item.food and item.food.id == &"pinaypay":
		_tracked_item = item
		_apply_step(_step_index + 1)
	elif sid == &"spawn_banana_cue_2" and item.food and item.food.id == &"banana_cue":
		_tracked_items.assign(_tracked_items.filter(func(it: FriedItem): return is_instance_valid(it)))
		_tracked_items.append(item)
		_body_label.text = "Click the Banana Cue container to place 2 bananas on the Prep Board (%d / 2)." % mini(_tracked_items.size(), 2)
		if _tracked_items.size() >= 2:
			_apply_step(_step_index + 1)


func _reset_to_spawn(reason: String) -> void:
	_tracked_item = null
	_tracked_items.clear()
	_flipped_once = false
	_apply_step(0)
	if not _steps.is_empty():
		_body_label.text = "%s %s" % [reason, _steps[0].get("body", "")]


func _check_single_tracked() -> bool:
	if not is_instance_valid(_tracked_item):
		_reset_to_spawn("Item was trashed or lost!")
		return false
	if _tracked_item.doneness == FriedItem.Doneness.BURNT:
		_reset_to_spawn("Oops, it burnt!")
		return false
	return true


func _check_multi_tracked() -> bool:
	if _tracked_items.size() < 2:
		_reset_to_spawn("An item was trashed or lost!")
		return false
	for it in _tracked_items:
		if not is_instance_valid(it):
			_reset_to_spawn("An item was trashed or lost!")
			return false
		if it.doneness == FriedItem.Doneness.BURNT:
			_reset_to_spawn("Oops, one burnt!")
			return false
	return true


func _process(delta: float) -> void:
	_time += delta
	_update_pointer()

	var sid := _current_step_id()
	match sid:
		&"cook_flip", &"pp_cook_flip":
			if not _check_single_tracked():
				return
			if not _flipped_once and absf(_tracked_item.rotation) > 1.2:
				_flipped_once = true
			if _tracked_item.doneness == FriedItem.Doneness.COOKED:
				_apply_step(_step_index + 1)
			elif _tracked_item.get_side_doneness(FriedItem.SIDE_B) != FriedItem.Doneness.RAW and not _flipped_once:
				_body_label.text = "One side is golden! Right-click now to flip it."
		&"to_board", &"pp_to_board":
			if _check_single_tracked() and _tracked_item.is_on_board:
				_apply_step(_step_index + 1)
		&"cut_tempura":
			if _check_single_tracked() and _tracked_item.is_cut_piece:
				_apply_step(_step_index + 1)
		&"pack_cup":
			if _cup and _cup.count(&"tempura") >= 1:
				_apply_step(_step_index + 1)
			else:
				_check_single_tracked()
		&"turon_sugar", &"pp_sugar":
			if _check_single_tracked() and _tracked_item.has_sugar:
				_apply_step(_step_index + 1)
		&"turon_wrap":
			if _check_single_tracked() and _tracked_item.is_wrapped:
				_apply_step(_step_index + 1)
		&"turon_drop", &"pp_drop":
			if _check_single_tracked() and not _tracked_item.is_on_board:
				_apply_step(_step_index + 1)
		&"turon_cook":
			if _check_single_tracked() and _tracked_item.doneness == FriedItem.Doneness.COOKED:
				_apply_step(_step_index + 1)
		&"turon_bag":
			if _bag and _bag.count(&"turon") >= 1:
				_apply_step(_step_index + 1)
			else:
				_check_single_tracked()
		&"pp_cut":
			if _check_single_tracked() and _tracked_item.is_fan_cut:
				_apply_step(_step_index + 1)
		&"pp_batter":
			if _check_single_tracked() and _tracked_item.has_batter:
				_apply_step(_step_index + 1)
		&"pp_bag":
			if _bag and _bag.count(&"pinaypay") >= 1:
				_apply_step(_step_index + 1)
			else:
				_check_single_tracked()
		&"bc_sugar_2":
			if _check_multi_tracked() and _all_tracked(func(it: FriedItem): return it.has_sugar):
				_apply_step(_step_index + 1)
		&"bc_drop_2":
			if _check_multi_tracked() and _all_tracked(func(it: FriedItem): return not it.is_on_board):
				_apply_step(_step_index + 1)
		&"bc_cook_2":
			if _check_multi_tracked() and _all_tracked(func(it: FriedItem): return it.doneness == FriedItem.Doneness.COOKED):
				_apply_step(_step_index + 1)
		&"bc_to_board_2":
			if _check_multi_tracked() and _all_tracked(func(it: FriedItem): return it.is_on_board):
				_apply_step(_step_index + 1)
		&"bc_skewer":
			if _skewers and _skewers.count(&"banana_cue") >= 1:
				_apply_step(_step_index + 1)
			else:
				_check_multi_tracked()


func _all_tracked(pred: Callable) -> bool:
	if _tracked_items.size() < 2:
		return false
	for it in _tracked_items:
		if not is_instance_valid(it) or not pred.call(it):
			return false
	return true


func _update_pointer() -> void:
	if _step_index >= _steps.size():
		_pointer.visible = false
		return
	var target_spec: String = _steps[_step_index].get("target", "none")
	var target_world := Vector2.ZERO
	var show_arrow := true

	if target_spec.begins_with("container:"):
		var fid := StringName(target_spec.substr(10))
		var c := _find_container(fid)
		if c:
			target_world = c.global_position + Vector2(0, -130)
		else:
			show_arrow = false
	else:
		match target_spec:
			"item":
				var focus: FriedItem = _tracked_item if is_instance_valid(_tracked_item) else (_tracked_items[0] if not _tracked_items.is_empty() and is_instance_valid(_tracked_items[0]) else null)
				if focus:
					target_world = focus.global_position + Vector2(0, -55)
				else:
					show_arrow = false
			"board":
				if _board:
					target_world = _board.global_position + Vector2(0, -140)
				else:
					show_arrow = false
			"cup":
				if _cup:
					target_world = _cup.global_position + Vector2(0, -190)
				else:
					show_arrow = false
			"bag":
				if _bag:
					target_world = _bag.global_position + Vector2(0, -190)
				else:
					show_arrow = false
			"batter":
				if _batter:
					target_world = _batter.global_position + Vector2(0, -130)
				else:
					show_arrow = false
			"sugar":
				if _sugar:
					target_world = _sugar.global_position + Vector2(0, -130)
				else:
					show_arrow = false
			"lumpia":
				if _lumpia_board:
					target_world = _lumpia_board.global_position + Vector2(0, -110)
				else:
					show_arrow = false
			_:
				show_arrow = false

	_pointer.visible = show_arrow
	if show_arrow:
		_pointer.position = _world_to_screen(target_world) + Vector2(0, sin(_time * 6.0) * 10.0)


func _find_container(food_id: StringName) -> IngredientContainer:
	for c in _shelf.get_containers():
		if c.food and c.food.id == food_id:
			return c
	return null


func _world_to_screen(world_pos: Vector2) -> Vector2:
	if _camera:
		return _camera.get_viewport().get_canvas_transform() * world_pos
	return world_pos


func _finish() -> void:
	if _kitchen and _kitchen.item_spawned.is_connected(_on_item_spawned):
		_kitchen.item_spawned.disconnect(_on_item_spawned)
	if _cup:
		_cup.clear_all()
	if _bag:
		_bag.clear_all()
	if _skewers:
		_skewers.clear_all()
	var om := get_tree().root.get_node_or_null("OrderManager")
	if om:
		om.paused = false
	if _day_timer:
		_day_timer.paused = false
	finished.emit()
	queue_free()


class _PointerArrow:
	extends Node2D

	func _draw() -> void:
		var pts := PackedVector2Array([
			Vector2(0, 0),
			Vector2(-18, -28),
			Vector2(-7, -28),
			Vector2(-7, -56),
			Vector2(7, -56),
			Vector2(7, -28),
			Vector2(18, -28),
		])
		draw_colored_polygon(pts, Color("ffd166"))
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 3.0)
