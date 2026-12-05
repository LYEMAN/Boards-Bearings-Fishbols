class_name Customer
extends Node2D
## A customer who walks up to the stall, shows their order in a speech bubble and waits.
## Click "Accept" to take the order; they then head off to the skatepark to wait for delivery.
## Placeholder art is drawn in _draw(); swap it for a Sprite2D/AnimatedSprite2D later.
## Origin = the customer's feet.

signal left_stall(customer: Customer)

enum Mode { ENTERING, WAITING, LEAVING }

@export var walk_speed: float = 420.0
@export var body_height: float = 720.0
@export var font_size: int = 60

const FALLBACK_TEXTURE: Texture2D = preload("res://Assets/customers/female_customer1.png")

var order: Order
var mode: Mode = Mode.ENTERING
var spot: Vector2
var exit_x: float = 0.0
var skin_color: Color

var _walk_time: float = 0.0
var _bubble: PanelContainer
var _nametag: PanelContainer
var _patience_bar: ProgressBar
var _accept_button: Button
var _speech: Label


func setup(new_order: Order, start_pos: Vector2, stall_spot: Vector2) -> void:
	order = new_order
	position = start_pos
	spot = stall_spot
	skin_color = [Color("f1c27d"), Color("e0ac69"), Color("c68642"), Color("8d5524")].pick_random()


func _ready() -> void:
	z_index = -4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if order == null:
		return
	_build_nametag()
	_build_bubble()
	_build_speech()
	_bubble.visible = false
	OrderManager.order_failed.connect(_on_order_failed)


func _process(delta: float) -> void:
	if order == null:
		return
	match mode:
		Mode.ENTERING:
			if _walk_to(spot.x, delta):
				mode = Mode.WAITING
				_bubble.visible = true
		Mode.WAITING:
			var ratio: float = order.time_ratio()
			_patience_bar.value = ratio
			_patience_bar.modulate = Color.RED.lerp(Color.GREEN, ratio)
		Mode.LEAVING:
			if _walk_to(exit_x, delta):
				left_stall.emit(self)
				queue_free()
	queue_redraw()


## Moves toward x; returns true on arrival.
func _walk_to(x: float, delta: float) -> bool:
	_walk_time += delta
	position.x = move_toward(position.x, x, walk_speed * delta)
	return is_equal_approx(position.x, x)


func leave(toward_x: float) -> void:
	mode = Mode.LEAVING
	exit_x = toward_x
	_bubble.visible = false
	if _nametag:
		_nametag.visible = false


func say(text: String, seconds: float = 2.5) -> void:
	_speech.text = text
	_speech.visible = true
	_speech.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(seconds)
	tw.tween_property(_speech, "modulate:a", 0.0, 0.4)


func _on_accept_pressed() -> void:
	if order.state != Order.State.PENDING:
		return
	OrderManager.accept(order)
	say("Salamat! Adto ra ko sa bowl. (I'll wait at the bowl!)")
	leave(-1400.0)  # heads off toward the skatepark


func _on_order_failed(failed: Order, reason: String) -> void:
	if failed == order and mode != Mode.LEAVING:
		say(reason)
		leave(2600.0)


# ---------------------------------------------------------------- UI

func _build_nametag() -> void:
	_nametag = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.14, 0.9)
	style.set_corner_radius_all(0)
	style.set_content_margin_all(4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 4
	style.content_margin_bottom = 0
	style.border_color = order.customer_color if order else Color.WHITE
	style.set_border_width_all(3)
	_nametag.add_theme_stylebox_override("panel", style)
	_nametag.z_index = 10
	_nametag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nametag)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_bottom", -12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nametag.add_child(margin)

	var name_label := _make_label(order.customer_name, Color.WHITE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	margin.add_child(name_label)

	_nametag.reset_size()
	_position_nametag()
	_nametag.resized.connect(_position_nametag)


func _position_nametag() -> void:
	if _nametag == null:
		return
	_nametag.position = Vector2(-_nametag.size.x * 0.5, -body_height * 0.50 - _nametag.size.y * 0.5 - 5.0)


func _position_bubble() -> void:
	if _bubble == null:
		return
	_bubble.position = Vector2(-_bubble.size.x * 0.5, -body_height - 20 - _bubble.size.y)


func _build_bubble() -> void:
	_bubble = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.95)
	style.set_corner_radius_all(0)
	style.set_content_margin_all(16)
	style.border_color = Color(0.15, 0.15, 0.15)
	style.set_border_width_all(4)
	_bubble.add_theme_stylebox_override("panel", style)
	_bubble.z_index = 10  # above the wok and food, even though the body stands behind the counter
	add_child(_bubble)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_bubble.add_child(vbox)

	vbox.add_child(_make_label("Boss, pa-order ko!", Color.BLACK))

	for id in order.items:
		var food := FoodCatalog.get_food(id)
		var row := HBoxContainer.new()
		var icon := TextureRect.new()
		icon.texture = food.get_icon_texture()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(48, 48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = Color.WHITE if food.has_dedicated_cooked_icon() else food.golden_color.lightened(0.2)
		row.add_child(icon)
		row.add_child(_make_label("%d x %s" % [order.items[id], food.display_name], Color.BLACK))
		vbox.add_child(row)

	_patience_bar = ProgressBar.new()
	_patience_bar.max_value = 1.0
	_patience_bar.show_percentage = false
	_patience_bar.custom_minimum_size = Vector2(0, 16)
	vbox.add_child(_patience_bar)

	_accept_button = Button.new()
	_accept_button.text = "Accept  (P%d)" % order.base_price()
	_accept_button.add_theme_font_size_override("font_size", font_size)
	_accept_button.pressed.connect(_on_accept_pressed)
	vbox.add_child(_accept_button)

	# Sit above the nametag, centred.
	_bubble.reset_size()
	_position_bubble()
	_bubble.resized.connect(_position_bubble)


func _build_speech() -> void:
	_speech = _make_label("", Color.WHITE)
	_speech.add_theme_color_override("font_outline_color", Color.BLACK)
	_speech.add_theme_constant_override("outline_size", 10)
	_speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speech.custom_minimum_size = Vector2(600, 0)
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech.position = Vector2(-300, -body_height - 110)
	_speech.visible = false
	_speech.z_index = 10
	add_child(_speech)


func _make_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# ---------------------------------------------------------------- customer sprite

func _draw() -> void:
	var bob: float = 0.0
	if mode != Mode.WAITING:
		bob = absf(sin(_walk_time * 10.0)) * -10.0
	var tex: Texture2D = order.customer_texture if (order and order.customer_texture) else FALLBACK_TEXTURE
	if tex:
		var tex_size: Vector2 = tex.get_size()
		var scale_f: float = body_height / maxf(1.0, tex_size.y)
		var draw_size: Vector2 = tex_size * scale_f
		draw_texture_rect(tex, Rect2(-draw_size.x * 0.5, -draw_size.y + bob, draw_size.x, draw_size.y), false)
