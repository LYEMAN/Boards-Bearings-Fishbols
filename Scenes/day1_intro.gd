extends Node2D

const INTRO_DIALOGUE_PATH := "res://Resources/dialogue/intro_2.dialogue"
const NEXT_SCENE_PATH := "res://Scenes/upgrade_screen.tscn"
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	BackgroundManager.register($Backgrounds)
	var dialogue_res := load(INTRO_DIALOGUE_PATH)
	DialogueManager.show_dialogue_balloon(dialogue_res)
	while true:
		var ended_res: Resource = await DialogueManager.dialogue_ended
		if ended_res == dialogue_res:
			break
	SceneTransition.change_scene_to_file(NEXT_SCENE_PATH)
