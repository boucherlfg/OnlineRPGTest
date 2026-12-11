extends Node
## Shared networking autoload (/root/Net). Must exist on both client and
## server so that RPC node paths match.

const DEFAULT_PORT := 8080
# TODO: set to the public wss:// URL of the deployed game server.
const PRODUCTION_URL := "wss://onlinerpgtest-server.fly.dev"

signal join_requested(peer_id: int, player_name: String)
signal move_requested(peer_id: int, target: Vector2)
signal state_received(state: Dictionary)


func server_port() -> int:
	var env := OS.get_environment("PORT")
	return int(env) if env.is_valid_int() else DEFAULT_PORT


## URL the web client connects to. Uses a local server when the page itself
## is served from localhost, otherwise the deployed production server.
func server_url() -> String:
	var override := OS.get_environment("SERVER_URL")
	if not override.is_empty():
		return override
	if OS.has_feature("web"):
		var host = JavaScriptBridge.eval("window.location.hostname")
		if host == "localhost" or host == "127.0.0.1":
			return "ws://localhost:%d" % DEFAULT_PORT
	return PRODUCTION_URL


## Client -> server: enter the world with a chosen name.
@rpc("any_peer", "call_remote", "reliable")
func join(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	join_requested.emit(multiplayer.get_remote_sender_id(), player_name)


## Client -> server: click-to-move target in world coordinates.
@rpc("any_peer", "call_remote", "reliable")
func move_to(target: Vector2) -> void:
	if not multiplayer.is_server():
		return
	move_requested.emit(multiplayer.get_remote_sender_id(), target)


## Server -> clients: snapshot {peer_id: {"pos": Vector2, "name": String}}.
@rpc("authority", "call_remote", "unreliable_ordered")
func send_state(state: Dictionary) -> void:
	state_received.emit(state)
