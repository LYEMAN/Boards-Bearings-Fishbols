class_name CookingHUD
extends CanvasLayer
## Screen-space UI for the cooking station: ingredient bins, order tickets, stove knob, money.
## Built in code so it adapts to the FoodCatalog and to live orders.

@export var kitchen: KitchenInput
@export var stove: Stove
@export var plastic_cup: ServingContainer
@export var paper_bag: ServingContainer
@export var skewer_stand: ServingContainer

var _money_label: Label
var _toast: Label
var _tickets_box: VBoxContainer
var _ticket_bars: Dictionary = {}  # Order -> ProgressBar
var _stove_knob: StoveKnob
var _tool_buttons: Array[Button] = []
var _temp_bar: ProgressBar
var _temp_label: Label
var _toast_tween: Tween


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_build_top_bar(root)
	_build_tickets(root)
	_build_stove(root)

	OrderManager.money_changed.connect(_on_money_changed)
	OrderManager.order_accepted.connect(_on_order_accepted)
	OrderManager.order_ready.connect(_on_order_ready)
	OrderManager.order_delivered.connect(_on_order_delivered)
	OrderManager.order_failed.connect(_on_order_failed)
	if plastic_cup:
		plastic_cup.contents_changed.connect(_rebuild_tickets)
	if paper_bag:
		paper_bag.contents_changed.connect(_rebuild_tickets)
	if skewer_stand:
		skewer_stand.contents_changed.connect(_rebuild_tickets)
	if stove:
		stove.knob_changed.connect(_on_stove_knob_changed)
	if kitchen:
		kitchen.tool_changed.connect(_on_tool_changed)
		kitchen.action_feedback.connect(_on_action_feedback)
	_rebuild_tickets()
	_announce_new_foods.call_deferred()


## "New on the menu!" message on the day a food unlocks.
func _announce_new_foods() -> void:
	var day: int = FoodCatalog.current_day()
	var names: PackedStringArray = []
	for food in FoodCatalog.newly_unlocked(day):
		names.append(food.display_name)
	if day > 1 and not names.is_empty():
		show_toast("Day %d - New on the menu: %s!" % [day, ", ".join(names)], Color("ffd166"))


func _process(_delta: float) -> void:
	for order in _ticket_bars:
		var bar: ProgressBar = _ticket_bars[order]
		var ratio: float = order.time_ratio()
		bar.value = ratio
		bar.modulate = Color.RED.lerp(Color.GREEN, ratio)
	if stove:
		_temp_bar.value = stove.get_temperature_ratio()
		_temp_bar.modulate = Color(0.4, 0.6, 1.0).lerp(Color(1.0, 0.3, 0.1), stove.get_temperature_ratio())
		_temp_label.text = "Oil: %s" % stove.get_temperature_label()


# ---------------------------------------------------------------- building

func _panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.06, 0.85)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel


func _label(text: String, size: int = 16, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_top_bar(root: Control) -> void:
	var panel := _panel(root)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_top = 6
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 24)
	panel.add_child(hbox)
	_money_label = _label("P %d" % OrderManager.money, 22, Color("ffd166"))
	hbox.add_child(_money_label)
	hbox.add_child(_label("1-3: Tools    LMB drag: move / prep / pack    RMB: flip", 14, Color(1, 1, 1, 0.7)))

	_toast = _label("", 20)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 52
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	root.add_child(_toast)


func _build_tickets(root: Control) -> void:
	var panel := _panel(root)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_top = 6
	panel.offset_right = -6
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.custom_minimum_size = Vector2(240, 0)
	var vbox := VBoxContainer.new()
	panel.add_child(vbox)
	vbox.add_child(_label("Orders", 16, Color("ffd166")))
	_tickets_box = VBoxContainer.new()
	_tickets_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_tickets_box)


func _build_stove(root: Control) -> void:
	var panel := _panel(root)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_bottom = -6
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)
	hbox.add_child(_label("Stove:", 16, Color("ffd166")))
	_stove_knob = StoveKnob.new()
	_stove_knob.value = stove.knob_value if stove else 0.6
	_stove_knob.value_changed.connect(func(v: float): if stove: stove.set_knob(v))
	hbox.add_child(_stove_knob)
	_temp_label = _label("Oil: -", 14)
	_temp_label.custom_minimum_size = Vector2(110, 0)
	hbox.add_child(_temp_label)
	_temp_bar = ProgressBar.new()
	_temp_bar.max_value = 1.0
	_temp_bar.show_percentage = false
	_temp_bar.custom_minimum_size = Vector2(120, 18)
	_temp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(_temp_bar)

	hbox.add_child(_label("   Tools:", 16, Color("ffd166")))
	var tool_group := ButtonGroup.new()
	for i in KitchenInput.TOOL_NAMES.size():
		var tb := Button.new()
		tb.text = "%d:%s" % [i + 1, KitchenInput.TOOL_NAMES[i]]
		tb.toggle_mode = true
		tb.button_group = tool_group
		tb.focus_mode = Control.FOCUS_NONE
		tb.button_pressed = kitchen != null and kitchen.active_tool == i
		tb.pressed.connect(func(): if kitchen: kitchen.set_tool(i as KitchenInput.Tool))
		hbox.add_child(tb)
		_tool_buttons.append(tb)


# ---------------------------------------------------------------- tickets

func _rebuild_tickets() -> void:
	if not is_inside_tree() or _tickets_box == null:
		return
	for child in _tickets_box.get_children():
		child.queue_free()
	_ticket_bars.clear()

	var shown: Array[Order] = OrderManager.get_orders(Order.State.ACCEPTED)
	shown.append_array(OrderManager.get_orders(Order.State.READY))
	if shown.is_empty():
		_tickets_box.add_child(_label("No orders yet.\nAccept one from a customer!", 13, Color(1, 1, 1, 0.6)))
		return
	for order in shown:
		_tickets_box.add_child(_make_ticket(order))


func _containers() -> Array:
	var list: Array = []
	if plastic_cup:
		list.append(plastic_cup)
	if paper_bag:
		list.append(paper_bag)
	if skewer_stand:
		list.append(skewer_stand)
	return list


func _make_ticket(order: Order) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("fff3d6") if order.state == Order.State.ACCEPTED else Color("d6ffd9")
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	style.border_color = order.customer_color
	style.border_width_left = 6
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	panel.add_child(vbox)
	vbox.add_child(_label("#%d  %s" % [order.id, order.customer_name], 14, Color.BLACK))

	var containers := _containers()
	if order.state == Order.State.ACCEPTED:
		for id in order.items:
			var food := FoodCatalog.get_food(id)
			var have: int = 0
			var where := "packed"
			if food.serve_in == FoodData.ServeContainer.PLASTIC_CUP and plastic_cup:
				have = plastic_cup.count(id)
				where = "in cup"
			elif food.serve_in == FoodData.ServeContainer.PAPER_BAG and paper_bag:
				have = paper_bag.count(id)
				where = "in bag"
			elif skewer_stand:
				have = skewer_stand.count(id)
				where = "on stick"
			var need: int = order.items[id]
			var color := Color("1b7a2a") if have >= need else Color("8a1c1c")
			vbox.add_child(_label("  %s  %d / %d %s" % [food.display_name, mini(have, need), need, where], 13, color))
	else:
		vbox.add_child(_label("  Bagged: %s" % order.describe(), 13, Color.BLACK))
		vbox.add_child(_label("  Ready for delivery!", 13, Color("1b7a2a")))

	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(bar)
	_ticket_bars[order] = bar

	if order.state == Order.State.ACCEPTED:
		var bag := Button.new()
		bag.text = "Bag it"
		bag.focus_mode = Control.FOCUS_NONE
		bag.disabled = not OrderManager.can_bag(order, containers)
		bag.pressed.connect(func(): OrderManager.bag(order, containers))
		vbox.add_child(bag)
	return panel


# ---------------------------------------------------------------- feedback

func _on_money_changed(total: int) -> void:
	_money_label.text = "P %d" % total


func _on_order_accepted(_order: Order) -> void:
	_rebuild_tickets()


func _on_stove_knob_changed(new_value: float) -> void:
	if _stove_knob:
		_stove_knob.value = new_value


func _on_tool_changed(new_tool: KitchenInput.Tool) -> void:
	if new_tool >= 0 and new_tool < _tool_buttons.size():
		_tool_buttons[new_tool].set_pressed_no_signal(true)


func _on_action_feedback(message: String, ok: bool) -> void:
	if not message.is_empty():
		show_toast(message, Color("b8f5b0") if ok else Color("ffd166"))


func _on_order_ready(order: Order) -> void:
	show_toast("Order #%d bagged! Deliver it to %s at the skatepark." % [order.id, order.customer_name])
	_rebuild_tickets()


func _on_order_delivered(order: Order) -> void:
	var stars := "★".repeat(order.rating) + "☆".repeat(5 - order.rating)
	var tricks := "  (tricks +P%d)" % order.trick_bonus if order.trick_bonus > 0 else ""
	show_toast("%s %s  \"%s\"  +P%d%s" % [order.customer_name, stars, order.feedback, order.payment, tricks], Color("b8f5b0"))
	_rebuild_tickets()


func _on_order_failed(order: Order, reason: String) -> void:
	if order.state == Order.State.FAILED:
		show_toast("%s left: \"%s\"" % [order.customer_name, reason], Color("ffb3b3"))
	_rebuild_tickets()


func show_toast(text: String, color: Color = Color.WHITE) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(4.0)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)
