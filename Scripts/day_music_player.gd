class_name DayMusicPlayer
extends Node
## Automatically plays random tracks from `playlist_dir` with 1-second fade-in and fade-out.
##
## Can be attached to any scene node or instantiated in code (automatically added in `day_1.gd`).

const AUDIO_EXTENSIONS := [".mp3", ".ogg", ".wav"]
const SILENT_DB: float = -80.0

@export_dir var playlist_dir: String = "res://Sounds/music/Day Playlist"
@export var fade_duration: float = 1.0
@export var target_volume_db: float = -6.0
@export var auto_start: bool = true

var _player: AudioStreamPlayer
var _track_paths: Array[String] = []
var _last_track_path: String = ""
var _fade_tween: Tween = null
var _is_fading_out: bool = false
var _stopping: bool = false


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.volume_db = SILENT_DB
	_player.finished.connect(_on_track_finished)
	add_child(_player)

	_scan_playlist()
	if auto_start and not _track_paths.is_empty():
		play_random_track()


func _process(_delta: float) -> void:
	if _stopping or _is_fading_out or _player == null or not _player.playing or _player.stream == null:
		return
	var length: float = _player.stream.get_length()
	if length <= fade_duration * 2.0:
		return
	var remaining: float = length - _player.get_playback_position()
	if remaining <= fade_duration:
		_fade_out_to_next()


## Scans `playlist_dir` for audio files (handles both editor and exported `.import` paths).
func _scan_playlist() -> void:
	_track_paths.clear()
	var dir := DirAccess.open(playlist_dir)
	if dir == null:
		push_warning("DayMusicPlayer: Could not open playlist folder: %s" % playlist_dir)
		return

	var seen: Dictionary = {}
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir():
			var clean_name: String = file_name
			if clean_name.ends_with(".import"):
				clean_name = clean_name.trim_suffix(".import")
			var lower: String = clean_name.to_lower()
			var is_audio := false
			for ext in AUDIO_EXTENSIONS:
				if lower.ends_with(ext):
					is_audio = true
					break
			if is_audio:
				var full_path: String = playlist_dir.path_join(clean_name)
				if not seen.has(full_path) and ResourceLoader.exists(full_path):
					seen[full_path] = true
					_track_paths.append(full_path)
		file_name = dir.get_next()
	dir.list_dir_end()


## Picks a random song from the playlist (avoiding immediate repeats) and fades it in.
func play_random_track() -> void:
	if _track_paths.is_empty():
		return
	_stopping = false
	_is_fading_out = false

	var candidates: Array[String] = _track_paths.duplicate()
	if candidates.size() > 1 and not _last_track_path.is_empty():
		candidates.erase(_last_track_path)

	var chosen_path: String = candidates.pick_random()
	var stream := load(chosen_path) as AudioStream
	if stream == null:
		push_warning("DayMusicPlayer: Failed to load track: %s" % chosen_path)
		return

	# Ensure individual tracks don't internally loop forever so the playlist advances.
	if stream is AudioStreamMP3:
		stream.loop = false
	elif stream is AudioStreamOggVorbis:
		stream.loop = false

	_last_track_path = chosen_path
	_kill_fade()
	_player.stream = stream
	_player.volume_db = SILENT_DB
	_player.play()
	_fade_in()


## Smoothly fades out the current track over `duration` seconds and stops playback.
func fade_out_and_stop(duration: float = -1.0) -> void:
	var dur: float = fade_duration if duration < 0.0 else duration
	_stopping = true
	_is_fading_out = true
	_kill_fade()
	if _player == null or not _player.playing:
		return
	if dur <= 0.0:
		_player.stop()
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_player, "volume_db", SILENT_DB, dur)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _fade_tween.finished
	if is_instance_valid(_player):
		_player.stop()


func _fade_in() -> void:
	_kill_fade()
	if fade_duration <= 0.0:
		_player.volume_db = target_volume_db
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_player, "volume_db", target_volume_db, fade_duration)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _fade_out_to_next() -> void:
	_is_fading_out = true
	_kill_fade()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_player, "volume_db", SILENT_DB, fade_duration)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _fade_tween.finished
	if not _stopping and is_instance_valid(_player):
		_player.stop()
		play_random_track()


func _on_track_finished() -> void:
	if not _stopping and not _is_fading_out:
		play_random_track()


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_running():
		_fade_tween.kill()
	_fade_tween = null
