extends Node2D
## A built structure on the map (floor, wall, crafting table...): the same pixel
## art as the inventory icon, drawn four screen pixels per art pixel. The node's
## origin is the bottom-centre of its tile for objects (so tall things depth-sort
## with characters) and the tile centre for floors.

const WorldMap = preload("res://scripts/world_map.gd")
const GroundItem = preload("res://scripts/ground_item.gd")
const Structures = preload("res://scripts/structures.gd")

const PIXEL := 4.0

var kind := ""
var height := 0.0  # sprite height in screen pixels (for tap hit-testing)


func setup(cell: Vector2i, structure_kind: String) -> void:
	kind = structure_kind
	var item := Structures.item_for_kind(kind)
	var size: Vector2i = GroundItem.ART[item]["size"]
	var layers: Array = GroundItem.ART[item]["layers"]
	height = size.y * PIXEL
	if kind == "floor":
		position = WorldMap.cell_center(cell)
		z_index = -6  # above the grass, below everything that stands on it
	else:
		position = WorldMap.cell_center(cell) + Vector2(0, WorldMap.CELL / 2.0)
	for i in layers.size():
		var s := Sprite2D.new()
		s.texture = GroundItem.layer_texture(item, i)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if kind != "floor":
			s.offset = Vector2(0, -size.y / 2.0)  # origin = bottom centre
		s.scale = Vector2(PIXEL, PIXEL)
		s.modulate = layers[i]["color"]
		add_child(s)
	if kind != "floor":  # a soft shadow under solid objects
		queue_redraw()


## A little pop when it is placed.
func pop() -> void:
	scale = Vector2(0.7, 0.7)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	if kind == "" or kind == "floor":
		return
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, 20.0, Color(0, 0, 0, 0.22))
