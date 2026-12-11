extends Node
## Shared networking autoload (/root/Net). Must exist on both client and
## server so that RPC node paths match.

const DEFAULT_PORT := 8080
# TODO: set to the public wss:// URL of the deployed game server.
const PRODUCTION_URL := "wss://onlinerpgtest-server.fly.dev"

signal input_received(peer_id: int, dir: Vector2)
signal state_received(state: Dictionary)


func server_port() -> int:
	var env := OS.get_environment("PORT")
	return int(env) if env.is_valid_int() else DEFAULT_PORT


## URL the web client connects to. Uses a local server when the page itself
## is served from localhost, otherwise the deployed production server.
func server_url() -> String:
	if OS.has_feature("web"):
		var host = JavaScriptBridge.eval("window.location.hostname")
		if host == "localhost" or host == "127.0.0.1":
			return "ws://localhost:%d" % DEFAULT_PORT
	return PRODUCTION_URL


## Client -> server: the player's desired movement direction.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func send_input(dir: Vector2) -> void:
	if not multiplayer.is_server():
		return
	input_received.emit(multiplayer.get_remote_sender_id(), dir)


## Server -> clients: snapshot of the world ({peer_id: Vector2 position}).
@rpc("authority", "call_remote", "unreliable_ordered")
func send_state(state: Dictionary) -> void:
	state_received.emit(state)
