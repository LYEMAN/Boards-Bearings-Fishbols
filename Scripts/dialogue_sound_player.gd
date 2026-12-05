extends Node
## Global dialogue sound player.
##
## Plays the dialogue typing noise continuously for as long as a DialogueLabel is
## typing out text, and stops immediately when typing finishes, is skipped, or
## the balloon closes.
##
## Usage:
##   DialogueSoundPlayer.bind_dialogue_label(dialogue_label)
##   # Or manually:
##   DialogueSoundPlayer.start_typing_sound()
##   DialogueSoundPlayer.stop_typing_sound()

const DEFAULT_SOUND: AudioStream = preload("res://Sounds/dialogue.mp3")
const DIALOGUE_MUSIC: AudioStream = preload("res://Sounds/music/dialogue.mp3")
const SILENT_DB: float = -80.0

@export var volume_db: float = -6.0
@export var music_volume_db: float = -8.0

var _player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _music_tween: Tween = null
var _music_should_loop: bool = false
var _should_loop: bool = false
var _bound_label: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.stream = DEFAULT_SOUND
	_player.volume_db = volume_db
	_player.finished.connect(_on_audio_finished)
	add_child(_player)

	_music_player = AudioStreamPlayer.new()
	var music_stream := DIALOGUE_MUSIC
	if music_stream is AudioStreamMP3:
		music_stream.loop = true
	_music_player.stream = music_stream
	_music_player.volume_db = SILENT_DB
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)


## Binds a DialogueLabel so the dialogue noise plays for as long as its text is typing out.
func bind_dialogue_label(label: Node, sound: AudioStream = null) -> void:
	if label == null:
		return
	if _bound_label == label:
		return

	unbind_dialogue_label()
	_bound_label = label

	if label.has_signal("started_typing"):
		label.started_typing.connect(_on_label_started_typing.bind(sound))
	if label.has_signal("finished_typing"):
		label.finished_typing.connect(stop_typing_sound)
	if label.has_signal("skipped_typing"):
		label.skipped_typing.connect(stop_typing_sound)
	if label is CanvasItem:
		label.hidden.connect(stop_typing_sound)
	label.tree_exiting.connect(_on_bound_label_exiting.bind(label), CONNECT_ONE_SHOT)


## Disconnects any currently bound DialogueLabel and stops playback.
func unbind_dialogue_label() -> void:
	stop_typing_sound()
	if not is_instance_valid(_bound_label):
		_bound_label = null
		return

	if _bound_label.has_signal("started_typing"):
		for conn in _bound_label.started_typing.get_connections():
			if conn["callable"].get_object() == self:
				_bound_label.started_typing.disconnect(conn["callable"])
	if _bound_label.has_signal("finished_typing") and _bound_label.finished_typing.is_connected(stop_typing_sound):
		_bound_label.finished_typing.disconnect(stop_typing_sound)
	if _bound_label.has_signal("skipped_typing") and _bound_label.skipped_typing.is_connected(stop_typing_sound):
		_bound_label.skipped_typing.disconnect(stop_typing_sound)
	if _bound_label is CanvasItem and _bound_label.hidden.is_connected(stop_typing_sound):
		_bound_label.hidden.disconnect(stop_typing_sound)

	_bound_label = null


## Starts playing the dialogue noise (loops seamlessly until stop_typing_sound() is called).
func start_typing_sound(sound: AudioStream = null) -> void:
	var target_stream: AudioStream = sound if sound != null else DEFAULT_SOUND
	if target_stream == null:
		return
	_should_loop = true
	_player.volume_db = volume_db
	if _player.stream != target_stream:
		_player.stream = target_stream
	if not _player.playing:
		_player.play()


## Stops the dialogue noise immediately.
func stop_typing_sound() -> void:
	_should_loop = false
	if _player and _player.playing:
		_player.stop()


## Starts looping `custom_stream` (or `Sounds/music/dialogue.mp3` by default) with an optional fade-in.
func start_music(fade_in: float = 0.5, custom_stream: AudioStream = null) -> void:
	if _music_player == null:
		return
	var target_stream: AudioStream = custom_stream if custom_stream != null else DIALOGUE_MUSIC
	if target_stream == null:
		return
	if target_stream is AudioStreamMP3:
		target_stream.loop = true
	_music_should_loop = true
	_kill_music_tween()
	if _music_player.stream != target_stream:
		_music_player.stop()
		_music_player.stream = target_stream
	if not _music_player.playing:
		_music_player.volume_db = SILENT_DB if fade_in > 0.0 else music_volume_db
		_music_player.play()
	if fade_in > 0.0:
		_music_tween = create_tween()
		_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_music_tween.tween_property(_music_player, "volume_db", music_volume_db, fade_in)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_music_player.volume_db = music_volume_db


## Stops `Sounds/music/dialogue.mp3` with an optional fade-out.
func stop_music(fade_out: float = 0.5) -> void:
	_music_should_loop = false
	_kill_music_tween()
	if _music_player == null or not _music_player.playing:
		return
	if fade_out > 0.0:
		var tw := create_tween()
		_music_tween = tw
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_music_player, "volume_db", SILENT_DB, fade_out)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tw.finished
		if tw == _music_tween and not _music_should_loop and is_instance_valid(_music_player):
			_music_player.stop()
	else:
		_music_player.stop()


## Convenience toggle callable from `.dialogue` files: `do DialogueSoundPlayer.set_music_enabled(false)`.
func set_music_enabled(enabled: bool, fade_time: float = 0.5) -> void:
	if enabled:
		start_music(fade_time)
	else:
		await stop_music(fade_time)


func _kill_music_tween() -> void:
	if _music_tween != null and _music_tween.is_running():
		_music_tween.kill()
	_music_tween = null


func _on_music_finished() -> void:
	if _music_should_loop and _music_player.stream != null:
		_music_player.play()


func _on_label_started_typing(sound: AudioStream) -> void:
	start_typing_sound(sound)


func _on_audio_finished() -> void:
	if _should_loop and _player.stream != null:
		_player.play()


func _on_bound_label_exiting(label: Node) -> void:
	if _bound_label == label:
		_bound_label = null
		stop_typing_sound()
