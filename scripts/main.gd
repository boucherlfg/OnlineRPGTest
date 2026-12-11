extends Node2D
## Web client: connects to the server, sends input, renders all players.

const SIZE := 32.0

var status := "Connecting..."
var targets := {}  # peer_id -> latest server position
var shown := {}    # peer_id -> interpolated position being drawn
var _last_dir := Vector2.ZERO
var _connected := false


func _ready() -> void:
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_client(Net.server_url())
	if err != OK:
		status = "Could not connect (error %d)" % err
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	Net.state_received.connect(_on_state)


func _on_connected() -> void:
	_connected = true
	status = "Connected"


func _on_failed() -> void:
	status = "Connection failed"


func _on_disconnected() -> void:
	_connected = false
	status = "Disconnected from server"
	targets.clear()
	shown.clear()


func _on_state(state: Dictionary) -> void:
	targets = state
	for id in shown.keys():
		if not state.has(id):
			shown.erase(id)


func _physics_process(_delta: float) -> void:
	if not _connected:
		return
	var dir := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))
			- float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
			- float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	if dir != _last_dir:
		_last_dir = dir
		Net.send_input.rpc_id(1, dir)


func _process(_delta: float) -> void:
	for id in targets:
		shown[id] = shown.get(id, targets[id]).lerp(targets[id], 0.3)
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(12, 24), "%s - %d online - WASD/arrows to move" % [status, shown.size()])
	var me := multiplayer.get_unique_id() if _connected else -1
	for id in shown:
		var pos: Vector2 = shown[id]
		var color := Color.from_hsv(fposmod(float(id) * 0.61803, 1.0), 0.6, 0.95)
		var rect := Rect2(pos - Vector2(SIZE, SIZE) / 2.0, Vector2(SIZE, SIZE))
		draw_rect(rect, color)
		if id == me:
			draw_rect(rect.grow(3), Color.WHITE, false, 2.0)
