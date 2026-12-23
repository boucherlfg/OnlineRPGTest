extends Node
## Shared networking autoload (/root/Net). Must exist on both client and
## server so that RPC node paths match.

const DEFAULT_PORT := 8080
# Published services are reachable at <name>.deraju.com.
const PRODUCTION_URL := "wss://onlinerpgtest-server.deraju.com"

signal join_requested(peer_id: int, player_name: String)
signal move_requested(peer_id: int, target: Vector2)
signal chat_requested(peer_id: int, text: String)
signal chop_requested(peer_id: int, cell: Vector2i)
signal break_requested(peer_id: int, cell: Vector2i)
signal boulder_hit_received(cell: Vector2i, hp: int)
signal boulder_broken_received(cell: Vector2i)
signal boulder_regrown_received(cell: Vector2i)
signal boulders_synced(broken: Array)
signal tree_hit_received(cell: Vector2i, hp: int)
signal tree_felled_received(cell: Vector2i)
signal tree_grown_received(cell: Vector2i)
signal trees_synced(felled: Array)
signal item_spawned_received(id: int, item: String, count: int, pos: Vector2)
signal item_updated_received(id: int, count: int)
signal item_removed_received(id: int)
signal items_synced(items: Dictionary)
signal inventory_received(slots: Array)
signal slot_move_requested(peer_id: int, from: int, to: int)
signal drop_requested(peer_id: int, slot: int, target: Vector2)
signal pickup_requested(peer_id: int, item_id: int)
signal notice_received(text: String)
signal pick_plant_requested(peer_id: int, plant_id: int)
signal plant_picked_received(plant_id: int)
signal plant_regrown_received(plant_id: int)
signal plants_synced(picked: Array)
signal attack_rabbit_requested(peer_id: int, rabbit_id: int)
signal craft_requested(peer_id: int, recipe_id: String)
signal place_requested(peer_id: int, slot: int, cell: Vector2i)
signal dismantle_requested(peer_id: int, cell: Vector2i)
signal structure_placed_received(cell: Vector2i, kind: String)
signal structure_removed_received(cell: Vector2i, kind: String)
signal structures_synced(floors: Array, objects: Dictionary)
signal rabbits_received(snapshot: Dictionary)
signal rabbit_hit_received(rabbit_id: int)
signal rabbit_died_received(rabbit_id: int, pos: Vector2)
signal state_received(state: Dictionary)
signal chat_received(peer_id: int, text: String)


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


## Client -> server: say something (shown above the player's head).
@rpc("any_peer", "call_remote", "reliable")
func say(text: String) -> void:
	if not multiplayer.is_server():
		return
	chat_requested.emit(multiplayer.get_remote_sender_id(), text)


## Server -> clients: a validated chat message from a player.
@rpc("authority", "call_remote", "reliable")
func chat(peer_id: int, text: String) -> void:
	chat_received.emit(peer_id, text)


## Client -> server: walk to a tree and chop it down.
@rpc("any_peer", "call_remote", "reliable")
func chop_tree(cell: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	chop_requested.emit(multiplayer.get_remote_sender_id(), cell)


## Server -> clients: a tree was hit (hp left) / felled / regrown.
@rpc("authority", "call_remote", "reliable")
func tree_hit(cell: Vector2i, hp: int) -> void:
	tree_hit_received.emit(cell, hp)


@rpc("authority", "call_remote", "reliable")
func tree_felled(cell: Vector2i) -> void:
	tree_felled_received.emit(cell)


@rpc("authority", "call_remote", "reliable")
func tree_grown(cell: Vector2i) -> void:
	tree_grown_received.emit(cell)


## Server -> one joining client: the trees that are currently felled.
@rpc("authority", "call_remote", "reliable")
func trees_sync(felled: Array) -> void:
	trees_synced.emit(felled)


## Server -> clients: a log appeared on the ground / was picked up or expired.
@rpc("authority", "call_remote", "reliable")
func item_spawned(id: int, item: String, count: int, pos: Vector2) -> void:
	item_spawned_received.emit(id, item, count, pos)


## Server -> clients: a pile on the ground changed size (partly picked up).
@rpc("authority", "call_remote", "reliable")
func item_updated(id: int, count: int) -> void:
	item_updated_received.emit(id, count)


@rpc("authority", "call_remote", "reliable")
func item_removed(id: int) -> void:
	item_removed_received.emit(id)


## Server -> one joining client: everything on the ground,
## {id: {"item": String, "count": int, "pos": Vector2}}.
@rpc("authority", "call_remote", "reliable")
func items_sync(items: Dictionary) -> void:
	items_synced.emit(items)


## Server -> one client: that player's inventory. Each slot is null or
## {"item": String, "count": int}.
@rpc("authority", "call_remote", "reliable")
func inventory(slots: Array) -> void:
	inventory_received.emit(slots)


## Client -> server: drag the stack in slot `from` onto slot `to`.
@rpc("any_peer", "call_remote", "reliable")
func move_slot(from: int, to: int) -> void:
	if not multiplayer.is_server():
		return
	slot_move_requested.emit(multiplayer.get_remote_sender_id(), from, to)


## Client -> server: drop the whole stack in `slot` on the floor, towards
## `target` (a world position; the server limits how far it can land).
@rpc("any_peer", "call_remote", "reliable")
func drop_item(slot: int, target: Vector2) -> void:
	if not multiplayer.is_server():
		return
	drop_requested.emit(multiplayer.get_remote_sender_id(), slot, target)


## Client -> server: walk to a pile on the ground and pick it up.
@rpc("any_peer", "call_remote", "reliable")
func pickup_item(item_id: int) -> void:
	if not multiplayer.is_server():
		return
	pickup_requested.emit(multiplayer.get_remote_sender_id(), item_id)


## Server -> one client: a short message for that player ("Inventory full").
@rpc("authority", "call_remote", "reliable")
func notice(text: String) -> void:
	notice_received.emit(text)


## Client -> server: walk to a boulder and break it.
@rpc("any_peer", "call_remote", "reliable")
func break_boulder(cell: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	break_requested.emit(multiplayer.get_remote_sender_id(), cell)


## Server -> clients: a boulder was hit (hp left) / broken / came back.
@rpc("authority", "call_remote", "reliable")
func boulder_hit(cell: Vector2i, hp: int) -> void:
	boulder_hit_received.emit(cell, hp)


@rpc("authority", "call_remote", "reliable")
func boulder_broken(cell: Vector2i) -> void:
	boulder_broken_received.emit(cell)


@rpc("authority", "call_remote", "reliable")
func boulder_regrown(cell: Vector2i) -> void:
	boulder_regrown_received.emit(cell)


## Server -> one joining client: the boulders that are currently broken.
@rpc("authority", "call_remote", "reliable")
func boulders_sync(broken: Array) -> void:
	boulders_synced.emit(broken)


## Client -> server: walk to a plant or flower in the meadow and pick it.
@rpc("any_peer", "call_remote", "reliable")
func pick_plant(plant_id: int) -> void:
	if not multiplayer.is_server():
		return
	pick_plant_requested.emit(multiplayer.get_remote_sender_id(), plant_id)


## Server -> clients: a plant/flower was picked / has grown back.
@rpc("authority", "call_remote", "reliable")
func plant_picked(plant_id: int) -> void:
	plant_picked_received.emit(plant_id)


@rpc("authority", "call_remote", "reliable")
func plant_regrown(plant_id: int) -> void:
	plant_regrown_received.emit(plant_id)


## Server -> one joining client: the plants/flowers that are currently picked.
@rpc("authority", "call_remote", "reliable")
func plants_sync(picked: Array) -> void:
	plants_synced.emit(picked)


## Client -> server: go and attack a rabbit.
@rpc("any_peer", "call_remote", "reliable")
func attack_rabbit(rabbit_id: int) -> void:
	if not multiplayer.is_server():
		return
	attack_rabbit_requested.emit(multiplayer.get_remote_sender_id(), rabbit_id)


## Server -> clients (20 times a second): every living rabbit,
## {id: {"pos": Vector2, "hp": int, "mode": 0 normal / 1 fleeing / 2 eating}}.
@rpc("authority", "call_remote", "unreliable_ordered")
func rabbit_state(snapshot: Dictionary) -> void:
	rabbits_received.emit(snapshot)


## Server -> clients: a rabbit was hit / died (for the flash and the puff).
@rpc("authority", "call_remote", "reliable")
func rabbit_hit(rabbit_id: int) -> void:
	rabbit_hit_received.emit(rabbit_id)


@rpc("authority", "call_remote", "reliable")
func rabbit_died(rabbit_id: int, pos: Vector2) -> void:
	rabbit_died_received.emit(rabbit_id, pos)


## Client -> server: craft one batch of a recipe (see scripts/recipes.gd).
@rpc("any_peer", "call_remote", "reliable")
func craft(recipe_id: String) -> void:
	if not multiplayer.is_server():
		return
	craft_requested.emit(multiplayer.get_remote_sender_id(), recipe_id)


## Client -> server: place the item in inventory `slot` on map tile `cell`
## (walking there first if needed).
@rpc("any_peer", "call_remote", "reliable")
func place_structure(slot: int, cell: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	place_requested.emit(multiplayer.get_remote_sender_id(), slot, cell)


## Client -> server: take down the wall/station on `cell` (or, if there is none,
## the floor) and get the item back.
@rpc("any_peer", "call_remote", "reliable")
func dismantle_structure(cell: Vector2i) -> void:
	if not multiplayer.is_server():
		return
	dismantle_requested.emit(multiplayer.get_remote_sender_id(), cell)


## Server -> clients: a structure was placed / removed. `kind` is "floor" or an
## object kind ("wall", "crafting_table", ...).
@rpc("authority", "call_remote", "reliable")
func structure_placed(cell: Vector2i, kind: String) -> void:
	structure_placed_received.emit(cell, kind)


@rpc("authority", "call_remote", "reliable")
func structure_removed(cell: Vector2i, kind: String) -> void:
	structure_removed_received.emit(cell, kind)


## Server -> one joining client: everything built so far.
@rpc("authority", "call_remote", "reliable")
func structures_sync(floors: Array, objects: Dictionary) -> void:
	structures_synced.emit(floors, objects)
