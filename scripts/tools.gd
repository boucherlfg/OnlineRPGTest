extends RefCounted
## Tools: carrying one in the inventory is what lets you chop trees (an axe) or
## break boulders (a pickaxe). "power" is how much damage one hit does; the best
## tool you carry is used. Shared by the server (which enforces it) and the client.

const TOOLS := {
	"stone_axe": {"kind": "axe", "power": 1},
	"iron_axe": {"kind": "axe", "power": 2},  # fells a tree in 2 hits instead of 3
	"stone_pickaxe": {"kind": "pickaxe", "power": 1},
	"iron_pickaxe": {"kind": "pickaxe", "power": 2},  # breaks boulders twice as fast
}

## What to tell a player who tries without the tool.
const MISSING := {
	"axe": "Needs an axe to chop trees",
	"pickaxe": "Needs a pickaxe to break boulders",
}


## The power of the best tool of this kind ("axe" / "pickaxe") in an inventory
## (an array of null / {item, count}); 0 if there is none.
static func best_power(inventory: Array, kind: String) -> int:
	var best := 0
	for slot in inventory:
		if slot != null and TOOLS.has(slot["item"]) and TOOLS[slot["item"]]["kind"] == kind:
			best = maxi(best, TOOLS[slot["item"]]["power"])
	return best
