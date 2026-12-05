extends Control

signal resume_requested

@export var slide_distance: float = 420.0
@export var slide_duration: float = 0.35
@export var button_stagger: float = 0.08

@onready var panel: Panel = $Panel
@onready var buttons_container: VBoxContainer = $Panel/VBoxContainer
@onready var trick_guide_menu: Control = $TrickGuideMenu
@onready var settings_menu: Control = $SettingsMenu

var _panel_target_pos: Vector2
var _buttons_target_pos: Vector2
var _has_target_pos: bool = false
var _active_tweens: Array[Tween] = []


func play_slide_in() -> void:
	_kill_tweens()
	trick_guide_menu.visible = false
	settings_menu.visible = false

	if not _has_target_pos:
		panel.modulate.a = 0.0
		await get_tree().process_frame
		_panel_target_pos = panel.position
		_buttons_target_pos = buttons_container.position
		_has_target_pos = true

	_slide_in(panel, _panel_target_pos, slide_distance, 0.0)
	_slide_in(buttons_container, _buttons_target_pos, 180.0, 0.06)

	var delay: float = 0.1
	for child in buttons_container.get_children():
		if child is Control:
			child.modulate.a = 0.0
			var tween := create_tween()
			tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			if delay > 0.0:
				tween.tween_interval(delay)
			tween.tween_property(child, "modulate:a", 1.0, slide_duration * 0.6)\
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_active_tweens.append(tween)
			delay += button_stagger


func _kill_tweens() -> void:
	for tween in _active_tweens:
		if tween != null and tween.is_running():
			tween.kill()
	_active_tweens.clear()


func _slide_in(node: CanvasItem, target_pos: Vector2, distance: float, delay: float) -> void:
	node.position = target_pos + Vector2.DOWN * distance
	node.modulate.a = 0.0

	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if delay > 0.0:
		tween.tween_interval(delay)
		tween.chain()

	tween.set_parallel(true)
	tween.tween_property(node, "position", target_pos, slide_duration)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate:a", 1.0, slide_duration * 0.6)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tweens.append(tween)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if trick_guide_menu.visible:
			trick_guide_menu.visible = false
		elif settings_menu.visible:
			settings_menu.visible = false
		else:
			resume_requested.emit()


func _on_trick_guide_pressed() -> void:
	settings_menu.visible = false
	trick_guide_menu.visible = true
	if trick_guide_menu.has_method("play_slide_in"):
		trick_guide_menu.play_slide_in()


func _on_trick_guide_back_pressed() -> void:
	trick_guide_menu.visible = false


func _on_settings_pressed() -> void:
	trick_guide_menu.visible = false
	settings_menu.visible = true
	if settings_menu.has_method("play_slide_in"):
		settings_menu.play_slide_in()


func _on_settings_back_pressed() -> void:
	settings_menu.visible = false


func _on_return_pressed() -> void:
	_kill_tweens()
	trick_guide_menu.visible = false
	settings_menu.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	OrderManager.clear_orders()
	OrderManager.paused = true
	get_tree().change_scene_to_file("res://Scenes/Main Menu.tscn")


func _on_resume_pressed() -> void:
	_kill_tweens()
	trick_guide_menu.visible = false
	settings_menu.visible = false
	resume_requested.emit()
