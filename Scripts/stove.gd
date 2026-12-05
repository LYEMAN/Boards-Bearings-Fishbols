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
## Temperature width around `high_heat_threshold` where low/med and high sounds crossfade.
@export var audio_blend_band: float = 0.25
## How fast (linear gain/sec) the frying sounds fade in and out.
@export var audio_fade_speed: float = 2.5
@export var lowmed_volume_db: float = 0.0
@export var high_volume_db: float = -10.0
## Heat gained / lost per second while moving toward the target.
@export var heat_up_rate: float = 0.25
@export var cool_down_rate: float = 0.15
@export var burner_width: float = 320.0


var knob_value: float = 0.6
var temperature: float = 0.0
var _time: float = 0.0
var _lowmed_sfx: AudioStreamPlayer
var _high_sfx: AudioStreamPlayer
var _lowmed_gain: float = 0.0
var _high_gain: float = 0.0


func _ready() -> void:
	knob_value = clampf(start_knob, 0.0, 1.0)
	temperature = start_temperature
	_lowmed_sfx = AudioStreamPlayer.new()
	_lowmed_sfx.stream = SFX_LOWMED_FRYING
	_lowmed_sfx.volume_db = -80.0
	_lowmed_sfx.finished.connect(func(): if _lowmed_gain > 0.01 and is_visible_in_tree(): _lowmed_sfx.play())
	add_child(_lowmed_sfx)

	_high_sfx = AudioStreamPlayer.new()
	_high_sfx.stream = SFX_HIGH_FRYING
	_high_sfx.volume_db = -80.0
	_high_sfx.finished.connect(func(): if _high_gain > 0.01 and is_visible_in_tree(): _high_sfx.play())
	add_child(_high_sfx)
	visibility_changed.connect(_on_visibility_changed)

	if oil_node:
		oil_node.body_entered_oil.connect(_on_body_entered_oil)
		oil_node.heat = temperature

	var wok_knob := get_parent().get_node_or_null("Wok/WokKnob")
	if wok_knob:
		wok_knob.value = knob_value
		wok_knob.value_changed.connect(set_knob)
		knob_changed.connect(func(v: float): wok_knob.value = v)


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
	_update_frying_audio(delta)


func _has_food_in_wok() -> bool:
	return oil_node != null and oil_node.get_fishball_count() > 0


func _is_heat_active() -> bool:
	return knob_value > 0.01 or temperature > 0.15


func _should_play_lowmed() -> bool:
	return is_inside_tree() and _has_food_in_wok() and _is_heat_active() and temperature < high_heat_threshold + audio_blend_band * 0.5


func _should_play_high() -> bool:
	return is_inside_tree() and _has_food_in_wok() and _is_heat_active() and temperature > high_heat_threshold - audio_blend_band * 0.5


func _update_frying_audio(delta: float) -> void:
	var target_low: float = 0.0
	var target_high: float = 0.0
	if is_inside_tree() and _has_food_in_wok() and _is_heat_active():
		var half: float = maxf(audio_blend_band * 0.5, 0.001)
		var mix_t: float = clampf(inverse_lerp(high_heat_threshold - half, high_heat_threshold + half, temperature), 0.0, 1.0)
		target_high = smoothstep(0.0, 1.0, mix_t)
		target_low = 1.0 - target_high

	_lowmed_gain = move_toward(_lowmed_gain, target_low, audio_fade_speed * delta)
	_high_gain = move_toward(_high_gain, target_high, audio_fade_speed * delta)

	if _lowmed_gain > 0.01:
		_lowmed_sfx.volume_db = lowmed_volume_db + linear_to_db(_lowmed_gain)
		if not _lowmed_sfx.playing:
			_lowmed_sfx.play()
	elif _lowmed_sfx.playing:
		_lowmed_sfx.stop()

	if _high_gain > 0.01:
		_high_sfx.volume_db = high_volume_db + linear_to_db(_high_gain)
		if not _high_sfx.playing:
			_high_sfx.play()
	elif _high_sfx.playing:
		_high_sfx.stop()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_lowmed_gain = 0.0
		_high_gain = 0.0
		if _lowmed_sfx and _lowmed_sfx.playing:
			_lowmed_sfx.stop()
		if _high_sfx and _high_sfx.playing:
			_high_sfx.stop()


func _on_body_entered_oil(body: Node2D) -> void:
	# Cold, raw pieces steal heat from the oil. Crowding the wok slows everything down.
	if body is FriedItem and body.get_cooked_amount() < 0.3:
		temperature = maxf(0.0, temperature - body.food.oil_cooling)
