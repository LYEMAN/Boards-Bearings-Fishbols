extends Control

signal back_pressed

const MAIN_MENU_PATH := "res://Scenes/Main Menu.tscn"
const SETTINGS_PATH := "user://settings.cfg"

@export var overlay_mode: bool = false
@export var slide_distance: float = 420.0
@export var slide_duration: float = 0.35

const REBINDABLE_ACTIONS := [
	{ "action": "move_left", "label": "Move Left" },
	{ "action": "move_right", "label": "Move Right" },
	{ "action": "prepare", "label": "Prepare / Crouch" },
	{ "action": "ollie", "label": "Ollie / Jump" },
	{ "action": "push", "label": "Push" },
]

@onready var background: TextureRect = $Background
@onready var panel: Panel = $Panel
@onready var volume_slider: HSlider = $Panel/MarginContainer/VBoxContainer/AudioSection/MasterRow/VolumeSlider
@onready var volume_value_label: Label = $Panel/MarginContainer/VBoxContainer/AudioSection/MasterRow/VolumeValue
@onready var mute_check: CheckButton = $Panel/MarginContainer/VBoxContainer/AudioSection/MuteRow/MuteCheck
@onready var keybinds_list: VBoxContainer = $Panel/MarginContainer/VBoxContainer/KeybindsSection/KeybindsScroll/KeybindsList
@onready var hint_label: Label = $Panel/MarginContainer/VBoxContainer/HintLabel

var _action_buttons: Dictionary = {}  # action_name -> Button
var _listening_action: String = ""
var _panel_target_pos: Vector2
var _has_target_pos: bool = false
var _slide_tween: Tween
var _saved_muted: bool = false


func _ready() -> void:
	if overlay_mode and background:
		background.visible = false
	_load_settings()
	_setup_audio_controls()
	_build_keybind_rows()
	hint_label.text = "Click a keybind to rebind it. Press Esc to cancel."

	if not overlay_mode:
		panel.modulate.a = 0.0
		await get_tree().process_frame
		play_slide_in()


func play_slide_in() -> void:
	if _slide_tween != null and _slide_tween.is_running():
		_slide_tween.kill()

	if not _has_target_pos:
		panel.modulate.a = 0.0
		await get_tree().process_frame
		_panel_target_pos = panel.position
		_has_target_pos = true

	panel.position = _panel_target_pos + Vector2.DOWN * slide_distance
	panel.modulate.a = 0.0

	_slide_tween = create_tween()
	_slide_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_slide_tween.set_parallel(true)
	_slide_tween.tween_property(panel, "position", _panel_target_pos, slide_duration)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide_tween.tween_property(panel, "modulate:a", 1.0, slide_duration * 0.6)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _setup_audio_controls() -> void:
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx == -1:
		return
	var db: float = AudioServer.get_bus_volume_db(bus_idx)
	var linear: float = clampf(db_to_linear(db), 0.0, 1.0)
	volume_slider.set_value_no_signal(linear)
	volume_value_label.text = "%d%%" % roundi(linear * 100.0)
	mute_check.set_pressed_no_signal(_saved_muted)


func _build_keybind_rows() -> void:
	for child in keybinds_list.get_children():
		child.queue_free()
	_action_buttons.clear()

	for entry in REBINDABLE_ACTIONS:
		var action_name: String = entry["action"]
		if not InputMap.has_action(action_name):
			continue

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)

		var name_label := Label.new()
		name_label.text = entry["label"]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 20)
		row.add_child(name_label)

		var bind_button := Button.new()
		bind_button.custom_minimum_size = Vector2(200, 48)
		bind_button.focus_mode = Control.FOCUS_NONE
		bind_button.text = _get_action_key_text(action_name)
		bind_button.pressed.connect(_start_rebind.bind(action_name))
		row.add_child(bind_button)

		keybinds_list.add_child(row)
		_action_buttons[action_name] = bind_button


func _get_action_key_text(action_name: String) -> String:
	var events := InputMap.action_get_events(action_name)
	for event in events:
		if event is InputEventKey:
			var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			return OS.get_keycode_string(code)
	return "Unbound"


func _start_rebind(action_name: String) -> void:
	if _listening_action != "" and _listening_action in _action_buttons:
		_action_buttons[_listening_action].text = _get_action_key_text(_listening_action)
	_listening_action = action_name
	if action_name in _action_buttons:
		_action_buttons[action_name].text = "Press any key..."
	hint_label.text = "Listening for new key for '%s'... (Esc to cancel)" % action_name


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _listening_action == "":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		var key_event := event as InputEventKey
		var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode

		if code == KEY_ESCAPE:
			_action_buttons[_listening_action].text = _get_action_key_text(_listening_action)
			_listening_action = ""
			hint_label.text = "Rebind cancelled."
			return

		var new_event := InputEventKey.new()
		new_event.physical_keycode = code

		InputMap.action_erase_events(_listening_action)
		InputMap.action_add_event(_listening_action, new_event)

		_action_buttons[_listening_action].text = _get_action_key_text(_listening_action)
		hint_label.text = "Bound '%s' to %s." % [_listening_action, OS.get_keycode_string(code)]
		_listening_action = ""
		_save_settings()


func _on_volume_slider_value_changed(value: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx != -1:
		if value <= 0.001:
			AudioServer.set_bus_volume_db(bus_idx, -80.0)
		else:
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
		AudioServer.set_bus_mute(bus_idx, mute_check.button_pressed or value <= 0.001)
	volume_value_label.text = "%d%%" % roundi(value * 100.0)
	_save_settings()


func _on_mute_check_toggled(toggled_on: bool) -> void:
	_saved_muted = toggled_on
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx != -1:
		AudioServer.set_bus_mute(bus_idx, toggled_on or volume_slider.value <= 0.001)
	_save_settings()


func _on_reset_pressed() -> void:
	_listening_action = ""
	_saved_muted = false
	InputMap.load_from_project_settings()
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx != -1:
		AudioServer.set_bus_volume_db(bus_idx, 0.0)
		AudioServer.set_bus_mute(bus_idx, false)
	_setup_audio_controls()
	for action_name in _action_buttons:
		_action_buttons[action_name].text = _get_action_key_text(action_name)
	_save_settings()
	hint_label.text = "Restored default volume and keybinds."


func _on_back_pressed() -> void:
	_listening_action = ""
	_save_settings()
	if overlay_mode:
		back_pressed.emit()
	else:
		get_tree().change_scene_to_file(MAIN_MENU_PATH)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", volume_slider.value)
	cfg.set_value("audio", "master_mute", mute_check.button_pressed)
	for entry in REBINDABLE_ACTIONS:
		var action_name: String = entry["action"]
		if not InputMap.has_action(action_name):
			continue
		var events := InputMap.action_get_events(action_name)
		for event in events:
			if event is InputEventKey:
				var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
				cfg.set_value("keybinds", action_name, int(code))
				break
	cfg.save(SETTINGS_PATH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return

	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx != -1:
		var vol: float = clampf(float(cfg.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
		_saved_muted = bool(cfg.get_value("audio", "master_mute", false))
		AudioServer.set_bus_volume_db(bus_idx, -80.0 if vol <= 0.001 else linear_to_db(vol))
		AudioServer.set_bus_mute(bus_idx, _saved_muted or vol <= 0.001)

	for entry in REBINDABLE_ACTIONS:
		var action_name: String = entry["action"]
		if cfg.has_section_key("keybinds", action_name) and InputMap.has_action(action_name):
			var code: Key = int(cfg.get_value("keybinds", action_name, KEY_NONE)) as Key
			if code != KEY_NONE:
				var key_event := InputEventKey.new()
				key_event.physical_keycode = code
				InputMap.action_erase_events(action_name)
				InputMap.action_add_event(action_name, key_event)
