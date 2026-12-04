extends Node2D

const DIALOGUE_PATH := "res://Resources/dialogue/day2_intro.dialogue"
const NEXT_SCENE_PATH := "res://Scenes/Day 2.tscn"


func _ready() -> void:
	var backgrounds := get_node_or_null("Backgrounds")
	if backgrounds != null:
		BackgroundManager.register(backgrounds)

	if ResourceLoader.exists(DIALOGUE_PATH):
		var dialogue_res := load(DIALOGUE_PATH)
		if dialogue_res != null:
			DialogueManager.show_dialogue_balloon(dialogue_res)
			while true:
				var ended_res: Resource = await DialogueManager.dialogue_ended
				if ended_res == dialogue_res:
					break

	_go_to_next_scene.call_deferred()


func _go_to_next_scene() -> void:
	get_tree().change_scene_to_file(NEXT_SCENE_PATH)
