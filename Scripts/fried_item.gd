class_name FriedItem
extends RigidBody2D
## One piece of street food in the wok.
##
## Cooks one SIDE at a time while touching the oil: the side facing down cooks at full heat,
## the side facing up cooks at food.top_side_rate. Flip it (right-click) or stir it to cook evenly.
## Side A = top half of the sprite, side B = bottom half.

signal doneness_changed(item: FriedItem, doneness: Doneness)

enum Doneness { RAW, COOKED, BURNT }

const SIDE_A := 0
const SIDE_B := 1
const DONENESS_NAMES := ["Raw", "Golden", "Burnt"]

@export var food: FoodData

## How hard the piece follows the mouse while held.
@export var hold_stiffness: float = 55.0
@export var hold_max_speed: float = 8000.0
@export var flip_duration: float = 0.35
@export var flip_hop: float = 420.0

## Cooking progress (seconds at heat 1.0) for side A and side B.
var side_progress := PackedFloat32Array([0.0, 0.0])
var doneness: Doneness = Doneness.RAW
var is_held: bool = false
var is_plated: bool = false
var is_on_board: bool = false
var ready_to_cook: bool = false
var hold_target: Vector2 = Vector2.ZERO

# Prep & serving state
var is_fan_cut: bool = false
var has_batter: bool = false
var has_sugar: bool = false
var is_wrapped: bool = false
var is_cut_piece: bool = false
var is_skewered: bool = false
var variation_index: int = 0

var _oil: Node2D = null
var _last_burn_mult: float = 1.0
var _flip_time_left: float = 0.0
var _flip_target: float = 0.0
var _was_perfect: bool = false
var _saved_z_index: int = 0
var _material: ShaderMaterial
var _smoke: CPUParticles2D

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	if food == null:
		food = FoodCatalog.get_food(&"fishball")
	add_to_group(&"fryable")
	collision_layer = 2          # food
	collision_mask = 1 | 2 | 4   # world, food, utensil
	mass = food.mass
	variation_index = randi() % food.get_variation_count()
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	_build_shape()
	_build_sprite()
	_build_smoke()
	_update_look()
	update_ready_to_cook()


func _build_shape() -> void:
	var item_size: Vector2 = _effective_size()
	if is_equal_approx(item_size.x, item_size.y):
		var circle := CircleShape2D.new()
		circle.radius = item_size.x * 0.5
		collision.shape = circle
		collision.rotation = 0.0
	else:
		# Capsules are vertical by default; lay it flat so it has two sides to rest on.
		var capsule := CapsuleShape2D.new()
		capsule.radius = item_size.y * 0.5
		capsule.height = item_size.x
		collision.shape = capsule
		collision.rotation = PI * 0.5


func _effective_size() -> Vector2:
	if is_skewered and food.skewer_count > 0:
		return Vector2(food.size.x * 1.15, food.size.y * 1.1)
	return food.size


func _build_sprite() -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_refresh_sprite()
	if sprite.material is ShaderMaterial:
		_material = (sprite.material as ShaderMaterial).duplicate()
		sprite.material = _material


func _refresh_sprite() -> void:
	if sprite == null or food == null:
		return
	var tex: Texture2D = _resolve_texture()
	sprite.texture = tex
	sprite.offset = food.texture_offset
	if tex != null:
		var target: Vector2 = _effective_size()
		var longest_tex: float = maxf(float(tex.get_width()), float(tex.get_height()))
		var longest_target: float = maxf(target.x, target.y)
		var s: float = longest_target / maxf(longest_tex, 1.0)
		sprite.scale = Vector2(s, s)


func _resolve_texture() -> Texture2D:
	if is_skewered and food.skewered_texture != null:
		return food.skewered_texture
	if is_cut_piece and not food.cooked_cut_textures.is_empty():
		return food.pick_texture(food.cooked_cut_textures, variation_index)
	if doneness != Doneness.RAW:
		if has_sugar and food.needs_sugar_after and not food.sugar_after_textures.is_empty():
			return food.pick_texture(food.sugar_after_textures, variation_index)
		if not food.cooked_textures.is_empty():
			return food.pick_texture(food.cooked_textures, variation_index)
	if is_wrapped and not food.wrapped_textures.is_empty():
		return food.pick_texture(food.wrapped_textures, variation_index)
	if has_batter and not food.battered_textures.is_empty():
		return food.pick_texture(food.battered_textures, variation_index)
	if has_sugar and food.needs_sugar_before and not food.sugar_before_textures.is_empty():
		return food.pick_texture(food.sugar_before_textures, variation_index)
	if is_fan_cut and not food.fan_cut_textures.is_empty():
		return food.pick_texture(food.fan_cut_textures, variation_index)
	if not food.raw_textures.is_empty():
		return food.pick_texture(food.raw_textures, variation_index)
	return food.texture


func _uses_dedicated_cooked_sprite() -> bool:
	if is_skewered and food.skewered_texture != null:
		return true
	if is_cut_piece and not food.cooked_cut_textures.is_empty():
		return true
	if doneness != Doneness.RAW:
		if has_sugar and food.needs_sugar_after and not food.sugar_after_textures.is_empty():
			return true
		if not food.cooked_textures.is_empty():
			return true
	return false


func _build_smoke() -> void:
	_smoke = CPUParticles2D.new()
	_smoke.emitting = false
	_smoke.amount = 10
	_smoke.lifetime = 1.2
	_smoke.local_coords = false
	_smoke.direction = Vector2.UP
	_smoke.spread = 20.0
	_smoke.gravity = Vector2(0, -60)
	_smoke.initial_velocity_min = 30.0
	_smoke.initial_velocity_max = 70.0
	_smoke.scale_amount_min = 8.0
	_smoke.scale_amount_max = 16.0
	_smoke.color = Color(0.25, 0.25, 0.25, 0.55)
	_smoke.top_level = true  # don't spin with the body
	add_child(_smoke)


# ---------------------------------------------------------------- oil callbacks (from oil.gd)

func enter_oil(oil_node: Node2D) -> void:
	_oil = oil_node
	if _oil != null and "burn_window_multiplier" in _oil:
		_last_burn_mult = _oil.burn_window_multiplier


func exit_oil(oil_node: Node2D) -> void:
	if _oil == oil_node:
		_oil = null


func is_in_oil() -> bool:
	return _oil != null


# ---------------------------------------------------------------- cooking

func _physics_process(delta: float) -> void:
	if global_position.y > 4000.0:
		queue_free()
		return

	_smoke.global_position = global_position
	_smoke.emitting = doneness == Doneness.BURNT and _oil != null

	if _oil == null or is_plated or is_on_board or not is_ready_to_fry():
		return
	var heat: float = _oil.heat
	if heat <= 0.0:
		return

	# Local +Y of the sprite is side B. cos(rotation) = 1 when side B points straight down.
	var b_down: float = (cos(rotation) + 1.0) * 0.5
	var top: float = food.top_side_rate if food.needs_flip else 1.0
	side_progress[SIDE_B] += delta * heat * lerpf(top, 1.0, b_down)
	side_progress[SIDE_A] += delta * heat * lerpf(top, 1.0, 1.0 - b_down)
	_update_look()


func update_ready_to_cook() -> void:
	ready_to_cook = doneness == Doneness.RAW and is_ready_to_fry()


func is_ready_to_fry() -> bool:
	if food.needs_fan_cut and not is_fan_cut:
		return false
	if food.needs_batter and not has_batter:
		return false
	if food.needs_sugar_before and not has_sugar:
		return false
	if food.needs_wrap and not is_wrapped:
		return false
	return true


func missing_prep_reason() -> String:
	if food.needs_fan_cut and not is_fan_cut:
		return "Cut %s into a fan with Scissors first!" % food.display_name
	if food.needs_batter and not has_batter:
		return "Dip %s in the Batter Bowl first!" % food.display_name
	if food.needs_sugar_before and not has_sugar:
		return "Coat %s with Sugar first!" % food.display_name
	if food.needs_wrap and not is_wrapped:
		return "Wrap %s on the Lumpia Board first!" % food.display_name
	return ""


func is_ready_to_serve() -> bool:
	if doneness == Doneness.RAW:
		return false
	if food.needs_sugar_after and not has_sugar:
		return false
	if food.cut_pieces_after_cook > 0 and not is_cut_piece:
		return false
	if food.skewer_count > 0 and not is_skewered:
		return false
	return true


func missing_serve_reason() -> String:
	if doneness == Doneness.RAW:
		return "%s isn't cooked yet!" % food.display_name
	if food.needs_sugar_after and not has_sugar:
		return "Coat cooked %s with Sugar first!" % food.display_name
	if food.cut_pieces_after_cook > 0 and not is_cut_piece:
		return "Cut %s into %d pieces with Scissors first!" % [food.display_name, food.cut_pieces_after_cook]
	if food.skewer_count > 0 and not is_skewered:
		return "Skewer %d %s with Skewer first!" % [food.skewer_count, food.display_name]
	return ""


func apply_fan_cut() -> bool:
	if not food.needs_fan_cut or is_fan_cut or doneness != Doneness.RAW:
		return false
	is_fan_cut = true
	update_ready_to_cook()
	_refresh_sprite()
	queue_redraw()
	return true


func apply_batter() -> bool:
	if not food.needs_batter or has_batter or doneness != Doneness.RAW:
		return false
	if food.needs_fan_cut and not is_fan_cut:
		return false
	has_batter = true
	update_ready_to_cook()
	_refresh_sprite()
	queue_redraw()
	return true


func apply_sugar() -> bool:
	if has_sugar:
		return false
	if food.needs_sugar_before and doneness == Doneness.RAW:
		has_sugar = true
		update_ready_to_cook()
		_refresh_sprite()
		queue_redraw()
		return true
	if food.needs_sugar_after and doneness != Doneness.RAW:
		has_sugar = true
		update_ready_to_cook()
		_refresh_sprite()
		queue_redraw()
		return true
	return false


func apply_wrap() -> bool:
	if not food.needs_wrap or is_wrapped or doneness != Doneness.RAW:
		return false
	if food.needs_sugar_before and not has_sugar:
		return false
	is_wrapped = true
	update_ready_to_cook()
	_refresh_sprite()
	queue_redraw()
	return true


func make_cut_piece() -> void:
	is_cut_piece = true
	_build_shape()
	_build_sprite()
	_update_look()
	queue_redraw()


func make_skewered() -> void:
	is_skewered = true
	_build_shape()
	_build_sprite()
	_update_look()
	queue_redraw()


func get_burn_time() -> float:
	var mult: float = _oil.burn_window_multiplier if (_oil != null and "burn_window_multiplier" in _oil) else _last_burn_mult
	var window: float = maxf(food.cook_time_burnt - food.cook_time_golden, 0.5)
	return food.cook_time_golden + window * mult


func get_side_doneness(side: int) -> Doneness:
	var p: float = side_progress[side]
	if p >= get_burn_time():
		return Doneness.BURNT
	if p >= food.cook_time_golden:
		return Doneness.COOKED
	return Doneness.RAW


## 0 (raw) .. 1 (golden). Average of both sides, used for floating.
func get_cooked_amount() -> float:
	var avg: float = (side_progress[SIDE_A] + side_progress[SIDE_B]) * 0.5
	return clampf(avg / food.cook_time_golden, 0.0, 1.0)


## 0..1 score of one side: rises to 1 at golden, stays perfect for a while, then drops off and burns.
func get_side_quality(side: int) -> float:
	var p: float = side_progress[side]
	var g: float = food.cook_time_golden
	var b: float = get_burn_time()
	if p < g:
		return lerpf(0.0, 0.6, p / g)
	if p >= b:
		return 0.05
	var t: float = inverse_lerp(g, b, p)
	return 1.0 if t < 0.6 else lerpf(1.0, 0.6, (t - 0.6) / 0.4)


## The worse side decides how good the piece is. 1.0 = perfect.
func get_quality() -> float:
	return minf(get_side_quality(SIDE_A), get_side_quality(SIDE_B))


func get_doneness_label() -> String:
	var a := get_side_doneness(SIDE_A)
	var b := get_side_doneness(SIDE_B)
	if a == Doneness.BURNT or b == Doneness.BURNT:
		return "Burnt"
	if a == Doneness.COOKED and b == Doneness.COOKED:
		return "Perfect!" if get_quality() >= 0.95 else "Golden"
	if a == Doneness.COOKED or b == Doneness.COOKED:
		return "Flip me!"
	return "Raw" if get_quality() < 0.3 else "Undercooked"


func get_side_color(side: int) -> Color:
	var p: float = side_progress[side]
	if p < food.cook_time_golden:
		return food.raw_color.lerp(food.golden_color, p / food.cook_time_golden)
	var t: float = clampf(inverse_lerp(food.cook_time_golden, get_burn_time(), p), 0.0, 1.0)
	var cooked_base: Color = Color.WHITE if _uses_dedicated_cooked_sprite() else food.golden_color
	# Stay golden for the first part of the window, then darken quickly.
	return cooked_base.lerp(food.burnt_color, t * t)


func _update_look() -> void:
	if _material == null:
		return

	var a := get_side_doneness(SIDE_A)
	var b := get_side_doneness(SIDE_B)
	var new_doneness: Doneness = Doneness.RAW
	if a == Doneness.BURNT or b == Doneness.BURNT:
		new_doneness = Doneness.BURNT
	elif a == Doneness.COOKED and b == Doneness.COOKED:
		new_doneness = Doneness.COOKED
	if new_doneness != doneness:
		doneness = new_doneness
		update_ready_to_cook()
		_refresh_sprite()
		doneness_changed.emit(self, doneness)
		if doneness == Doneness.COOKED:
			_pulse()

	_material.set_shader_parameter("side_a_color", get_side_color(SIDE_A))
	_material.set_shader_parameter("side_b_color", get_side_color(SIDE_B))


## Little white flash + pop when both sides turn golden, so the player notices.
func _pulse() -> void:
	if _was_perfect:
		return
	_was_perfect = true
	var base_scale: Vector2 = sprite.scale
	var tw := create_tween().set_parallel()
	tw.tween_method(func(v: float): _material.set_shader_parameter("flash", v), 0.8, 0.0, 0.4)
	tw.tween_property(sprite, "scale", base_scale * 1.25, 0.1)
	tw.chain().tween_property(sprite, "scale", base_scale, 0.15)


# ---------------------------------------------------------------- player interaction

func flip() -> void:
	if is_plated or is_held:
		return
	_flip_target = wrapf(rotation + PI, -PI, PI)
	_flip_time_left = flip_duration
	sleeping = false
	apply_central_impulse(Vector2.UP * mass * flip_hop)


func hold(collide: bool = true) -> void:
	if not is_held:
		_saved_z_index = z_index
	z_index = 10
	is_held = true
	freeze = false
	_flip_time_left = 0.0
	gravity_scale = 0.0
	if collide:
		collision.set_deferred("disabled", false)
		collision_layer = 2
		collision_mask = 2 | 4  # pass through the wok walls while carried, still pushes other food
	else:
		# On the scooper / dragged from board: disable collision completely.
		collision.set_deferred("disabled", true)
		collision_layer = 0
		collision_mask = 0
	sleeping = false


func release() -> void:
	is_held = false
	z_index = _saved_z_index
	gravity_scale = 1.0
	collision.set_deferred("disabled", false)
	collision_layer = 2
	collision_mask = 1 | 2 | 4


func set_on_board(on_board: bool) -> void:
	is_on_board = on_board
	if on_board:
		collision.set_deferred("disabled", false)
		collision_layer = 2
		collision_mask = 1 | 2 | 4
	set_plated(on_board)


func set_plated(plated: bool) -> void:
	is_plated = plated
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	freeze = plated


func _process(_delta: float) -> void:
	if is_held and collision_layer == 0:
		global_position = hold_target


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if is_plated:
		return

	if is_held:
		if collision_layer == 0:
			state.transform = Transform2D(state.transform.get_rotation(), hold_target)
			state.linear_velocity = Vector2.ZERO
		else:
			var to_target: Vector2 = hold_target - state.transform.origin
			state.linear_velocity = (to_target * hold_stiffness).limit_length(hold_max_speed)
		state.angular_velocity *= 0.85
		return

	if _flip_time_left > 0.0:
		_flip_time_left -= state.step
		var diff: float = angle_difference(state.transform.get_rotation(), _flip_target)
		state.angular_velocity = diff / maxf(_flip_time_left, state.step)

	# Cooked pieces get lighter and float. float_target_depth = 0 floats at the top;
	# > 0 (e.g. kwek-kwek) sinks and hovers near the middle-bottom of the wok.
	if _oil != null and food.float_strength > 0.0:
		var surface_y: float = _oil.get_surface_global_y()
		var target_y: float = surface_y + _oil.water_size.y * food.float_target_depth
		var r: float = food.size.y * 0.5
		var submerged: float = clampf((state.transform.origin.y - target_y + r) / (2.0 * r), 0.0, 1.0)
		var g: float = ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)
		state.apply_central_force(Vector2.UP * mass * g * food.float_strength * get_cooked_amount() * submerged)


func _draw() -> void:
	var s: Vector2 = _effective_size()
	if is_fan_cut and food.fan_cut_textures.is_empty():
		# Fan lines placeholder for cut Pinaypay banana.
		for i in range(-1, 2):
			draw_line(Vector2(0, s.y * 0.35), Vector2(i * s.x * 0.28, -s.y * 0.4), Color("f7e3a1"), 3)
	if has_batter and food.battered_textures.is_empty():
		draw_arc(Vector2.ZERO, maxf(s.x, s.y) * 0.46, 0, TAU, 24, Color("f6c270"), 4)
	if has_sugar:
		var missing_before: bool = food.needs_sugar_before and food.sugar_before_textures.is_empty()
		var missing_after: bool = food.needs_sugar_after and food.sugar_after_textures.is_empty()
		if missing_before or missing_after:
			for p in [Vector2(-s.x * 0.2, -4), Vector2(s.x * 0.15, 3), Vector2(0, -8), Vector2(s.x * 0.25, -2)]:
				draw_circle(p, 3.0, Color("fff8e7"))
	if is_wrapped and food.wrapped_textures.is_empty():
		draw_rect(Rect2(-s.x * 0.42, -s.y * 0.36, s.x * 0.84, s.y * 0.72), Color(0.95, 0.88, 0.72, 0.45))
	if is_skewered and food.skewered_texture == null:
		# Bamboo skewer through the pieces.
		draw_line(Vector2(-s.x * 0.65, 0), Vector2(s.x * 0.65, 0), Color("c8a165"), 6)
	if is_cut_piece and food.cut_pieces_after_cook > 1 and food.cooked_cut_textures.is_empty():
		# Visual cut lines across the clump of pieces.
		for i in range(1, food.cut_pieces_after_cook):
			var x: float = lerpf(-s.x * 0.35, s.x * 0.35, float(i) / float(food.cut_pieces_after_cook))
			draw_line(Vector2(x, -s.y * 0.45), Vector2(x, s.y * 0.45), Color(0.15, 0.08, 0.03, 0.85), 3)
