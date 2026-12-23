extends Node2D
## Web client: welcome window (pick a name, press Play), then click to move.

const WorldMap = preload("res://scripts/world_map.gd")
const Character = preload("res://scripts/character.gd")
const TreeSprite = preload("res://scripts/tree.gd")
const BoulderSprite = preload("res://scripts/boulder.gd")
const GroundItem = preload("res://scripts/ground_item.gd")
const Items = preload("res://scripts/items.gd")
const InventorySlot = preload("res://scripts/inventory_slot.gd")
const Ground = preload("res://scripts/ground.gd")
const Meadow = preload("res://scripts/meadow.gd")
const Rabbit = preload("res://scripts/rabbit.gd")
const CraftingMenu = preload("res://scripts/crafting_menu.gd")
const Structure = preload("res://scripts/structure.gd")
const Structures = preload("res://scripts/structures.gd")

const SIZE := 32.0
const UI_FONT := 28
const MAX_ATTEMPTS := 4  # connection tries (the server restarts on each deploy)
const RETRY_DELAY := 3.0

var status := ""
var targets := {}  # peer_id -> {"pos": Vector2, "name": String} from the server
var shown := {}    # peer_id -> interpolated position being drawn
var _chars := {}   # peer_id -> Character node
var _tree_nodes := {}  # tree cell -> TreeSprite
var _boulder_nodes := {}  # boulder cell -> BoulderSprite
var _rabbit_nodes := {}   # rabbit id -> Rabbit
var _rabbit_goals := {}   # rabbit id -> latest server position (the node eases towards it)
var _item_totals := {}  # item name -> how many the player carries (for +N popups)
var _slot_icons: Array[TextureRect] = []
var _slot_counts: Array[Label] = []
var _inv_bar: HBoxContainer
var _selected_slot := -1  # -1 = nothing selected (so taps just move/interact)
var _floor_nodes := {}   # cell -> Structure (floors)
var _object_nodes := {}  # cell -> Structure (walls, stations)
var _ghost: Structure  # preview of what would be placed
var _ghost_kind := ""
var _pointer := Vector2.ZERO  # last mouse/touch position, in screen (viewport) coordinates
var _sel_label: Label
var _slots: Array[InventorySlot] = []
var _inventory: Array = []  # last known inventory (server copy + local prediction)
var _log_nodes := {}  # item id -> GroundItem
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
var _ground: Node2D  # the Ground (plants/flowers can be picked)
var _chat_bar: HBoxContainer
var _crafting: PanelContainer
var _craft_button: Button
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
	_ground = Ground.new()
	add_child(_ground)
	_spawn_trees()
	_spawn_boulders()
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
	Net.boulder_hit_received.connect(_on_boulder_hit)
	Net.boulder_broken_received.connect(_on_boulder_broken)
	Net.boulder_regrown_received.connect(_on_boulder_regrown)
	Net.boulders_synced.connect(_on_boulders_synced)
	Net.item_spawned_received.connect(_on_item_spawned)
	Net.item_removed_received.connect(_on_item_removed)
	Net.items_synced.connect(_on_items_synced)
	Net.item_updated_received.connect(_on_item_updated)
	Net.inventory_received.connect(_on_inventory)
	Net.notice_received.connect(_on_notice)
	Net.rabbits_received.connect(_on_rabbits)
	Net.rabbit_hit_received.connect(func(id: int) -> void:
		if _rabbit_nodes.has(id):
			_rabbit_nodes[id].hurt())
	Net.rabbit_died_received.connect(func(id: int, pos: Vector2) -> void: _puff(pos + Vector2(0, -10)))
	Net.structure_placed_received.connect(_on_structure_placed)
	Net.structure_removed_received.connect(_on_structure_removed)
	Net.structures_synced.connect(_on_structures_synced)
	Net.plant_picked_received.connect(func(id: int) -> void: _ground.set_picked(id, true))
	Net.plant_regrown_received.connect(func(id: int) -> void: _ground.set_picked(id, false))
	Net.plants_synced.connect(func(picked: Array) -> void: _ground.reset_picked(picked))


## What a tap at this world point would act on: {"kind": "pile", "id": int},
## {"kind": "plant", "id": int} (a plant or flower in the meadow),
## {"kind": "rabbit", "id": int}, {"kind": "structure", "cell": Vector2i} (a built wall/station: tap to dismantle),
## {"kind": "tree", "cell": Vector2i}, {"kind": "boulder", "cell": Vector2i},
## or {} if it would just be a move. Piles win; between a tree and a boulder
## the one in front (lower on screen) wins; a rabbit is checked before them. The tap handler and the cursor
## both use this, so what the cursor promises is what the tap does.
func _interactable_at(point: Vector2) -> Dictionary:
	var pile: Variant = _item_at(point)
	if pile != null:
		return {"kind": "pile", "id": pile}
	var rabbit := _rabbit_at(point)
	if rabbit >= 0:
		return {"kind": "rabbit", "id": rabbit}
	var built: Variant = _object_at(point)
	if built != null:
		return {"kind": "structure", "cell": built}
	var tree: Variant = _tree_at(point)
	var boulder: Variant = _boulder_at(point)
	if tree == null and boulder == null:
		var plant := Meadow.pickable_near(point, 16.0, _ground.picked)
		if plant >= 0:
			return {"kind": "plant", "id": plant}
		return {}
	var tree_y: float = _tree_nodes[tree].position.y if tree != null else -INF
	var boulder_y: float = _boulder_nodes[boulder].position.y if boulder != null else -INF
	if tree_y >= boulder_y:
		return {"kind": "tree", "cell": tree}
	return {"kind": "boulder", "cell": boulder}


func _ui_under_pointer() -> bool:
	return (_inv_bar.visible and _inv_bar.get_global_rect().has_point(_pointer)) \
		or (_chat_bar.visible and _chat_bar.get_global_rect().has_point(_pointer)) \
		or (_crafting.visible and _crafting.get_global_rect().has_point(_pointer))


## A pointing hand while hovering anything a click would act on: piles,
## standing trees, intact boulders (mouse only; touch screens have no cursor).
func _update_cursor() -> void:
	var interactive := false
	if playing:
		var over_ui: bool = (_inv_bar.visible and _inv_bar.get_global_rect().has_point(_pointer)) \
			or (_chat_bar.visible and _chat_bar.get_global_rect().has_point(_pointer)) \
			or (_crafting.visible and _crafting.get_global_rect().has_point(_pointer))
		interactive = not over_ui and not _interactable_at(_to_world(_pointer)).is_empty()
	var shape := Input.CURSOR_ARROW
	if interactive:
		shape = Input.CURSOR_POINTING_HAND
	elif playing and _placing_kind() != "" and not _ui_under_pointer():
		shape = Input.CURSOR_CROSS  # building: tap a tile
	Input.set_default_cursor_shape(shape)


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


func _spawn_boulders() -> void:
	for cell in WorldMap.boulders():
		var boulder := BoulderSprite.new()
		add_child(boulder)
		boulder.setup(cell)
		boulder.set_broken(not WorldMap.is_boulder(cell))
		_boulder_nodes[cell] = boulder


func _on_boulder_hit(cell: Vector2i, _hp: int) -> void:
	if _boulder_nodes.has(cell):
		_boulder_nodes[cell].hit()


func _on_boulder_broken(cell: Vector2i) -> void:
	WorldMap.set_boulder_alive(cell, false)
	if _boulder_nodes.has(cell):
		_boulder_nodes[cell].set_broken(true, true)


func _on_boulder_regrown(cell: Vector2i) -> void:
	WorldMap.set_boulder_alive(cell, true)
	if _boulder_nodes.has(cell):
		_boulder_nodes[cell].set_broken(false)


## On joining: show exactly the boulders the server says are broken.
func _on_boulders_synced(broken: Array) -> void:
	for cell in WorldMap.boulders():
		WorldMap.set_boulder_alive(cell, true)
		_boulder_nodes[cell].set_broken(false)
	for cell in broken:
		WorldMap.set_boulder_alive(cell, false)
		_boulder_nodes[cell].set_broken(true)


## The intact boulder under a tap, if any.
func _boulder_at(point: Vector2) -> Variant:
	var best: Variant = null
	var best_y := -INF
	for cell in _boulder_nodes:
		if not WorldMap.is_boulder(cell):
			continue
		var node: Node2D = _boulder_nodes[cell]
		if Rect2(node.position + Vector2(-26, -40), Vector2(52, 44)).has_point(point) and node.position.y > best_y:
			best = cell
			best_y = node.position.y
	return best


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


func _on_item_spawned(id: int, item: String, count: int, pos: Vector2) -> void:
	if _log_nodes.has(id):
		return
	var pile := GroundItem.new()
	add_child(pile)
	pile.setup(id, item, count, pos)
	_log_nodes[id] = pile


func _on_item_updated(id: int, count: int) -> void:
	if _log_nodes.has(id):
		_log_nodes[id].set_count(count)


func _on_item_removed(id: int) -> void:
	if _log_nodes.has(id):
		_log_nodes[id].pick_up()
		_log_nodes.erase(id)


## On joining: show exactly the logs the server says are on the ground.
func _on_items_synced(items: Dictionary) -> void:
	_clear_logs()
	for id in items:
		var it: Dictionary = items[id]
		_on_item_spawned(id, it["item"], it["count"], it["pos"])


func _clear_logs() -> void:
	for item in _log_nodes.values():
		item.queue_free()
	_log_nodes.clear()


## The server's latest rabbit positions: add, update and remove rabbit nodes.
func _on_rabbits(snapshot: Dictionary) -> void:
	for id in _rabbit_nodes.keys():
		if not snapshot.has(id):  # died (the puff comes from the death event) or gone
			_rabbit_nodes[id].queue_free()
			_rabbit_nodes.erase(id)
			_rabbit_goals.erase(id)
	for id in snapshot:
		var data: Dictionary = snapshot[id]
		if not _rabbit_nodes.has(id):
			var rabbit := Rabbit.new()
			rabbit.position = data["pos"]
			add_child(rabbit)
			_rabbit_nodes[id] = rabbit
		_rabbit_goals[id] = data["pos"]
		_rabbit_nodes[id].mode = data["mode"]
		_rabbit_nodes[id].set_hp(data["hp"])


## Ease each rabbit towards where the server says it is, and animate it.
func _update_rabbits(delta: float) -> void:
	for id in _rabbit_nodes:
		var node: Node2D = _rabbit_nodes[id]
		var goal: Vector2 = _rabbit_goals[id]
		var step := goal - node.position
		node.moving = step.length() > 1.0
		node.face(step.x)
		node.position = node.position.lerp(goal, minf(1.0, delta * 12.0))


## A little burst of dust at a world position.
func _puff(pos: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.6
	p.explosiveness = 0.95
	p.spread = 180.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 110.0
	p.gravity = Vector2(0, 120)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 5.0
	p.color = Color(0.9, 0.88, 0.8)
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


## The nearest rabbit under a world point, or -1.
func _rabbit_at(point: Vector2) -> int:
	var best := -1
	var best_d := 26.0
	for id in _rabbit_nodes:
		var d: float = _rabbit_nodes[id].position.distance_to(point + Vector2(0, 10))
		if d < best_d:
			best = id
			best_d = d
	return best


## --- Built structures: mirror what the server tells us.

func _add_structure(cell: Vector2i, kind: String, animate: bool) -> void:
	var node := Structure.new()
	add_child(node)
	node.setup(cell, kind)
	if animate:
		node.pop()
	if kind == "floor":
		WorldMap.set_floor(cell, true)
		_floor_nodes[cell] = node
	else:
		WorldMap.set_object(cell, kind)
		_object_nodes[cell] = node


func _remove_structure(cell: Vector2i, kind: String) -> void:
	if kind == "floor":
		WorldMap.set_floor(cell, false)
		if _floor_nodes.has(cell):
			_floor_nodes[cell].queue_free()
			_floor_nodes.erase(cell)
	else:
		WorldMap.set_object(cell, "")
		if _object_nodes.has(cell):
			_object_nodes[cell].queue_free()
			_object_nodes.erase(cell)


func _on_structure_placed(cell: Vector2i, kind: String) -> void:
	_add_structure(cell, kind, true)


func _on_structure_removed(cell: Vector2i, kind: String) -> void:
	_remove_structure(cell, kind)
	_puff(WorldMap.cell_center(cell))


## On joining: show exactly what has been built.
func _on_structures_synced(floors: Array, objects: Dictionary) -> void:
	for cell in _floor_nodes.keys():
		_remove_structure(cell, "floor")
	for cell in _object_nodes.keys():
		_remove_structure(cell, _object_nodes[cell].kind)
	for cell in floors:
		_add_structure(cell, "floor", false)
	for cell in objects:
		_add_structure(cell, objects[cell], false)


## The built wall/station under a world point (its sprite stands up above its
## tile, so taps on the visible part count), or null.
func _object_at(point: Vector2) -> Variant:
	var best: Variant = null
	var best_y := -INF
	for cell in _object_nodes:
		var node: Node2D = _object_nodes[cell]
		var rect := Rect2(node.position + Vector2(-WorldMap.CELL / 2.0, -node.height), Vector2(WorldMap.CELL, node.height + 2.0))
		if rect.has_point(point) and node.position.y > best_y:
			best = cell
			best_y = node.position.y
	return best


## Can `kind` be placed on `cell`? (A guess from what the client knows; the server decides.)
func _could_place(kind: String, cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= WorldMap.COLS or cell.y >= WorldMap.ROWS:
		return false
	if WorldMap.is_resource_site(cell) or WorldMap.has_object(cell):
		return false
	return not WorldMap.has_floor(cell) if kind == "floor" else true


## The semi-transparent preview of the structure that would be placed (mouse only).
func _update_ghost() -> void:
	var kind := _placing_kind() if playing else ""
	var over_ui: bool = (_inv_bar.visible and _inv_bar.get_global_rect().has_point(_pointer)) \
		or (_chat_bar.visible and _chat_bar.get_global_rect().has_point(_pointer)) \
		or (_crafting.visible and _crafting.get_global_rect().has_point(_pointer))
	if kind == "" or over_ui:
		if _ghost != null:
			_ghost.hide()
		return
	if kind != _ghost_kind or _ghost == null:
		if _ghost != null:
			_ghost.queue_free()
		_ghost = Structure.new()
		add_child(_ghost)
		_ghost.setup(Vector2i.ZERO, kind)
		_ghost.z_index = 5
		_ghost_kind = kind
	var cell := WorldMap.world_to_cell(_to_world(_pointer))
	var ok := _could_place(kind, cell)
	var base := WorldMap.cell_center(cell)
	_ghost.position = base if kind == "floor" else base + Vector2(0, WorldMap.CELL / 2.0)
	_ghost.modulate = Color(0.6, 1.0, 0.6, 0.6) if ok else Color(1.0, 0.45, 0.45, 0.6)
	_ghost.show()


## The ground pile under a screen-space-independent world point, if any.
func _item_at(point: Vector2) -> Variant:
	var best: Variant = null
	var best_d := 30.0  # forgiving for fingers
	for id in _log_nodes:
		var d: float = _log_nodes[id].position.distance_to(point + Vector2(0, 6))
		if d < best_d:
			best = id
			best_d = d
	return best


func _on_notice(text: String) -> void:
	var my_id := multiplayer.get_unique_id()
	if _chars.has(my_id):
		_chars[my_id].popup(text)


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
	_play_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
	send.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	send.custom_minimum_size = Vector2(140, 0)
	send.add_theme_font_size_override("font_size", UI_FONT)
	send.pressed.connect(_send_chat)
	_chat_bar.add_child(send)
	_build_inventory(layer)
	_build_crafting(layer)
	_name_edit.grab_focus()


## The crafting menu (centre of the screen) and the Craft button (top-right).
func _build_crafting(layer: CanvasLayer) -> void:
	_crafting = CraftingMenu.new()
	_crafting.anchor_left = 0.5
	_crafting.anchor_right = 0.5
	_crafting.anchor_top = 0.5
	_crafting.anchor_bottom = 0.5
	_crafting.offset_left = -340
	_crafting.offset_right = 340
	_crafting.offset_top = -440
	_crafting.offset_bottom = 440
	_crafting.hide()
	_crafting.craft_requested.connect(func(recipe_id: String) -> void: Net.craft.rpc_id(1, recipe_id))
	_crafting.close_requested.connect(func() -> void: _crafting.hide())
	layer.add_child(_crafting)
	_craft_button = Button.new()
	_craft_button.text = "Craft"
	_craft_button.anchor_left = 1.0
	_craft_button.anchor_right = 1.0
	_craft_button.offset_left = -170
	_craft_button.offset_right = -16
	_craft_button.offset_top = 12
	_craft_button.offset_bottom = 84
	_craft_button.add_theme_font_size_override("font_size", 28)
	_craft_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_craft_button.pressed.connect(_toggle_crafting)
	_craft_button.hide()
	layer.add_child(_craft_button)


func _toggle_crafting() -> void:
	_crafting.visible = not _crafting.visible
	if _crafting.visible:
		_crafting.refresh(_inventory)
		_update_nearby_stations()


## Which stations are within reach of my character right now (the server checks again).
func _update_nearby_stations() -> void:
	var my_id := multiplayer.get_unique_id() if playing else -1
	if _crafting.visible and shown.has(my_id):
		_crafting.set_nearby(Structures.nearby_kinds(WorldMap.objects(), shown[my_id]))


## 10-slot inventory bar, bottom-right (see _layout_inventory for placement).
func _build_inventory(layer: CanvasLayer) -> void:
	const SLOT := 64
	const GAP := 4
	_inv_bar = HBoxContainer.new()
	_inv_bar.anchor_left = 1.0
	_inv_bar.anchor_right = 1.0
	_inv_bar.anchor_top = 1.0
	_inv_bar.anchor_bottom = 1.0
	_inv_bar.offset_left = -16 - (Items.SLOTS * SLOT + (Items.SLOTS - 1) * GAP)
	_inv_bar.offset_right = -16
	_inv_bar.add_theme_constant_override("separation", GAP)
	_inv_bar.hide()
	layer.add_child(_inv_bar)
	get_viewport().size_changed.connect(_layout_inventory)
	_layout_inventory()
	_sel_label = Label.new()  # names the selected item, right above the bar
	_sel_label.anchor_left = 1.0
	_sel_label.anchor_right = 1.0
	_sel_label.anchor_top = 1.0
	_sel_label.anchor_bottom = 1.0
	_sel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sel_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sel_label.add_theme_font_size_override("font_size", 22)
	_sel_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_sel_label.add_theme_constant_override("outline_size", 6)
	_sel_label.hide()
	layer.add_child(_sel_label)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.1, 0.82)
	style.border_color = Color(0.55, 0.5, 0.42, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	var selected_style: StyleBoxFlat = style.duplicate()
	selected_style.border_color = Color("#ffd24a")
	selected_style.set_border_width_all(4)
	selected_style.bg_color = Color(0.2, 0.17, 0.08, 0.9)
	for i in Items.SLOTS:
		var slot := InventorySlot.new()
		slot.index = i
		slot.normal_style = style
		slot.selected_style = selected_style
		slot.moved.connect(_on_slot_dragged)
		slot.selected.connect(_select_slot)
		slot.dropped_outside.connect(_on_slot_dropped_outside)
		slot.custom_minimum_size = Vector2(SLOT, SLOT)
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND  # click to select, drag to move
		slot.add_theme_stylebox_override("panel", style)
		_slots.append(slot)
		_inv_bar.add_child(slot)
		var icon := TextureRect.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 8
		icon.offset_right = -8
		icon.offset_top = 8
		icon.offset_bottom = -8
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.hide()
		slot.add_child(icon)
		var count := Label.new()
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		count.offset_left = -40
		count.offset_top = -26
		count.offset_right = -5
		count.offset_bottom = -2
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.add_theme_font_size_override("font_size", 20)
		count.add_theme_color_override("font_outline_color", Color.BLACK)
		count.add_theme_constant_override("outline_size", 5)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.hide()
		slot.add_child(count)
		var key := Label.new()  # the number key that selects this slot (1-9, then 0)
		key.text = str((i + 1) % 10)
		key.position = Vector2(6, 2)
		key.add_theme_font_size_override("font_size", 16)
		key.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(key)
		slot.icon = icon
		_slot_icons.append(icon)
		_slot_counts.append(count)


## On a wide screen the bar sits in the bottom-right corner next to the chat
## bar (bottom-left); on a narrow one (phones) it sits just above the chat bar.
func _layout_inventory() -> void:
	if _inv_bar == null:
		return
	const SLOT := 64
	var chat_bar_height := 96
	var needed := 16 + 688 + 10 + (Items.SLOTS * SLOT + (Items.SLOTS - 1) * 4) + 16
	var bottom := -16 if get_viewport_rect().size.x >= needed else -(chat_bar_height + 8)
	_inv_bar.offset_bottom = bottom
	_inv_bar.offset_top = bottom - SLOT
	if _sel_label != null:
		_sel_label.offset_right = -16
		_sel_label.offset_left = -400
		_sel_label.offset_bottom = bottom - SLOT - 4
		_sel_label.offset_top = bottom - SLOT - 32


## The server sent this player's inventory: store it, refresh the slots, and
## show a "+N Item" popup for anything gained.
func _on_inventory(slots: Array) -> void:
	_inventory = slots.duplicate(true)
	_refresh_slots()
	if _crafting != null:
		_crafting.refresh(_inventory)
	var totals := {}
	for slot in _inventory:
		if slot != null:
			totals[slot["item"]] = totals.get(slot["item"], 0) + slot["count"]
	var my_id := multiplayer.get_unique_id()
	for item in totals:
		var gained: int = totals[item] - _item_totals.get(item, 0)
		if gained > 0 and _chars.has(my_id):
			_chars[my_id].popup("+%d %s" % [gained, Items.display_name(item)])
	_item_totals = totals


func _refresh_slots() -> void:
	_update_selection()
	for i in Items.SLOTS:
		var slot = _inventory[i] if i < _inventory.size() else null
		if slot == null:
			_slot_icons[i].hide()
			_slot_counts[i].hide()
			continue
		_slot_icons[i].texture = Items.icon(slot["item"])
		_slot_icons[i].show()
		_slot_counts[i].text = str(slot["count"])
		_slot_counts[i].visible = slot["count"] > 1


## Highlight a slot (click or number key). Selection is local to the client.
func _select_slot(index: int) -> void:
	index = clampi(index, 0, Items.SLOTS - 1)
	_selected_slot = -1 if index == _selected_slot else index  # selecting it again deselects
	_update_selection()


## The structure kind the selected inventory item would place ("" if none / not placeable).
func _placing_kind() -> String:
	if _selected_slot < 0 or _selected_slot >= _inventory.size() or _inventory[_selected_slot] == null:
		return ""
	return Structures.kind_for_item(_inventory[_selected_slot]["item"])


func _update_selection() -> void:
	for i in _slots.size():
		_slots[i].set_selected(i == _selected_slot)
	var slot = _inventory[_selected_slot] if _selected_slot >= 0 and _selected_slot < _inventory.size() else null
	_sel_label.visible = slot != null and playing
	if slot != null:
		var count: int = slot["count"]
		var name: String = Items.display_name(slot["item"]) + (" x%d" % count if count > 1 else "")
		if _placing_kind() != "":
			name = "Placing: " + name + " - tap the ground (tap the slot to stop)"
		_sel_label.text = name
	if _placing_kind() == "" and _ghost != null:
		_ghost.hide()


## A stack was dragged out of the bar. Released over the map, it is dropped on
## the floor; released over other UI (chat bar...) or outside the game, nothing happens.
func _on_slot_dropped_outside(index: int) -> void:
	var pointer := _pointer
	if not get_viewport_rect().has_point(pointer):
		return
	for bar in [_inv_bar, _chat_bar]:
		if bar.visible and bar.get_global_rect().grow(8.0).has_point(pointer):
			return
	if index >= _inventory.size() or _inventory[index] == null:
		return
	_inventory[index] = null  # predict; the server's inventory update is the final word
	_refresh_slots()
	Net.drop_item.rpc_id(1, index, _to_world(pointer))


## A stack was dragged from one slot to another: apply it right away
## (prediction) and ask the server; its reply is the final word.
func _on_slot_dragged(from: int, to: int) -> void:
	if Items.move_slot(_inventory, from, to):
		_refresh_slots()
	Net.move_slot.rpc_id(1, from, to)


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
	_inv_bar.show()
	_craft_button.show()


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
	_on_structures_synced([], {})
	for rabbit in _rabbit_nodes.values():
		rabbit.queue_free()
	_rabbit_nodes.clear()
	_rabbit_goals.clear()
	_welcome.show()
	_hud.hide()
	_chat_bar.hide()
	_inv_bar.hide()
	_craft_button.hide()
	_crafting.hide()
	_item_totals = {}
	_on_inventory([])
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


## Track the pointer from the events themselves (also covers touches, which
## arrive as emulated mouse events). _input runs before the GUI handles a
## release, so a finished drag sees the up-to-date position.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer = event.position


## Screen (viewport) coordinates -> world coordinates, following the camera.
func _to_world(screen: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	# 1-9 select slots 1-9, 0 selects slot 10. A focused text field (chat) takes
	# key events first, so typing numbers there never reaches this.
	if event is InputEventKey and event.pressed and not event.echo and not _chat_edit.has_focus():
		var key: int = event.keycode
		if key >= KEY_1 and key <= KEY_9:
			_select_slot(key - KEY_1)
		elif key == KEY_0:
			_select_slot(9)
		elif key == KEY_C:
			_toggle_crafting()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# Never treat taps on (or near) the chat bar as movement; the bar is
		# padded for fat fingers and for the on-screen keyboard shifting layout.
		if _chat_bar.visible and _chat_bar.get_global_rect().grow(16.0).has_point(event.position):
			return
		if _inv_bar.visible and _inv_bar.get_global_rect().grow(8.0).has_point(event.position):
			return
		if _crafting.visible and _crafting.get_global_rect().has_point(event.position):
			return
		# While typing, a tap on the map only dismisses the keyboard.
		if _chat_edit.has_focus():
			_chat_edit.release_focus()
			return
		var target := _to_world(event.position)
		if Rect2(Vector2.ZERO, WorldMap.SIZE).has_point(target):
			_marker = target
			_marker_time = 0.6
			var thing := _interactable_at(target)
			var placing := _placing_kind()
			if placing != "" and (thing.is_empty() or thing["kind"] == "plant"):
				# Holding something placeable: a tap on open ground builds there. With a
				# floor selected, tapping an existing floor picks it up instead.
				var cell := WorldMap.world_to_cell(target)
				thing = {"kind": "dismantle_floor" if placing == "floor" and WorldMap.has_floor(cell) else "place", "cell": cell}
			match thing.get("kind", ""):
				"place":
					Net.place_structure.rpc_id(1, _selected_slot, thing["cell"])
				"dismantle_floor":
					Net.dismantle_structure.rpc_id(1, thing["cell"])
				"pile":
					Net.pickup_item.rpc_id(1, thing["id"])
				"tree":
					Net.chop_tree.rpc_id(1, thing["cell"])
				"boulder":
					Net.break_boulder.rpc_id(1, thing["cell"])
				"plant":
					Net.pick_plant.rpc_id(1, thing["id"])
				"rabbit":
					Net.attack_rabbit.rpc_id(1, thing["id"])
				"structure":
					Net.dismantle_structure.rpc_id(1, thing["cell"])
				_:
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
		_chars[id].attack_target = targets[id].get("target")
		_chars[id].attack_period = targets[id].get("period", 0.9)
	_marker_time = maxf(_marker_time - delta, 0.0)
	var me := multiplayer.get_unique_id() if playing else -1
	_update_camera(shown[me] if shown.has(me) else WorldMap.SIZE / 2.0)
	_update_cursor()
	_update_ghost()
	_update_nearby_stations()
	_update_rabbits(delta)
	if playing:
		_hud.text = "%d online" % shown.size()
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
