extends Control

const DAY_SCENE_PATH := "res://Scenes/Day 1.tscn"

## Optional per-stat icon textures (stat_id -> Texture2D). Overrides PlayerData.STAT_DEFS[id]["icon"].
@export var upgrade_icons: Dictionary = {}

@onready var title_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/Header/TitleLabel
@onready var money_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/Header/MoneyBadge/MoneyLabel
@onready var tab_container: TabContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabContainer
@onready var cooking_tab_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabButtons/CookingTabButton
@onready var skating_tab_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabButtons/SkatingTabButton
@onready var cooking_list: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabContainer/Cooking/CookingList
@onready var skating_list: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabContainer/Skating/SkatingList
@onready var status_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/Footer/StatusLabel
@onready var next_day_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/Footer/NextDayButton


func _ready() -> void:
	var tab_group := ButtonGroup.new()
	cooking_tab_button.button_group = tab_group
	skating_tab_button.button_group = tab_group
	cooking_tab_button.pressed.connect(func(): _select_tab(0))
	skating_tab_button.pressed.connect(func(): _select_tab(1))
	_select_tab(0)

	PlayerData.data_changed.connect(_refresh)
	_refresh()


func _select_tab(index: int) -> void:
	tab_container.current_tab = index
	cooking_tab_button.set_pressed_no_signal(index == 0)
	skating_tab_button.set_pressed_no_signal(index == 1)
	cooking_tab_button.modulate = Color(1.15, 1.05, 0.75) if index == 0 else Color(0.65, 0.65, 0.65)
	skating_tab_button.modulate = Color(1.15, 1.05, 0.75) if index == 1 else Color(0.65, 0.65, 0.65)


func _refresh() -> void:
	title_label.text = "End of Day %d - Upgrades" % PlayerData.day
	money_label.text = "P %d" % PlayerData.money
	next_day_button.text = "Start Day %d" % (PlayerData.day + 1)

	for child in cooking_list.get_children():
		child.queue_free()
	for child in skating_list.get_children():
		child.queue_free()

	for stat_id in PlayerData.STAT_DEFS:
		var def: Dictionary = PlayerData.STAT_DEFS[stat_id]
		var card := _create_upgrade_row(stat_id)
		if def.get("category", "cooking") == "skating":
			skating_list.add_child(card)
		else:
			cooking_list.add_child(card)


func _resolve_icon(stat_id: String, def: Dictionary) -> Texture2D:
	if upgrade_icons.has(stat_id) and upgrade_icons[stat_id] is Texture2D:
		return upgrade_icons[stat_id]
	var icon_path: String = str(def.get("icon", ""))
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		var tex := load(icon_path)
		if tex is Texture2D:
			return tex
	return null


func _create_upgrade_row(stat_id: String) -> Control:
	var def: Dictionary = PlayerData.STAT_DEFS[stat_id]
	var level: int = PlayerData.get_stat_level(stat_id)
	var max_level: int = PlayerData.get_max_level(stat_id)
	var maxed: bool = PlayerData.is_maxed(stat_id)
	var cost: int = PlayerData.get_upgrade_cost(stat_id)

	var card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.22, 0.18, 0.14, 0.95)
	card_style.set_corner_radius_all(0)
	card_style.set_border_width_all(1)
	card_style.border_color = Color(1, 0.85, 0.5, 0.2)
	card_style.set_content_margin_all(10)
	card.add_theme_stylebox_override("panel", card_style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	# Image / icon slot (64x64)
	var tex := _resolve_icon(stat_id, def)
	if tex:
		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(64, 64)
		icon_rect.texture = tex
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon_rect)
	else:
		var icon_frame := PanelContainer.new()
		icon_frame.custom_minimum_size = Vector2(64, 64)
		var icon_style := StyleBoxFlat.new()
		icon_style.bg_color = Color(0.13, 0.11, 0.08, 1)
		icon_style.set_corner_radius_all(0)
		icon_style.set_border_width_all(1)
		icon_style.border_color = Color(1, 1, 1, 0.18)
		icon_style.set_content_margin_all(4)
		icon_frame.add_theme_stylebox_override("panel", icon_style)
		row.add_child(icon_frame)

		var placeholder := Label.new()
		placeholder.text = "IMG"
		placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.add_theme_font_size_override("font_size", 14)
		placeholder.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
		icon_frame.add_child(placeholder)

	# Middle info column
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 10)
	info.add_child(top_line)

	var name_label := Label.new()
	name_label.text = str(def["name"])
	name_label.add_theme_font_size_override("font_size", 18)
	top_line.add_child(name_label)

	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 4)
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_line.add_child(pips)
	for i in max_level:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(14, 8)
		pip.color = Color("ffd166") if i < level else Color(1, 1, 1, 0.18)
		pips.add_child(pip)

	var lv_label := Label.new()
	lv_label.text = "Lv. %d/%d" % [level, max_level]
	lv_label.add_theme_font_size_override("font_size", 13)
	lv_label.add_theme_color_override("font_color", Color(1, 0.85, 0.45, 0.9))
	top_line.add_child(lv_label)

	var desc_label := Label.new()
	desc_label.text = str(def["description"])
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 13)
	desc_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.78))
	info.add_child(desc_label)

	# Right buy button
	var buy_button := Button.new()
	buy_button.custom_minimum_size = Vector2(150, 44)
	buy_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy_button.focus_mode = Control.FOCUS_NONE
	buy_button.text = "MAXED" if maxed else "Buy (P %d)" % cost
	buy_button.disabled = not PlayerData.can_upgrade(stat_id)
	buy_button.pressed.connect(_on_buy_pressed.bind(stat_id))
	row.add_child(buy_button)

	return card


func _on_buy_pressed(stat_id: String) -> void:
	if PlayerData.buy_upgrade(stat_id):
		var stat_name: String = str(PlayerData.STAT_DEFS[stat_id]["name"])
		status_label.text = "Upgraded %s! Progress saved." % stat_name


func _on_next_day_button_pressed() -> void:
	PlayerData.advance_day()
	get_tree().change_scene_to_file(PlayerData.get_day_scene_path())
