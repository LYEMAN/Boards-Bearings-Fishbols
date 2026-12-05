extends Node2D
## Reusable cutscene controller for day intro and outro scenes (`day<N>_intro.tscn` / `day<N>_outro.tscn`).
##
## If a `Backgrounds` child node exists, it is registered with BackgroundManager.
## If `dialogue_path` is assigned (or a matching `res://Resources/dialogue/day<N>_(intro|outro).dialogue`
## file exists), it plays that dialogue and transitions to `next_scene_path` when finished.
## Otherwise, it transitions directly to `next_scene_path`.

@export_range(1, 9) var day_number: int = 1
@export var is_outro: bool = false
@export var hide_portraits: bool = false
@export var play_music: bool = true
@export var custom_music: AudioStream = null
@export_file("*.dialogue") var dialogue_path: String = ""
@export_file("*.tscn") var next_scene_path: String = ""


func _ready() -> void:
	var backgrounds := get_node_or_null("Backgrounds")
	if backgrounds != null:
		BackgroundManager.register(backgrounds)

	if custom_music != null:
		DialogueSoundPlayer.start_music(0.5, custom_music)
	elif play_music and day_number < 6:
		DialogueSoundPlayer.start_music()

	var resolved_dialogue := _resolve_dialogue_path()
	if not resolved_dialogue.is_empty():
		var dialogue_res := load(resolved_dialogue)
		if dialogue_res != null:
			var finished := [false]
			var on_ended := func(ended_res: Resource):
				if ended_res == dialogue_res:
					finished[0] = true
			DialogueManager.dialogue_ended.connect(on_ended)
			DialogueManager.show_dialogue_balloon(dialogue_res, "", [self])
			while not finished[0]:
				await DialogueManager.dialogue_ended
			if DialogueManager.dialogue_ended.is_connected(on_ended):
				DialogueManager.dialogue_ended.disconnect(on_ended)

	await DialogueSoundPlayer.stop_music()
	_go_to_next_scene.call_deferred()


func stop_music(fade_out: float = 0.5) -> void:
	await DialogueSoundPlayer.stop_music(fade_out)


func start_music(fade_in: float = 0.5) -> void:
	DialogueSoundPlayer.start_music(fade_in)


func _resolve_dialogue_path() -> String:
	if not dialogue_path.is_empty() and ResourceLoader.exists(dialogue_path):
		return dialogue_path
	var suffix := "outro" if is_outro else "intro"
	var auto_path := "res://Resources/dialogue/day%d_%s.dialogue" % [day_number, suffix]
	if ResourceLoader.exists(auto_path):
		return auto_path
	return ""


func _go_to_next_scene() -> void:
	var target := next_scene_path
	if target.is_empty():
		if is_outro:
			target = "res://Scenes/upgrade_screen.tscn"
		else:
			target = PlayerData.get_day_scene_path(day_number)

	if not target.is_empty() and ResourceLoader.exists(target):
		SceneTransition.change_scene_to_file(target)
