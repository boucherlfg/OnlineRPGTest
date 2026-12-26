extends Node
## Authoritative headless game server. Run with:
##   godot --headless --path . res://scenes/server.tscn

const WorldMap = preload("res://scripts/world_map.gd")
const Items = preload("res://scripts/items.gd")
const Meadow = preload("res://scripts/meadow.gd")
const Recipes = preload("res://scripts/recipes.gd")
const Structures = preload("res://scripts/structures.gd")
const Tools = preload("res://scripts/tools.gd")

const SPEED := 220.0
const MAX_NAME_LENGTH := 16
const MAX_CHAT_LENGTH := 80
const CHAT_COOLDOWN_MSEC := 700
const SEND_EVERY_N_TICKS := 3  # 60 physics ticks/s -> 20 snapshots/s
const TREE_HP := 3             # axe hits to fell a tree
const CHOP_INTERVAL := 0.9     # seconds per hit
const REGROW_TIME := 45.0      # seconds until a felled tree regrows
const LOGS_PER_TREE := 2
const BOULDER_HP := 4           # hits to break a boulder
const BOULDER_REGROW_TIME := 90.0
const ROCKS_PER_BOULDER := 3
const FLINT_SHED_CHANCE := 0.2   # one boulder shed in five is a piece of flint (so early tools can be made from what lies about)
const MAX_GROUND_FLINT := 12
const FLINT_CHANCE := 0.35       # a plain boulder sometimes drops a piece of flint when destroyed
const DIAMOND_CHANCE := 0.12     # a coal boulder rarely hides a diamond
const PLANT_REGROW_TIME := 120.0  # picked plants and flowers grow back after this
const BUILD_REACH := 130.0          # how close you must be to place/dismantle (about 3 tiles)
const BUILD_CLEARANCE := 30.0       # no walls/stations on a tile with a player, rabbit or item this close to its centre
const RABBIT_COUNT := 16
const RABBIT_LEASH := 400.0         # 10 tiles ("10 m"): a rabbit never strays farther than this from its spawn point
const RABBIT_HP := 3
const RABBIT_WANDER_SPEED := 60.0
const RABBIT_FLEE_SPEED := 200.0    # a bit slower than a player (220), so a chase can succeed
const RABBIT_FLEE_TIME := 3.0       # seconds a rabbit keeps running after being hit
const RABBIT_RESPAWN_TIME := 60.0
const RABBIT_HUNGER_MIN := 20.0     # a rabbit looks for a plant to eat every 20-40 s
const RABBIT_HUNGER_MAX := 40.0
const RABBIT_EAT_TIME := 1.2
const RABBIT_ATTACK_RANGE := 40.0   # how close a player must be to hit a rabbit
const RABBIT_ATTACK_INTERVAL := 0.6
const PICKUP_RADIUS := 26.0     # how close you must be to take a pile you clicked
const LOG_LIFETIME := 120.0    # unclaimed logs vanish after this long
const BRANCH_FIRST_MIN := 20.0      # nothing sheds sooner than this after the server starts, a
const BRANCH_FIRST_MAX := 60.0      # player joins an empty server, or (for one tree) it regrows
const BRANCH_INTERVAL_MIN := 60.0   # after that, a standing tree sheds a branch every 60-180 s
const BRANCH_INTERVAL_MAX := 180.0
const MAX_GROUND_BRANCHES := 40     # cap so the forest floor can't fill up
const ROCK_INTERVAL_MIN := 30.0     # a standing boulder sheds a rock every 30-90 s
const ROCK_INTERVAL_MAX := 90.0
const MAX_GROUND_ROCKS := 40        # same idea for rocks
const SHED_RADIUS_MIN := 48.0       # shed items land this far from the trunk/boulder...
const SHED_RADIUS_MAX := 100.0      # ...and no farther
const DROP_MIN_DISTANCE := 56.0  # dropped items land this far from you (not on your feet)...
const DROP_MAX_DISTANCE := 96.0  # ...and no farther than this

# peer_id -> {"name", "pos", "path", "last_chat", "chop_cell" (Vector2i or
# null), "place_order" ({"slot", "cell"} or null), "dismantle_cell" (Vector2i or null), "pickup_plant" (meadow id or null), "attack_rabbit" (rabbit id or null), "rabbit_replan", "chop_kind" ("tree" or "boulder"), "chop_timer", "chopping", "pickup_item" (ground item id or null), "inventory" (Items.SLOTS entries, each
# null or {"item", "count"})}
var players := {}
var _tree_hp := {}  # standing tree cell -> hits left
var _regrow := {}   # felled tree cell -> seconds until it regrows
var _boulder_hp := {}      # intact boulder cell -> hits left
var _boulder_regrow := {}  # broken boulder cell -> seconds until it is back
var _plant_regrow := {}    # picked plant/flower id (see Meadow) -> seconds until it grows back
var _rabbits := {}         # rabbit id -> {"pos", "spawn", "hp", "state", "timer", "path", "hunger", ...}
var _rabbit_spawns := {}   # rabbit id -> its permanent spawn point
var _rabbit_respawn := {}  # dead rabbit id -> seconds until it is back
var _rabbit_claims := {}   # plant id -> id of the rabbit walking to / eating it
var _branch_timer := {}  # standing tree cell -> seconds until it sheds a branch
var _rock_timer := {}    # standing boulder cell -> seconds until it sheds a rock
var _items := {}    # ground item id -> {"item", "count", "pos", "age"}
var _next_item_id := 1
var _astar: AStarGrid2D
var _tick := 0


func _ready() -> void:
	_astar = WorldMap.make_astar()
	for cell in WorldMap.boulders():
		_boulder_hp[cell] = BOULDER_HP
		_rock_timer[cell] = _initial_rock_delay()
	for cell in WorldMap.trees():
		_tree_hp[cell] = TREE_HP
		_branch_timer[cell] = _initial_branch_delay()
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
	Net.chop_requested.connect(_on_chop)
	Net.break_requested.connect(_on_break)
	Net.slot_move_requested.connect(_on_slot_move)
	Net.drop_requested.connect(_on_drop)
	Net.pickup_requested.connect(_on_pickup)
	Net.pick_plant_requested.connect(_on_pick_plant)
	Net.attack_rabbit_requested.connect(_on_attack_rabbit)
	Net.craft_requested.connect(_on_craft)
	Net.place_requested.connect(_on_place)
	Net.dismantle_requested.connect(_on_dismantle)
	for rabbit_id in RABBIT_COUNT:
		_rabbit_spawns[rabbit_id] = WorldMap.cell_center(_random_open_cell())
		_spawn_rabbit(rabbit_id)
	print("Server listening on port ", Net.server_port())


func _broadcast_possible() -> bool:
	return not multiplayer.get_peers().is_empty()


func _on_join(id: int, player_name: String) -> void:
	if players.has(id):
		return
	player_name = player_name.strip_edges().left(MAX_NAME_LENGTH)
	if player_name.is_empty():
		player_name = "Player%d" % (id % 1000)
	if players.is_empty():
		_reset_shed_timers()  # nobody was here: the world starts quiet again
	players[id] = {
		"name": player_name,
		"pos": WorldMap.cell_center(_random_open_cell()),
		"path": PackedVector2Array(),
		"last_chat": 0,
		"chop_cell": null,
		"chop_kind": "tree",
		"chop_timer": 0.0,
		"chopping": false,
		"pickup_item": null,
		"pickup_plant": null,
		"place_order": null,
		"dismantle_cell": null,
		"attack_rabbit": null,
		"rabbit_replan": 0.0,
		"inventory": _empty_inventory(),
	}
	Net.inventory.rpc_id(id, players[id]["inventory"])
	Net.trees_sync.rpc_id(id, _regrow.keys())
	Net.boulders_sync.rpc_id(id, _boulder_regrow.keys())
	Net.plants_sync.rpc_id(id, _plant_regrow.keys())
	Net.structures_sync.rpc_id(id, WorldMap.floors(), WorldMap.objects())
	var ground := {}
	for item_id in _items:
		var it: Dictionary = _items[item_id]
		ground[item_id] = {"item": it["item"], "count": it["count"], "pos": it["pos"]}
	Net.items_sync.rpc_id(id, ground)
	print("Player joined: ", player_name, " (", players.size(), " online)")


func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		print("Player left: ", players[id]["name"])
		players.erase(id)


func _stop_chopping(p: Dictionary) -> void:
	p["pickup_item"] = null  # any new order also cancels a pending pickup
	p["pickup_plant"] = null
	p["place_order"] = null
	p["dismantle_cell"] = null
	p["attack_rabbit"] = null
	p["chop_cell"] = null
	p["chopping"] = false
	p["chop_timer"] = 0.0


func _on_move(id: int, target: Vector2) -> void:
	if not players.has(id) or not is_finite(target.x) or not is_finite(target.y):
		return
	var p: Dictionary = players[id]
	_stop_chopping(p)
	var from := WorldMap.world_to_cell(p["pos"])
	var to := WorldMap.nearest_open(WorldMap.world_to_cell(target))
	var path := _astar.get_point_path(from, to)
	if path.size() > 1:
		path.remove_at(0)  # skip the cell the player is already in
	p["path"] = path


## Walk next to a standing tree and start chopping it.
func _on_chop(id: int, cell: Vector2i) -> void:
	if not players.has(id) or not _tree_hp.has(cell):
		return
	if Tools.best_power(players[id]["inventory"], "axe") == 0:
		Net.notice.rpc_id(id, Tools.MISSING["axe"])
		return
	_start_attack(id, cell, "tree")


## Walk next to a standing boulder and start breaking it.
func _on_break(id: int, cell: Vector2i) -> void:
	if not players.has(id) or not _boulder_hp.has(cell):
		return
	if Tools.best_power(players[id]["inventory"], "pickaxe") == 0:
		Net.notice.rpc_id(id, Tools.MISSING["pickaxe"])
		return
	_start_attack(id, cell, "boulder")


## Walk to a free cell next to `cell` and start attacking it (tree or boulder).
func _start_attack(id: int, cell: Vector2i, kind: String) -> void:
	if not players.has(id):
		return
	var p: Dictionary = players[id]
	var from := WorldMap.world_to_cell(p["pos"])
	# Free cells around the target, nearest to the player first.
	var spots: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var n := cell + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and n.x >= 0 and n.y >= 0 \
					and n.x < WorldMap.COLS and n.y < WorldMap.ROWS \
					and not WorldMap.is_blocked(n):
				spots.append(n)
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return WorldMap.cell_center(a).distance_squared_to(p["pos"]) \
			< WorldMap.cell_center(b).distance_squared_to(p["pos"]))
	for spot in spots:
		var path := _astar.get_point_path(from, spot)
		if path.is_empty():
			continue  # unreachable, try the next spot
		if path.size() > 1:
			path.remove_at(0)
		_stop_chopping(p)
		p["path"] = path
		p["chop_cell"] = cell
		p["chop_kind"] = kind
		return


func _on_slot_move(id: int, from: int, to: int) -> void:
	if not players.has(id):
		return
	Items.move_slot(players[id]["inventory"], from, to)  # validates the indices
	# Always reply, so a client that guessed wrong gets corrected.
	Net.inventory.rpc_id(id, players[id]["inventory"])


## Drop the whole stack in a slot on the floor, a short way towards `target`.
func _on_drop(id: int, slot: int, target: Vector2) -> void:
	if not players.has(id) or slot < 0 or slot >= Items.SLOTS \
			or not is_finite(target.x) or not is_finite(target.y):
		return
	var inv: Array = players[id]["inventory"]
	var stack = inv[slot]
	if stack == null:
		return
	var from: Vector2 = players[id]["pos"]
	var dir := target - from
	if dir.length() < 1.0:
		dir = Vector2.DOWN
	var landing := from + dir.normalized() * clampf(dir.length(), DROP_MIN_DISTANCE, DROP_MAX_DISTANCE)
	var cell := WorldMap.nearest_open(WorldMap.world_to_cell(landing))  # not inside a tree
	if cell != WorldMap.world_to_cell(landing):
		landing = WorldMap.cell_center(cell)
	inv[slot] = null
	Net.inventory.rpc_id(id, inv)
	_spawn_item(stack["item"], stack["count"], landing)
	print(players[id]["name"], " dropped ", stack["count"], " ", stack["item"])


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
		_update_chopping(id, delta)
		_update_pickup(id)
		_update_plant_pickup(id)
		_update_rabbit_attack(id, delta)
		_update_building(id)
	_update_rabbits(delta)
	_update_regrowth(delta)
	_update_boulder_regrowth(delta)
	_update_plants(delta)
	_update_items(delta)
	_update_branches(delta)
	_update_rocks(delta)
	_tick += 1
	if _tick % SEND_EVERY_N_TICKS == 0 and not players.is_empty():
		var state := {}
		for id in players:
			var p: Dictionary = players[id]
			state[id] = {"pos": p["pos"], "name": p["name"], "chopping": p["chopping"]}
			if p["chopping"]:  # clients animate a dash towards the target, in time with the hits
				if p["attack_rabbit"] != null and _rabbits.has(p["attack_rabbit"]):
					state[id]["target"] = _rabbits[p["attack_rabbit"]]["pos"]
					state[id]["period"] = RABBIT_ATTACK_INTERVAL
				elif p["chop_cell"] != null:
					state[id]["target"] = WorldMap.cell_center(p["chop_cell"])
					state[id]["period"] = CHOP_INTERVAL
		Net.send_state.rpc(state)
		var rabbits := {}
		for rabbit_id in _rabbits:
			var r: Dictionary = _rabbits[rabbit_id]
			var mode := 0
			if r["state"] == "flee":
				mode = 1
			elif r["state"] == "eat":
				mode = 2
			rabbits[rabbit_id] = {"pos": r["pos"], "hp": r["hp"], "mode": mode}
		Net.rabbit_state.rpc(rabbits)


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


func _update_chopping(id: int, delta: float) -> void:
	var p: Dictionary = players[id]
	if p["chop_cell"] == null:
		return
	var target: Vector2i = p["chop_cell"]
	var kind: String = p["chop_kind"]
	var standing := _tree_hp.has(target) if kind == "tree" else _boulder_hp.has(target)
	if not standing:  # felled/broken by someone else meanwhile
		_stop_chopping(p)
		return
	if not p["path"].is_empty():
		p["chopping"] = false  # still walking to it
		return
	var here := WorldMap.world_to_cell(p["pos"])
	if maxi(absi(here.x - target.x), absi(here.y - target.y)) > 1:
		_stop_chopping(p)
		return
	p["chopping"] = true
	p["chop_timer"] += delta
	if p["chop_timer"] >= CHOP_INTERVAL:
		p["chop_timer"] -= CHOP_INTERVAL
		var tool_kind := "axe" if kind == "tree" else "pickaxe"
		if Tools.best_power(p["inventory"], tool_kind) == 0:  # dropped or lost the tool meanwhile
			Net.notice.rpc_id(id, Tools.MISSING[tool_kind])
			_stop_chopping(p)
			return
		if kind == "tree":
			_hit_tree(id, target)
		else:
			_hit_boulder(id, target)


func _hit_tree(id: int, tree: Vector2i) -> void:
	var hp: int = _tree_hp[tree] - Tools.best_power(players[id]["inventory"], "axe")  # iron fells a tree in 2 hits
	if hp > 0:
		_tree_hp[tree] = hp
		if _broadcast_possible():
			Net.tree_hit.rpc(tree, hp)
		return
	# Felled: it stops blocking movement, drops logs, and regrows later.
	_tree_hp.erase(tree)
	_regrow[tree] = REGROW_TIME
	WorldMap.set_tree_alive(tree, false)
	_astar.set_point_solid(tree, false)
	print(players[id]["name"], " felled a tree")
	if _broadcast_possible():
		Net.tree_felled.rpc(tree)
	_drop_around(tree, "log", LOGS_PER_TREE)
	for pid in players:  # anyone else chopping it stops
		if players[pid]["chop_cell"] == tree:
			_stop_chopping(players[pid])


func _update_regrowth(delta: float) -> void:
	for tree in _regrow.keys():
		_regrow[tree] -= delta
		if _regrow[tree] > 0.0:
			continue
		var centre := WorldMap.cell_center(tree)
		var blocked := false
		for pid in players:  # don't regrow on top of a player
			if players[pid]["pos"].distance_to(centre) < WorldMap.CELL:
				blocked = true
		if blocked:
			_regrow[tree] = 3.0
			continue
		_regrow.erase(tree)
		_tree_hp[tree] = TREE_HP
		_branch_timer[tree] = randf_range(BRANCH_FIRST_MIN, BRANCH_FIRST_MAX)
		WorldMap.set_tree_alive(tree, true)
		_astar.set_point_solid(tree, true)
		if _broadcast_possible():
			Net.tree_grown.rpc(tree)


## Drop `count` single items of `item` on free cells around `origin`
## (a felled tree drops logs, a broken boulder drops rocks).
func _drop_around(origin: Vector2i, item: String, count: int) -> void:
	var spots: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var n := origin + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and n.x >= 0 and n.y >= 0 \
					and n.x < WorldMap.COLS and n.y < WorldMap.ROWS \
					and not WorldMap.is_blocked(n):
				spots.append(n)
	spots.shuffle()
	for i in count:
		var cell: Vector2i = spots[i % spots.size()] if not spots.is_empty() else origin
		var pos := WorldMap.cell_center(cell) + Vector2(randf_range(-8.0, 8.0), randf_range(-6.0, 10.0))
		_spawn_item(item, 1, pos)


func _hit_boulder(id: int, cell: Vector2i) -> void:
	var hp: int = _boulder_hp[cell] - Tools.best_power(players[id]["inventory"], "pickaxe")  # iron breaks twice as fast
	if hp > 0:
		_boulder_hp[cell] = hp
		if _broadcast_possible():
			Net.boulder_hit.rpc(cell, hp)
		return
	# Broken: it stops blocking movement, drops rocks, and comes back later.
	_boulder_hp.erase(cell)
	_boulder_regrow[cell] = BOULDER_REGROW_TIME
	WorldMap.set_boulder_alive(cell, false)
	_astar.set_point_solid(cell, false)
	print(players[id]["name"], " broke a boulder")
	if _broadcast_possible():
		Net.boulder_broken.rpc(cell)
	_drop_boulder_loot(cell)
	for pid in players:  # anyone else breaking it stops
		if players[pid]["chop_cell"] == cell and players[pid]["chop_kind"] == "boulder":
			_stop_chopping(players[pid])


## What a broken boulder leaves behind, by kind:
## plain: 3 rocks, sometimes flint; iron-rich: 2 rocks + 2-3 iron;
## coal-rich: 2 rocks + 2-3 coal, rarely a diamond.
func _drop_boulder_loot(cell: Vector2i) -> void:
	match WorldMap.boulder_kind(cell):
		"iron":
			_drop_around(cell, "rock", 2)
			_drop_around(cell, "iron", randi_range(2, 3))
		"coal":
			_drop_around(cell, "rock", 2)
			_drop_around(cell, "coal", randi_range(2, 3))
			if randf() < DIAMOND_CHANCE:
				_drop_around(cell, "diamond", 1)
		_:
			_drop_around(cell, "rock", ROCKS_PER_BOULDER)
			if randf() < FLINT_CHANCE:
				_drop_around(cell, "flint", 1)


func _update_boulder_regrowth(delta: float) -> void:
	for cell in _boulder_regrow.keys():
		_boulder_regrow[cell] -= delta
		if _boulder_regrow[cell] > 0.0:
			continue
		var centre := WorldMap.cell_center(cell)
		var occupied := false
		for pid in players:  # don't come back on top of a player
			if players[pid]["pos"].distance_to(centre) < WorldMap.CELL:
				occupied = true
		if occupied:
			_boulder_regrow[cell] = 3.0
			continue
		_boulder_regrow.erase(cell)
		_boulder_hp[cell] = BOULDER_HP
		_rock_timer[cell] = randf_range(BRANCH_FIRST_MIN, BRANCH_FIRST_MAX)
		WorldMap.set_boulder_alive(cell, true)
		_astar.set_point_solid(cell, true)
		if _broadcast_possible():
			Net.boulder_regrown.rpc(cell)


## Standing trees drop a branch on the ground around them every now and then.
func _update_branches(delta: float) -> void:
	if players.is_empty():
		return  # nobody around: nothing sheds, so the ground doesn't fill up unseen
	for tree in _tree_hp.keys():  # standing trees only
		_branch_timer[tree] -= delta
		if _branch_timer[tree] <= 0.0:
			_branch_timer[tree] = randf_range(BRANCH_INTERVAL_MIN, BRANCH_INTERVAL_MAX)
			if _shed_item(tree, "branch", MAX_GROUND_BRANCHES) and _broadcast_possible():
				Net.tree_hit.rpc(tree, _tree_hp[tree])  # the tree shakes as the branch falls


## Standing boulders drop a rock on the ground around them now and then.
func _update_rocks(delta: float) -> void:
	if players.is_empty():
		return
	for cell in _boulder_hp.keys():  # intact boulders only
		_rock_timer[cell] -= delta
		if _rock_timer[cell] <= 0.0:
			_rock_timer[cell] = randf_range(ROCK_INTERVAL_MIN, ROCK_INTERVAL_MAX)
			var shed := "flint" if randf() < FLINT_SHED_CHANCE else "rock"
			var cap := MAX_GROUND_FLINT if shed == "flint" else MAX_GROUND_ROCKS
			if _shed_item(cell, shed, cap) and _broadcast_possible():
				Net.boulder_hit.rpc(cell, _boulder_hp[cell])  # the boulder shakes as the rock falls


func _reset_shed_timers() -> void:
	for tree in _tree_hp.keys():
		_branch_timer[tree] = _initial_branch_delay()
	for cell in _boulder_hp.keys():
		_rock_timer[cell] = _initial_rock_delay()


## First shed of a tree: never before BRANCH_FIRST_MIN, then spread over the
## first few minutes so branches trickle in instead of all appearing at once.
func _initial_branch_delay() -> float:
	return randf_range(BRANCH_FIRST_MIN, BRANCH_INTERVAL_MAX)


## Same for a boulder's first rock: not before BRANCH_FIRST_MIN, spread out.
func _initial_rock_delay() -> float:
	return randf_range(BRANCH_FIRST_MIN, ROCK_INTERVAL_MAX)


## Drop one `item` on a free tile in the ring around `origin_cell`, unless
## `cap` of them already lie on the ground. Returns whether one was dropped.
func _shed_item(origin_cell: Vector2i, item: String, cap: int) -> bool:
	var on_ground := 0
	for item_id in _items:
		if _items[item_id]["item"] == item:
			on_ground += 1
	if on_ground >= cap:
		return false
	var origin := WorldMap.cell_center(origin_cell)
	for attempt in 8:  # find a free spot in the ring
		var pos := origin + Vector2.from_angle(randf() * TAU) * randf_range(SHED_RADIUS_MIN, SHED_RADIUS_MAX)
		if pos.x < 8.0 or pos.y < 8.0 or pos.x > WorldMap.SIZE.x - 8.0 or pos.y > WorldMap.SIZE.y - 8.0:
			continue
		if WorldMap.is_blocked(WorldMap.world_to_cell(pos)):
			continue  # don't land inside a tree or boulder
		_spawn_item(item, 1, pos)
		return true
	return false


## Put an item pile on the ground.
func _spawn_item(item: String, count: int, pos: Vector2) -> void:
	var item_id := _next_item_id
	_next_item_id += 1
	_items[item_id] = {"item": item, "count": count, "pos": pos, "age": 0.0}
	if _broadcast_possible():
		Net.item_spawned.rpc(item_id, item, count, pos)


## Unclaimed piles expire. (Picking up is done by clicking: see _on_pickup.)
func _update_items(delta: float) -> void:
	for item_id in _items.keys():
		_items[item_id]["age"] += delta
		if _items[item_id]["age"] >= LOG_LIFETIME:
			_remove_item(item_id)


func _remove_item(item_id: int) -> void:
	_items.erase(item_id)
	if _broadcast_possible():
		Net.item_removed.rpc(item_id)


## The player clicked a pile: walk to it, and take it on arrival.
func _on_pickup(id: int, item_id: int) -> void:
	if not players.has(id) or not _items.has(item_id):
		return
	var p: Dictionary = players[id]
	var item_pos: Vector2 = _items[item_id]["pos"]
	var from := WorldMap.world_to_cell(p["pos"])
	var to := WorldMap.nearest_open(WorldMap.world_to_cell(item_pos))
	var path := _astar.get_point_path(from, to)
	if path.is_empty():
		return  # unreachable
	if path.size() > 1:
		path.remove_at(0)
	path.append(item_pos)  # finish exactly on the pile
	_stop_chopping(p)
	p["path"] = path
	p["pickup_item"] = item_id


## The player clicked a plant or flower in the meadow: walk to it and pick it.
func _on_pick_plant(id: int, plant_id: int) -> void:
	var pickables := Meadow.pickables()
	if not players.has(id) or plant_id < 0 or plant_id >= pickables.size() or _plant_regrow.has(plant_id):
		return
	var p: Dictionary = players[id]
	var plant_pos: Vector2 = pickables[plant_id]["pos"]
	if WorldMap.is_blocked(WorldMap.world_to_cell(plant_pos)):
		return  # built over
	var from := WorldMap.world_to_cell(p["pos"])
	var to := WorldMap.nearest_open(WorldMap.world_to_cell(plant_pos))
	var path := _astar.get_point_path(from, to)
	if path.is_empty():
		return  # unreachable
	if path.size() > 1:
		path.remove_at(0)
	path.append(plant_pos)  # finish right on it
	_stop_chopping(p)
	p["path"] = path
	p["pickup_plant"] = plant_id


func _update_plant_pickup(id: int) -> void:
	var p: Dictionary = players[id]
	if p["pickup_plant"] == null:
		return
	var plant_id: int = p["pickup_plant"]
	if _plant_regrow.has(plant_id):  # someone else got there first
		p["pickup_plant"] = null
		return
	var plant: Dictionary = Meadow.pickables()[plant_id]
	if p["pos"].distance_to(plant["pos"]) > PICKUP_RADIUS:
		if p["path"].is_empty():
			p["pickup_plant"] = null  # stopped short: give up
		return
	p["pickup_plant"] = null
	var inv: Array = p["inventory"]
	if not _has_room(inv, plant["item"]):
		Net.notice.rpc_id(id, "Inventory full")
		return
	_add_item(inv, plant["item"], 1)
	Net.inventory.rpc_id(id, inv)
	_plant_regrow[plant_id] = PLANT_REGROW_TIME
	print(p["name"], " picked a ", plant["item"])
	if _broadcast_possible():
		Net.plant_picked.rpc(plant_id)


func _update_plants(delta: float) -> void:
	for plant_id in _plant_regrow.keys():
		_plant_regrow[plant_id] -= delta
		if _plant_regrow[plant_id] <= 0.0:
			_plant_regrow.erase(plant_id)
			if _broadcast_possible():
				Net.plant_regrown.rpc(plant_id)


func _update_pickup(id: int) -> void:
	var p: Dictionary = players[id]
	if p["pickup_item"] == null:
		return
	var item_id: int = p["pickup_item"]
	if not _items.has(item_id):  # taken by someone else or expired
		p["pickup_item"] = null
		return
	var item: Dictionary = _items[item_id]
	if p["pos"].distance_to(item["pos"]) > PICKUP_RADIUS:
		if p["path"].is_empty():
			p["pickup_item"] = null  # stopped short (blocked): give up
		return
	p["pickup_item"] = null
	var inv: Array = p["inventory"]
	if not _has_room(inv, item["item"]):
		Net.notice.rpc_id(id, "Inventory full")
		return
	var taken := _add_item(inv, item["item"], item["count"])  # as much as fits
	item["count"] -= taken
	Net.inventory.rpc_id(id, inv)
	print(p["name"], " picked up ", taken, " ", item["item"])
	if item["count"] > 0:  # inventory filled up part-way
		Net.notice.rpc_id(id, "Inventory full")
		if _broadcast_possible():
			Net.item_updated.rpc(item_id, item["count"])
	else:
		_remove_item(item_id)


## Craft one batch of a recipe: all-or-nothing. The ingredients are taken and
## the product added on a copy of the inventory, which only replaces the real
## one if everything worked, so a failed craft never costs anything.
func _on_craft(id: int, recipe_id: String) -> void:
	if not players.has(id):
		return
	var recipe := Recipes.find(recipe_id)
	if recipe.is_empty():
		return
	var p: Dictionary = players[id]
	var station: String = recipe["station"]
	if station != "" and station not in Structures.nearby_kinds(WorldMap.objects(), p["pos"]):
		Net.notice.rpc_id(id, Structures.needs_text(station))
		return
	var inv: Array = p["inventory"].duplicate(true)
	for item in recipe["inputs"]:
		if not _take_from_inventory(inv, item, recipe["inputs"][item]):
			Net.notice.rpc_id(id, "Missing ingredients")
			Net.inventory.rpc_id(id, p["inventory"])  # resync the client's menu
			return
	var product: Dictionary = recipe["output"]
	if _add_item(inv, product["item"], product["count"]) < product["count"]:
		Net.notice.rpc_id(id, "Inventory full")
		return
	p["inventory"] = inv
	Net.inventory.rpc_id(id, inv)
	print(p["name"], " crafted ", product["count"], " ", product["item"])


## Take `amount` of `item` out of an inventory (from any stacks). Returns false,
## changing nothing, if there is not enough.
func _take_from_inventory(inv: Array, item: String, amount: int) -> bool:
	var have := 0
	for slot in inv:
		if slot != null and slot["item"] == item:
			have += slot["count"]
	if have < amount:
		return false
	var left := amount
	for i in inv.size():
		var slot = inv[i]
		if slot != null and slot["item"] == item and left > 0:
			var take := mini(left, slot["count"])
			slot["count"] -= take
			left -= take
			if slot["count"] == 0:
				inv[i] = null
	return true


func _empty_inventory() -> Array:
	var slots := []
	slots.resize(Items.SLOTS)  # filled with null
	return slots


## Is there a slot that can take one more of `item` (matching stack or empty)?
func _has_room(inv: Array, item: String) -> bool:
	for slot in inv:
		if slot == null or (slot["item"] == item and slot["count"] < Items.max_stack(item)):
			return true
	return false


## Add `amount` of `item`, topping up stacks first. Returns how many fit.
func _add_item(inv: Array, item: String, amount: int) -> int:
	var left := amount
	for i in inv.size():  # existing stacks first
		var slot = inv[i]
		if slot != null and slot["item"] == item and left > 0:
			var add := mini(left, Items.max_stack(item) - slot["count"])
			slot["count"] += add
			left -= add
	for i in inv.size():  # then empty slots
		if inv[i] == null and left > 0:
			var add := mini(left, Items.max_stack(item))
			inv[i] = {"item": item, "count": add}
			left -= add
	return amount - left


# --- Rabbits -----------------------------------------------------------------
# States: "idle" (standing), "wander" (walking to a random spot), "to_plant"
# (walking to a plant it wants), "eat" (eating it), "flee" (running from the
# player who hit it). Rabbits never go farther than RABBIT_LEASH from their
# spawn point, and only simulate while somebody is online.

func _spawn_rabbit(rabbit_id: int) -> void:
	var spawn: Vector2 = _rabbit_spawns[rabbit_id]
	if WorldMap.is_blocked(WorldMap.world_to_cell(spawn)):  # something was built there
		spawn = WorldMap.cell_center(WorldMap.nearest_open(WorldMap.world_to_cell(spawn)))
		_rabbit_spawns[rabbit_id] = spawn
	_rabbits[rabbit_id] = {
		"pos": spawn, "spawn": spawn, "hp": RABBIT_HP,
		"state": "idle", "timer": randf_range(0.5, 3.0), "path": PackedVector2Array(),
		"hunger": randf_range(RABBIT_HUNGER_MIN, RABBIT_HUNGER_MAX),
		"plant": -1, "flee_from": Vector2.ZERO, "flee_timer": 0.0, "replan": 0.0,
	}


func _update_rabbits(delta: float) -> void:
	if players.is_empty():
		return
	for rabbit_id in _rabbit_respawn.keys():
		_rabbit_respawn[rabbit_id] -= delta
		if _rabbit_respawn[rabbit_id] <= 0.0:
			_rabbit_respawn.erase(rabbit_id)
			_spawn_rabbit(rabbit_id)
	for rabbit_id in _rabbits.keys():
		var r: Dictionary = _rabbits[rabbit_id]
		r["hunger"] -= delta
		match r["state"]:
			"idle":
				r["timer"] -= delta
				if r["timer"] <= 0.0:
					if r["hunger"] <= 0.0 and _rabbit_go_eat(rabbit_id, r):
						pass
					else:
						_rabbit_wander(r)
			"wander":
				_rabbit_move(r, RABBIT_WANDER_SPEED * delta)
				if r["path"].is_empty():
					_rabbit_idle(r, randf_range(1.5, 4.0))
			"to_plant":
				_rabbit_move(r, RABBIT_WANDER_SPEED * delta)
				if r["path"].is_empty():
					if _plant_regrow.has(r["plant"]):  # eaten or picked meanwhile
						_rabbit_release_plant(rabbit_id, r)
						_rabbit_idle(r, 1.0)
					else:
						r["state"] = "eat"
						r["timer"] = RABBIT_EAT_TIME
			"eat":
				r["timer"] -= delta
				if r["timer"] <= 0.0:
					_rabbit_finish_eating(rabbit_id, r)
			"flee":
				r["flee_timer"] -= delta
				r["replan"] -= delta
				if r["flee_timer"] <= 0.0:
					_rabbit_idle(r, 1.0)
				else:
					if r["replan"] <= 0.0 or r["path"].is_empty():
						_rabbit_flee_path(r)
						r["replan"] = 0.5
					_rabbit_move(r, RABBIT_FLEE_SPEED * delta)


func _rabbit_idle(r: Dictionary, seconds: float) -> void:
	r["state"] = "idle"
	r["timer"] = seconds
	r["path"] = PackedVector2Array()


## Walk along the rabbit's path, never leaving the leash circle.
func _rabbit_move(r: Dictionary, distance: float) -> void:
	_advance(r, distance)
	var offset: Vector2 = r["pos"] - r["spawn"]
	if offset.length() > RABBIT_LEASH:
		r["pos"] = r["spawn"] + offset.limit_length(RABBIT_LEASH)


## A path to the cell of `to` (a world point), or an empty one if unreachable.
func _rabbit_path_to(r: Dictionary, to: Vector2) -> PackedVector2Array:
	var path := _astar.get_point_path(WorldMap.world_to_cell(r["pos"]), WorldMap.world_to_cell(to))
	if path.size() > 1:
		path.remove_at(0)  # the cell it is already in
	return path


func _rabbit_wander(r: Dictionary) -> void:
	for attempt in 6:
		var target: Vector2 = r["spawn"] + Vector2.from_angle(randf() * TAU) * randf_range(40.0, RABBIT_LEASH)
		var cell := WorldMap.world_to_cell(target)
		if WorldMap.is_blocked(cell):
			continue
		var path := _rabbit_path_to(r, WorldMap.cell_center(cell))
		if not path.is_empty():
			r["path"] = path
			r["state"] = "wander"
			return
	_rabbit_idle(r, randf_range(1.0, 3.0))


## The best escape: of a few spots inside the leash, the one farthest from the attacker.
func _rabbit_flee_path(r: Dictionary) -> void:
	var best := PackedVector2Array()
	var best_d := -1.0
	for attempt in 8:
		var target: Vector2 = r["spawn"] + Vector2.from_angle(randf() * TAU) * randf_range(0.0, RABBIT_LEASH)
		var cell := WorldMap.world_to_cell(target)
		if WorldMap.is_blocked(cell):
			continue
		var d: float = WorldMap.cell_center(cell).distance_to(r["flee_from"])
		if d <= best_d:
			continue
		var path := _rabbit_path_to(r, WorldMap.cell_center(cell))
		if not path.is_empty():
			best = path
			best_d = d
	if not best.is_empty():
		r["path"] = best


## Hungry: walk to the nearest plant or flower inside the leash that nobody else has claimed.
func _rabbit_go_eat(rabbit_id: int, r: Dictionary) -> bool:
	var best := -1
	var best_d := INF
	for plant in Meadow.pickables():
		var plant_id: int = plant["id"]
		if _plant_regrow.has(plant_id) or _rabbit_claims.has(plant_id):
			continue
		if plant["pos"].distance_to(r["spawn"]) > RABBIT_LEASH:
			continue
		if WorldMap.is_blocked(WorldMap.world_to_cell(plant["pos"])):
			continue  # under a wall or station
		var d: float = plant["pos"].distance_to(r["pos"])
		if d < best_d:
			best = plant_id
			best_d = d
	if best < 0:
		return false
	var plant_pos: Vector2 = Meadow.pickables()[best]["pos"]
	var path := _rabbit_path_to(r, plant_pos)
	if path.is_empty() and WorldMap.world_to_cell(r["pos"]) != WorldMap.world_to_cell(plant_pos):
		return false  # unreachable
	path.append(plant_pos)
	r["path"] = path
	r["plant"] = best
	r["state"] = "to_plant"
	_rabbit_claims[best] = rabbit_id
	return true


func _rabbit_release_plant(rabbit_id: int, r: Dictionary) -> void:
	if r["plant"] >= 0 and _rabbit_claims.get(r["plant"], -1) == rabbit_id:
		_rabbit_claims.erase(r["plant"])
	r["plant"] = -1


## Finished chewing: the plant is gone for everyone and regrows like a picked one.
func _rabbit_finish_eating(rabbit_id: int, r: Dictionary) -> void:
	var plant_id: int = r["plant"]
	if plant_id >= 0 and not _plant_regrow.has(plant_id):
		_plant_regrow[plant_id] = PLANT_REGROW_TIME
		if _broadcast_possible():
			Net.plant_picked.rpc(plant_id)
	_rabbit_release_plant(rabbit_id, r)
	r["hunger"] = randf_range(RABBIT_HUNGER_MIN, RABBIT_HUNGER_MAX)
	_rabbit_idle(r, randf_range(1.5, 3.0))


## --- player vs rabbit

func _on_attack_rabbit(id: int, rabbit_id: int) -> void:
	if not players.has(id) or not _rabbits.has(rabbit_id):
		return
	var p: Dictionary = players[id]
	_stop_chopping(p)  # also cancels any other order
	p["path"] = PackedVector2Array()
	p["attack_rabbit"] = rabbit_id
	p["rabbit_replan"] = 0.0


## Chase the rabbit, and hit it every RABBIT_ATTACK_INTERVAL while in range.
func _update_rabbit_attack(id: int, delta: float) -> void:
	var p: Dictionary = players[id]
	if p["attack_rabbit"] == null:
		return
	var rabbit_id: int = p["attack_rabbit"]
	if not _rabbits.has(rabbit_id):  # killed (by someone) or gone
		_stop_chopping(p)
		return
	var r: Dictionary = _rabbits[rabbit_id]
	if p["pos"].distance_to(r["pos"]) <= RABBIT_ATTACK_RANGE:
		p["path"] = PackedVector2Array()
		p["chopping"] = true
		p["chop_timer"] += delta
		if p["chop_timer"] >= RABBIT_ATTACK_INTERVAL:
			p["chop_timer"] -= RABBIT_ATTACK_INTERVAL
			_hit_rabbit(id, rabbit_id)
		return
	p["chopping"] = false  # too far: run after it
	p["chop_timer"] = 0.0
	p["rabbit_replan"] -= delta
	if p["rabbit_replan"] <= 0.0 or p["path"].is_empty():
		p["rabbit_replan"] = 0.35
		var path := _astar.get_point_path(WorldMap.world_to_cell(p["pos"]), WorldMap.world_to_cell(r["pos"]))
		if path.size() > 1:
			path.remove_at(0)
		p["path"] = path


func _hit_rabbit(attacker_id: int, rabbit_id: int) -> void:
	var r: Dictionary = _rabbits[rabbit_id]
	r["hp"] -= 1
	if _broadcast_possible():
		Net.rabbit_hit.rpc(rabbit_id)
	if r["hp"] <= 0:
		_kill_rabbit(attacker_id, rabbit_id)
		return
	_rabbit_release_plant(rabbit_id, r)
	r["state"] = "flee"  # it runs from the attacker for a few seconds
	r["flee_from"] = players[attacker_id]["pos"]
	r["flee_timer"] = RABBIT_FLEE_TIME
	r["replan"] = 0.0
	r["path"] = PackedVector2Array()


## A spot 18-32px from `pos` that is not inside a tree or boulder (or `pos` itself).
func _scatter_near(pos: Vector2) -> Vector2:
	for attempt in 8:
		var spot := pos + Vector2.from_angle(randf() * TAU) * randf_range(18.0, 32.0)
		if not WorldMap.is_blocked(WorldMap.world_to_cell(spot)):
			return spot
	return pos


func _kill_rabbit(attacker_id: int, rabbit_id: int) -> void:
	var r: Dictionary = _rabbits[rabbit_id]
	print(players[attacker_id]["name"], " killed a rabbit")
	_rabbit_release_plant(rabbit_id, r)
	# Loot: meat, 1-2 bones and 1-2 fur, scattered close together where it fell.
	_spawn_item("rabbit_meat", 1, r["pos"])
	_spawn_item("bone", randi_range(1, 2), _scatter_near(r["pos"]))
	_spawn_item("fur", randi_range(1, 2), _scatter_near(r["pos"]))
	if _broadcast_possible():
		Net.rabbit_died.rpc(rabbit_id, r["pos"])
	_rabbits.erase(rabbit_id)
	_rabbit_respawn[rabbit_id] = RABBIT_RESPAWN_TIME
	for pid in players:  # anyone chasing it stops right away
		if players[pid]["attack_rabbit"] == rabbit_id:
			_stop_chopping(players[pid])


# --- Building -----------------------------------------------------------------
# Each tile can hold a floor (walkable) and one object (wall/station: solid).
# The player walks within BUILD_REACH of the tile first, then the server checks
# everything again and places or dismantles it.

## Why `kind` can't be built on `cell` right now ("" if it can).
func _build_problem(kind: String, cell: Vector2i) -> String:
	if cell.x < 0 or cell.y < 0 or cell.x >= WorldMap.COLS or cell.y >= WorldMap.ROWS:
		return "Outside the map"
	if WorldMap.is_resource_site(cell) or WorldMap.is_wall(cell):
		return "Can't build here"
	if WorldMap.has_object(cell):
		return "Something is already built here"
	if kind == "floor":
		return "There is already a floor here" if WorldMap.has_floor(cell) else ""
	# A solid object: nobody (and nothing) may be standing in it.
	var centre := WorldMap.cell_center(cell)
	for pid in players:
		if players[pid]["pos"].distance_to(centre) < BUILD_CLEARANCE:
			return "Someone is standing there"
	for rabbit_id in _rabbits:
		if _rabbits[rabbit_id]["pos"].distance_to(centre) < BUILD_CLEARANCE:
			return "A rabbit is in the way"
	for item_id in _items:
		if _items[item_id]["pos"].distance_to(centre) < BUILD_CLEARANCE:
			return "Something is on the ground there"
	return ""


func _on_place(id: int, slot: int, cell: Vector2i) -> void:
	if not players.has(id) or slot < 0 or slot >= Items.SLOTS:
		return
	var stack = players[id]["inventory"][slot]
	if stack == null:
		return
	var kind := Structures.kind_for_item(stack["item"])
	if kind == "":
		return
	var problem := _build_problem(kind, cell)
	if problem != "":
		Net.notice.rpc_id(id, problem)
		return
	_stop_chopping(players[id])
	players[id]["place_order"] = {"slot": slot, "cell": cell}
	_walk_within_reach(players[id], cell, kind == "floor")


func _on_dismantle(id: int, cell: Vector2i) -> void:
	if not players.has(id) or not (WorldMap.has_object(cell) or WorldMap.has_floor(cell)):
		return
	_stop_chopping(players[id])
	players[id]["dismantle_cell"] = cell
	_walk_within_reach(players[id], cell, not WorldMap.has_object(cell))


## Start walking so the player ends up within BUILD_REACH of `cell` (nothing to do if already close).
func _walk_within_reach(p: Dictionary, cell: Vector2i, can_stand_on_it: bool) -> void:
	var centre := WorldMap.cell_center(cell)
	if p["pos"].distance_to(centre) <= BUILD_REACH:
		return
	var from := WorldMap.world_to_cell(p["pos"])
	var path := PackedVector2Array()
	if can_stand_on_it:
		path = _astar.get_point_path(from, cell)
	else:  # solid: stop beside it
		var spots: Array[Vector2i] = []
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var n := cell + Vector2i(dx, dy)
				if (dx != 0 or dy != 0) and n.x >= 0 and n.y >= 0 and n.x < WorldMap.COLS \
						and n.y < WorldMap.ROWS and not WorldMap.is_blocked(n):
					spots.append(n)
		spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return WorldMap.cell_center(a).distance_squared_to(p["pos"]) \
				< WorldMap.cell_center(b).distance_squared_to(p["pos"]))
		for spot in spots:
			path = _astar.get_point_path(from, spot)
			if not path.is_empty():
				break
	if path.size() > 1:
		path.remove_at(0)
	p["path"] = path


func _update_building(id: int) -> void:
	var p: Dictionary = players[id]
	var order = p["place_order"]
	var dismantle = p["dismantle_cell"]
	if order == null and dismantle == null:
		return
	var cell: Vector2i = order["cell"] if order != null else dismantle
	if p["pos"].distance_to(WorldMap.cell_center(cell)) > BUILD_REACH:
		if p["path"].is_empty():  # couldn't get close: give up
			p["place_order"] = null
			p["dismantle_cell"] = null
		return
	p["path"] = PackedVector2Array()  # stop walking: we are in reach
	p["place_order"] = null
	p["dismantle_cell"] = null
	if order != null:
		_do_place(id, order["slot"], order["cell"])
	else:
		_do_dismantle(id, dismantle)


func _do_place(id: int, slot: int, cell: Vector2i) -> void:
	var inv: Array = players[id]["inventory"]
	var stack = inv[slot]
	if stack == null:
		return
	var kind := Structures.kind_for_item(stack["item"])
	var problem := _build_problem(kind, cell) if kind != "" else "Can't place that"
	if problem != "":
		Net.notice.rpc_id(id, problem)
		return
	stack["count"] -= 1
	if stack["count"] <= 0:
		inv[slot] = null
	Net.inventory.rpc_id(id, inv)
	if kind == "floor":
		WorldMap.set_floor(cell, true)
	else:
		WorldMap.set_object(cell, kind)
		_astar.set_point_solid(cell, true)
		_clear_paths_through(cell)
	print(players[id]["name"], " placed a ", kind, " at ", cell)
	if _broadcast_possible():
		Net.structure_placed.rpc(cell, kind)


func _do_dismantle(id: int, cell: Vector2i) -> void:
	var kind := WorldMap.object_kind(cell)
	if kind != "":
		WorldMap.set_object(cell, "")
		_astar.set_point_solid(cell, false)
	elif WorldMap.has_floor(cell):
		kind = "floor"
		WorldMap.set_floor(cell, false)
	else:
		return
	var item := Structures.item_for_kind(kind)
	if _add_item(players[id]["inventory"], item, 1) < 1:
		_spawn_item(item, 1, WorldMap.cell_center(cell))  # inventory full: it falls on the ground
	Net.inventory.rpc_id(id, players[id]["inventory"])
	print(players[id]["name"], " dismantled a ", kind, " at ", cell)
	if _broadcast_possible():
		Net.structure_removed.rpc(cell, kind)


## A new solid object: anyone walking a path that crosses its tile stops instead of walking through it.
func _clear_paths_through(cell: Vector2i) -> void:
	var centre := WorldMap.cell_center(cell)
	for pid in players:
		var p: Dictionary = players[pid]
		for point in p["path"]:
			if point.distance_to(centre) < WorldMap.CELL * 0.75:
				p["path"] = PackedVector2Array()
				_stop_chopping(p)
				break
	for rabbit_id in _rabbits:
		var r: Dictionary = _rabbits[rabbit_id]
		for point in r["path"]:
			if point.distance_to(centre) < WorldMap.CELL * 0.75:
				_rabbit_release_plant(rabbit_id, r)
				_rabbit_idle(r, 0.5)
				break
