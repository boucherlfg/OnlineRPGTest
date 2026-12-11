extends Node
## Authoritative headless game server. Run with:
##   godot --headless --path . res://scenes/server.tscn

const SPEED := 220.0
const WORLD := Rect2(0, 0, 1280, 720)
const SEND_EVERY_N_TICKS := 3  # 60 physics ticks/s -> 20 snapshots/s

var players := {}  # peer_id -> {"pos": Vector2, "dir": Vector2}
var _tick := 0


func _ready() -> void:
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(Net.server_port())
	if err != OK:
		push_error("Could not start server on port %d (error %d)" % [Net.server_port(), err])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	Net.input_received.connect(_on_input)
	print("Server listening on port ", Net.server_port())


func _on_peer_connected(id: int) -> void:
	players[id] = {
		"pos": Vector2(randf_range(100, WORLD.size.x - 100), randf_range(100, WORLD.size.y - 100)),
		"dir": Vector2.ZERO,
	}
	print("Player joined: ", id, " (", players.size(), " online)")


func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	print("Player left: ", id, " (", players.size(), " online)")


func _on_input(id: int, dir: Vector2) -> void:
	if not players.has(id):
		return
	# Never trust the client: clamp to a unit vector.
	players[id]["dir"] = dir.limit_length(1.0)


func _physics_process(delta: float) -> void:
	for id in players:
		var p: Dictionary = players[id]
		p["pos"] = (p["pos"] + p["dir"] * SPEED * delta).clamp(WORLD.position, WORLD.end)
	_tick += 1
	if _tick % SEND_EVERY_N_TICKS == 0 and not players.is_empty():
		var state := {}
		for id in players:
			state[id] = players[id]["pos"]
		Net.send_state.rpc(state)
