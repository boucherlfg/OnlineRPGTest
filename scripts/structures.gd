extends RefCounted
## Things players can build: which inventory item places which structure,
## and whether it blocks movement. Shared by client and server.
##
## Each map tile can hold one *floor* (walkable) and one *object* (a wall or a
## station: solid). See WorldMap.set_floor / set_object for the shared state.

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
