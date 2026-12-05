class_name TrickGuidePanel
extends Control
## Overlay menu opened from the "Trick Guide" button in the Escape / Pause Menu.
## Lists every skateboarding trick (Basic, Air Gestures, Rail Grinds) alongside
## a live animated Trick Stick indicator showing how to execute each move.

signal back_pressed

const HEADER_FONT: Font = preload("res://Fonts/Bangers-Regular.ttf")
const ANIMATED_BUTTON_SCENE: PackedScene = preload("res://Scenes/animated_button.tscn")
const MENU_THEME: Theme = preload("res://Scenes/menu.tres")

@export var slide_distance: float = 420.0
@export var slide_duration: float = 0.35

enum FilterMode { ALL, AIR, GRIND }

const TRICK_ENTRIES := [
	{
		"name": "Ollie",
		"points": 10,
		"category": "AIR",
		"tag": "BASIC POP",
		"steps": "Press SPACE on flat ground or off a rail to pop into the air.",
		"mode": "ollie",
		"waypoints": [],
	},
	{
		"name": "Kickflip",
		"points": 75,
		"category": "AIR",
		"tag": "AIR FLIP",
		"steps": "SPACE to Ollie -> Pull stick DOWN, then sharp V-flick UP-RIGHT.",
		"mode": "gesture",
		"waypoints": [
			Vector2(0.0, -0.05), Vector2(-0.06, 0.78), Vector2(0.58, -0.84),
		],
	},
	{
		"name": "Heelflip",
		"points": 75,
		"category": "AIR",
		"tag": "AIR FLIP",
		"steps": "SPACE to Ollie -> Pull stick DOWN, then sharp V-flick UP-LEFT.",
		"mode": "gesture",
		"waypoints": [
			Vector2(0.0, -0.05), Vector2(0.06, 0.78), Vector2(-0.58, -0.84),
		],
	},
	{
		"name": "Backside Pop-shuvit",
		"points": 55,
		"category": "AIR",
		"tag": "AIR SCOOP",
		"steps": "SPACE to Ollie -> Pull DOWN, then scoop CCW up the RIGHT rim.",
		"mode": "gesture",
		"waypoints": [
			Vector2(0.0, 0.0), Vector2(0.0, 0.86), Vector2(0.42, 0.82),
			Vector2(0.74, 0.60), Vector2(0.90, 0.24), Vector2(0.88, -0.34),
		],
	},
	{
		"name": "Frontside Pop-shuvit",
		"points": 55,
		"category": "AIR",
		"tag": "AIR SCOOP",
		"steps": "SPACE to Ollie -> Pull DOWN, then scoop CW up the LEFT rim.",
		"mode": "gesture",
		"waypoints": [
			Vector2(0.0, 0.0), Vector2(0.0, 0.86), Vector2(-0.42, 0.82),
			Vector2(-0.74, 0.60), Vector2(-0.90, 0.24), Vector2(-0.88, -0.34),
		],
	},
	{
		"name": "360 Flip",
		"points": 115,
		"category": "AIR",
		"tag": "PRO FLIP",
		"steps": "SPACE to Ollie -> Pull LEFT, scoop BOTTOM rim, flick UP-RIGHT.",
		"mode": "gesture",
		"waypoints": [
			Vector2(-0.08, -0.02), Vector2(-0.84, 0.26), Vector2(-0.76, 0.62),
			Vector2(-0.48, 0.84), Vector2(-0.12, 0.90), Vector2(0.24, 0.16),
			Vector2(0.58, -0.78),
		],
	},
	{
		"name": "Laserflip",
		"points": 115,
		"category": "AIR",
		"tag": "PRO FLIP",
		"steps": "SPACE to Ollie -> Pull RIGHT, scoop BOTTOM rim, flick UP-LEFT.",
		"mode": "gesture",
		"waypoints": [
			Vector2(0.08, -0.02), Vector2(0.84, 0.30), Vector2(0.74, 0.64),
			Vector2(0.44, 0.84), Vector2(-0.06, 0.88), Vector2(-0.26, 0.16),
			Vector2(-0.56, -0.78),
		],
	},
	{
		"name": "50-50 Grind",
		"points": 50,
		"category": "GRIND",
		"tag": "RAIL GRIND",
		"steps": "SPACE to Ollie above any rail to lock on automatically.",
		"mode": "grind_5050",
		"waypoints": [],
	},
	{
		"name": "Boardslide",
		"points": 80,
		"category": "GRIND",
		"tag": "RAIL SWITCH",
		"steps": "While grinding, flick stick UP-FORWARD (Top-Right when skating ->).",
		"mode": "grind_stick",
		"waypoints": [
			Vector2(0.0, 0.0), Vector2(0.68, -0.68),
		],
	},
	{
		"name": "5-0 Grind",
		"points": 65,
		"category": "GRIND",
		"tag": "RAIL SWITCH",
		"steps": "While grinding, push stick FORWARD (Right when skating ->).",
		"mode": "grind_stick",
		"waypoints": [
			Vector2(0.0, 0.0), Vector2(0.86, 0.0),
		],
	},
	{
		"name": "Nosegrind",
		"points": 65,
		"category": "GRIND",
		"tag": "RAIL SWITCH",
		"steps": "While grinding, push stick BACKWARD (Left when skating ->).",
		"mode": "grind_stick",
		"waypoints": [
			Vector2(0.0, 0.0), Vector2(-0.86, 0.0),
		],
	},
]

var _panel: PanelContainer
var _panel_target_pos: Vector2
var _has_target_pos: bool = false
var _slide_tween: Tween
var _filter: FilterMode = FilterMode.ALL
var _cards: Array[Control] = []
var _filter_buttons: Dictionary = {}
var _grid: GridContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = MENU_THEME
	_build_overlay()
	_apply_filter(FilterMode.ALL)


func play_slide_in() -> void:
	if _panel == null:
		return
	if _slide_tween != null and _slide_tween.is_running():
		_slide_tween.kill()

	if not _has_target_pos:
		_panel.modulate.a = 0.0
		await get_tree().process_frame
		_panel_target_pos = _panel.position
		_has_target_pos = true

	_panel.position = _panel_target_pos + Vector2.DOWN * slide_distance
	_panel.modulate.a = 0.0

	_slide_tween = create_tween()
	_slide_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_slide_tween.set_parallel(true)
	_slide_tween.tween_property(_panel, "position", _panel_target_pos, slide_duration)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide_tween.tween_property(_panel, "modulate:a", 1.0, slide_duration * 0.6)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _build_overlay() -> void:
	# Full-screen dimmer matching Settings Menu overlay.
	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.04, 0.02, 0.1, 0.62)
	add_child(dimmer)

	# Centered Trick Guide modal panel.
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -450.0
	_panel.offset_top = -300.0
	_panel.offset_right = 450.0
	_panel.offset_bottom = 300.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.14, 0.96)
	style.border_color = Color(0.875, 0.769, 0.114, 0.96)
	style.set_border_width_all(2)
	style.set_corner_radius_all(20)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(root_vbox)

	# Top bar: Title + subtitle on left, category filter buttons on right.
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header_row)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header_row.add_child(title_box)

	var title := Label.new()
	title.text = "TRICK GUIDE"
	title.add_theme_font_override("font", HEADER_FONT)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("ffd166"))
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 5)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Move mouse to flick the Trick Stick  |  Unique tricks build Combo Tiers: 3=E, 5=D, 6=C, 7=B, 9=A, 10=S"
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", Color(0.84, 0.88, 0.96, 0.9))
	title_box.add_child(subtitle)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 8)
	filter_row.alignment = BoxContainer.ALIGNMENT_END
	header_row.add_child(filter_row)

	_add_filter_button(filter_row, FilterMode.ALL, "All (11)")
	_add_filter_button(filter_row, FilterMode.AIR, "Air (7)")
	_add_filter_button(filter_row, FilterMode.GRIND, "Grinds (4)")

	root_vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_grid)

	for i in TRICK_ENTRIES.size():
		var entry: Dictionary = TRICK_ENTRIES[i]
		var card := _build_trick_card(entry, float(i) * 0.13)
		_grid.add_child(card)
		_cards.append(card)

	var footer_row := HBoxContainer.new()
	footer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_vbox.add_child(footer_row)

	var back_btn := ANIMATED_BUTTON_SCENE.instantiate() as Button
	back_btn.text = "Back"
	back_btn.custom_minimum_size = Vector2(220.0, 58.0)
	back_btn.pressed.connect(func(): back_pressed.emit())
	footer_row.add_child(back_btn)


func _add_filter_button(parent: HBoxContainer, mode: FilterMode, label_text: String) -> void:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(96.0, 40.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 24)
	btn.pressed.connect(func(): _apply_filter(mode))
	parent.add_child(btn)
	_filter_buttons[mode] = btn


func _apply_filter(mode: FilterMode) -> void:
	_filter = mode
	for m in _filter_buttons:
		var btn: Button = _filter_buttons[m]
		var active: bool = (m == mode)
		btn.modulate = Color("ffd166") if active else Color(0.82, 0.82, 0.9, 0.85)

	for i in _cards.size():
		var cat: String = TRICK_ENTRIES[i]["category"]
		match mode:
			FilterMode.ALL:
				_cards[i].visible = true
			FilterMode.AIR:
				_cards[i].visible = (cat == "AIR")
			FilterMode.GRIND:
				_cards[i].visible = (cat == "GRIND")


func _build_trick_card(entry: Dictionary, phase_offset: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cstyle := StyleBoxFlat.new()
	var is_grind: bool = entry["category"] == "GRIND"
	cstyle.bg_color = Color(0.10, 0.11, 0.22, 0.94)
	cstyle.border_color = Color("4cc9f0") if not is_grind else Color("ff9f1c")
	cstyle.border_width_left = 4
	cstyle.border_width_top = 1
	cstyle.border_width_right = 1
	cstyle.border_width_bottom = 1
	cstyle.set_corner_radius_all(10)
	cstyle.content_margin_left = 12
	cstyle.content_margin_right = 10
	cstyle.content_margin_top = 8
	cstyle.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", cstyle)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	info_vbox.add_child(top_row)

	var name_lbl := Label.new()
	name_lbl.text = entry["name"]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_override("font", HEADER_FONT)
	name_lbl.add_theme_font_size_override("font_size", 22)
	name_lbl.add_theme_color_override("font_color", Color.WHITE)
	name_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	name_lbl.add_theme_constant_override("outline_size", 4)
	top_row.add_child(name_lbl)

	var pts_lbl := Label.new()
	pts_lbl.text = "%d PTS" % int(entry["points"])
	pts_lbl.add_theme_font_override("font", HEADER_FONT)
	pts_lbl.add_theme_font_size_override("font_size", 18)
	pts_lbl.add_theme_color_override("font_color", Color("8cff8c"))
	pts_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	pts_lbl.add_theme_constant_override("outline_size", 4)
	top_row.add_child(pts_lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = entry["tag"]
	tag_lbl.add_theme_font_size_override("font_size", 18)
	tag_lbl.add_theme_color_override("font_color", Color("4cc9f0") if not is_grind else Color("ff9f1c"))
	info_vbox.add_child(tag_lbl)

	var steps_lbl := Label.new()
	steps_lbl.text = entry["steps"]
	steps_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	steps_lbl.add_theme_font_size_override("font_size", 22)
	steps_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.95))
	info_vbox.add_child(steps_lbl)

	var diagram := _TrickStickDiagram.new(entry["mode"], entry["waypoints"], phase_offset)
	hbox.add_child(diagram)

	return card


# ---------------------------------------------------------------- Live Trick Stick Diagram

class _TrickStickDiagram extends Control:
	const DIAGRAM_SIZE := Vector2(96.0, 96.0)
	const RADIUS := 41.0

	var _mode: String = "gesture"
	var _waypoints: PackedVector2Array = PackedVector2Array()
	var _cum_lengths: PackedFloat32Array = PackedFloat32Array()
	var _total_len: float = 0.0
	var _anim_t: float = 0.0

	func _init(mode: String, waypoints_arr: Array, phase_offset: float = 0.0) -> void:
		_mode = mode
		_anim_t = fmod(phase_offset, 1.0)
		for wp in waypoints_arr:
			_waypoints.append(wp as Vector2)
		_precompute_lengths()

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		custom_minimum_size = DIAGRAM_SIZE
		size = DIAGRAM_SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_anim_t = fmod(_anim_t + delta * 0.72, 1.0)
		queue_redraw()

	func _precompute_lengths() -> void:
		_cum_lengths.clear()
		_total_len = 0.0
		if _waypoints.is_empty():
			return
		_cum_lengths.append(0.0)
		for i in range(1, _waypoints.size()):
			_total_len += _waypoints[i - 1].distance_to(_waypoints[i])
			_cum_lengths.append(_total_len)

	func _sample_curve(u: float) -> Vector2:
		if _waypoints.is_empty():
			return Vector2.ZERO
		if _waypoints.size() == 1 or _total_len <= 0.0001:
			return _waypoints[0]
		var target_d: float = clampf(u, 0.0, 1.0) * _total_len
		for i in range(1, _cum_lengths.size()):
			if target_d <= _cum_lengths[i]:
				var seg_start: float = _cum_lengths[i - 1]
				var seg_len: float = maxf(_cum_lengths[i] - seg_start, 0.0001)
				var t: float = (target_d - seg_start) / seg_len
				return _waypoints[i - 1].lerp(_waypoints[i], t)
		return _waypoints[_waypoints.size() - 1]

	func _draw() -> void:
		var c := DIAGRAM_SIZE * 0.5
		var inner_r: float = RADIUS - 5.0

		draw_circle(c, RADIUS + 2.0, Color(0.32, 0.44, 0.60, 0.95))
		draw_circle(c, RADIUS, Color(0.03, 0.04, 0.07, 0.98))
		draw_line(c + Vector2(-inner_r * 0.82, 0.0), c + Vector2(inner_r * 0.82, 0.0), Color(1, 1, 1, 0.09), 1.0)
		draw_line(c + Vector2(0.0, -inner_r * 0.82), c + Vector2(0.0, inner_r * 0.82), Color(1, 1, 1, 0.09), 1.0)

		if _mode == "ollie" or _mode == "grind_5050":
			_draw_space_pop_icon(c, _mode == "grind_5050")
			return

		if _mode == "grind_stick":
			draw_line(c + Vector2(-inner_r * 0.78, 16.0), c + Vector2(inner_r * 0.78, 16.0), Color(1.0, 0.78, 0.25, 0.35), 4.0)

		if _waypoints.size() < 2:
			return

		var steps: int = 24
		var prev := c + _sample_curve(0.0) * inner_r
		for i in range(1, steps + 1):
			var cur := c + _sample_curve(float(i) / float(steps)) * inner_r
			draw_line(prev, cur, Color(0.95, 0.22, 0.26, 0.78), 3.6, true)
			prev = cur

		var start_pt := c + _sample_curve(0.0) * inner_r
		draw_circle(start_pt, 3.8, Color(1.0, 0.85, 0.35, 0.9))

		var tip := c + _sample_curve(1.0) * inner_r
		var pre_tip := c + _sample_curve(0.86) * inner_r
		var dir := (tip - pre_tip).normalized()
		if dir.length_squared() < 0.01:
			dir = Vector2.UP
		var perp := Vector2(-dir.y, dir.x)
		var arrow := PackedVector2Array([
			tip + dir * 3.5,
			tip - dir * 9.5 + perp * 6.2,
			tip - dir * 9.5 - perp * 6.2,
		])
		draw_colored_polygon(arrow, Color(1.0, 0.28, 0.32, 0.96))

		var active_u: float = clampf(_anim_t / 0.78, 0.0, 1.0)
		var trail_span: float = 0.30
		var segs: int = 12
		for s in range(1, segs + 1):
			var u0: float = clampf(active_u - trail_span * (1.0 - float(s - 1) / float(segs)), 0.0, active_u)
			var u1: float = clampf(active_u - trail_span * (1.0 - float(s) / float(segs)), 0.0, active_u)
			if u1 <= u0:
				continue
			var a := c + _sample_curve(u0) * inner_r
			var b := c + _sample_curve(u1) * inner_r
			var life: float = float(s) / float(segs)
			draw_line(a, b, Color(0.25, 0.85, 1.0, life * 0.48), 7.5 * life + 1.2, true)
			draw_line(a, b, Color(1.0, 1.0, 1.0, life * 0.95), 2.6 * life + 0.7, true)

		var dot := c + _sample_curve(active_u) * inner_r
		draw_circle(dot, 4.8, Color(0.45, 0.92, 1.0, 0.68))
		draw_circle(dot, 2.6, Color.WHITE)

	func _draw_space_pop_icon(c: Vector2, show_rail: bool) -> void:
		var pulse: float = sin(_anim_t * TAU) * 0.5 + 0.5
		if show_rail:
			var rail_y: float = c.y + 14.0
			draw_line(Vector2(c.x - 28.0, rail_y), Vector2(c.x + 28.0, rail_y), Color("ffd166"), 4.5)
			draw_line(Vector2(c.x - 18.0, rail_y + 2.0), Vector2(c.x - 18.0, rail_y + 13.0), Color(0.6, 0.65, 0.72), 2.5)
			draw_line(Vector2(c.x + 18.0, rail_y + 2.0), Vector2(c.x + 18.0, rail_y + 13.0), Color(0.6, 0.65, 0.72), 2.5)
			var hop_y: float = lerpf(c.y - 16.0, rail_y - 6.0, pulse)
			draw_circle(Vector2(c.x, hop_y), 4.5, Color("8cff8c"))
		else:
			var top_y: float = lerpf(c.y - 6.0, c.y - 24.0, pulse)
			draw_line(Vector2(c.x, c.y + 4.0), Vector2(c.x, top_y), Color("8cff8c"), 3.2, true)
			var arrow := PackedVector2Array([
				Vector2(c.x, top_y - 5.0),
				Vector2(c.x - 6.0, top_y + 4.0),
				Vector2(c.x + 6.0, top_y + 4.0),
			])
			draw_colored_polygon(arrow, Color("8cff8c"))

		var key_rect := Rect2(c.x - 28.0, c.y + (20.0 if not show_rail else -28.0), 56.0, 18.0)
		draw_rect(key_rect, Color(0.16, 0.22, 0.34, 1.0))
		draw_rect(key_rect, Color("ffd166"), false, 1.5)
		draw_string(
			HEADER_FONT, Vector2(key_rect.position.x + 7.0, key_rect.position.y + 14.0),
			"SPACE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE
		)
