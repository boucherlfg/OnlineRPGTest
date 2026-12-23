extends Panel
## One inventory slot. Drag its item onto another slot to move, merge or swap.
## Works with mouse and touch (the engine's drag-and-drop, with touch emulated
## as mouse). The parent owns the actual inventory data.

signal moved(from: int, to: int)
signal selected(index: int)
signal dropped_outside(index: int)  # dragged out of the bar and released elsewhere

var index := 0
var icon: TextureRect  # set by the parent
var normal_style: StyleBox
var selected_style: StyleBox
var _dragging := false
var _click_armed := false


func set_selected(on: bool) -> void:
	add_theme_stylebox_override("panel", selected_style if on else normal_style)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_click_armed = true
		elif _click_armed:  # released without having started a drag: that was a click/tap
			_click_armed = false
			selected.emit(index)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if icon == null or not icon.visible:
		return null  # empty slot: nothing to drag
	var preview := TextureRect.new()
	preview.texture = icon.texture
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(56, 56)
	preview.size = Vector2(56, 56)
	preview.position = Vector2(-28, -28)  # centre the item on the pointer
	preview.modulate = Color(1, 1, 1, 0.9)
	var holder := Control.new()  # set_drag_preview moves the root, so offset the child
	holder.add_child(preview)
	set_drag_preview(holder)
	_click_armed = false  # dragging, so not a click
	icon.modulate.a = 0.3  # dim the source while dragging
	_dragging = true
	return {"slot": index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("slot") and data["slot"] != index


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	moved.emit(data["slot"], index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and icon != null:
		icon.modulate.a = 1.0
		# Released without landing on another slot: the parent decides whether
		# that means "drop on the floor" (over the map) or "cancel" (over UI).
		if _dragging and not get_viewport().gui_is_drag_successful():
			dropped_outside.emit(index)
		_dragging = false
