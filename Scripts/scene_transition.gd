extends CanvasLayer
## Global black fade-out / fade-in scene transition overlay.
##
## Usage:
##   SceneTransition.change_scene_to_file("res://Scenes/outros/day1_outro.tscn")

@export var default_fade_out: float = 0.5
@export var default_fade_in: float = 0.5

var _rect: ColorRect
var _is_transitioning: bool = false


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
