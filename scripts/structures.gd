extends RefCounted
## Things players can build: which inventory item places which structure,
## and whether it blocks movement. Shared by client and server.
##
## Each map tile can hold one *floor* (walkable) and one *object* (a wall or a
## station: solid). See WorldMap.set_floor / set_object for the shared state.

const WorldMap = preload("res://scripts/world_map.gd")
const ItemsScript = preload("res://scripts/items.gd")

const STATION_REACH := 130.0  # a station counts as "nearby" within this many pixels (about 3 tiles)

const KINDS := {
	"floor": {"item": "wood_floor", "solid": false},
	"wall": {"item": "stone_wall", "solid": true},
	"crafting_table": {"item": "crafting_table", "solid": true},
	"smelting_station": {"item": "smelting_station", "solid": true},
	"anvil": {"item": "anvil", "solid": true},
}


## The structure kind an inventory item places, or "" if it is not placeable.
static func kind_for_item(item: String) -> String:
	for kind in KINDS:
		if KINDS[kind]["item"] == item:
			return kind
	return ""


static func item_for_kind(kind: String) -> String:
	return KINDS[kind]["item"]


static func is_solid(kind: String) -> bool:
	return KINDS[kind]["solid"]


## The kinds of built object within STATION_REACH of `pos`, e.g. ["crafting_table"].
## `objects` is WorldMap.objects() (cell -> kind).
static func nearby_kinds(objects: Dictionary, pos: Vector2) -> Array:
	var kinds := []
	for cell in objects:
		if objects[cell] not in kinds and WorldMap.cell_center(cell).distance_to(pos) <= STATION_REACH:
			kinds.append(objects[cell])
	return kinds


## "Needs a Crafting Table nearby" / "Needs an Anvil nearby".
static func needs_text(kind: String) -> String:
	var name: String = ItemsScript.display_name(item_for_kind(kind))
	return "Needs %s %s nearby" % ["an" if name[0] in "AEIOU" else "a", name]
