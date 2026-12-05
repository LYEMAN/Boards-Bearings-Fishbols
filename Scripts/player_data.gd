extends Node
## Autoload "PlayerData": stores persistent player progress (stats, day, money)
## and saves/loads it as XML at user://player_save.xml.

signal data_changed

const SAVE_PATH := "user://player_save.xml"
const ENDLESS_SAVE_PATH := "user://endless_save.xml"

const STAT_DEFS := {
	"skate_speed": {
		"name": "Better Bearings",
		"description": "You've swapped out your bearings! You skate faster than before.",
		"category": "skating",
		"icon": "res://Assets/upgrade_icons/better_bearings.png",
		"base_cost": 25,
		"cost_step": 20,
		"max_level": 5,
	},
	"ollie_height": {
		"name": "Deck Pop",
		"description": "You can pop your deck better! You have a higher jump height.",
		"category": "skating",
		"icon": "res://Assets/upgrade_icons/deck_pop.png",
		"base_cost": 25,
		"cost_step": 20,
		"max_level": 5,
	},
	"stove_heat": {
		"name": "Burner Power",
		"description": "Your stove has upgrades that are definitely not dangerous! Your oil heats up faster and cooking speed is increased.",
		"category": "cooking",
		"icon": "res://Assets/upgrade_icons/burner_power.png",
		"base_cost": 30,
		"cost_step": 25,
		"max_level": 5,
	},
	"customer_patience": {
		"name": "Stall Appeal",
		"description": "Your stall is mesmerizing! Customers wait longer before losing patience.",
		"category": "cooking",
		"icon": "res://Assets/upgrade_icons/stall_appeal.png",
		"base_cost": 30,
		"cost_step": 25,
		"max_level": 5,
	},
	"bigger_scooper": {
		"name": "Bigger Scooper",
		"description": "Your scooper is larger and can grab more food! Only cooked foods will be taken.",
		"category": "cooking",
		"icon": "res://Assets/upgrade_icons/bigger_scooper.png",
		"base_cost": 35,
		"cost_step": 25,
		"max_level": 5,
	},
	"sticker_bomb": {
		"name": "Sticker Bomb",
		"description": "Your board is full of stickers and looks sick as hell! You get bonus points when doing tricks.",
		"category": "skating",
		"icon": "res://Assets/upgrade_icons/sticker_bomb.png",
		"base_cost": 30,
		"cost_step": 25,
		"max_level": 5,
	},
	"super_sneakers": {
		"name": "Super Sneakers",
		"description": "You've got explosive J's! Accelerate faster toward your max speed.",
		"category": "skating",
		"icon": "res://Assets/upgrade_icons/super_sneakers.png",
		"base_cost": 25,
		"cost_step": 20,
		"max_level": 5,
	},
	"waxxed_deck": {
		"name": "Waxxed out Bottom Deck",
		"description": "Your board accelerates while sliding on railings.",
		"category": "skating",
		"icon": "res://Assets/upgrade_icons/waxxed_out_bottom_deck.png",
		"base_cost": 35,
		"cost_step": 25,
		"max_level": 5,
	},
	"quality_oil": {
		"name": "Higher Quality Oil",
		"description": "You've got dat fancy oil! Your food will take longer to burn after being cooked.",
		"category": "cooking",
		"icon": "res://Assets/upgrade_icons/higher_quality_oil.png",
		"base_cost": 35,
		"cost_step": 25,
		"max_level": 5,
	},
}

var day: int = 0
var money: int = 0
var stats: Dictionary = {}
var endless_mode: bool = false

var _syncing_money: bool = false

const DAY_0_SCENE := "res://Scenes/intros/day1_intro.tscn"
const DAY_1_SCENE := "res://Scenes/Day 1.tscn"


func _ready() -> void:
	_init_default_stats()
	_load_user_settings()
	load_data()
	sync_to_order_manager()
	OrderManager.money_changed.connect(_on_order_manager_money_changed)


func _load_user_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") != OK:
		return
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx != -1:
		var vol: float = clampf(float(cfg.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
		var muted: bool = bool(cfg.get_value("audio", "master_mute", false))
		AudioServer.set_bus_volume_db(bus_idx, -80.0 if vol <= 0.001 else linear_to_db(vol))
		AudioServer.set_bus_mute(bus_idx, muted or vol <= 0.001)
	for action_name in ["move_left", "move_right", "prepare", "ollie", "push"]:
		if cfg.has_section_key("keybinds", action_name) and InputMap.has_action(action_name):
			var code: Key = int(cfg.get_value("keybinds", action_name, KEY_NONE)) as Key
			if code != KEY_NONE:
				var key_event := InputEventKey.new()
				key_event.physical_keycode = code
				InputMap.action_erase_events(action_name)
				InputMap.action_add_event(action_name, key_event)


func _init_default_stats() -> void:
	stats.clear()
	for stat_id in STAT_DEFS:
		stats[stat_id] = 0


func get_stat_level(stat_id: String) -> int:
	return int(stats.get(stat_id, 0))


func set_stat_level(stat_id: String, level: int) -> void:
	if stat_id not in STAT_DEFS:
		return
	stats[stat_id] = clampi(level, 0, get_max_level(stat_id))


func get_max_level(stat_id: String) -> int:
	if stat_id not in STAT_DEFS:
		return 0
	return int(STAT_DEFS[stat_id]["max_level"])


func is_maxed(stat_id: String) -> bool:
	return get_stat_level(stat_id) >= get_max_level(stat_id)


func get_upgrade_cost(stat_id: String) -> int:
	if stat_id not in STAT_DEFS:
		return 0
	var def: Dictionary = STAT_DEFS[stat_id]
	return int(def["base_cost"]) + get_stat_level(stat_id) * int(def["cost_step"])


func can_upgrade(stat_id: String) -> bool:
	if stat_id not in STAT_DEFS or is_maxed(stat_id):
		return false
	return money >= get_upgrade_cost(stat_id)


func buy_upgrade(stat_id: String) -> bool:
	if not can_upgrade(stat_id):
		return false
	money -= get_upgrade_cost(stat_id)
	stats[stat_id] = get_stat_level(stat_id) + 1
	sync_to_order_manager()
	save_data()
	data_changed.emit()
	return true


func advance_day() -> void:
	day = (day + 1) if endless_mode else mini(day + 1, 9)
	save_data()
	data_changed.emit()


func sync_from_order_manager() -> void:
	money = maxi(0, OrderManager.money)


func sync_to_order_manager() -> void:
	_syncing_money = true
	OrderManager.set_money(money)
	_syncing_money = false
	apply_stats_to_order_manager()


func apply_stats_to_order_manager() -> void:
	var patience_lv: int = get_stat_level("customer_patience")
	OrderManager.wait_patience = Vector2(28.0 + patience_lv * 4.0, 40.0 + patience_lv * 5.0)
	OrderManager.delivery_time_base = 60.0 + patience_lv * 10.0


func apply_stats_to_stove(stove: Stove) -> void:
	if stove == null:
		return
	var heat_lv: int = get_stat_level("stove_heat")
	var oil_lv: int = get_stat_level("quality_oil")
	var mult: float = 1.0 + heat_lv * 0.1
	stove.heat_up_rate = 0.25 + heat_lv * 0.08
	stove.max_heat = 1.7 * mult
	if stove.oil_node and "burn_window_multiplier" in stove.oil_node:
		stove.oil_node.burn_window_multiplier = 1.0 + oil_lv * 0.35
	if stove.oil_node and "quality_oil_level" in stove.oil_node:
		stove.oil_node.quality_oil_level = oil_lv


func apply_stats_to_stirrer(stirrer: Stirrer) -> void:
	if stirrer == null:
		return
	var lv: int = get_stat_level("bigger_scooper")
	stirrer.max_capacity = 1 + lv
	stirrer.radius = 26.0 * (1.0 + lv * 0.2)
	stirrer.scale = Vector2.ONE * (1.0 + lv * 0.15)


func apply_stats_to_player(player: Node) -> void:
	if player == null:
		return
	var speed_lv: int = get_stat_level("skate_speed")
	var ollie_lv: int = get_stat_level("ollie_height")
	var sticker_lv: int = get_stat_level("sticker_bomb")
	var sneaker_lv: int = get_stat_level("super_sneakers")
	var wax_lv: int = get_stat_level("waxxed_deck")
	if "max_speed" in player:
		player.max_speed = 400.0 + speed_lv * 60.0
	if "push_impulse" in player:
		player.push_impulse = (120.0 + speed_lv * 20.0) * (1.0 + sneaker_lv * 0.25)
	if "push_interval" in player:
		player.push_interval = 0.55 / (1.0 + sneaker_lv * 0.15)
	if "ollie_force" in player:
		player.ollie_force = 550.0 + ollie_lv * 55.0
	if "trick_point_multiplier" in player:
		player.trick_point_multiplier = 1.0 + sticker_lv * 0.25
	if "rail_acceleration" in player:
		player.rail_acceleration = wax_lv * 120.0
	if "max_grind_speed" in player:
		player.max_grind_speed = 640.0 + wax_lv * 40.0


func get_active_save_path() -> String:
	return ENDLESS_SAVE_PATH if endless_mode else SAVE_PATH


func set_game_mode(is_endless: bool) -> void:
	endless_mode = is_endless
	day = 9 if endless_mode else 0
	money = 0
	_init_default_stats()
	load_data()
	sync_to_order_manager()
	data_changed.emit()


func save_data() -> Error:
	var lines := PackedStringArray([
		'<?xml version="1.0" encoding="UTF-8"?>',
		"<PlayerData>",
		"\t<Day>%d</Day>" % day,
		"\t<Money>%d</Money>" % money,
		"\t<Stats>",
	])
	for stat_id in STAT_DEFS:
		lines.append('\t\t<Stat id="%s" level="%d" />' % [stat_id.xml_escape(true), get_stat_level(stat_id)])
	lines.append("\t</Stats>")
	lines.append("</PlayerData>")

	var file := FileAccess.open(get_active_save_path(), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string("\n".join(lines) + "\n")
	file.close()
	return OK


func load_data() -> Error:
	var path := get_active_save_path()
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var parser := XMLParser.new()
	var err: Error = parser.open(path)
	if err != OK:
		return err

	var current_tag: String = ""
	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				current_tag = parser.get_node_name()
				if current_tag == "Stat":
					var stat_id: String = parser.get_named_attribute_value_safe("id")
					var level_str: String = parser.get_named_attribute_value_safe("level")
					if stat_id in STAT_DEFS and level_str.is_valid_int():
						stats[stat_id] = clampi(level_str.to_int(), 0, get_max_level(stat_id))
			XMLParser.NODE_TEXT:
				var text: String = parser.get_node_data().strip_edges()
				if text.is_empty():
					continue
				if current_tag == "Day" and text.is_valid_int():
					day = maxi(0, text.to_int())
				elif current_tag == "Money" and text.is_valid_int():
					money = maxi(0, text.to_int())
			XMLParser.NODE_ELEMENT_END:
				current_tag = ""

	data_changed.emit()
	return OK


func reset_data() -> void:
	day = 9 if endless_mode else 0
	money = 0
	_init_default_stats()
	sync_to_order_manager()
	save_data()
	data_changed.emit()


func _on_order_manager_money_changed(total: int) -> void:
	if _syncing_money:
		return
	money = maxi(0, total)
	data_changed.emit()


func get_day_scene_path(target_day: int = -1) -> String:
	if endless_mode:
		return "res://Scenes/Day 9.tscn"
	var d: int = day if target_day < 0 else target_day
	if d <= 0:
		return DAY_0_SCENE
	return "res://Scenes/Day %d.tscn" % clampi(d, 1, 9)


func get_day_intro_scene_path(target_day: int = -1) -> String:
	var d: int = day if target_day < 0 else target_day
	return "res://Scenes/intros/day%d_intro.tscn" % clampi(d, 1, 9)


func get_day_outro_scene_path(target_day: int = -1) -> String:
	var d: int = day if target_day < 0 else target_day
	return "res://Scenes/outros/day%d_outro.tscn" % clampi(d, 1, 9)


func switch_day_scene() -> void:
	if day <= 0:
		get_tree().change_scene_to_file(DAY_0_SCENE)
	else:
		get_tree().change_scene_to_file(get_day_scene_path())
