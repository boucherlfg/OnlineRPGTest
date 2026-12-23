extends RefCounted
## Shared tile map: wall layout and A* grid. Used by the server for
## pathfinding and by the client for drawing.

const CELL := 40
const COLS := 64
const ROWS := 64
const SIZE := Vector2(COLS * CELL, ROWS * CELL)
# Walls in cell coordinates (x, y, width, height). None for now; the map is
# an open field with trees.
const WALLS: Array[Rect2i] = []


# Counts are scaled with the map area (48 trees / 14 boulders per 32x32 tiles).
const TREE_COUNT := 192
const TREE_SEED := 20261222
const BOULDER_COUNT := 56       # plain boulders
const IRON_BOULDER_COUNT := 8   # iron-rich boulders, added on top of the plain ones
const COAL_BOULDER_COUNT := 6   # coal-rich boulders, likewise
const BOULDER_SEED := 7301

static var _trees: Array[Vector2i] = []
static var _tree_set := {}
static var _tree_sites := {}  # every seeded tree spot (standing or felled): nothing may be built there
static var _floors := {}   # cell -> true: a player-built floor
static var _objects := {}  # cell -> kind: a player-built wall or station
static var _boulders: Array[Vector2i] = []
static var _boulder_set := {}
static var _boulder_kinds := {}  # cell -> "stone" | "iron" | "coal"


static func is_wall(cell: Vector2i) -> bool:
	for r in WALLS:
		if r.has_point(cell):
			return true
	return false


static func is_tree(cell: Vector2i) -> bool:
	trees()
	return _tree_set.has(cell)


## Mark a tree as standing (true) or felled (false). Server and clients both
## call this when told about a tree changing.
static func set_tree_alive(cell: Vector2i, alive: bool) -> void:
	trees()
	if alive:
		_tree_set[cell] = true
	else:
		_tree_set.erase(cell)


## "stone", "iron" or "coal": what kind of boulder is (or was) at this cell.
static func boulder_kind(cell: Vector2i) -> String:
	boulders()
	return _boulder_kinds.get(cell, "stone")


static func is_boulder(cell: Vector2i) -> bool:
	boulders()
	return _boulder_set.has(cell)


## Mark a boulder as intact (true) or broken (false).
static func set_boulder_alive(cell: Vector2i, alive: bool) -> void:
	boulders()
	if alive:
		_boulder_set[cell] = true
	else:
		_boulder_set.erase(cell)


## Cells that cannot be walked on (walls, standing trees, intact boulders,
## and player-built walls/stations).
static func is_blocked(cell: Vector2i) -> bool:
	return is_wall(cell) or is_tree(cell) or is_boulder(cell) or _objects.has(cell)


## A seeded tree or boulder spot (even if the tree is felled or the boulder
## broken right now): it grows back, so nothing may be built on it.
static func is_resource_site(cell: Vector2i) -> bool:
	trees()
	boulders()
	return _tree_sites.has(cell) or _boulder_kinds.has(cell)


## --- Player-built structures (the server decides; clients mirror its events).

static func has_floor(cell: Vector2i) -> bool:
	return _floors.has(cell)


static func has_object(cell: Vector2i) -> bool:
	return _objects.has(cell)


static func object_kind(cell: Vector2i) -> String:
	return _objects.get(cell, "")


static func set_floor(cell: Vector2i, present: bool) -> void:
	if present:
		_floors[cell] = true
	else:
		_floors.erase(cell)


## Put an object (kind "wall", "anvil"...) on a tile, or remove it with kind "".
static func set_object(cell: Vector2i, kind: String) -> void:
	if kind == "":
		_objects.erase(cell)
	else:
		_objects[cell] = kind


static func floors() -> Array:
	return _floors.keys()


static func objects() -> Dictionary:
	return _objects


## Every tree position (including felled ones). Standing trees: is_tree().
## Trees scattered with a fixed seed, so server and clients agree. Each tree
## stands alone (all 8 neighbours free, away from the map border), so trees
## can never wall off an area.
static func trees() -> Array[Vector2i]:
	if not _trees.is_empty():
		return _trees
	var rng := RandomNumberGenerator.new()
	rng.seed = TREE_SEED
	var attempts := 0
	while _trees.size() < TREE_COUNT and attempts < 5000:
		attempts += 1
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
		var ok := true
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var n := c + Vector2i(dx, dy)
				if is_wall(n) or _tree_set.has(n):
					ok = false
		if ok:
			_trees.append(c)
			_tree_set[c] = true
			_tree_sites[c] = true
	return _trees


static func make_astar() -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, COLS, ROWS)
	grid.cell_size = Vector2(CELL, CELL)
	grid.offset = Vector2(CELL, CELL) / 2.0
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in COLS:
		for y in ROWS:
			if is_blocked(Vector2i(x, y)):
				grid.set_point_solid(Vector2i(x, y), true)
	return grid


static func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(p.x / CELL)), 0, COLS - 1),
		clampi(int(floor(p.y / CELL)), 0, ROWS - 1))


static func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


## Closest walkable cell to `cell` (the cell itself if it is open).
static func nearest_open(cell: Vector2i) -> Vector2i:
	if not is_blocked(cell):
		return cell
	var best := cell
	var best_d := INF
	for x in COLS:
		for y in ROWS:
			var c := Vector2i(x, y)
			if is_blocked(c):
				continue
			var d := Vector2(c - cell).length_squared()
			if d < best_d:
				best_d = d
				best = c
	return best


## Every boulder position (including broken ones), scattered with a fixed seed
## like the trees. Each stands alone, clear of walls, trees and other boulders.
## Uses the full seeded tree list (not the live "standing" set), so the layout
## never depends on what has been chopped down when it is first computed.
static func boulders() -> Array[Vector2i]:
	if not _boulders.is_empty():
		return _boulders
	var tree_cells := {}
	for t in trees():
		tree_cells[t] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = BOULDER_SEED
	var attempts := 0
	var total := BOULDER_COUNT + IRON_BOULDER_COUNT + COAL_BOULDER_COUNT
	# The list is filled in order: plain boulders first (so they keep their places when
	# ore boulders are added), then iron, then coal.
	while _boulders.size() < total and attempts < 5000:
		attempts += 1
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
		var ok := true
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var n := c + Vector2i(dx, dy)
				if is_wall(n) or tree_cells.has(n) or _boulder_set.has(n):
					ok = false
		if ok:
			var index := _boulders.size()
			_boulder_kinds[c] = "stone" if index < BOULDER_COUNT \
				else ("iron" if index < BOULDER_COUNT + IRON_BOULDER_COUNT else "coal")
			_boulders.append(c)
			_boulder_set[c] = true
	return _boulders
