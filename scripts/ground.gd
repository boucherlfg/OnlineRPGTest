extends Node2D
## Static ground decoration drawn from the shared meadow layout (scripts/meadow.gd):
## grass base, lighter/darker patches, tufts and flowers. Some plants and
## flowers are pickable; those the server says are picked are simply not drawn
## until they grow back.
##
## The decoration is split into square chunks, each its own canvas item, so
## the renderer can skip every chunk that is off screen. (One big item makes
## the renderer walk all of its tens of thousands of rectangles every frame.)
## Picking or regrowing something only redraws the chunk(s) it sits in.

const WorldMap = preload("res://scripts/world_map.gd")
const Meadow = preload("res://scripts/meadow.gd")

const CHUNK := 320  # chunk edge in pixels (8 tiles)


## One square of the ground: replays the rectangles assigned to it, skipping
## the ones that belong to a picked plant/flower.
class Chunk extends Node2D:
	var rects: Array[Rect2] = []
	var colors := PackedColorArray()
	var ids := PackedInt32Array()  # pickable id per rectangle, or -1 for plain decoration
	var picked: Dictionary  # shared with Ground

	func _draw() -> void:
		for i in rects.size():
			if ids[i] >= 0 and picked.has(ids[i]):
				continue
			draw_rect(rects[i], colors[i])


var picked := {}  # ids of picked plants/flowers (not drawn)
var _chunks := {}  # Vector2i -> Chunk
var _id_chunks := {}  # pickable id -> Array of the chunks holding its rectangles


func _ready() -> void:
	z_index = -10  # below trees and characters
	_generate()
	for chunk in _chunks.values():
		add_child(chunk)


func _add(rect: Rect2, color: Color, id := -1) -> void:
	var key := Vector2i(int(floorf(rect.position.x / CHUNK)), int(floorf(rect.position.y / CHUNK)))
	if not _chunks.has(key):
		var fresh := Chunk.new()
		fresh.picked = picked
		_chunks[key] = fresh
	var chunk: Chunk = _chunks[key]
	chunk.rects.append(rect)
	chunk.colors.append(color)
	chunk.ids.append(id)
	if id >= 0:
		if not _id_chunks.has(id):
			_id_chunks[id] = []
		if not _id_chunks[id].has(chunk):
			_id_chunks[id].append(chunk)


func _generate() -> void:
	var size := WorldMap.SIZE
	# Grass base, one rectangle per chunk (drawn first, so it sits underneath).
	for cy in int(ceilf(size.y / CHUNK)):
		for cx in int(ceilf(size.x / CHUNK)):
			var origin := Vector2(cx * CHUNK, cy * CHUNK)
			_add(Rect2(origin, Vector2(minf(CHUNK, size.x - origin.x), minf(CHUNK, size.y - origin.y))), Meadow.BASE)
	var meadow := Meadow.visual()
	for patch in meadow["patches"]:
		_add(patch[0], patch[1])
	for shape in meadow["shapes"]:
		for part in shape["rects"]:
			_add(part[0], part[1], shape["id"])


func is_picked(id: int) -> bool:
	return picked.has(id)


## Hide (picked) or show (grown back) one plant/flower.
func set_picked(id: int, is_picked: bool) -> void:
	if is_picked:
		picked[id] = true
	else:
		picked.erase(id)
	for chunk in _id_chunks.get(id, []):
		chunk.queue_redraw()


## Make exactly `picked_ids` the picked ones (used when joining).
func reset_picked(picked_ids: Array) -> void:
	for id in picked.keys():
		set_picked(id, false)
	for id in picked_ids:
		set_picked(id, true)
