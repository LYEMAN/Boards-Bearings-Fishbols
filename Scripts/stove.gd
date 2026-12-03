class_name Stove
extends Node2D
## The burner under the wok. A rotary knob (0.0 .. 1.0) sets the target heat;
## the oil temperature slowly moves toward it, and raw food cools the oil slightly.
## The oil's `heat` (cooking speed multiplier) is the current temperature.

signal knob_changed(value: float)

const SFX_LOWMED_FRYING: AudioStream = preload("res://Sounds/lowmed_frying.mp3")
const SFX_HIGH_FRYING: AudioStream = preload("res://Sounds/high_frying.mp3")

@export var oil_node: Node2D
## Oil heat at full knob (1.0). 1.0 = normal medium cook times written in FoodData.
@export var max_heat: float = 1.7
@export_range(0.0, 1.0) var start_knob: float = 0.6
@export var start_temperature: float = 0.7
## Oil temperature threshold at which frying audio swaps from low/med to high.
@export var high_heat_threshold: float = 1.25
## Heat gained / lost per second while moving toward the target.
@export var heat_up_rate: float = 0.25
@export var cool_down_rate: float = 0.15
@export var burner_width: float = 320.0


var knob_value: float = 0.6
var temperature: float = 0.0
var _time: float = 0.0
var _lowmed_sfx: AudioStreamPlayer
var _high_sfx: AudioStreamPlayer


func _ready() -> void:
	knob_value = clampf(start_knob, 0.0, 1.0)
	temperature = start_temperature
	_lowmed_sfx = AudioStreamPlayer.new()
	_lowmed_sfx.stream = SFX_LOWMED_FRYING
	_lowmed_sfx.finished.connect(func(): if _should_play_lowmed(): _lowmed_sfx.play())
	add_child(_lowmed_sfx)

	_high_sfx = AudioStreamPlayer.new()
	_high_sfx.stream = SFX_HIGH_FRYING
	_high_sfx.volume_db = -10.0
	_high_sfx.finished.connect(func(): if _should_play_high(): _high_sfx.play())
	add_child(_high_sfx)

	if oil_node:
		oil_node.body_entered_oil.connect(_on_body_entered_oil)
		oil_node.heat = temperature


func set_knob(value: float) -> void:
	var clamped: float = clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, knob_value):
		return
	knob_value = clamped
	knob_changed.emit(knob_value)


func get_target_heat() -> float:
	return knob_value * max_heat


## 0..1 for UI bars (1 = as hot as High gets).
func get_temperature_ratio() -> float:
	return clampf(temperature / maxf(max_heat, 0.01), 0.0, 1.0)


func get_temperature_label() -> String:
	if temperature < 0.2:
		return "Cold"
	if temperature < 0.75:
		return "Warm"
	if temperature < high_heat_threshold:
		return "Hot"
	return "Very hot!"


func _process(delta: float) -> void:
	_time += delta
	var target: float = get_target_heat()
	var rate: float = heat_up_rate if target > temperature else cool_down_rate
	temperature = move_toward(temperature, target, rate * delta)
	if oil_node:
		oil_node.heat = temperature
	_update_frying_audio()
	queue_redraw()


func _has_food_in_wok() -> bool:
	return oil_node != null and oil_node.get_fishball_count() > 0


func _is_heat_active() -> bool:
	return knob_value > 0.01 or temperature > 0.15


func _should_play_lowmed() -> bool:
	return is_inside_tree() and _has_food_in_wok() and _is_heat_active() and temperature < high_heat_threshold


func _should_play_high() -> bool:
	return is_inside_tree() and _has_food_in_wok() and temperature >= high_heat_threshold


func _update_frying_audio() -> void:
	if _should_play_lowmed():
		if not _lowmed_sfx.playing:
			_lowmed_sfx.play()
	elif _lowmed_sfx.playing:
		_lowmed_sfx.stop()

	if _should_play_high():
		if not _high_sfx.playing:
			_high_sfx.play()
	elif _high_sfx.playing:
		_high_sfx.stop()


func _on_body_entered_oil(body: Node2D) -> void:
	# Cold, raw pieces steal heat from the oil. Crowding the wok slows everything down.
	if body is FriedItem and body.get_cooked_amount() < 0.3:
		temperature = maxf(0.0, temperature - body.food.oil_cooling)


func _draw() -> void:
	var half: float = burner_width * 0.5
	# Burner ring
	draw_rect(Rect2(-half, 0, burner_width, 22), Color("2d2d2d"))
	draw_rect(Rect2(-half + 20, -8, burner_width - 40, 10), Color("4a4a4a"))
	if knob_value <= 0.01:
		return
	# Flames scale smoothly with the knob.
	var flame_h: float = lerpf(15.0, 95.0, knob_value)
	var count: int = 9
	for i in count:
		var x: float = lerpf(-half + 35, half - 35, float(i) / (count - 1))
		var flicker: float = 0.75 + 0.25 * sin(_time * 18.0 + i * 1.7)
		var h: float = flame_h * flicker
		var outer := PackedVector2Array([Vector2(x - 14, -8), Vector2(x + 14, -8), Vector2(x, -8 - h)])
		var inner := PackedVector2Array([Vector2(x - 7, -8), Vector2(x + 7, -8), Vector2(x, -8 - h * 0.55)])
		draw_colored_polygon(outer, Color(0.25, 0.45, 1.0, 0.85))
		draw_colored_polygon(inner, Color(0.7, 0.9, 1.0, 0.9))
