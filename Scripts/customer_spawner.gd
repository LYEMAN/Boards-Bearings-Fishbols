class_name CustomerSpawner
extends Node2D
## Sends customers to the stall every so often. Each customer gets a random order.
## Stall spots are the children Marker2Ds named Spot*, or a default row if there are none.

@export var customer_scene: PackedScene = preload("res://Scenes/customer.tscn")
@export var spawn_interval := Vector2(15.0, 20.0)
@export var first_customer_delay: float = 2.0
## Where customers walk in from (world x).
@export var enter_x: float = 2300.0
@export var enabled: bool = true

const CUSTOMER_DIR := "res://Assets/customers"
const DEFAULT_FEMALE_TEXTURES: Array[Texture2D] = [
	preload("res://Assets/customers/female_customer1.png"),
	preload("res://Assets/customers/female_customer2.png"),
	preload("res://Assets/customers/female_customer3.png"),
	preload("res://Assets/customers/female_customer4.png"),
	preload("res://Assets/customers/female_customer5.png"),
	preload("res://Assets/customers/female_customer6.png"),
	preload("res://Assets/customers/female_customer7.png"),
]
const DEFAULT_MALE_TEXTURES: Array[Texture2D] = [
	preload("res://Assets/customers/male_customer1.png"),
	preload("res://Assets/customers/male_customer2.png"),
	preload("res://Assets/customers/male_customer3.png"),
	preload("res://Assets/customers/male_customer4.png"),
	preload("res://Assets/customers/male_customer5.png"),
	preload("res://Assets/customers/male_customer6.png"),
]
const FEMALE_NAMES := [
	"Margaux", "Odessa", "Vivi", "Maeve", "Sera", "Quinn", "Laurent", "Haziel", "Thalia", "Ruby", "Angela", "Aurora", "Harumi", "Zeireux", "Ootori", "Azure", "Chantal",
]
const MALE_NAMES := [
	"Luciel", "Olivier", "Artemis", "Eden", "Matthieux", "Reeves", "Yves", "Wolfgang", "Escanor", "Lukas", "Gusion", "Tigreal", "Atlas", "Patalinghug", "Masuda", "Frucious", "Pocdough", "Kurei",
]
const SHIRT_COLORS := [
	Color("e63946"), Color("f4a261"), Color("2a9d8f"), Color("457b9d"), Color("8338ec"),
	Color("ffbe0b"), Color("fb5607"), Color("3a86ff"), Color("06d6a0"),
]

var _spots: Array[Vector2] = []
var _occupied: Dictionary = {}  # spot index -> Order standing there
var _timer: float = 0.0
var _female_textures: Array[Texture2D] = []
var _male_textures: Array[Texture2D] = []


func _ready() -> void:
	_load_customer_textures()
	for child in get_children():
		if child is Marker2D:
			_spots.append(child.global_position)
	if _spots.is_empty():
		for i in 3:
			_spots.append(global_position + Vector2(i * 400.0, 0))
	_timer = first_customer_delay
	# Free the spot as soon as a customer starts leaving so the next one can come.
	OrderManager.order_accepted.connect(_free_spot_of)
	OrderManager.order_failed.connect(_on_order_failed)


func _process(delta: float) -> void:
	if not enabled or OrderManager.paused:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = randf_range(spawn_interval.x, spawn_interval.y)
		spawn_customer()


func spawn_customer() -> Customer:
	var free_spot: int = -1
	for i in _spots.size():
		if not _occupied.has(i):
			free_spot = i
			break
	if free_spot == -1:
		return null

	var pool: Array[Dictionary] = []
	for tex in _female_textures:
		pool.append({ "is_female": true, "tex": tex })
	for tex in _male_textures:
		pool.append({ "is_female": false, "tex": tex })

	var chosen: Dictionary = pool.pick_random()
	var is_female: bool = chosen["is_female"]
	var customer_name: String = FEMALE_NAMES.pick_random() if is_female else MALE_NAMES.pick_random()
	var order := OrderManager.create_random_order(customer_name, SHIRT_COLORS.pick_random())
	order.customer_texture = chosen["tex"]
	var customer: Customer = customer_scene.instantiate()
	customer.setup(order, Vector2(enter_x, _spots[free_spot].y), _spots[free_spot])
	_occupied[free_spot] = order
	get_parent().add_child.call_deferred(customer)
	return customer


func _on_order_failed(order: Order, _reason: String) -> void:
	_free_spot_of(order)


func _free_spot_of(order: Order) -> void:
	for i in _occupied.keys():
		if _occupied[i] == order:
			_occupied.erase(i)


func _load_customer_textures() -> void:
	_female_textures.clear()
	_male_textures.clear()
	var dir := DirAccess.open(CUSTOMER_DIR)
	if dir:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.get_extension().to_lower() == "png":
				var path := CUSTOMER_DIR.path_join(fname)
				if ResourceLoader.exists(path):
					var tex := load(path)
					if tex is Texture2D:
						var lower := fname.to_lower()
						if lower.begins_with("female"):
							_female_textures.append(tex)
						elif lower.begins_with("male"):
							_male_textures.append(tex)
			fname = dir.get_next()
		dir.list_dir_end()
	if _female_textures.is_empty():
		_female_textures = DEFAULT_FEMALE_TEXTURES.duplicate()
	if _male_textures.is_empty():
		_male_textures = DEFAULT_MALE_TEXTURES.duplicate()
