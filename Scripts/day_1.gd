extends Node2D

const UPGRADE_SCENE_PATH := "res://Scenes/upgrade_screen.tscn"

## Campaign day for this scene (1-9). 0 = use PlayerData.day.
@export_range(0, 9) var day_number: int = 0

@onready var cooking: Node2D = $Cooking
@onready var skating: SkatingArea = $Skating
@onready var cooking_hud: CookingHUD = $Cooking/HUD
@onready var cooking_camera: Camera2D = $Cooking/Camera2D
@onready var skating_camera: Camera2D = $Skating/Node2D/CharacterBody2D/Camera2D
@onready var stove: Stove = $Cooking/Stove
@onready var stirrer: Stirrer = $Cooking/Stirrer
@onready var kitchen_input: KitchenInput = $Cooking/KitchenInput
@onready var skater: CharacterBody2D = $Skating/Node2D/CharacterBody2D
@onready var cooking_button: Button = $SceneSwitcher/HBoxContainer/CookingButton
@onready var skating_button: Button = $SceneSwitcher/HBoxContainer/SkatingButton
@onready var day_timer: Timer = $DayTimer
@onready var day_timer_label: Label = $SceneSwitcher/HBoxContainer/DayTimerLabel
@onready var pause_layer: CanvasLayer = $PauseLayer
@onready var pause_menu: Control = $PauseLayer/PauseMenu
@onready var reset_park_button: Button = $SceneSwitcher/HBoxContainer/ResetParkButton

var current_day: int = 1
var _tutorial_active: bool = false
var _music_player: DayMusicPlayer = null


func _enter_tree() -> void:
	var active_day: int = day_number if day_number > 0 else maxi(PlayerData.day, 1)
	FoodCatalog.day_override = active_day


func _ready() -> void:
	get_tree().paused = false
	pause_layer.visible = false
	OrderManager.clear_orders()
	OrderManager.paused = false
	PlayerData.sync_to_order_manager()
	PlayerData.apply_stats_to_stove(stove)
	PlayerData.apply_stats_to_stirrer(stirrer)
	PlayerData.apply_stats_to_player(skater)
	current_day = day_number if day_number > 0 else maxi(PlayerData.day, 1)
	if skating and current_day > 1:
		skating.regenerate_park(current_day, false)

	_update_day_button_text()
	show_scene(cooking)
	_update_timer_label()

	_music_player = DayMusicPlayer.new()
	add_child(_music_player)

	if current_day in [2, 4, 5, 7] and cooking:
		_tutorial_active = true
		skating_button.disabled = true
		var tutorial := FoodTutorial.new()
		add_child(tutorial)
		tutorial.finished.connect(func():
			_tutorial_active = false
			skating_button.disabled = not cooking.visible
		)
		tutorial.start(current_day, cooking, day_timer)


func _process(_delta: float) -> void:
	_update_timer_label()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and (cooking.visible or skating.visible):
		get_viewport().set_input_as_handled()
		_set_paused(true)
		return

	if not _tutorial_active and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		show_scene(skating if cooking.visible else cooking)
		get_viewport().set_input_as_handled()


func _set_paused(paused: bool) -> void:
	pause_layer.visible = paused
	get_tree().paused = paused
	if paused:
		if skater and "stick_input_enabled" in skater:
			skater.stick_input_enabled = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if kitchen_input:
			kitchen_input._update_tool_cursor()
		if pause_menu.has_method("play_slide_in"):
			pause_menu.play_slide_in()
	else:
		if skating.visible:
			if skater and "stick_input_enabled" in skater:
				skater.stick_input_enabled = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if kitchen_input:
				kitchen_input._update_tool_cursor()


func show_scene(scene: Node2D) -> void:
	var is_cooking := scene == cooking
	if is_cooking:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	cooking.visible = is_cooking
	cooking.process_mode = Node.PROCESS_MODE_INHERIT if is_cooking else Node.PROCESS_MODE_DISABLED
	if cooking_hud:
		cooking_hud.visible = is_cooking

	skating.visible = not is_cooking
	skating.process_mode = Node.PROCESS_MODE_DISABLED if is_cooking else Node.PROCESS_MODE_INHERIT

	if is_cooking and cooking_camera:
		cooking_camera.make_current()
	elif not is_cooking and skating_camera:
		skating_camera.make_current()

	cooking_button.disabled = is_cooking
	skating_button.disabled = not is_cooking


func _update_timer_label() -> void:
	var seconds_left: int = ceili(day_timer.time_left)
	var mins: int = seconds_left / 60
	var secs: int = seconds_left % 60
	day_timer_label.text = "Day %d | %02d:%02d" % [current_day, mins, secs]
	if day_timer.time_left <= 10.0 and not day_timer.is_stopped():
		var flash_red: bool = int(Time.get_ticks_msec() / 250) % 2 == 0
		day_timer_label.add_theme_color_override("font_color", Color.RED if flash_red else Color.WHITE)
	else:
		day_timer_label.remove_theme_color_override("font_color")


func _on_cooking_button_pressed() -> void:
	show_scene(cooking)


func _on_skating_button_pressed() -> void:
	show_scene(skating)


func _on_pause_menu_resume_requested() -> void:
	_set_paused(false)


func _on_reset_park_button_pressed() -> void:
	current_day += 1
	_update_day_button_text()
	if skating:
		skating.regenerate_park(current_day, true)
	if cooking.visible and cooking_hud:
		cooking_hud.show_toast("Day %d: New skatepark layout generated!" % current_day, Color("ffd166"))


func _update_day_button_text() -> void:
	if reset_park_button:
		reset_park_button.text = "New Day: Reset Park (Day %d)" % current_day

func _on_tutorial_button_pressed() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://Scenes/skating_tutorial.tscn")

func _on_day_timer_timeout() -> void:
	_set_paused(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	PlayerData.day = current_day
	PlayerData.sync_from_order_manager()
	OrderManager.clear_orders()
	OrderManager.paused = true
	PlayerData.save_data()
	if _music_player:
		await _music_player.fade_out_and_stop()
	var outro_path: String = PlayerData.get_day_outro_scene_path(current_day)
	if ResourceLoader.exists(outro_path):
		SceneTransition.change_scene_to_file(outro_path)
	else:
		SceneTransition.change_scene_to_file(UPGRADE_SCENE_PATH)
