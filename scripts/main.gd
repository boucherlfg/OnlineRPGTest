extends Node2D
## Web client: welcome window (pick a name, press Play), then click to move.

const WorldMap = preload("res://scripts/world_map.gd")

const SIZE := 28.0

var status := ""
var targets := {}  # peer_id -> {"pos": Vector2, "name": String} from the server
var shown := {}    # peer_id -> interpolated position being drawn
var playing := false
var _marker := Vector2.INF
var _marker_time := 0.0

var _welcome: Control
var _name_edit: LineEdit
var _play_button: Button
var _status_label: Label


func _ready() -> void:
	_build_welcome()
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	Net.state_received.connect(_on_state)


func _build_welcome() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_welcome = CenterContainer.new()
	_welcome.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_welcome)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	_welcome.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var title := Label.new()
	title.text = "Welcome to OnlineRPGTest"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	var prompt := Label.new()
	prompt.text = "Choose your name"
	box.add_child(prompt)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 16
	_name_edit.placeholder_text = "Your name"
	_name_edit.text_submitted.connect(func(_t): _on_play())
	box.add_child(_name_edit)
	_play_button = Button.new()
	_play_button.text = "Play"
	_play_button.pressed.connect(_on_play)
	box.add_child(_play_button)
	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status_label)
	_name_edit.grab_focus()


func _on_play() -> void:
	if _play_button.disabled:
		return
	_play_button.disabled = true
	_name_edit.editable = false
	_status_label.text = "Connecting..."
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


func _on_failed() -> void:
	multiplayer.multiplayer_peer = null
	_status_label.text = "Could not connect to the server. Try again."
	_play_button.disabled = false
	_name_edit.editable = true


func _on_disconnected() -> void:
	playing = false
	multiplayer.multiplayer_peer = null
	targets.clear()
	shown.clear()
	_welcome.show()
	_status_label.text = "Disconnected from server."
	_play_button.disabled = false
	_name_edit.editable = true


func _on_state(state: Dictionary) -> void:
	targets = state
	for id in shown.keys():
		if not state.has(id):
			shown.erase(id)


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target := get_global_mouse_position()
		if Rect2(Vector2.ZERO, WorldMap.SIZE).has_point(target):
			_marker = target
			_marker_time = 0.6
			Net.move_to.rpc_id(1, target)


func _process(delta: float) -> void:
	for id in targets:
		var pos: Vector2 = targets[id]["pos"]
		shown[id] = shown.get(id, pos).lerp(pos, 0.3)
	_marker_time = maxf(_marker_time - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, WorldMap.SIZE), Color(0.16, 0.2, 0.17))
	for r in WorldMap.WALLS:
		draw_rect(Rect2(Vector2(r.position * WorldMap.CELL), Vector2(r.size * WorldMap.CELL)), Color(0.35, 0.3, 0.28))
	if not playing:
		return
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(12, 24), "%d online - click to move" % shown.size())
	if _marker_time > 0.0:
		draw_arc(_marker, 14.0 * (1.0 - _marker_time), 0.0, TAU, 24, Color.WHITE, 2.0)
	var me := multiplayer.get_unique_id()
	for id in shown:
		var pos: Vector2 = shown[id]
		var color := Color.from_hsv(fposmod(float(id) * 0.61803, 1.0), 0.6, 0.95)
		var rect := Rect2(pos - Vector2(SIZE, SIZE) / 2.0, Vector2(SIZE, SIZE))
		draw_rect(rect, color)
		if id == me:
			draw_rect(rect.grow(3), Color.WHITE, false, 2.0)
		draw_string(font, pos + Vector2(-60, -SIZE / 2.0 - 6), targets[id]["name"],
			HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14)
