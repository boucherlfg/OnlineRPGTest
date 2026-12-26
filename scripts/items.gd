extends RefCounted
## Shared item definitions, used by the server (stacking rules) and clients
## (icons, names).

const GroundItem = preload("res://scripts/ground_item.gd")

const SLOTS := 10
const ITEMS := {
	"log": {"name": "Log", "max_stack": 20},
	"branch": {"name": "Branch", "max_stack": 20},
	"rock": {"name": "Rock", "max_stack": 20},
	"plant": {"name": "Plant", "max_stack": 20},
	"flower_white": {"name": "White Flower", "max_stack": 20},
	"flower_yellow": {"name": "Yellow Flower", "max_stack": 20},
	"flower_pink": {"name": "Pink Flower", "max_stack": 20},
	"flower_blue": {"name": "Blue Flower", "max_stack": 20},
	"rabbit_meat": {"name": "Rabbit Meat", "max_stack": 10},
	"bone": {"name": "Bone", "max_stack": 20},
	"fur": {"name": "Fur", "max_stack": 20},
	"iron": {"name": "Iron Ore", "max_stack": 20},
	"coal": {"name": "Coal", "max_stack": 20},
	"diamond": {"name": "Diamond", "max_stack": 10},
	"flint": {"name": "Flint", "max_stack": 20},
	"plank": {"name": "Plank", "max_stack": 20},
	"torch": {"name": "Torch", "max_stack": 10},
	"cooked_meat": {"name": "Cooked Meat", "max_stack": 10},
	"iron_ingot": {"name": "Iron Ingot", "max_stack": 20},
	"stone_axe": {"name": "Stone Axe", "max_stack": 1, "tip": "Carry it to chop trees"},
	"iron_axe": {"name": "Iron Axe", "max_stack": 1, "tip": "Chops trees faster"},
	"stone_pickaxe": {"name": "Stone Pickaxe", "max_stack": 1, "tip": "Carry it to break boulders"},
	"iron_pickaxe": {"name": "Iron Pickaxe", "max_stack": 1, "tip": "Breaks boulders twice as fast"},
	"bandage": {"name": "Bandage", "max_stack": 10},
	"crafting_table": {"name": "Crafting Table", "max_stack": 5},
	"smelting_station": {"name": "Smelting Station", "max_stack": 5},
	"anvil": {"name": "Anvil", "max_stack": 5},
	"wood_floor": {"name": "Wood Floor", "max_stack": 50},
	"stone_wall": {"name": "Stone Wall", "max_stack": 50},
}


static func max_stack(item: String) -> int:
	return ITEMS[item]["max_stack"]


## A short description for tools ("" for everything else).
static func tip(item: String) -> String:
	return ITEMS[item].get("tip", "")


static func display_name(item: String) -> String:
	return ITEMS[item]["name"]


static func icon(item: String) -> Texture2D:
	return GroundItem.icon_texture(item) if ITEMS.has(item) else null


## Move/merge/swap the stack in slot `from` onto slot `to`, in place. Shared
## by the server (authoritative) and the client (instant prediction).
## Returns false when nothing changed.
static func move_slot(inv: Array, from: int, to: int) -> bool:
	if from == to or from < 0 or to < 0 or from >= inv.size() or to >= inv.size():
		return false
	var a = inv[from]
	if a == null:
		return false
	var b = inv[to]
	if b == null:  # move to an empty slot
		inv[to] = a
		inv[from] = null
		return true
	if b["item"] == a["item"]:  # merge as much as fits
		var room: int = max_stack(b["item"]) - b["count"]
		if room <= 0:
			return false
		var moved := mini(room, a["count"])
		b["count"] += moved
		a["count"] -= moved
		if a["count"] == 0:
			inv[from] = null
		return true
	inv[from] = b  # different items: swap
	inv[to] = a
	return true
