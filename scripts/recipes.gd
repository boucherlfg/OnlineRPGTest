extends RefCounted
## Crafting recipes, shared by the server (which does the crafting) and the
## client (which shows the menu). "station" is the kind of built object that must
## be within reach to craft it (see scripts/structures.gd), or "" for by hand. To add one, append an entry here and, if it
## makes a new item, define that item in scripts/items.gd and its art in
## scripts/ground_item.gd.

const RECIPES := [
	# By hand (no station needed):
	{"id": "plank", "station": "", "inputs": {"log": 1}, "output": {"item": "plank", "count": 2}},
	{"id": "torch", "station": "", "inputs": {"branch": 1, "coal": 1}, "output": {"item": "torch", "count": 2}},
	{"id": "bandage", "station": "", "inputs": {"plant": 2, "fur": 1}, "output": {"item": "bandage", "count": 1}},
	{"id": "crafting_table", "station": "", "inputs": {"plank": 4}, "output": {"item": "crafting_table", "count": 1}},
	# The first tools are made by hand from things that fall on the ground by themselves
	# (rocks, flint, branches), so a new player can always get started:
	{"id": "stone_axe", "station": "", "inputs": {"rock": 2, "flint": 1, "branch": 1}, "output": {"item": "stone_axe", "count": 1}},
	{"id": "stone_pickaxe", "station": "", "inputs": {"rock": 3, "flint": 1, "branch": 2}, "output": {"item": "stone_pickaxe", "count": 1}},
	# At a crafting table:
	{"id": "wood_floor", "station": "crafting_table", "inputs": {"plank": 1}, "output": {"item": "wood_floor", "count": 2}},
	{"id": "stone_wall", "station": "crafting_table", "inputs": {"rock": 3}, "output": {"item": "stone_wall", "count": 2}},
	{"id": "smelting_station", "station": "crafting_table", "inputs": {"rock": 8, "coal": 2}, "output": {"item": "smelting_station", "count": 1}},
	{"id": "anvil", "station": "crafting_table", "inputs": {"iron_ingot": 4}, "output": {"item": "anvil", "count": 1}},
	# At a smelting station (it has a fire):
	{"id": "cooked_meat", "station": "smelting_station", "inputs": {"rabbit_meat": 1, "branch": 1}, "output": {"item": "cooked_meat", "count": 1}},
	{"id": "iron_ingot", "station": "smelting_station", "inputs": {"iron": 2, "coal": 1}, "output": {"item": "iron_ingot", "count": 1}},
	# At an anvil:
	{"id": "iron_axe", "station": "anvil", "inputs": {"iron_ingot": 2, "branch": 2}, "output": {"item": "iron_axe", "count": 1}},
	{"id": "iron_pickaxe", "station": "anvil", "inputs": {"iron_ingot": 2, "branch": 2}, "output": {"item": "iron_pickaxe", "count": 1}},
]


## The recipe with this id, or {} if there is none.
static func find(recipe_id: String) -> Dictionary:
	for recipe in RECIPES:
		if recipe["id"] == recipe_id:
			return recipe
	return {}
