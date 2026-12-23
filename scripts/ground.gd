extends Node2D
## Static ground decoration: grass base, lighter/darker patches, tufts and a
## few flowers. Purely visual (no collision). Placed with a fixed seed so every
## client sees the same meadow.
##
## The decoration is split into square chunks, each its own canvas item, so
## the renderer can skip every chunk that is off screen. (One big item makes
## the renderer walk all of its tens of thousands of rectangles every frame.)

const WorldMap = preload("res://scripts/world_map.gd")

const SEED := 7342
const PX := 4  # pixel-art grid size
const CHUNK := 320  # chunk edge in pixels (8 tiles)

const BASE := Color("#3d6b38")
const LIGHT := Color("#4a7e42")
const DARK := Color("#335c31")
const TUFT_LIGHT := Color("#72ad5c")
const TUFT_DARK := Color("#285026")
const FLOWERS := [Color("#f4f1e6"), Color("#f2d24b"), Color("#e8739b"), Color("#9ab8f0")]


## One square of the ground: just replays the rectangles assigned to it.
class Chunk extends Node2D:
	var rects: Array[Rect2] = []
	var colors := PackedColorArray()

	func _draw() -> void:
		for i in rects.size():
			draw_rect(rects[i], colors[i])


var _chunks := {}  # Vector2i -> Chunk


func _ready() -> void:
	z_index = -10  # below trees and characters
	_generate()
	for chunk in _chunks.values():
		add_child(chunk)


func _snap(v: float) -> float:
	return floorf(v / PX) * PX


func _add(rect: Rect2, color: Color) -> void:
	var key := Vector2i(int(floorf(rect.position.x / CHUNK)), int(floorf(rect.position.y / CHUNK)))
	if not _chunks.has(key):
		_chunks[key] = Chunk.new()
	var chunk: Chunk = _chunks[key]
	chunk.rects.append(rect)
	chunk.colors.append(color)


func _generate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var size := WorldMap.SIZE
	var area := size.x * size.y / (1280.0 * 1280.0)  # decoration density follows the map area

	# Grass base, one rectangle per chunk (drawn first, so it sits underneath).
	for cy in int(ceilf(size.y / CHUNK)):
		for cx in int(ceilf(size.x / CHUNK)):
			var origin := Vector2(cx * CHUNK, cy * CHUNK)
			_add(Rect2(origin, Vector2(minf(CHUNK, size.x - origin.x), minf(CHUNK, size.y - origin.y))), BASE)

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
					if Rect2(Vector2.ZERO, size).has_point(pos):
						_add(Rect2(pos, Vector2(step, step)), colour)

	# Grass tufts: three little blades.
	for i in int(260 * area):
		var base := Vector2(_snap(rng.randf_range(8, size.x - 8)), _snap(rng.randf_range(12, size.y - 4)))
		var c := TUFT_LIGHT if rng.randf() < 0.65 else TUFT_DARK
		_add(Rect2(base + Vector2(-PX, -2 * PX), Vector2(PX, 2 * PX)), c)
		_add(Rect2(base + Vector2(0, -3 * PX), Vector2(PX, 3 * PX)), c)
		_add(Rect2(base + Vector2(PX, -2 * PX), Vector2(PX, 2 * PX)), c)

	# Flowers.
	for i in int(45 * area):
		var p := Vector2(_snap(rng.randf_range(8, size.x - 8)), _snap(rng.randf_range(8, size.y - 8)))
		var c: Color = FLOWERS[rng.randi() % FLOWERS.size()]
		_add(Rect2(p, Vector2(PX, PX)), c)
		_add(Rect2(p + Vector2(PX / 2.0, PX), Vector2(PX / 2.0, PX)), TUFT_DARK)
