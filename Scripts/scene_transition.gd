extends CanvasLayer
## Global black fade-out / fade-in scene transition overlay.
##
## Usage:
##   SceneTransition.change_scene_to_file("res://Scenes/outros/day1_outro.tscn")

const TUTORIAL_MUSIC: AudioStreamMP3 = preload("res://Sounds/music/Mr Smith - The Stones.mp3")

@export var default_fade_out: float = 0.5
@export var default_fade_in: float = 0.5

var _rect: ColorRect
var _is_transitioning: bool = false
var _tutorial_music_player: AudioStreamPlayer
var _music_fade_tween: Tween


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.color = Color.BLACK
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.modulate.a = 0.0
	_rect.visible = false
	add_child(_rect)


## Fades to black, changes scene to `scene_path`, and fades back in.
func change_scene_to_file(scene_path: String, fade_out_time: float = -1.0, fade_in_time: float = -1.0) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true

	var out_dur: float = default_fade_out if fade_out_time < 0.0 else fade_out_time
	var in_dur: float = default_fade_in if fade_in_time < 0.0 else fade_in_time

	_rect.visible = true
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_rect.modulate.a = 0.0

	if out_dur > 0.0:
		var t_out := create_tween()
		t_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t_out.tween_property(_rect, "modulate:a", 1.0, out_dur)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		await t_out.finished
	else:
		_rect.modulate.a = 1.0

	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame

	if in_dur > 0.0:
		var t_in := create_tween()
		t_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t_in.tween_property(_rect, "modulate:a", 0.0, in_dur)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		await t_in.finished
	else:
		_rect.modulate.a = 0.0

	_rect.visible = false
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false


func start_tutorial_music(volume_db: float = -10.0, fade_in: float = 0.6) -> void:
	if _tutorial_music_player == null:
		_tutorial_music_player = AudioStreamPlayer.new()
		_tutorial_music_player.process_mode = Node.PROCESS_MODE_ALWAYS
		var stream := TUTORIAL_MUSIC.duplicate() as AudioStreamMP3
		if stream:
			stream.loop = true
			_tutorial_music_player.stream = stream
		else:
			_tutorial_music_player.stream = TUTORIAL_MUSIC
		add_child(_tutorial_music_player)
	if _music_fade_tween != null and _music_fade_tween.is_running():
		_music_fade_tween.kill()
	if _tutorial_music_player.playing:
		return
	_tutorial_music_player.volume_db = -40.0 if fade_in > 0.0 else volume_db
	_tutorial_music_player.play()
	if fade_in > 0.0:
		_music_fade_tween = create_tween()
		_music_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_music_fade_tween.tween_property(_tutorial_music_player, "volume_db", volume_db, fade_in)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func stop_tutorial_music(fade_out: float = 0.5) -> void:
	if _tutorial_music_player == null or not _tutorial_music_player.playing:
		return
	if _music_fade_tween != null and _music_fade_tween.is_running():
		_music_fade_tween.kill()
	if fade_out <= 0.0:
		_tutorial_music_player.stop()
		return
	_music_fade_tween = create_tween()
	_music_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_music_fade_tween.tween_property(_tutorial_music_player, "volume_db", -40.0, fade_out)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_music_fade_tween.tween_callback(_tutorial_music_player.stop)
