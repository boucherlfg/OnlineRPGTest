extends RefCounted
## Crafting recipes, shared by the server (which does the crafting) and the
## client (which shows the menu). To add one, append an entry here and, if it
## makes a new item, define that item in scripts/items.gd and its art in
## scripts/ground_item.gd.

const RECIPES := [
	{"id": "plank", "inputs": {"log": 1}, "output": {"item": "plank", "count": 2}},
	{"id": "torch", "inputs": {"branch": 1, "coal": 1}, "output": {"item": "torch", "count": 2}},
	{"id": "cooked_meat", "inputs": {"rabbit_meat": 1, "branch": 1}, "output": {"item": "cooked_meat", "count": 1}},
	{"id": "iron_ingot", "inputs": {"iron": 2, "coal": 1}, "output": {"item": "iron_ingot", "count": 1}},
	{"id": "stone_axe", "inputs": {"rock": 2, "flint": 1, "branch": 1}, "output": {"item": "stone_axe", "count": 1}},
	{"id": "iron_pickaxe", "inputs": {"iron_ingot": 2, "branch": 2}, "output": {"item": "iron_pickaxe", "count": 1}},
	{"id": "bandage", "inputs": {"plant": 2, "fur": 1}, "output": {"item": "bandage", "count": 1}},
	# Things to build (select one in the inventory, then tap the map to place it):
	{"id": "wood_floor", "inputs": {"plank": 1}, "output": {"item": "wood_floor", "count": 2}},
	{"id": "stone_wall", "inputs": {"rock": 3}, "output": {"item": "stone_wall", "count": 2}},
	{"id": "crafting_table", "inputs": {"plank": 4}, "output": {"item": "crafting_table", "count": 1}},
	{"id": "smelting_station", "inputs": {"rock": 8, "coal": 2}, "output": {"item": "smelting_station", "count": 1}},
	{"id": "anvil", "inputs": {"iron_ingot": 4}, "output": {"item": "anvil", "count": 1}},
]


## The recipe with this id, or {} if there is none.
static func find(recipe_id: String) -> Dictionary:
	for recipe in RECIPES:
		if recipe["id"] == recipe_id:
			return recipe
	return {}
