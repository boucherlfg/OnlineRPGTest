extends RefCounted
## The meadow layout: grass patches, tufts and flowers, placed with a fixed
## seed. Shared by the client (drawing, tap targets) and the server (which
## plants and flowers can be picked), so both always agree on what is where.
##
## Every flower and every PLANT_EVERY-th grass tuft is a *pickable*: the
## server owns whether it is currently picked (and regrows it); everything
## else is pure decoration.

const WorldMap = preload("res://scripts/world_map.gd")

const SEED := 7342
const PX := 4  # pixel-art grid size
const PLANT_EVERY := 4  # every 4th tuft is a pickable plant

const BASE := Color("#3d6b38")
const LIGHT := Color("#4a7e42")
const DARK := Color("#335c31")
const TUFT_LIGHT := Color("#72ad5c")
const TUFT_DARK := Color("#285026")
const PLANT_TIP := Color("#b4e590")
const FLOWERS := [Color("#f4f1e6"), Color("#f2d24b"), Color("#e8739b"), Color("#9ab8f0")]
const FLOWER_ITEMS := ["flower_white", "flower_yellow", "flower_pink", "flower_blue"]

static var _pickables: Array = []  # id -> {"id", "kind", "item", "pos"}
static var _by_cell := {}          # Vector2i (map tile) -> Array of pickable ids
static var _visual := {}           # drawing data, only built on the client
static var _have_pickables := false
static var _have_visual := false


## Everything that can be picked, indexed by id. (Cheap: no drawing data.)
static func pickables() -> Array:
	if not _have_pickables:
		_run(false)
	return _pickables


## Drawing data for the ground: {"patches": [[Rect2, Color]...],
## "shapes": [{"rects": [[Rect2, Color]...], "id": int (-1 = decoration)}...]},
## in draw order (tufts, then plants, then flowers).
static func visual() -> Dictionary:
	if not _have_visual:
		_run(true)
	return _visual


## Id of the nearest not-yet-picked pickable within `radius` of `point`, or -1.
## `picked` is the set of ids that are currently picked.
static func pickable_near(point: Vector2, radius: float, picked: Dictionary) -> int:
	_ensure_pickables()
	var cell := Vector2i(int(floorf(point.x / WorldMap.CELL)), int(floorf(point.y / WorldMap.CELL)))
	var best := -1
	var best_d := radius
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for id in _by_cell.get(cell + Vector2i(dx, dy), []):
				if picked.has(id):
					continue
				var d: float = _pickables[id]["pos"].distance_to(point)
				if d <= best_d:
					best = id
					best_d = d
	return best


static func _ensure_pickables() -> void:
	if not _have_pickables:
		_run(false)


static func _snap(v: float) -> float:
	return floorf(v / PX) * PX


static func tuft_shapes(base: Vector2, c: Color) -> Array:
	return [
		[Rect2(base + Vector2(-PX, -2 * PX), Vector2(PX, 2 * PX)), c],
		[Rect2(base + Vector2(0, -3 * PX), Vector2(PX, 3 * PX)), c],
		[Rect2(base + Vector2(PX, -2 * PX), Vector2(PX, 2 * PX)), c],
	]


## A pickable plant: the same tuft with an extra blade and a bright tip.
static func plant_shapes(base: Vector2, c: Color) -> Array:
	var shapes := tuft_shapes(base, c)
	shapes.append([Rect2(base + Vector2(2 * PX, -3 * PX), Vector2(PX, 3 * PX)), c])
	shapes.append([Rect2(base + Vector2(0, -4 * PX), Vector2(PX, PX)), PLANT_TIP])
	shapes.append([Rect2(base + Vector2(2 * PX, -4 * PX), Vector2(PX, PX)), PLANT_TIP])
	return shapes


static func flower_shapes(p: Vector2, c: Color) -> Array:
	return [
		[Rect2(p, Vector2(PX, PX)), c],
		[Rect2(p + Vector2(PX / 2.0, PX), Vector2(PX / 2.0, PX)), TUFT_DARK],
	]


## Runs the whole seeded layout. The random calls must happen in the same
## order whether or not drawing data is kept, so server and client agree.
static func _run(keep_visual: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var size := WorldMap.SIZE
	var area := size.x * size.y / (1280.0 * 1280.0)  # density follows the map area
	var patches := []
	var tufts := []
	var plants := []
	var flowers := []
	var pickables := []
	var by_cell := {}
	# Pickables are not placed under a (seeded) tree or boulder.
	var blocked := {}
	for c in WorldMap.trees():
		blocked[c] = true
	for c in WorldMap.boulders():
		blocked[c] = true

	# Blobby patches of lighter and darker grass built from 8px blocks.
	for i in int(70 * area):
		var centre := Vector2(rng.randf_range(0, size.x), rng.randf_range(0, size.y))
		var radius := rng.randf_range(28.0, 90.0)
		var colour := LIGHT if i % 3 != 0 else DARK
		var step := PX * 2
		for gx in range(-int(radius), int(radius), step):
			for gy in range(-int(radius * 0.7), int(radius * 0.7), step):
				var p := Vector2(gx, gy)
				# squash vertically for a flatter, ground-hugging shape
				var d := Vector2(p.x, p.y / 0.7).length() / radius
				if d < 1.0 and rng.randf() < (1.15 - d):
					var pos := Vector2(_snap(centre.x + gx), _snap(centre.y + gy))
					if keep_visual and Rect2(Vector2.ZERO, size).has_point(pos):
						patches.append([Rect2(pos, Vector2(step, step)), colour])

	# Grass tufts; every PLANT_EVERY-th is a pickable plant.
	for i in int(260 * area):
		var base := Vector2(_snap(rng.randf_range(8, size.x - 8)), _snap(rng.randf_range(12, size.y - 4)))
		var c := TUFT_LIGHT if rng.randf() < 0.65 else TUFT_DARK
		var centre := base + Vector2(2, -6)
		var tile := WorldMap.world_to_cell(centre)
		if i % PLANT_EVERY == 0 and not blocked.has(tile):
			var id := pickables.size()
			pickables.append({"id": id, "kind": "plant", "item": "plant", "pos": centre})
			if not by_cell.has(tile):
				by_cell[tile] = []
			by_cell[tile].append(id)
			if keep_visual:
				plants.append({"rects": plant_shapes(base, c), "id": id})
		elif keep_visual:
			tufts.append({"rects": tuft_shapes(base, c), "id": -1})

	# Flowers: all pickable (unless under a tree or boulder).
	for i in int(45 * area):
		var p := Vector2(_snap(rng.randf_range(8, size.x - 8)), _snap(rng.randf_range(8, size.y - 8)))
		var kind := rng.randi() % FLOWERS.size()
		var centre := p + Vector2(2, 4)
		var tile := WorldMap.world_to_cell(centre)
		if not blocked.has(tile):
			var id := pickables.size()
			pickables.append({"id": id, "kind": "flower", "item": FLOWER_ITEMS[kind], "pos": centre})
			if not by_cell.has(tile):
				by_cell[tile] = []
			by_cell[tile].append(id)
			if keep_visual:
				flowers.append({"rects": flower_shapes(p, FLOWERS[kind]), "id": id})
		elif keep_visual:
			flowers.append({"rects": flower_shapes(p, FLOWERS[kind]), "id": -1})

	_pickables = pickables
	_by_cell = by_cell
	_have_pickables = true
	if keep_visual:
		_visual = {"patches": patches, "shapes": tufts + plants + flowers}
		_have_visual = true
