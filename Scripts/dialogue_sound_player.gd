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

@export var volume_db: float = -6.0

var _player: AudioStreamPlayer
var _should_loop: bool = false
var _bound_label: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.stream = DEFAULT_SOUND
	_player.volume_db = volume_db
	_player.finished.connect(_on_audio_finished)
	add_child(_player)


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


func _on_label_started_typing(sound: AudioStream) -> void:
	start_typing_sound(sound)


func _on_audio_finished() -> void:
	if _should_loop and _player.stream != null:
		_player.play()


func _on_bound_label_exiting(label: Node) -> void:
	if _bound_label == label:
		_bound_label = null
		stop_typing_sound()
