extends Node2D
## Web client: welcome window (pick a name, press Play), then click to move.

const WorldMap = preload("res://scripts/world_map.gd")
const Character = preload("res://scripts/character.gd")
const TreeSprite = preload("res://scripts/tree.gd")
const LogItem = preload("res://scripts/log_item.gd")
const Ground = preload("res://scripts/ground.gd")

const SIZE := 32.0
const UI_FONT := 28
const MAX_ATTEMPTS := 4  # connection tries (the server restarts on each deploy)
const RETRY_DELAY := 3.0

var status := ""
var targets := {}  # peer_id -> {"pos": Vector2, "name": String} from the server
var shown := {}    # peer_id -> interpolated position being drawn
var _chars := {}   # peer_id -> Character node
var _tree_nodes := {}  # tree cell -> TreeSprite
var _wood := 0
var _log_nodes := {}  # item id -> LogItem
var playing := false
var _attempt := 0
var _retrying := false
var _marker := Vector2.INF
var _marker_time := 0.0

var _welcome: Control
var _name_edit: LineEdit
var _play_button: Button
var _status_label: Label
var _hud: Label
var _camera: Camera2D
var _chat_bar: HBoxContainer
var _chat_edit: LineEdit


func _ready() -> void:
	y_sort_enabled = true  # characters lower on screen draw in front
	RenderingServer.set_default_clear_color(Color(0.08, 0.09, 0.1))
	_camera = Camera2D.new()
	_camera.position_smoothing_enabled = true
	# Camera limits are handled manually in _update_camera(): built-in limits
	# pin the map to one side when the screen is wider than the map.
	_camera.position = WorldMap.SIZE / 2.0
	add_child(_camera)
	add_child(Ground.new())
	_spawn_trees()
	_build_welcome()
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	Net.state_received.connect(_on_state)
	Net.chat_received.connect(_on_chat)
	Net.tree_hit_received.connect(_on_tree_hit)
	Net.tree_felled_received.connect(_on_tree_felled)
	Net.tree_grown_received.connect(_on_tree_grown)
	Net.trees_synced.connect(_on_trees_synced)
	Net.item_spawned_received.connect(_on_item_spawned)
	Net.item_removed_received.connect(_on_item_removed)
	Net.items_synced.connect(_on_items_synced)


## Follow `focus`, keeping the map in view. On an axis where the screen is
## larger than the map the map is centred instead.
func _update_camera(focus: Vector2) -> void:
	var vp := get_viewport_rect().size
	var zoom := 1.0
	if vp.x > vp.y:  # landscape (desktop): zoom in so characters aren't tiny
		zoom = clampf(vp.y / 800.0, 1.0, 2.0)
	_camera.zoom = Vector2(zoom, zoom)
	var half := vp / zoom / 2.0
	# Padding past the map edge keeps heads, names and bubbles at the border visible.
	var lo := Vector2(-40.0, -140.0) + half
	var hi := WorldMap.SIZE + Vector2(40.0, 40.0) - half
	var pos := focus
	for axis in 2:
		if lo[axis] > hi[axis]:
			pos[axis] = (lo[axis] + hi[axis]) / 2.0
		else:
			pos[axis] = clampf(pos[axis], lo[axis], hi[axis])
	_camera.position = pos


func _spawn_trees() -> void:
	for cell in WorldMap.trees():
		var tree := TreeSprite.new()
		add_child(tree)
		tree.setup(cell)
		tree.set_felled(not WorldMap.is_tree(cell))
		_tree_nodes[cell] = tree


func _on_tree_hit(cell: Vector2i, _hp: int) -> void:
	if _tree_nodes.has(cell):
		_tree_nodes[cell].hit()


func _on_tree_felled(cell: Vector2i) -> void:
	WorldMap.set_tree_alive(cell, false)
	if _tree_nodes.has(cell):
		_tree_nodes[cell].set_felled(true, true)


func _on_tree_grown(cell: Vector2i) -> void:
	WorldMap.set_tree_alive(cell, true)
	if _tree_nodes.has(cell):
		_tree_nodes[cell].set_felled(false)


## On joining: show exactly the trees the server says are felled.
func _on_trees_synced(felled: Array) -> void:
	for cell in WorldMap.trees():
		WorldMap.set_tree_alive(cell, true)
		_tree_nodes[cell].set_felled(false)
	for cell in felled:
		WorldMap.set_tree_alive(cell, false)
		_tree_nodes[cell].set_felled(true)


func _on_item_spawned(id: int, pos: Vector2) -> void:
	if _log_nodes.has(id):
		return
	var item := LogItem.new()
	add_child(item)
	item.setup(id, pos)
	_log_nodes[id] = item


func _on_item_removed(id: int) -> void:
	if _log_nodes.has(id):
		_log_nodes[id].pick_up()
		_log_nodes.erase(id)


## On joining: show exactly the logs the server says are on the ground.
func _on_items_synced(items: Dictionary) -> void:
	_clear_logs()
	for id in items:
		_on_item_spawned(id, items[id])


func _clear_logs() -> void:
	for item in _log_nodes.values():
		item.queue_free()
	_log_nodes.clear()


## The standing tree under a tap, if any (taps on the leaves count too).
func _tree_at(point: Vector2) -> Variant:
	var best: Variant = null
	var best_y := -INF
	for cell in _tree_nodes:
		if not WorldMap.is_tree(cell):
			continue
		var node: Node2D = _tree_nodes[cell]
		if Rect2(node.position + Vector2(-26, -68), Vector2(52, 72)).has_point(point) and node.position.y > best_y:
			best = cell
			best_y = node.position.y
	return best


func _build_welcome() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_welcome = CenterContainer.new()
	_welcome.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_welcome)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.09, 0.1, 0.11, 0.98)
	panel_style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", panel_style)
	_welcome.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Welcome to OnlineRPGTest"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)
	var prompt := Label.new()
	prompt.text = "Choose your name"
	prompt.add_theme_font_size_override("font_size", UI_FONT)
	box.add_child(prompt)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 16
	_name_edit.placeholder_text = "Your name"
	_name_edit.custom_minimum_size = Vector2(0, 80)
	_name_edit.add_theme_font_size_override("font_size", UI_FONT)
	_name_edit.text_submitted.connect(func(_t): _on_play())
	box.add_child(_name_edit)
	_play_button = Button.new()
	_play_button.text = "Play"
	_play_button.custom_minimum_size = Vector2(0, 88)
	_play_button.add_theme_font_size_override("font_size", 32)
	_play_button.pressed.connect(_on_play)
	box.add_child(_play_button)
	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 22)
	box.add_child(_status_label)
	_hud = Label.new()
	_hud.position = Vector2(16, 12)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_font_size_override("font_size", 24)
	_hud.hide()
	layer.add_child(_hud)

	_chat_bar = HBoxContainer.new()
	# Bottom-left, at most phone-width, so it doesn't stretch across a desktop window.
	_chat_bar.anchor_left = 0.0
	_chat_bar.anchor_right = 0.0
	_chat_bar.anchor_top = 1.0
	_chat_bar.anchor_bottom = 1.0
	_chat_bar.offset_left = 16
	_chat_bar.offset_right = 704
	_chat_bar.offset_top = -96
	_chat_bar.offset_bottom = -16
	_chat_bar.add_theme_constant_override("separation", 10)
	_chat_bar.hide()
	layer.add_child(_chat_bar)
	_chat_edit = LineEdit.new()
	_chat_edit.max_length = 80
	_chat_edit.placeholder_text = "Say something..."
	_chat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_edit.add_theme_font_size_override("font_size", UI_FONT)
	_chat_edit.text_submitted.connect(func(_t): _send_chat())
	_chat_bar.add_child(_chat_edit)
	var send := Button.new()
	send.text = "Send"
	send.custom_minimum_size = Vector2(140, 0)
	send.add_theme_font_size_override("font_size", UI_FONT)
	send.pressed.connect(_send_chat)
	_chat_bar.add_child(send)
	_name_edit.grab_focus()


func _on_play() -> void:
	if _play_button.disabled:
		return
	_play_button.disabled = true
	_name_edit.editable = false
	_attempt = 0
	_try_connect()


func _try_connect() -> void:
	_retrying = false
	_attempt += 1
	_status_label.text = "Connecting..." if _attempt == 1 else "Connecting (try %d/%d)..." % [_attempt, MAX_ATTEMPTS]
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_client(Net.server_url())
	if err != OK:
		_on_failed()
		return
	multiplayer.multiplayer_peer = peer


func _on_connected() -> void:
	Net.join.rpc_id(1, _name_edit.text.strip_edges())
	playing = true
	_welcome.hide()
	_hud.show()
	_chat_bar.show()


func _on_failed() -> void:
	if _retrying:
		return
	multiplayer.multiplayer_peer = null
	if _attempt < MAX_ATTEMPTS:
		_retrying = true
		_status_label.text = "Server not ready, retrying (%d/%d)..." % [_attempt, MAX_ATTEMPTS]
		await get_tree().create_timer(RETRY_DELAY).timeout
		_try_connect()
		return
	_status_label.text = "Could not connect to the server (%s). Try again." % Net.server_url()
	_play_button.disabled = false
	_name_edit.editable = true


func _on_disconnected() -> void:
	playing = false
	multiplayer.multiplayer_peer = null
	targets.clear()
	shown.clear()
	_clear_characters()
	_clear_logs()
	_welcome.show()
	_hud.hide()
	_chat_bar.hide()
	_status_label.text = "Disconnected from server."
	_play_button.disabled = false
	_name_edit.editable = true


func _on_state(state: Dictionary) -> void:
	targets = state
	for id in shown.keys():
		if not state.has(id):
			shown.erase(id)
			if _chars.has(id):
				_chars[id].queue_free()
				_chars.erase(id)


func _send_chat() -> void:
	var text := _chat_edit.text.strip_edges()
	if text.is_empty():
		return
	Net.say.rpc_id(1, text)
	_chat_edit.clear()
	if DisplayServer.is_touchscreen_available():
		_chat_edit.release_focus()  # close the on-screen keyboard


func _on_chat(id: int, text: String) -> void:
	if _chars.has(id):
		_chars[id].say(text)


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# Never treat taps on (or near) the chat bar as movement; the bar is
		# padded for fat fingers and for the on-screen keyboard shifting layout.
		if _chat_bar.visible and _chat_bar.get_global_rect().grow(16.0).has_point(event.position):
			return
		# While typing, a tap on the map only dismisses the keyboard.
		if _chat_edit.has_focus():
			_chat_edit.release_focus()
			return
		var target := get_global_mouse_position()
		if Rect2(Vector2.ZERO, WorldMap.SIZE).has_point(target):
			_marker = target
			_marker_time = 0.6
			var tree: Variant = _tree_at(target)
			if tree != null:
				Net.chop_tree.rpc_id(1, tree)
			else:
				Net.move_to.rpc_id(1, target)


func _process(delta: float) -> void:
	var my_id := multiplayer.get_unique_id() if playing else -1
	for id in targets:
		var pos: Vector2 = targets[id]["pos"]
		shown[id] = shown.get(id, pos).lerp(pos, 0.3)
		if not _chars.has(id):
			var c := Character.new()
			add_child(c)
			c.setup(id, targets[id]["name"])
			c.is_me = id == my_id
			_chars[id] = c
		_chars[id].position = shown[id]
		_chars[id].moving = shown[id].distance_to(pos) > 3.0
		_chars[id].chopping = targets[id].get("chopping", false)
		if id == my_id:
			var wood: int = targets[id].get("wood", 0)
			if wood > _wood:
				_chars[id].popup("+%d wood" % (wood - _wood))
			_wood = wood
	_marker_time = maxf(_marker_time - delta, 0.0)
	var me := multiplayer.get_unique_id() if playing else -1
	_update_camera(shown[me] if shown.has(me) else WorldMap.SIZE / 2.0)
	if playing:
		_hud.text = "%d online - tap to move, tap a tree to chop it - Wood: %d" % [shown.size(), _wood]
	queue_redraw()


func _draw() -> void:
	for r in WorldMap.WALLS:
		draw_rect(Rect2(Vector2(r.position * WorldMap.CELL), Vector2(r.size * WorldMap.CELL)), Color(0.35, 0.3, 0.28))
	if not playing:
		return
	if _marker_time > 0.0:
		draw_arc(_marker, 28.0 * (1.0 - _marker_time), 0.0, TAU, 24, Color.WHITE, 3.0)


func _clear_characters() -> void:
	for c in _chars.values():
		c.queue_free()
	_chars.clear()
