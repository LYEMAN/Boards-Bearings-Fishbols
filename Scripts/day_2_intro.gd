extends Node2D

const DIALOGUE_PATH := "res://Resources/dialogue/day2_intro.dialogue"
const NEXT_SCENE_PATH := "res://Scenes/Day 2.tscn"


func _ready() -> void:
	var backgrounds := get_node_or_null("Backgrounds")
	if backgrounds != null:
		BackgroundManager.register(backgrounds)

	DialogueSoundPlayer.start_music()

	if ResourceLoader.exists(DIALOGUE_PATH):
		var dialogue_res := load(DIALOGUE_PATH)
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


func _go_to_next_scene() -> void:
	get_tree().change_scene_to_file(NEXT_SCENE_PATH)
