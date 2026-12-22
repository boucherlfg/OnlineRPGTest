extends RefCounted
## Shared item definitions, used by the server (stacking rules) and clients
## (icons, names).

const LogItem = preload("res://scripts/log_item.gd")

const SLOTS := 10
const ITEMS := {
	"log": {"name": "Log", "max_stack": 20},
}


static func max_stack(item: String) -> int:
	return ITEMS[item]["max_stack"]


static func display_name(item: String) -> String:
	return ITEMS[item]["name"]


static func icon(item: String) -> Texture2D:
	match item:
		"log":
			return LogItem.icon_texture()
	return null
