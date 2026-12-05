extends Node2D
## Cooking station scene.

## Testing only: force a campaign day (1-9) when running cooking.tscn by itself. 0 = use PlayerData.day.
@export_range(0, 9) var debug_day: int = 0

@export_group("Debug Upgrades (-1 = Use PlayerData)")
@export_range(-1, 5) var debug_stove_heat_level: int = -1:
	set(value):
		debug_stove_heat_level = value
		if is_node_ready():
			_apply_debug_upgrades()
@export_range(-1, 5) var debug_quality_oil_level: int = -1:
	set(value):
		debug_quality_oil_level = value
		if is_node_ready():
			_apply_debug_upgrades()
@export_range(-1, 5) var debug_bigger_scooper_level: int = -1:
	set(value):
		debug_bigger_scooper_level = value
		if is_node_ready():
			_apply_debug_upgrades()
@export_range(-1, 5) var debug_customer_patience_level: int = -1:
	set(value):
		debug_customer_patience_level = value
		if is_node_ready():
			_apply_debug_upgrades()

@onready var kitchen: KitchenInput = $KitchenInput
@onready var wok: Node2D = $Wok
@onready var stove: Stove = get_node_or_null("Stove") as Stove
@onready var stirrer: Stirrer = get_node_or_null("Stirrer") as Stirrer


func _enter_tree() -> void:
	# Runs before the children's _ready, so the shelf/orders see the right day.
	if debug_day > 0:
		FoodCatalog.day_override = debug_day


func _ready() -> void:
	_apply_debug_upgrades()


func _apply_debug_upgrades() -> void:
	var overrides := {
		"stove_heat": debug_stove_heat_level,
		"quality_oil": debug_quality_oil_level,
		"bigger_scooper": debug_bigger_scooper_level,
		"customer_patience": debug_customer_patience_level,
	}
	var any_override := false
	for stat_id in overrides:
		var lv: int = overrides[stat_id]
		if lv >= 0:
			PlayerData.set_stat_level(stat_id, lv)
			any_override = true
	if any_override:
		PlayerData.apply_stats_to_stove(stove)
		PlayerData.apply_stats_to_stirrer(stirrer)
		PlayerData.apply_stats_to_order_manager()


func _unhandled_input(event: InputEvent) -> void:
	# Standalone debug only (when debug_day > 0): Space / Enter spawns a random unlocked raw food.
	if debug_day > 0 and event.is_action_pressed("ui_accept"):
		var food: FoodData = FoodCatalog.unlocked().pick_random()
		var item := kitchen.spawn_food(food, wok.global_position + Vector2(randf_range(200, 1000), -150))
		if not food.ready_to_cook_on_spawn() and kitchen.prep_board:
			kitchen.prep_board.place_item(item)
