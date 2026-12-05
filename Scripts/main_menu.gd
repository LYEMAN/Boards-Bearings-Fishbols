extends Control

const MENU_MUSIC: AudioStream = preload("res://Sounds/music/main menu.mp3")

@export var slide_distance: float = 420.0
@export var slide_duration: float = 0.35
@export var button_stagger: float = 0.08
@export var fade_duration: float = 0.5
@export var fade_rect: ColorRect
@export var music_volume_db: float = -6.0

@onready var panel: Panel = $Panel
@onready var logo: Sprite2D = $Panel/Logo
@onready var buttons_container: VBoxContainer = $Panel/VBoxContainer

var _is_transitioning: bool = false
var _music_player: AudioStreamPlayer


func _ready() -> void:
	_setup_fade_rect()
	_setup_music()

	# Hide via alpha on frame 0 so VBoxContainer still computes final layout without a 1-frame flash.
	panel.modulate.a = 0.0
	logo.modulate.a = 0.0
	for child in buttons_container.get_children():
		if child is Control:
			child.modulate.a = 0.0

	await get_tree().process_frame
	_play_intro_animations()


func _setup_music() -> void:
	_music_player = AudioStreamPlayer.new()
	var stream := MENU_MUSIC
	if stream is AudioStreamMP3:
		stream.loop = true
	_music_player.stream = stream
	_music_player.volume_db = music_volume_db
	_music_player.finished.connect(func(): if is_inside_tree() and not _is_transitioning: _music_player.play())
	add_child(_music_player)
	_music_player.play()


func _setup_fade_rect() -> void:
	if fade_rect == null:
		fade_rect = get_node_or_null("ColorRect") as ColorRect
	if fade_rect == null:
		for child in get_children():
			if child is ColorRect:
				fade_rect = child
				break
	if fade_rect != null:
		fade_rect.visible = false
		fade_rect.modulate.a = 0.0
		fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _play_intro_animations() -> void:
	_slide_in(panel, Vector2.RIGHT, slide_distance, 0.0)
	_slide_in(logo, Vector2.DOWN, 180.0, 0.12)

	var delay: float = 0.16
	for child in buttons_container.get_children():
		if child is Control:
			_slide_in(child, Vector2.RIGHT, 240.0, delay)
			delay += button_stagger


func _slide_in(node: CanvasItem, direction: Vector2, distance: float, delay: float) -> void:
	var dir := direction.normalized()
	var target_pos: Vector2 = node.position

	node.position = target_pos - dir * distance
	node.modulate.a = 0.0

	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
		tween.chain()

	tween.set_parallel(true)
	tween.tween_property(node, "position", target_pos, slide_duration)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate:a", 1.0, slide_duration * 0.6)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_settings_pressed() -> void:
	if _is_transitioning:
		return
	get_tree().change_scene_to_file("res://Scenes/Settings Menu.tscn")


func _on_start_pressed() -> void:
	if not await _fade_out_menu():
		return
	PlayerData.set_game_mode(false)
	PlayerData.switch_day_scene()


func _on_endless_pressed() -> void:
	if not await _fade_out_menu():
		return
	PlayerData.set_game_mode(true)
	get_tree().change_scene_to_file(PlayerData.get_day_scene_path())


func _fade_out_menu() -> bool:
	if _is_transitioning:
		return false
	_is_transitioning = true

	if fade_rect != null:
		fade_rect.z_index = 100
		fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
		fade_rect.modulate.a = 0.0
		fade_rect.visible = true
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(fade_rect, "modulate:a", 1.0, fade_duration)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		if _music_player != null and _music_player.playing:
			tween.tween_property(_music_player, "volume_db", -80.0, fade_duration)\
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tween.finished
	return true
