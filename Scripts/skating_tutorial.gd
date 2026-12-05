class_name SkatingTutorial
extends Node2D
## Interactive skating tutorial scene:
##   1. Intro dialogue -> Pushing Tutorial (press A and D to ride around)
##   2. Dialogue -> Trick Tutorial (animated Kickflip graphic + land a Kickflip)
##   3. Dialogue -> Combo Tutorial (chain 3+ unique tricks to reach at least E Tier)
##   4. Dialogue -> Delivery Tutorial (bagged fishballs + nearby NPC delivery)

enum Stage {
	NONE,
	DIALOGUE,
	PUSH_TUTORIAL,
	TRICK_TUTORIAL,
	COMBO_TUTORIAL,
	DELIVERY_TUTORIAL,
	COMPLETE,
}

const DIALOGUE_PATH := "res://Resources/dialogue/skating_tutorial.dialogue"
const BALLOON_PATH := "res://Resources/dialogue/balloon.tscn"
const NEXT_SCENE_PATH := "res://Scenes/cooking_tutorial.tscn"
const COMBO_FONT: Font = preload("res://Fonts/Bangers-Regular.ttf")
const SFX_DELIVERY_SUCCESS: AudioStream = preload("res://Sounds/Combo/delivery_success.mp3")

@export var player_path: NodePath = ^"Node2D/CharacterBody2D"
@export var ground_y: float = 93.0
@export var delivery_reach := Vector2(55.0, 175.0)
@export var pesos_per_point: float = 0.035
@export var pixels_per_meter: float = 50.0
## Distance (px) the player must push left and right during the Pushing Tutorial.
@export var required_push_distance: float = 110.0

var player: Skater
var tip_pool: float = 0.0
var stage: Stage = Stage.NONE

var _hud: SkatingHUD
var _delivery_sfx: AudioStreamPlayer
var _dialogue_res: Resource
var _cursor_freed: bool = false
var _in_dialogue: bool = false
var _step_transitioning: bool = false

# Push tutorial tracking
var _left_dist: float = 0.0
var _right_dist: float = 0.0

# Delivery tutorial tracking
var _tutorial_order: Order
var _tutorial_npc: DeliveryNPC
var _last_banked_tier: String = ""

# Tutorial UI elements (inside _hud)
var _objective_panel: PanelContainer
var _objective_title: Label
var _objective_body: Label
var _kickflip_guide: _KickflipGuideCard
var _complete_panel: PanelContainer


func _ready() -> void:
	SceneTransition.start_tutorial_music()
	OrderManager.clear_orders()
	player = get_node_or_null(player_path) as Skater
	if player and player.camera:
		player.camera.make_current()

	# Spawn Emi standing in the background near the start spot.
	var emi_prop := _EmiStandee.new()
	emi_prop.position = Vector2(-95.0, ground_y)
	add_child(emi_prop)
	move_child(emi_prop, 0)

	_hud = SkatingHUD.new()
	add_child(_hud)
	_hud.set_bottom_hint("Alt: Free Cursor")
	_build_tutorial_ui()

	_delivery_sfx = AudioStreamPlayer.new()
	_delivery_sfx.stream = SFX_DELIVERY_SUCCESS
	add_child(_delivery_sfx)

	if player:
		player.trick_landed.connect(_on_trick_landed)
		player.combo_changed.connect(_on_combo_changed)
		player.combo_banked.connect(_on_combo_banked)
		player.combo_lost.connect(_on_combo_lost)
		player.gesture_matched.connect(_on_gesture_matched)

	OrderManager.order_delivered.connect(_on_order_delivered)

	_dialogue_res = _load_dialogue_resource()
	_start_tutorial_sequence.call_deferred()


func _exit_tree() -> void:
	OrderManager.paused = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if _in_dialogue or stage == Stage.COMPLETE:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ALT:
		_cursor_freed = not _cursor_freed
		if player:
			player.stick_input_enabled = not _cursor_freed
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _cursor_freed else Input.MOUSE_MODE_CAPTURED
		if _cursor_freed and _hud:
			_hud.show_toast("Cursor freed - click skatepark or press Alt to lock back to Trick Stick", Color("ffd166"))
		get_viewport().set_input_as_handled()
	elif _cursor_freed and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_cursor_freed = false
		if player:
			player.stick_input_enabled = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if player and _hud and _hud.stick_ui:
		_hud.stick_ui.update_stick(player.gesture.stick_pos, delta)


func _physics_process(delta: float) -> void:
	if _in_dialogue or player == null:
		return

	match stage:
		Stage.PUSH_TUTORIAL:
			_update_push_tutorial(delta)
		Stage.DELIVERY_TUTORIAL:
			_update_delivery_tutorial()

	_update_deliveries_hud()


# ---------------------------------------------------------------- tutorial sequence

func _start_tutorial_sequence() -> void:
	await _run_dialogue("intro")
	_begin_push_tutorial()


func _begin_push_tutorial() -> void:
	stage = Stage.PUSH_TUTORIAL
	_step_transitioning = false
	_left_dist = 0.0
	_right_dist = 0.0
	_objective_panel.visible = true
	_objective_title.text = "MOVING AROUND"
	_refresh_push_objective_text()


func _update_push_tutorial(delta: float) -> void:
	if _step_transitioning:
		return
	if Input.is_action_pressed("move_left") and player.velocity.x < -15.0:
		_left_dist = minf(_left_dist + absf(player.velocity.x) * delta, required_push_distance)
	if Input.is_action_pressed("move_right") and player.velocity.x > 15.0:
		_right_dist = minf(_right_dist + absf(player.velocity.x) * delta, required_push_distance)

	_refresh_push_objective_text()

	if _left_dist >= required_push_distance and _right_dist >= required_push_distance:
		_step_transitioning = true
		_objective_body.text = "[✓] Push Left (A)     [✓] Push Right (D)"
		_objective_body.add_theme_color_override("font_color", Color("8cff8c"))
		await get_tree().create_timer(0.55).timeout
		await _run_dialogue("after_push")
		_begin_trick_tutorial()


func _refresh_push_objective_text() -> void:
	var l_done: bool = _left_dist >= required_push_distance
	var r_done: bool = _right_dist >= required_push_distance
	var l_mark := "✓" if l_done else "○"
	var r_mark := "✓" if r_done else "○"
	_objective_body.add_theme_color_override("font_color", Color.WHITE)
	_objective_body.text = "[%s] Hold A to push Left     [%s] Hold D to push Right" % [l_mark, r_mark]


func _begin_trick_tutorial() -> void:
	stage = Stage.TRICK_TUTORIAL
	_step_transitioning = false
	_objective_panel.visible = true
	_objective_title.text = "TRY A KICKFLIP"
	_objective_body.add_theme_color_override("font_color", Color.WHITE)
	_objective_body.text = "Press SPACE to Ollie, then follow the Kickflip motion: pull DOWN -> flick TOP-RIGHT!"
	_kickflip_guide.visible = true


func _on_trick_landed(trick_name: String, _points: int) -> void:
	if stage != Stage.TRICK_TUTORIAL or _step_transitioning or _in_dialogue:
		return
	if trick_name == "Kickflip":
		_step_transitioning = true
		_objective_body.text = "[✓] Kickflip landed!"
		_objective_body.add_theme_color_override("font_color", Color("8cff8c"))
		_kickflip_guide.flash_success()
		await get_tree().create_timer(0.75).timeout
		_kickflip_guide.visible = false
		await _run_dialogue("after_trick")
		_begin_combo_tutorial()
	elif trick_name != "Ollie":
		_objective_body.text = "Nice %s! For a Kickflip: pull straight DOWN, then flick TOP-RIGHT." % trick_name


func _begin_combo_tutorial() -> void:
	if player and player.combo_active:
		player.bank_combo()
	_hud.clear_combo()
	stage = Stage.COMBO_TUTORIAL
	_step_transitioning = false
	_objective_panel.visible = true
	_objective_title.text = "CREATE A COMBO (REACH E TIER)"
	_objective_body.add_theme_color_override("font_color", Color.WHITE)
	_objective_body.text = "Chain 3 DIFFERENT tricks in one line (0 / 3 unique tricks)\nTry mixing: Ollie, Kickflip, Heelflip, Pop-shuvits, or Rail Grinds!"


func _check_combo_tutorial_progress(tricks: Array, tier: String) -> void:
	if stage != Stage.COMBO_TUTORIAL or _step_transitioning or _in_dialogue:
		return
	var unique := {}
	for t in tricks:
		unique[t] = true
	if tier != "":
		_step_transitioning = true
		_objective_body.text = "[✓] %s-Tier Combo reached! (%d unique tricks)" % [tier, unique.size()]
		_objective_body.add_theme_color_override("font_color", Color("8cff8c"))
		# Let the exaggerated E-rank starburst + sound shine before Emi reacts!
		await get_tree().create_timer(1.0).timeout
		await _run_dialogue("after_combo")
		_begin_delivery_tutorial()
	else:
		_objective_body.add_theme_color_override("font_color", Color.WHITE)
		_objective_body.text = "Chain 3 DIFFERENT tricks in one line (%d / 3 unique tricks)\nTry mixing: Ollie, Kickflip, Heelflip, Pop-shuvits, or Rail Grinds!" % unique.size()


func _begin_delivery_tutorial() -> void:
	stage = Stage.DELIVERY_TUTORIAL
	_step_transitioning = false
	tip_pool = 0.0

	# Clear any leftover active orders and bag fresh fishballs into the player's inventory!
	for old in OrderManager.orders.duplicate():
		OrderManager.orders.erase(old)
	_tutorial_order = OrderManager.create_ready_order(
		"Luciel", Color("2a9d8f"), { &"fishball": 10 }, 180.0
	)
	_tutorial_order.customer_texture = preload("res://Assets/customers/male_customer1.png")

	# Spawn the customer a short skate away on flat ground inside our compact park.
	var p_local_x: float = to_local(player.global_position).x if player else 0.0
	var npc_x: float = 920.0 if p_local_x < 250.0 else -760.0
	npc_x = clampf(npc_x, -1500.0, 1500.0)

	_tutorial_npc = DeliveryNPC.new()
	_tutorial_npc.setup(_tutorial_order, Vector2(npc_x, ground_y))
	add_child(_tutorial_npc)
	move_child(_tutorial_npc, 0)

	_objective_panel.visible = true
	_objective_title.text = "DELIVER THE FISHBALLS"
	_objective_body.add_theme_color_override("font_color", Color.WHITE)
	_hud.set_pool(0, true)
	_hud.show_toast("10x Fishballs bagged! Skate them to Luciel!", Color("8cff8c"))


func _update_delivery_tutorial() -> void:
	if _tutorial_order == null or _step_transitioning:
		return
	# Keep tutorial delivery timer generous so the learner can never fail out.
	if _tutorial_order.delivery_time_left < 45.0:
		_tutorial_order.delivery_time_left = 120.0

	if is_instance_valid(_tutorial_npc) and _tutorial_npc.mode == DeliveryNPC.Mode.WAITING:
		var dx: float = _tutorial_npc.global_position.x - player.global_position.x
		var dir_arrow := "<- Left" if dx < 0.0 else "Right ->"
		var meters: int = roundi(absf(dx) / pixels_per_meter)
		_objective_body.text = "Bagged: 10x Fishball   |   Skate %s (%dm) to Kuya Ben!\nDo tricks on the way for extra peso tips." % [dir_arrow, meters]

		var d: Vector2 = player.global_position - _tutorial_npc.global_position
		if absf(d.x) <= delivery_reach.x and d.y <= 0.0 and d.y >= -delivery_reach.y:
			_step_transitioning = true
			_last_banked_tier = ""
			player.bank_combo()
			var bonus: int = roundi(tip_pool)
			tip_pool = 0.0
			var prev_money: int = OrderManager.money
			OrderManager.deliver(_tutorial_order, bonus)
			OrderManager.money = prev_money
			PlayerData.money = prev_money


func _on_order_delivered(order: Order) -> void:
	if order != _tutorial_order:
		return
	if _delivery_sfx:
		_delivery_sfx.play()
	if is_instance_valid(_tutorial_npc):
		var exit_x: float = -1950.0 if _tutorial_npc.position.x < 0.0 else 1950.0
		_tutorial_npc.celebrate("Salamat! +P%d" % order.payment, exit_x)

	var tricks := "  (style tips +P%d)" % order.trick_bonus if order.trick_bonus > 0 else ""
	_hud.show_toast("Order delivered! +P%d%s" % [order.payment, tricks], Color("b8f5b0"))
	_hud.set_pool(0, false)

	stage = Stage.COMPLETE
	_objective_panel.visible = false
	await get_tree().create_timer(1.4).timeout
	await _run_dialogue("after_delivery")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(NEXT_SCENE_PATH)


func _show_tutorial_complete(total_paid: int, trick_tip: int) -> void:
	if player:
		player.stick_input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var summary_lbl := _complete_panel.find_child("SummaryLabel", true, false) as Label
	if summary_lbl:
		summary_lbl.text = "You delivered the fishballs and earned P%d (including P%d in trick tips)!\nYou're ready to run the stall and hit the streets." % [total_paid, trick_tip]
	_complete_panel.visible = true


# ---------------------------------------------------------------- DialogueManager bridge

func _load_dialogue_resource() -> Resource:
	if ResourceLoader.exists(DIALOGUE_PATH):
		var res := load(DIALOGUE_PATH)
		if res != null:
			return res
	if FileAccess.file_exists(DIALOGUE_PATH):
		var raw := FileAccess.get_file_as_string(DIALOGUE_PATH)
		return DialogueManager.create_resource_from_text(raw)
	return null


func _run_dialogue(cue: String) -> void:
	if _dialogue_res == null:
		return
	_in_dialogue = true
	OrderManager.paused = true
	_objective_panel.visible = false

	if player:
		player._stop_rail_sfx()
		player._stop_ground_roll_sfx()
		player.velocity = Vector2.ZERO
		player.stick_input_enabled = false
		player.set_physics_process(false)
		if player.sprite:
			player.sprite.play("ride")

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	DialogueManager.show_dialogue_balloon_scene(BALLOON_PATH, _dialogue_res, cue)
	await DialogueManager.dialogue_ended

	# Wait two physics frames so the Space/Click that closed the balloon doesn't trigger an ollie.
	await get_tree().physics_frame
	await get_tree().physics_frame

	_in_dialogue = false
	OrderManager.paused = false
	if player:
		player.set_physics_process(true)
		player.stick_input_enabled = not _cursor_freed
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _cursor_freed else Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------- HUD & combo callbacks

func _carrying() -> bool:
	return not OrderManager.get_orders(Order.State.READY).is_empty()


func _on_gesture_matched(trick_name: String, stroke_points: PackedVector2Array) -> void:
	if _hud and _hud.stick_ui:
		_hud.stick_ui.flash_recognized(trick_name, stroke_points)


func _on_combo_changed(tricks: Array, _points: int, _multiplier: float, tier: String) -> void:
	_hud.show_combo_tier(tier, tricks.size())
	_check_combo_tutorial_progress(tricks, tier)


func _on_combo_banked(points: int, _tricks: Array, tier: String) -> void:
	_last_banked_tier = tier
	if _carrying():
		tip_pool += points * pesos_per_point
	_hud.finish_combo_tier(false)
	_hud.set_pool(roundi(tip_pool), _carrying())


func _on_combo_lost(_points: int, _reason: String) -> void:
	_hud.finish_combo_tier(true)
	if stage == Stage.COMBO_TUTORIAL and not _step_transitioning:
		_objective_body.text = "Combo bailed! Try again: chain 3 DIFFERENT tricks in one line (0 / 3)."


func _update_deliveries_hud() -> void:
	if _hud == null:
		return
	var entries: Array[Dictionary] = []
	if stage == Stage.DELIVERY_TUTORIAL and is_instance_valid(_tutorial_npc) and _tutorial_npc.mode == DeliveryNPC.Mode.WAITING and _tutorial_order and _tutorial_order.state == Order.State.READY:
		var vp := get_viewport()
		var vp_size: Vector2 = vp.get_visible_rect().size
		var screen_pos: Vector2 = vp.get_canvas_transform() * _tutorial_npc.global_position
		if vp_size.x > 0.0:
			if screen_pos.x < 0.0 or screen_pos.x > vp_size.x:
				entries.append({
					"order": _tutorial_order,
					"is_left": screen_pos.x < 0.0,
					"screen_y": screen_pos.y,
				})
		else:
			var dx: float = _tutorial_npc.global_position.x - (player.global_position.x if player else 0.0)
			entries.append({
				"order": _tutorial_order,
				"is_left": dx < 0.0,
				"screen_y": 240.0,
			})
	_hud.update_customer_navigators(entries)


# ---------------------------------------------------------------- Tutorial UI builders

func _build_tutorial_ui() -> void:
	# Objective banner at top-left.
	_objective_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.13, 0.90)
	style.border_color = Color("ffd166")
	style.border_width_left = 5
	style.set_corner_radius_all(0)
	style.set_content_margin_all(12)
	_objective_panel.add_theme_stylebox_override("panel", style)
	_objective_panel.anchor_left = 0.0
	_objective_panel.anchor_right = 0.0
	_objective_panel.anchor_top = 0.0
	_objective_panel.anchor_bottom = 0.0
	_objective_panel.offset_left = 20.0
	_objective_panel.offset_top = 16.0
	_objective_panel.custom_minimum_size = Vector2(440.0, 0.0)
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.visible = false
	_hud.add_child(_objective_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.add_child(vbox)

	_objective_title = Label.new()
	_objective_title.add_theme_font_override("font", COMBO_FONT)
	_objective_title.add_theme_font_size_override("font_size", 26)
	_objective_title.add_theme_color_override("font_color", Color("ffd166"))
	_objective_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_objective_title.add_theme_constant_override("outline_size", 5)
	_objective_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_objective_title)

	_objective_body = Label.new()
	_objective_body.add_theme_font_size_override("font_size", 30)
	_objective_body.add_theme_color_override("font_color", Color.WHITE)
	_objective_body.add_theme_color_override("font_outline_color", Color.BLACK)
	_objective_body.add_theme_constant_override("outline_size", 4)
	_objective_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_objective_body)

	# Animated Kickflip Gesture Guide Card (sits cleanly above the bottom-left Trick Stick!).
	_kickflip_guide = _KickflipGuideCard.new()
	_kickflip_guide.anchor_left = 0.0
	_kickflip_guide.anchor_right = 0.0
	_kickflip_guide.anchor_top = 1.0
	_kickflip_guide.anchor_bottom = 1.0
	var gsize := _kickflip_guide.CARD_SIZE
	_kickflip_guide.offset_left = 20.0
	_kickflip_guide.offset_right = 20.0 + gsize.x
	_kickflip_guide.offset_bottom = -246.0
	_kickflip_guide.offset_top = -246.0 - gsize.y
	_kickflip_guide.visible = false
	_hud.add_child(_kickflip_guide)

	# Tutorial Complete modal card.
	_complete_panel = PanelContainer.new()
	var cstyle := StyleBoxFlat.new()
	cstyle.bg_color = Color(0.08, 0.09, 0.13, 0.94)
	cstyle.border_color = Color("8cff8c")
	cstyle.set_border_width_all(3)
	cstyle.set_corner_radius_all(0)
	cstyle.set_content_margin_all(24)
	_complete_panel.add_theme_stylebox_override("panel", cstyle)
	_complete_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_complete_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_complete_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_complete_panel.custom_minimum_size = Vector2(460.0, 0.0)
	_complete_panel.visible = false
	_hud.add_child(_complete_panel)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 14)
	cvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_complete_panel.add_child(cvbox)

	var ctitle := Label.new()
	ctitle.text = "TUTORIAL COMPLETE!"
	ctitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctitle.add_theme_font_override("font", COMBO_FONT)
	ctitle.add_theme_font_size_override("font_size", 38)
	ctitle.add_theme_color_override("font_color", Color("8cff8c"))
	ctitle.add_theme_color_override("font_outline_color", Color.BLACK)
	ctitle.add_theme_constant_override("outline_size", 6)
	cvbox.add_child(ctitle)

	var csummary := Label.new()
	csummary.name = "SummaryLabel"
	csummary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	csummary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	csummary.add_theme_font_size_override("font_size", 32)
	cvbox.add_child(csummary)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	cvbox.add_child(btn_row)

	var replay_btn := Button.new()
	replay_btn.text = "Replay Tutorial"
	replay_btn.custom_minimum_size = Vector2(150.0, 40.0)
	replay_btn.pressed.connect(func(): get_tree().reload_current_scene())
	btn_row.add_child(replay_btn)

	var start_btn := Button.new()
	start_btn.text = "Continue to Day 1"
	start_btn.custom_minimum_size = Vector2(170.0, 40.0)
	start_btn.pressed.connect(func(): get_tree().change_scene_to_file(NEXT_SCENE_PATH))
	btn_row.add_child(start_btn)


# ---------------------------------------------------------------- Animated Kickflip Guide Graphic

class _KickflipGuideCard extends Control:
	const CARD_SIZE := Vector2(270.0, 195.0)
	const RADIUS := 58.0

	var _anim_t: float = 0.0
	var _succeeded: bool = false

	func _ready() -> void:
		custom_minimum_size = CARD_SIZE
		size = CARD_SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if not visible:
			return
		_anim_t = fmod(_anim_t + delta * 0.78, 1.0)
		queue_redraw()

	func flash_success() -> void:
		_succeeded = true
		queue_redraw()

	## Evaluates the Kickflip path (Center -> Down -> sharp V-flick Top-Right) for `u` in [0..1].
	func _sample_kickflip_curve(u: float) -> Vector2:
		var p0 := Vector2(0.0, -0.05)
		var p1 := Vector2(-0.05, 0.76)
		var p2 := Vector2(0.58, -0.84)
		if u < 0.42:
			var t: float = u / 0.42
			return p0.lerp(p1, t * t * (3.0 - 2.0 * t))
		else:
			var t: float = (u - 0.42) / 0.58
			return p1.lerp(p2, ease(t, 0.65))

	func _draw() -> void:
		# Sleek card backdrop.
		var bg_rect := Rect2(Vector2.ZERO, CARD_SIZE)
		var border_col := Color("8cff8c") if _succeeded else Color("ffd166")
		draw_rect(bg_rect, Color(0.06, 0.07, 0.11, 0.92))
		draw_rect(bg_rect, border_col, false, 2.5)

		var font: Font = ThemeDB.fallback_font
		draw_string(
			COMBO_FONT, Vector2(14.0, 26.0), "HOW TO KICKFLIP",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, border_col
		)

		# Left column: Step 1 [SPACE] + Step 2 instructions.
		var key_rect := Rect2(14.0, 42.0, 102.0, 30.0)
		draw_rect(key_rect, Color(0.16, 0.20, 0.28, 1.0))
		draw_rect(key_rect, Color(0.75, 0.85, 1.0, 0.9), false, 2.0)
		draw_string(font, Vector2(26.0, 62.0), "1. SPACE", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
		draw_string(font, Vector2(16.0, 90.0), "Pop an Ollie,", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.85, 0.9, 0.95))
		draw_string(font, Vector2(16.0, 110.0), "2. Pull DOWN,", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("ff6b6b"))
		draw_string(font, Vector2(16.0, 130.0), "3. Flick UP-RIGHT!", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("8cff8c"))

		# Right column: Dark Trick Stick demonstration circle + red reference arrow + live animated trail!
		var c := Vector2(194.0, 112.0)
		var r := RADIUS
		var inner_r := r - 6.0
		draw_circle(c, r + 2.0, Color(0.32, 0.42, 0.56, 0.95))
		draw_circle(c, r, Color(0.03, 0.04, 0.06, 0.98))
		draw_line(c + Vector2(-inner_r * 0.8, 0.0), c + Vector2(inner_r * 0.8, 0.0), Color(1, 1, 1, 0.08), 1.0)
		draw_line(c + Vector2(0.0, -inner_r * 0.8), c + Vector2(0.0, inner_r * 0.8), Color(1, 1, 1, 0.08), 1.0)

		# Reference red gesture guide curve + arrowhead (matches the uploaded Kickflip diagram!).
		var guide_steps: int = 24
		var prev := c + _sample_kickflip_curve(0.0) * inner_r
		for i in range(1, guide_steps + 1):
			var cur := c + _sample_kickflip_curve(float(i) / float(guide_steps)) * inner_r
			draw_line(prev, cur, Color(0.95, 0.22, 0.26, 0.72), 4.2, true)
			prev = cur

		var tip := c + _sample_kickflip_curve(1.0) * inner_r
		var pre_tip := c + _sample_kickflip_curve(0.88) * inner_r
		var dir := (tip - pre_tip).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var arrow := PackedVector2Array([
			tip + dir * 4.0,
			tip - dir * 11.0 + perp * 7.5,
			tip - dir * 11.0 - perp * 7.5,
		])
		draw_colored_polygon(arrow, Color(0.98, 0.25, 0.28, 0.92))

		# Animated live light trail sweeping along the Kickflip curve!
		var active_u: float = clampf(_anim_t / 0.78, 0.0, 1.0)
		var trail_span: float = 0.28
		var segs: int = 14
		for s in range(1, segs + 1):
			var u0: float = clampf(active_u - trail_span * (1.0 - float(s - 1) / float(segs)), 0.0, active_u)
			var u1: float = clampf(active_u - trail_span * (1.0 - float(s) / float(segs)), 0.0, active_u)
			if u1 <= u0:
				continue
			var a := c + _sample_kickflip_curve(u0) * inner_r
			var b := c + _sample_kickflip_curve(u1) * inner_r
			var life: float = float(s) / float(segs)
			draw_line(a, b, Color(0.25, 0.85, 1.0, life * 0.45), 9.0 * life + 1.5, true)
			draw_line(a, b, Color(1.0, 1.0, 1.0, life * 0.95), 3.0 * life + 0.8, true)

		var dot := c + _sample_kickflip_curve(active_u) * inner_r
		draw_circle(dot, 5.5, Color(0.45, 0.92, 1.0, 0.65))
		draw_circle(dot, 3.0, Color.WHITE)


# ---------------------------------------------------------------- Emi Background Standee

class _EmiStandee extends Node2D:
	const EMI_TEXTURE: Texture2D = preload("res://Assets/emi_standing.png")
	const TARGET_HEIGHT: float = 100.0

	func _ready() -> void:
		var sprite := Sprite2D.new()
		sprite.texture = EMI_TEXTURE
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var tex_size := EMI_TEXTURE.get_size()
		var scale_factor: float = TARGET_HEIGHT / maxf(tex_size.y, 1.0)
		sprite.scale = Vector2.ONE * scale_factor
		sprite.position = Vector2(0.0, -tex_size.y * scale_factor * 0.5 + 3.5)
		add_child(sprite)

		var lbl := Label.new()
		lbl.text = "Emi"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.position = Vector2(-40.0, -TARGET_HEIGHT - 22.0)
		lbl.size = Vector2(80.0, 20.0)
		lbl.add_theme_font_size_override("font_size", 26)
		lbl.add_theme_color_override("font_color", Color("ffd166"))
		lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		lbl.add_theme_constant_override("outline_size", 4)
		add_child(lbl)
