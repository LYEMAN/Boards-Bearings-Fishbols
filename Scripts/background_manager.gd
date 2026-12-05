extends Node
## Global background switcher for dialogue cutscenes.
##
## Usage:
##   1. Put your scene's background TextureRects, ColorRects, or Sprite2Ds under a parent node (e.g. `Backgrounds`).
##   2. In the scene's `_ready()`, call: `BackgroundManager.register($Backgrounds)`
##   3. In any `.dialogue` file, switch backgrounds with:
##        do BackgroundManager.show_bg("bg_name")
##        do BackgroundManager.show_bg("bg_name", 0.5)   # custom fade duration
##        do BackgroundManager.show_bg("bg_name", 0.0)   # instant switch
##        do BackgroundManager.hide_all()

var _container: Node = null
var _current_bg: CanvasItem = null
var _active_tween: Tween = null
var _fading_out: Array[CanvasItem] = []


## Registers a parent node whose CanvasItem children act as switchable backgrounds.
func register(container: Node, hide_children: bool = true, fit_viewport: bool = true) -> void:
	_kill_tween()
	_container = container
	_current_bg = null

	if _container == null:
		return

	if not _container.tree_exiting.is_connected(_on_container_exiting):
		_container.tree_exiting.connect(_on_container_exiting.bind(_container), CONNECT_ONE_SHOT)

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	for child in _container.get_children():
		if child is TextureRect:
			child.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			child.stretch_mode = TextureRect.STRETCH_SCALE
			if fit_viewport:
				child.position = Vector2.ZERO
				child.size = vp_size
		elif child is ColorRect:
			if fit_viewport:
				child.position = Vector2.ZERO
				child.size = vp_size
		if hide_children and child is CanvasItem:
			child.visible = false
			child.modulate.a = 0.0


## Crossfades from the current background to the child named `bg_name`.
func show_bg(bg_name: String, fade_time: float = 0.25) -> void:
	if not is_instance_valid(_container):
		push_warning("BackgroundManager: No container registered. Call BackgroundManager.register($Backgrounds) in _ready().")
		return

	var target := _find_bg(bg_name)
	if target == null:
		push_warning("BackgroundManager: No background child named '%s' under '%s'." % [bg_name, _container.name])
		return

	if target == _current_bg and target.visible:
		return

	_kill_tween()
	var prev := _current_bg
	_current_bg = target

	if fade_time <= 0.0:
		if is_instance_valid(prev) and prev != target:
			prev.visible = false
			prev.modulate.a = 0.0
		target.modulate.a = 1.0
		target.visible = true
		return

	target.modulate.a = 0.0
	target.visible = true

	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(target, "modulate:a", 1.0, fade_time)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if is_instance_valid(prev) and prev != target:
		_fading_out.append(prev)
		_active_tween.tween_property(prev, "modulate:a", 0.0, fade_time)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	var tw := _active_tween
	await tw.finished
	if tw != _active_tween:
		return
	if is_instance_valid(prev) and prev != _current_bg:
		prev.visible = false
		prev.modulate.a = 0.0
	_fading_out.erase(prev)


## Fades out and hides all visible backgrounds under the registered container.
func hide_all(fade_time: float = 0.25) -> void:
	if not is_instance_valid(_container):
		return

	_kill_tween()
	var visible_items: Array[CanvasItem] = []
	for child in _container.get_children():
		if child is CanvasItem and child.visible:
			visible_items.append(child)

	_current_bg = null
	if visible_items.is_empty():
		return

	if fade_time <= 0.0:
		for item in visible_items:
			item.visible = false
			item.modulate.a = 0.0
		return

	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	for item in visible_items:
		_fading_out.append(item)
		_active_tween.tween_property(item, "modulate:a", 0.0, fade_time)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	var tw := _active_tween
	await tw.finished
	if tw != _active_tween:
		return
	for item in visible_items:
		if is_instance_valid(item) and item != _current_bg:
			item.visible = false
			item.modulate.a = 0.0
		_fading_out.erase(item)


func _find_bg(bg_name: String) -> CanvasItem:
	var direct := _container.get_node_or_null(bg_name)
	if direct is CanvasItem:
		return direct
	var lower := bg_name.to_lower()
	for child in _container.get_children():
		if child is CanvasItem and child.name.to_lower() == lower:
			return child
	return null


func _kill_tween() -> void:
	if _active_tween != null and _active_tween.is_running():
		_active_tween.kill()
	_active_tween = null
	for item in _fading_out:
		if is_instance_valid(item) and item != _current_bg:
			item.visible = false
			item.modulate.a = 0.0
	_fading_out.clear()


func _on_container_exiting(container: Node) -> void:
	if _container == container:
		_kill_tween()
		_container = null
		_current_bg = null
