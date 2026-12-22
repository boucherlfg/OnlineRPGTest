extends Node
## Authoritative headless game server. Run with:
##   godot --headless --path . res://scenes/server.tscn

const WorldMap = preload("res://scripts/world_map.gd")

const SPEED := 220.0
const MAX_NAME_LENGTH := 16
const MAX_CHAT_LENGTH := 80
const CHAT_COOLDOWN_MSEC := 700
const SEND_EVERY_N_TICKS := 3  # 60 physics ticks/s -> 20 snapshots/s

# peer_id -> {"name": String, "pos": Vector2, "path": PackedVector2Array}
var players := {}
var _astar: AStarGrid2D
var _tick := 0


func _ready() -> void:
	_astar = WorldMap.make_astar()
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(Net.server_port())
	if err != OK:
		push_error("Could not start server on port %d (error %d)" % [Net.server_port(), err])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	Net.join_requested.connect(_on_join)
	Net.move_requested.connect(_on_move)
	Net.chat_requested.connect(_on_chat)
	print("Server listening on port ", Net.server_port())


func _on_join(id: int, player_name: String) -> void:
	if players.has(id):
		return
	player_name = player_name.strip_edges().left(MAX_NAME_LENGTH)
	if player_name.is_empty():
		player_name = "Player%d" % (id % 1000)
	players[id] = {
		"name": player_name,
		"pos": WorldMap.cell_center(_random_open_cell()),
		"path": PackedVector2Array(),
		"last_chat": 0,
	}
	print("Player joined: ", player_name, " (", players.size(), " online)")


func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		print("Player left: ", players[id]["name"])
		players.erase(id)


func _on_move(id: int, target: Vector2) -> void:
	if not players.has(id) or not is_finite(target.x) or not is_finite(target.y):
		return
	var p: Dictionary = players[id]
	var from := WorldMap.world_to_cell(p["pos"])
	var to := WorldMap.nearest_open(WorldMap.world_to_cell(target))
	var path := _astar.get_point_path(from, to)
	if path.size() > 1:
		path.remove_at(0)  # skip the cell the player is already in
	p["path"] = path


func _on_chat(id: int, text: String) -> void:
	if not players.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - int(players[id]["last_chat"]) < CHAT_COOLDOWN_MSEC:
		return  # rate limit
	text = text.replace("\n", " ").replace("\r", " ").strip_edges().left(MAX_CHAT_LENGTH)
	if text.is_empty():
		return
	players[id]["last_chat"] = now
	print("[chat] ", players[id]["name"], ": ", text)
	Net.chat.rpc(id, text)


func _random_open_cell() -> Vector2i:
	while true:
		var c := Vector2i(randi_range(0, WorldMap.COLS - 1), randi_range(0, WorldMap.ROWS - 1))
		if not WorldMap.is_blocked(c):
			return c
	return Vector2i.ZERO


func _physics_process(delta: float) -> void:
	for id in players:
		_advance(players[id], SPEED * delta)
	_tick += 1
	if _tick % SEND_EVERY_N_TICKS == 0 and not players.is_empty():
		var state := {}
		for id in players:
			state[id] = {"pos": players[id]["pos"], "name": players[id]["name"]}
		Net.send_state.rpc(state)


func _advance(p: Dictionary, distance: float) -> void:
	var path: PackedVector2Array = p["path"]
	while distance > 0.0 and not path.is_empty():
		var to: Vector2 = path[0]
		var d: float = p["pos"].distance_to(to)
		if d <= distance:
			p["pos"] = to
			distance -= d
			path.remove_at(0)
		else:
			p["pos"] = p["pos"].move_toward(to, distance)
			distance = 0.0
	p["path"] = path
