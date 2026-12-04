extends Node2D

const INTRO_DIALOGUE_PATH := "res://Resources/dialogue/intro.dialogue"
const TUTORIAL_SCENE_PATH := "res://Scenes/skating_tutorial.tscn"


func _ready() -> void:
	BackgroundManager.register($Backgrounds)
	var dialogue_res := load(INTRO_DIALOGUE_PATH)
	DialogueManager.show_dialogue_balloon(dialogue_res)
	while true:
		var ended_res: Resource = await DialogueManager.dialogue_ended
		if ended_res == dialogue_res:
			break
	get_tree().change_scene_to_file(TUTORIAL_SCENE_PATH)
