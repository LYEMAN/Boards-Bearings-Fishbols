class_name FoodData
extends Resource
## Everything that makes one street food different from another.
## Make one .tres per food in res://Resources/Foods/ and add it to FoodCatalog.

@export var id: StringName = &"fishball"
@export var display_name: String = "Fishball"

@export_group("Campaign")
## First campaign day (1-9) this food appears in the ingredient shelf and in customer orders.
@export_range(1, 9) var unlock_day: int = 1
## Difficulty rating used to budget customer orders per day.
@export_range(1, 10) var difficulty_value: int = 1

@export_group("Container")
## Sprite for this food's container on the shelf (falls back to procedural shape if empty).
@export var container_texture: Texture2D
## What the raw pieces sit in on the ingredient shelf (used if container_texture is empty).
@export var container_style: ContainerStyle = ContainerStyle.TUB
@export var container_color: Color = Color("3a7bd5")

enum ContainerStyle { TUB, BOWL, TRAY, PLATE, BASKET, CRATE }

@export_group("Look")
@export var texture: Texture2D = preload("res://Assets/fishball.png")
## Raw variation sprites (if non-empty, one is picked at random per spawned piece).
@export var raw_textures: Array[Texture2D] = []
## Fan-cut raw variation sprites (e.g. Pinaypay after Scissors).
@export var fan_cut_textures: Array[Texture2D] = []
## Battered raw variation sprites (e.g. Kwek-kwek, Pinaypay after Batter).
@export var battered_textures: Array[Texture2D] = []
## Sugar-coated raw variation sprites (e.g. Turon, Banana Cue, Kamote Cue after Sugar).
@export var sugar_before_textures: Array[Texture2D] = []
## Wrapped raw variation sprites (e.g. Turon after Lumpia Board).
@export var wrapped_textures: Array[Texture2D] = []
## Dedicated cooked variation sprites (swaps once cooked; tint resets to white until burning).
@export var cooked_textures: Array[Texture2D] = []
## Sugar-coated cooked variation sprites (e.g. Pinaypay after Sugar post-cook).
@export var sugar_after_textures: Array[Texture2D] = []
## Cooked & cut variation sprites (e.g. Tempura after Scissors post-cook).
@export var cooked_cut_textures: Array[Texture2D] = []
## Finished skewered sprite (e.g. Banana Cue / Kamote Cue on a skewer).
@export var skewered_texture: Texture2D
## Empty bamboo skewer sprite.
@export var skewer_texture: Texture2D
## Size of ONE piece in the world, in pixels (x = length, y = thickness).
## Equal x and y = a round piece (circle collider), otherwise a capsule lying flat.
@export var size: Vector2 = Vector2(40, 40)
## How many pixels wide the food actually is inside the texture (fishball.png has padding).
@export var texture_visible_size: float = 37.0
## Shifts the texture so the visible food is centred on the collider.
@export var texture_offset: Vector2 = Vector2(-1, 4)
@export var raw_color: Color = Color("f2efe6")
@export var golden_color: Color = Color("d9962b")
@export var burnt_color: Color = Color("2b1a0e")

@export_group("Cooking")
## Seconds at heat 1.0 (Medium), facing down, for ONE side to turn golden.
@export var cook_time_golden: float = 6.0
## Seconds at heat 1.0, facing down, for one side to burn.
@export var cook_time_burnt: float = 16.0
## If false, both sides cook evenly without flipping (kwek-kwek, turon, banana/kamote cue).
@export var needs_flip: bool = true
## How fast the side facing UP cooks compared to the side facing down (0..1).
## Low values mean the piece must be flipped / stirred to cook evenly.
@export_range(0.0, 1.0) var top_side_rate: float = 0.5
## How strongly a cooked piece floats up in the oil (fishballs float when done!). 0 = never.
@export var float_strength: float = 0.5
## Target depth in oil (0.0 = top surface, 0.55 = middle-bottom of wok).
@export_range(0.0, 0.9) var float_target_depth: float = 0.0
@export var mass: float = 0.1
## How much the oil temperature drops when a raw piece goes in.
@export var oil_cooling: float = 0.02

@export_group("Prep & Serving")
@export var needs_fan_cut: bool = false
@export var needs_batter: bool = false
@export var needs_sugar_before: bool = false
@export var needs_wrap: bool = false
@export var needs_sugar_after: bool = false
## How many cut pieces this food splits into when clicked with scissors after cooking (0 = none).
@export var cut_pieces_after_cook: int = 0
## How many pieces must be skewered onto a skewer to form 1 order unit (0 = not skewered).
@export var skewer_count: int = 0
@export var serve_in: ServeContainer = ServeContainer.PLASTIC_CUP

enum ServeContainer { PLASTIC_CUP, PAPER_BAG, SKEWER }

@export_group("Selling")
## Price per piece, in pesos.
@export var price: int = 1
@export var order_min: int = 5
@export var order_max: int = 10
## Quantities come in steps of this (e.g. 5 = fishballs sold per skewer of 5).
@export var order_step: int = 5
## Relative chance customers pick this food.
@export var order_weight: float = 1.0


func is_round() -> bool:
	return is_equal_approx(size.x, size.y)


func get_variation_count() -> int:
	return maxi(raw_textures.size(), 1)


func pick_texture(list: Array[Texture2D], variation: int) -> Texture2D:
	if list.is_empty():
		return null
	return list[posmod(variation, list.size())]


func get_icon_texture() -> Texture2D:
	if skewered_texture != null:
		return skewered_texture
	if not cooked_cut_textures.is_empty():
		return cooked_cut_textures[0]
	if not sugar_after_textures.is_empty():
		return sugar_after_textures[0]
	if not cooked_textures.is_empty():
		return cooked_textures[0]
	if not wrapped_textures.is_empty():
		return wrapped_textures[0]
	if not raw_textures.is_empty():
		return raw_textures[0]
	return texture


func has_dedicated_cooked_icon() -> bool:
	return skewered_texture != null or not cooked_cut_textures.is_empty() or not sugar_after_textures.is_empty() or not cooked_textures.is_empty()


func random_quantity() -> int:
	var step: int = maxi(order_step, 1)
	var steps: int = maxi((order_max - order_min) / step, 0)
	return order_min + randi_range(0, steps) * step


func allowed_quantities() -> Array[int]:
	var result: Array[int] = []
	var step: int = maxi(order_step, 1)
	var q: int = order_min
	while q <= order_max:
		result.append(q)
		q += step
	if result.is_empty():
		result.append(maxi(order_min, 1))
	return result
