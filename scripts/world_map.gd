extends RefCounted
## Shared tile map: wall layout and A* grid. Used by the server for
## pathfinding and by the client for drawing.

const CELL := 40
const COLS := 32
const ROWS := 32
const SIZE := Vector2(COLS * CELL, ROWS * CELL)
# Walls in cell coordinates (x, y, width, height).
const WALLS := [
	Rect2i(8, 3, 1, 8),
	Rect2i(14, 10, 8, 1),
	Rect2i(22, 2, 1, 6),
	Rect2i(4, 13, 7, 1),
	Rect2i(26, 11, 1, 6),
	Rect2i(6, 18, 1, 8),
	Rect2i(12, 22, 10, 1),
	Rect2i(24, 20, 1, 8),
	Rect2i(15, 26, 1, 5),
	Rect2i(3, 29, 8, 1),
]


static func is_wall(cell: Vector2i) -> bool:
	for r in WALLS:
		if r.has_point(cell):
			return true
	return false


static func make_astar() -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, COLS, ROWS)
	grid.cell_size = Vector2(CELL, CELL)
	grid.offset = Vector2(CELL, CELL) / 2.0
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in COLS:
		for y in ROWS:
			if is_wall(Vector2i(x, y)):
				grid.set_point_solid(Vector2i(x, y), true)
	return grid


static func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(p.x / CELL)), 0, COLS - 1),
		clampi(int(floor(p.y / CELL)), 0, ROWS - 1))


static func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


## Closest non-wall cell to `cell` (the cell itself if it is open).
static func nearest_open(cell: Vector2i) -> Vector2i:
	if not is_wall(cell):
		return cell
	var best := cell
	var best_d := INF
	for x in COLS:
		for y in ROWS:
			var c := Vector2i(x, y)
			if is_wall(c):
				continue
			var d := Vector2(c - cell).length_squared()
			if d < best_d:
				best_d = d
				best = c
	return best
