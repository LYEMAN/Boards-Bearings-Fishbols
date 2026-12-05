extends Node
## Autoload "OrderManager": the single source of truth for orders and money.
##
## Flow:  create_random_order() -> PENDING  (customer waits at the stall)
##        accept(order)         -> ACCEPTED (cook it!)
##        bag(order, tray)      -> READY    (bagged, waiting to be delivered by skateboard)
##        deliver(order)        -> DELIVERED (paid)   ... or FAILED if a timer runs out.
##
## SKATEBOARDING: SkatingArea (Scripts/skating.gd) spawns a DeliveryNPC in the skatepark on
## `order_accepted`. When the skater reaches that NPC with a READY bag it calls
## OrderManager.deliver(order, trick_bonus), where trick_bonus = pesos earned from trick combos.

signal order_created(order: Order)
signal order_accepted(order: Order)
signal order_ready(order: Order)
signal order_delivered(order: Order)
signal order_failed(order: Order, reason: String)
signal money_changed(total: int)

## Seconds a customer waits at the stall before giving up (random in range).
var wait_patience := Vector2(28.0, 40.0)
## Delivery time = base + per piece.
var delivery_time_base: float = 60.0
var delivery_time_per_piece: float = 4.0
var max_foods_per_order: int = 3
## Day (1..9) -> Vector2i(min_difficulty, max_difficulty) for generated orders.
const DAY_DIFFICULTY_RANGES := {
	1: Vector2i(3, 5),
	2: Vector2i(4, 5),
	3: Vector2i(5, 7),
	4: Vector2i(5, 8),
	5: Vector2i(5, 10),
	6: Vector2i(5, 12),
	7: Vector2i(6, 12),
	8: Vector2i(6, 14),
	9: Vector2i(7, 15),
}
## Pause all order timers (e.g. during a cutscene).
var paused: bool = false

var orders: Array[Order] = []
var money: int = 0
var _next_id: int = 1


func get_day_difficulty_range(day: int = -1) -> Vector2i:
	if day < 0:
		day = FoodCatalog.current_day()
	if PlayerData.endless_mode:
		var endless_day: int = maxi(day, 9)
		var elapsed: int = endless_day - 9
		return Vector2i(7 + int(elapsed / 3), 15 + int(elapsed / 2))
	var clamped: int = clampi(day, 1, 9)
	return DAY_DIFFICULTY_RANGES.get(clamped, Vector2i(3, 5))


func create_random_order(customer_name: String, customer_color: Color) -> Order:
	var order := Order.new()
	order.id = _next_id
	_next_id += 1
	order.customer_name = customer_name
	order.customer_color = customer_color

	# 1 food = 45%, 2 foods = 35%, 3 foods = 20%.
	var target_kinds: int = 1
	var roll: float = randf()
	if roll >= 0.80:
		target_kinds = 3
	elif roll >= 0.45:
		target_kinds = 2
	target_kinds = mini(target_kinds, max_foods_per_order)

	var unlocked: Array[FoodData] = FoodCatalog.unlocked()
	var diff_range: Vector2i = get_day_difficulty_range()
	order.items = _pick_order_items(unlocked, target_kinds, diff_range.x, diff_range.y)

	order.wait_time_total = randf_range(wait_patience.x, wait_patience.y)
	order.wait_time_left = order.wait_time_total
	order.delivery_time_total = delivery_time_base + delivery_time_per_piece * order.total_pieces()
	order.delivery_time_left = order.delivery_time_total

	orders.append(order)
	order_created.emit(order)
	return order


## Creates an already-bagged (READY) order with specific items (e.g. for the skating tutorial).
func create_ready_order(customer_name: String, customer_color: Color, items_dict: Dictionary, delivery_seconds: float = 120.0) -> Order:
	var order := Order.new()
	order.id = _next_id
	_next_id += 1
	order.customer_name = customer_name
	order.customer_color = customer_color
	order.items = items_dict.duplicate()
	order.wait_time_total = 30.0
	order.wait_time_left = 30.0
	order.delivery_time_total = delivery_seconds
	order.delivery_time_left = delivery_seconds
	order.quality = 1.0
	order.state = Order.State.READY
	orders.append(order)
	order_created.emit(order)
	order_accepted.emit(order)
	order_ready.emit(order)
	return order


## Picks `target_kinds` unique foods AND quantities so sum(qty * difficulty_value) is in [min_diff, max_diff].
## Falls back to other kind counts (1..max_foods_per_order) if `target_kinds` has no valid combo.
func _pick_order_items(pool: Array[FoodData], target_kinds: int, min_diff: int, max_diff: int) -> Dictionary:
	if pool.is_empty():
		return {}
	var combos: Array = _find_valid_combos(pool, target_kinds, min_diff, max_diff)
	if combos.is_empty():
		for k in range(1, mini(max_foods_per_order, pool.size()) + 1):
			if k == target_kinds:
				continue
			combos.append_array(_find_valid_combos(pool, k, min_diff, max_diff))
	if not combos.is_empty():
		var chosen: Array[FoodData] = _pick_weighted_combo(combos)
		return _assign_quantities(chosen, min_diff, max_diff)

	# Last-resort fallback if no combo overlaps [min_diff, max_diff].
	var best: FoodData = pool[0]
	for f in pool:
		if f.difficulty_value <= max_diff and f.difficulty_value > best.difficulty_value:
			best = f
	return { best.id: best.order_min }


func _find_valid_combos(pool: Array[FoodData], kinds: int, min_diff: int, max_diff: int) -> Array:
	var results: Array = []
	if kinds <= 0 or kinds > pool.size():
		return results
	var current: Array[FoodData] = []
	_collect_combos(pool, 0, kinds, 0, 0, min_diff, max_diff, current, results)
	return results


func _collect_combos(pool: Array[FoodData], start: int, remaining: int, min_sum: int, max_sum: int, min_diff: int, max_diff: int, current: Array[FoodData], results: Array) -> void:
	if min_sum > max_diff:
		return
	if remaining == 0:
		if max_sum >= min_diff:
			results.append(current.duplicate())
		return
	for i in range(start, pool.size() - remaining + 1):
		var f: FoodData = pool[i]
		var f_min: int = f.order_min * f.difficulty_value
		var f_max: int = f.order_max * f.difficulty_value
		current.append(f)
		_collect_combos(pool, i + 1, remaining - 1, min_sum + f_min, max_sum + f_max, min_diff, max_diff, current, results)
		current.pop_back()


## Assigns a random valid quantity to each food in `chosen` so total difficulty stays in [min_diff, max_diff].
func _assign_quantities(chosen: Array[FoodData], min_diff: int, max_diff: int) -> Dictionary:
	var result: Dictionary = {}
	var n: int = chosen.size()
	var suffix_min := PackedInt32Array()
	var suffix_max := PackedInt32Array()
	suffix_min.resize(n + 1)
	suffix_max.resize(n + 1)
	suffix_min[n] = 0
	suffix_max[n] = 0
	for i in range(n - 1, -1, -1):
		suffix_min[i] = suffix_min[i + 1] + chosen[i].order_min * chosen[i].difficulty_value
		suffix_max[i] = suffix_max[i + 1] + chosen[i].order_max * chosen[i].difficulty_value

	var cur: int = 0
	for i in n:
		var f: FoodData = chosen[i]
		var valid_qs: Array[int] = []
		for q in f.allowed_quantities():
			var d: int = cur + q * f.difficulty_value
			if d + suffix_min[i + 1] <= max_diff and d + suffix_max[i + 1] >= min_diff:
				valid_qs.append(q)
		var picked_q: int = valid_qs.pick_random() if not valid_qs.is_empty() else f.order_min
		result[f.id] = picked_q
		cur += picked_q * f.difficulty_value
	return result


func _pick_weighted_combo(combos: Array) -> Array[FoodData]:
	var total: float = 0.0
	var weights: Array[float] = []
	for combo in combos:
		var w: float = 1.0
		for f in combo:
			w *= maxf((f as FoodData).order_weight, 0.05)
		weights.append(w)
		total += w
	var r: float = randf() * total
	for i in combos.size():
		r -= weights[i]
		if r <= 0.0:
			var picked: Array[FoodData] = []
			for f in combos[i]:
				picked.append(f)
			return picked
	var last: Array[FoodData] = []
	for f in combos.back():
		last.append(f)
	return last


func accept(order: Order) -> void:
	if order.state != Order.State.PENDING:
		return
	order.state = Order.State.ACCEPTED
	order_accepted.emit(order)


## Finds the right ServingContainer for `food`, if one was provided.
func _container_for(food: FoodData, containers: Array) -> ServingContainer:
	if food == null:
		return null
	for c in containers:
		if c is ServingContainer and c.accepts_food(food):
			return c
	return null


## True if the serving containers hold enough of every food in the order.
func can_bag(order: Order, containers: Array = []) -> bool:
	if order.state != Order.State.ACCEPTED:
		return false
	for id in order.items:
		var food := FoodCatalog.get_food(id)
		var sc := _container_for(food, containers)
		var have: int = sc.count(id) if sc else 0
		if have < order.items[id]:
			return false
	return true


## Takes the food from the serving containers, grades it and marks the order READY for delivery.
func bag(order: Order, containers: Array = []) -> bool:
	if not can_bag(order, containers):
		return false
	var total_quality: float = 0.0
	var pieces: int = 0
	order.burnt_count = 0
	order.raw_count = 0
	for id in order.items:
		var food := FoodCatalog.get_food(id)
		var sc := _container_for(food, containers)
		if sc:
			for entry in sc.take_entries(id, order.items[id]):
				total_quality += float(entry["quality"])
				pieces += 1
				if entry["burnt"]:
					order.burnt_count += 1
				elif entry["raw"]:
					order.raw_count += 1
	order.quality = total_quality / maxf(pieces, 1)
	order.state = Order.State.READY
	order_ready.emit(order)
	return true


## Call this when the bag reaches the customer. `bonus` = extra pesos (e.g. from skate tricks).
func deliver(order: Order, bonus: int = 0) -> void:
	if order.state != Order.State.READY:
		return
	var time_left: float = clampf(order.delivery_time_left / order.delivery_time_total, 0.0, 1.0)
	# Bad food pays less, fast delivery earns a tip, tricks on the way earn a bonus.
	order.trick_bonus = maxi(bonus, 0)
	order.payment = roundi(order.base_price() * (0.4 + 0.6 * order.quality) * (1.0 + 0.25 * time_left)) + order.trick_bonus
	order.rating = clampi(roundi((order.quality * 0.8 + time_left * 0.2) * 5.0), 1, 5)
	order.feedback = _feedback_for(order, time_left)
	order.state = Order.State.DELIVERED
	orders.erase(order)
	add_money(order.payment)
	order_delivered.emit(order)


func fail(order: Order, reason: String) -> void:
	if not order.is_active():
		return
	order.state = Order.State.FAILED
	order.rating = 1
	order.feedback = reason
	orders.erase(order)
	order_failed.emit(order, reason)


func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)


func set_money(amount: int) -> void:
	money = maxi(0, amount)
	money_changed.emit(money)


func clear_orders() -> void:
	orders.clear()


func get_orders(state: Order.State) -> Array[Order]:
	var result: Array[Order] = []
	for o in orders:
		if o.state == state:
			result.append(o)
	return result


func _process(delta: float) -> void:
	if paused:
		return
	# Iterate over a copy: failing an order removes it from the list.
	for order in orders.duplicate():
		match order.state:
			Order.State.PENDING:
				order.wait_time_left -= delta
				if order.wait_time_left <= 0.0:
					fail(order, "Dugay kaayo! (Too slow!)")
			Order.State.ACCEPTED, Order.State.READY:
				order.delivery_time_left -= delta
				if order.delivery_time_left <= 0.0:
					fail(order, "Asa na akong order? (Where's my order?)")


func _pick_weighted(pool: Array[FoodData]) -> FoodData:
	var total: float = 0.0
	for f in pool:
		total += f.order_weight
	var r: float = randf() * total
	for f in pool:
		r -= f.order_weight
		if r <= 0.0:
			return f
	return pool.back()


func _feedback_for(order: Order, time_left: float) -> String:
	if order.burnt_count > 0 and order.quality < 0.6:
		return "Nasunog man ni, boss! (This is burnt!)"
	if order.raw_count > 0 and order.quality < 0.6:
		return "Hilaw pa man! (It's still raw!)"
	if order.trick_bonus >= 20:
		return "Astig kaayo ka mag-skate! (Sick tricks, boss!)"
	if order.quality >= 0.85 and time_left > 0.3:
		return "Lami kaayo! Salamat, boss! (Delicious! Thanks!)"
	if time_left < 0.15:
		return "Dugay pero okay ra. (Slow, but okay.)"
	return "Okay ra. (It's alright.)"
