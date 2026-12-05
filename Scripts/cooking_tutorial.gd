class_name CookingTutorial
extends Node2D
## Interactive Day 1 cooking tutorial scene:
##   1. Stove heat: adjust the stove knob to control oil temperature.
##   2. Fishball: spawn into wok -> wait a few seconds -> flip to cook evenly -> scoop into Plastic Cup.
##   3. Kwek-Kwek: spawn onto Prep Board -> dip in Batter Bowl -> drop into wok (no flip) -> scoop into Plastic Cup.
##   4. Outro dialogue -> Tutorial Complete modal (Replay Tutorial or Continue to Day 1).

enum Stage {
	NONE,
	STOVE_HEAT,
	FB_SPAWN,
	FB_COOK,
	FB_SCOOP,
	KK_SPAWN,
	KK_BATTER,
	KK_COOK,
	KK_SCOOP,
	COMPLETE,
}

const DIALOGUE_PATH := "res://Resources/dialogue/cooking_tutorial.dialogue"
const BALLOON_PATH := "res://Resources/dialogue/balloon.tscn"
const SKATING_TUTORIAL_SCENE_PATH := "res://Scenes/skating_tutorial.tscn"
const NEXT_SCENE_PATH := "res://Scenes/Day 1.tscn"
const COMBO_FONT: Font = preload("res://Fonts/Bangers-Regular.ttf")

@onready var cooking: Node2D = $Cooking
@onready var kitchen: KitchenInput = $Cooking/KitchenInput
@onready var shelf: IngredientShelf = $Cooking/IngredientShelf
@onready var board: PrepBoard = $Cooking/PrepBoard
@onready var cup: ServingContainer = $Cooking/PlasticCup
@onready var batter: PrepStation = $Cooking/BatterBowl
@onready var stirrer: Stirrer = $Cooking/Stirrer
@onready var stove: Stove = $Cooking/Stove
@onready var wok_knob: WokKnob = $Cooking/Wok/WokKnob
@onready var camera: Camera2D = $Cooking/Camera2D
@onready var cooking_hud: CookingHUD = $Cooking/HUD
@onready var customer_spawner: CustomerSpawner = $Cooking/CustomerSpawner

var stage: Stage = Stage.NONE
var _dialogue_res: Resource
var _in_dialogue: bool = false
var _step_transitioning: bool = false
var _tracked_item: FriedItem = null
var _fb_flip_prompted: bool = false
var _initial_knob: float = 0.6
var _knob_adjusted: bool = false
var _time: float = 0.0

var _ui_layer: CanvasLayer
var _objective_panel: PanelContainer
var _objective_title: Label
var _objective_body: Label
var _complete_panel: PanelContainer
var _pointer: _PointerArrow


func _enter_tree() -> void:
	FoodCatalog.day_override = 1


func _ready() -> void:
	SceneTransition.start_tutorial_music()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	OrderManager.clear_orders()
	OrderManager.paused = true

	if customer_spawner:
		customer_spawner.enabled = false
	if cooking:
		# Prevent main.gd debug Space/Enter food spawn during the tutorial.
		cooking.set_process_unhandled_input(false)
	if stove:
		PlayerData.apply_stats_to_stove(stove)
		stove.knob_changed.connect(_on_knob_changed)
	if camera:
		camera.make_current()
	if kitchen:
		kitchen.item_spawned.connect(_on_item_spawned)

	_build_tutorial_ui()
	_dialogue_res = _load_dialogue_resource()
	_start_tutorial_sequence.call_deferred()


func _exit_tree() -> void:
	OrderManager.paused = false


func _process(delta: float) -> void:
	_time += delta
	_update_pointer()

	if _in_dialogue or _step_transitioning:
		return

	match stage:
		Stage.FB_COOK:
			_update_fb_cook()
		Stage.FB_SCOOP:
			_update_fb_scoop()
		Stage.KK_BATTER:
			_update_kk_batter()
		Stage.KK_COOK:
			_update_kk_cook()
		Stage.KK_SCOOP:
			_update_kk_scoop()


# ---------------------------------------------------------------- Tutorial sequence

func _start_tutorial_sequence() -> void:
	stage = Stage.STOVE_HEAT
	_initial_knob = stove.knob_value if stove else 0.6
	_knob_adjusted = false
	_set_objective("STOVE HEAT", "Drag or scroll the stove knob to adjust the oil heat (keep it at least Warm to fry).")
	await _run_dialogue("stove_heat")


func _on_knob_changed(value: float) -> void:
	if _in_dialogue or _step_transitioning or stage != Stage.STOVE_HEAT:
		return
	if absf(value - _initial_knob) >= 0.06:
		_knob_adjusted = true
	if _knob_adjusted and value < 0.25:
		_set_objective("STOVE HEAT", "Good! Now turn the knob up a bit so the oil stays hot enough to fry.")
		return
	if _knob_adjusted and value >= 0.25:
		_step_transitioning = true
		_set_objective("STOVE HEAT", "Heat adjusted!")
		await get_tree().create_timer(0.5).timeout
		await _run_dialogue("fb_intro")
		stage = Stage.FB_SPAWN
		_set_objective("FISHBALLS", "Click the Fishball container on the shelf to drop one into the wok.")
		await _run_dialogue("fb_put_in_wok")
		_step_transitioning = false


func _on_item_spawned(item: FriedItem) -> void:
	if _in_dialogue or _step_transitioning or item == null or item.food == null:
		return
	if stage == Stage.FB_SPAWN and item.food.id == &"fishball":
		_tracked_item = item
		_fb_flip_prompted = false
		stage = Stage.FB_COOK
		_set_objective("FRY THE FISHBALL", "Wait for it to fry, then right-click to flip it so both sides cook evenly.")
		_begin_fb_flip_prompt()
	elif stage == Stage.KK_SPAWN and item.food.id == &"kwek_kwek":
		_tracked_item = item
		stage = Stage.KK_BATTER
		_set_objective("DIP IN BATTER", "Drag the quail egg from the Prep Board onto the Batter Bowl.")


func _begin_fb_flip_prompt() -> void:
	_step_transitioning = true
	await get_tree().create_timer(2.5).timeout
	_step_transitioning = false
	if stage != Stage.FB_COOK or _fb_flip_prompted:
		return
	if not is_instance_valid(_tracked_item) or _tracked_item.doneness != FriedItem.Doneness.RAW:
		return
	_fb_flip_prompted = true
	await _run_dialogue("fb_flip")


func _update_fb_cook() -> void:
	if not is_instance_valid(_tracked_item):
		_retry_fishball("Fishball lost! Grab another fishball from the container.")
		return
	if _tracked_item.doneness == FriedItem.Doneness.BURNT:
		_retry_fishball("Oops, that one burnt! Grab another fishball from the container.")
		return
	if _tracked_item.doneness == FriedItem.Doneness.COOKED:
		_step_transitioning = true
		stage = Stage.FB_SCOOP
		_set_objective("SERVE THE FISHBALL", "Drag in the wok with the Scooper to pick up the cooked fishball, then click the Plastic Cup.")
		await _run_dialogue("fb_scoop")
		_step_transitioning = false


func _update_fb_scoop() -> void:
	if cup and cup.count(&"fishball") >= 1:
		_step_transitioning = true
		await _run_dialogue("kk_intro")
		stage = Stage.KK_SPAWN
		_set_objective("KWEK-KWEK", "Click the Kwek-Kwek container on the shelf to place a quail egg on the Prep Board.")
		await _run_dialogue("kk_prep")
		_step_transitioning = false
		return
	if not is_instance_valid(_tracked_item) or _tracked_item.doneness == FriedItem.Doneness.BURNT:
		_retry_fishball("Fishball lost or burnt! Grab another fishball from the container.")


func _retry_fishball(msg: String) -> void:
	_tracked_item = null
	_fb_flip_prompted = false
	stage = Stage.FB_SPAWN
	_set_objective("FISHBALLS", msg)
	if cooking_hud:
		cooking_hud.show_toast(msg, Color("ffd166"))


func _update_kk_batter() -> void:
	if not is_instance_valid(_tracked_item):
		_retry_kwek_kwek("Quail egg lost! Grab another one from the Kwek-Kwek container.")
		return
	if _tracked_item._oil != null or _tracked_item.doneness == FriedItem.Doneness.BURNT:
		_tracked_item.queue_free()
		_retry_kwek_kwek("Dip the quail egg in batter before frying! Grab a fresh one.")
		return
	if _tracked_item.has_batter:
		_step_transitioning = true
		stage = Stage.KK_COOK
		_set_objective("FRY THE KWEK-KWEK", "Click the battered Kwek-Kwek on the Prep Board to drop it in the wok (no flipping needed!).")
		await _run_dialogue("kk_cook")
		_step_transitioning = false


func _update_kk_cook() -> void:
	if not is_instance_valid(_tracked_item):
		_retry_kwek_kwek("Kwek-Kwek lost! Grab another quail egg from the container.")
		return
	if _tracked_item.doneness == FriedItem.Doneness.BURNT:
		_retry_kwek_kwek("Oops, that one burnt! Grab another quail egg from the container.")
		return
	if _tracked_item.doneness == FriedItem.Doneness.COOKED:
		_step_transitioning = true
		stage = Stage.KK_SCOOP
		_set_objective("SERVE THE KWEK-KWEK", "Scoop the cooked Kwek-Kwek from the wok and put it into the Plastic Cup.")
		await _run_dialogue("kk_scoop")
		_step_transitioning = false


func _update_kk_scoop() -> void:
	if cup and cup.count(&"kwek_kwek") >= 1:
		_step_transitioning = true
		stage = Stage.COMPLETE
		_objective_panel.visible = false
		_pointer.visible = false
		await _run_dialogue("outro")
		_show_tutorial_complete()
		return
	if not is_instance_valid(_tracked_item) or _tracked_item.doneness == FriedItem.Doneness.BURNT:
		_retry_kwek_kwek("Kwek-Kwek lost or burnt! Grab another quail egg from the container.")


func _retry_kwek_kwek(msg: String) -> void:
	_tracked_item = null
	stage = Stage.KK_SPAWN
	_set_objective("KWEK-KWEK", msg)
	if cooking_hud:
		cooking_hud.show_toast(msg, Color("ffd166"))


func _show_tutorial_complete() -> void:
	if cooking:
		cooking.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_complete_panel.visible = true


# ---------------------------------------------------------------- DialogueManager bridge

func _load_dialogue_resource() -> Resource:
	if ResourceLoader.exists(DIALOGUE_PATH):
		var res := load(DIALOGUE_PATH)
		if res != null:
			return res
	if FileAccess.file_exists(DIALOGUE_PATH):
		var raw := FileAccess.get_file_as_string(DIALOGUE_PATH)
		return DialogueManager.create_resource_from_text(raw)
	return null


func _run_dialogue(cue: String) -> void:
	if _dialogue_res == null:
		return
	_in_dialogue = true
	if cooking:
		cooking.process_mode = Node.PROCESS_MODE_DISABLED

	DialogueManager.show_dialogue_balloon_scene(BALLOON_PATH, _dialogue_res, cue)
	await DialogueManager.dialogue_ended

	await get_tree().process_frame
	_in_dialogue = false
	if cooking and stage != Stage.COMPLETE:
		cooking.process_mode = Node.PROCESS_MODE_INHERIT


# ---------------------------------------------------------------- Pointer & UI

func _set_objective(title: String, body: String) -> void:
	_objective_panel.visible = true
	_objective_title.text = title
	_objective_body.text = body


func _update_pointer() -> void:
	if _pointer == null:
		return
	var target_world := Vector2.ZERO
	var show_arrow := true

	match stage:
		Stage.STOVE_HEAT:
			if wok_knob:
				target_world = wok_knob.global_position + Vector2(0, -80)
			else:
				show_arrow = false
		Stage.FB_SPAWN:
			var c := _find_container(&"fishball")
			if c:
				target_world = c.global_position + Vector2(0, -130)
			else:
				show_arrow = false
		Stage.FB_COOK:
			if is_instance_valid(_tracked_item):
				target_world = _tracked_item.global_position + Vector2(0, -55)
			else:
				show_arrow = false
		Stage.FB_SCOOP:
			if stirrer and stirrer.has_stuck_items() and cup:
				target_world = cup.global_position + Vector2(0, -190)
			elif is_instance_valid(_tracked_item):
				target_world = _tracked_item.global_position + Vector2(0, -55)
			else:
				show_arrow = false
		Stage.KK_SPAWN:
			var c := _find_container(&"kwek_kwek")
			if c:
				target_world = c.global_position + Vector2(0, -130)
			else:
				show_arrow = false
		Stage.KK_BATTER:
			if batter:
				target_world = batter.global_position + Vector2(0, -130)
			else:
				show_arrow = false
		Stage.KK_COOK:
			if is_instance_valid(_tracked_item):
				if _tracked_item.is_on_board and board:
					target_world = board.global_position + Vector2(0, -140)
				else:
					target_world = _tracked_item.global_position + Vector2(0, -55)
			else:
				show_arrow = false
		Stage.KK_SCOOP:
			if stirrer and stirrer.has_stuck_items() and cup:
				target_world = cup.global_position + Vector2(0, -190)
			elif is_instance_valid(_tracked_item):
				target_world = _tracked_item.global_position + Vector2(0, -55)
			else:
				show_arrow = false
		_:
			show_arrow = false

	_pointer.visible = show_arrow
	if show_arrow:
		_pointer.position = _world_to_screen(target_world) + Vector2(0, sin(_time * 6.0) * 10.0)


func _find_container(food_id: StringName) -> IngredientContainer:
	if shelf == null:
		return null
	for c in shelf.get_containers():
		if c.food and c.food.id == food_id:
			return c
	return null


func _world_to_screen(world_pos: Vector2) -> Vector2:
	if camera:
		return camera.get_viewport().get_canvas_transform() * world_pos
	return world_pos


func _build_tutorial_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 20
	add_child(_ui_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	_objective_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.13, 0.90)
	style.border_color = Color("ffd166")
	style.border_width_left = 5
	style.set_corner_radius_all(0)
	style.set_content_margin_all(12)
	_objective_panel.add_theme_stylebox_override("panel", style)
	_objective_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_objective_panel.offset_top = 18.0
	_objective_panel.custom_minimum_size = Vector2(540.0, 0.0)
	_objective_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.visible = false
	root.add_child(_objective_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.add_child(vbox)

	_objective_title = Label.new()
	_objective_title.add_theme_font_override("font", COMBO_FONT)
	_objective_title.add_theme_font_size_override("font_size", 26)
	_objective_title.add_theme_color_override("font_color", Color("ffd166"))
	_objective_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_objective_title.add_theme_constant_override("outline_size", 5)
	_objective_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_objective_title)

	_objective_body = Label.new()
	_objective_body.add_theme_font_size_override("font_size", 30)
	_objective_body.add_theme_color_override("font_color", Color.WHITE)
	_objective_body.add_theme_color_override("font_outline_color", Color.BLACK)
	_objective_body.add_theme_constant_override("outline_size", 4)
	_objective_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_objective_body)

	_pointer = _PointerArrow.new()
	_pointer.visible = false
	root.add_child(_pointer)

	# Tutorial Complete modal card.
	_complete_panel = PanelContainer.new()
	var cstyle := StyleBoxFlat.new()
	cstyle.bg_color = Color(0.08, 0.09, 0.13, 0.94)
	cstyle.border_color = Color("8cff8c")
	cstyle.set_border_width_all(3)
	cstyle.set_corner_radius_all(0)
	cstyle.set_content_margin_all(24)
	_complete_panel.add_theme_stylebox_override("panel", cstyle)
	_complete_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_complete_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_complete_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_complete_panel.custom_minimum_size = Vector2(460.0, 0.0)
	_complete_panel.visible = false
	root.add_child(_complete_panel)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 14)
	cvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_complete_panel.add_child(cvbox)

	var ctitle := Label.new()
	ctitle.text = "TUTORIAL COMPLETE!"
	ctitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctitle.add_theme_font_override("font", COMBO_FONT)
	ctitle.add_theme_font_size_override("font_size", 38)
	ctitle.add_theme_color_override("font_color", Color("8cff8c"))
	ctitle.add_theme_color_override("font_outline_color", Color.BLACK)
	ctitle.add_theme_constant_override("outline_size", 6)
	cvbox.add_child(ctitle)

	var csummary := Label.new()
	csummary.text = "You've learned the basics of skating, delivering, and cooking fishballs & kwek-kwek!\nYou're ready to run the stall and hit the streets."
	csummary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	csummary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	csummary.add_theme_font_size_override("font_size", 32)
	cvbox.add_child(csummary)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	cvbox.add_child(btn_row)

	var replay_btn := Button.new()
	replay_btn.text = "Replay Tutorial"
	replay_btn.custom_minimum_size = Vector2(150.0, 40.0)
	replay_btn.pressed.connect(func(): get_tree().change_scene_to_file(SKATING_TUTORIAL_SCENE_PATH))
	btn_row.add_child(replay_btn)

	var start_btn := Button.new()
	var target_day: int = maxi(PlayerData.day, 1)
	start_btn.text = "Continue to Day %d" % target_day
	start_btn.custom_minimum_size = Vector2(170.0, 40.0)
	start_btn.pressed.connect(_on_continue_pressed)
	btn_row.add_child(start_btn)


func _on_continue_pressed() -> void:
	SceneTransition.stop_tutorial_music()
	if PlayerData.day < 1:
		PlayerData.day = 1
		PlayerData.save_data()
	get_tree().change_scene_to_file(PlayerData.get_day_scene_path())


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
