extends PanelContainer
## The crafting menu: one row per recipe showing what it makes, what it needs
## (have/need, green or red) and a Craft button that is only enabled when the
## player can afford it. It only displays and asks; the server does the crafting.

signal craft_requested(recipe_id: String)
signal close_requested

const Items = preload("res://scripts/items.gd")
const Recipes = preload("res://scripts/recipes.gd")
const Structures = preload("res://scripts/structures.gd")

const GOOD := Color("#8fe388")
const BAD := Color("#ff8a80")

var _rows := {}  # recipe id -> {"button": Button, "needs": {item: Label}, "station": Label}
var _inventory: Array = []
var _nearby: Array = []  # kinds of stations within reach of the player


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP  # taps on the menu never reach the map
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.11, 0.98)
	style.border_color = Color(0.55, 0.5, 0.42, 0.9)
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(20)
	add_theme_stylebox_override("panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "Crafting"
	title.add_theme_font_size_override("font_size", 34)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "X"
	close.custom_minimum_size = Vector2(64, 64)
	close.add_theme_font_size_override("font_size", 28)
	close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	for recipe in Recipes.RECIPES:
		list.add_child(_build_row(recipe))


func _icon(item: String, size: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = Items.icon(item)
	icon.custom_minimum_size = Vector2(size, size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _build_row(recipe: Dictionary) -> Control:
	var row_style := StyleBoxFlat.new()
	row_style.bg_color = Color(0.16, 0.17, 0.19, 0.9)
	row_style.set_corner_radius_all(10)
	row_style.set_content_margin_all(8)
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", row_style)
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	row.add_child(box)
	var out: Dictionary = recipe["output"]
	box.add_child(_icon(out["item"], 64))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	box.add_child(info)
	var name_label := Label.new()
	name_label.text = Items.display_name(out["item"]) + (" x%d" % out["count"] if out["count"] > 1 else "")
	name_label.add_theme_font_size_override("font_size", 26)
	info.add_child(name_label)

	var tip := Items.tip(out["item"])
	if tip != "":  # tools say what they are for
		var tip_label := Label.new()
		tip_label.text = tip
		tip_label.add_theme_font_size_override("font_size", 18)
		tip_label.add_theme_color_override("font_color", Color(0.72, 0.78, 0.9))
		info.add_child(tip_label)

	var station_label := Label.new()  # "Crafting Table nearby" (green) / "Needs a Crafting Table nearby" (red)
	station_label.add_theme_font_size_override("font_size", 20)
	station_label.visible = recipe["station"] != ""
	info.add_child(station_label)

	var needs := {}
	var ingredients := HBoxContainer.new()
	ingredients.add_theme_constant_override("separation", 18)
	info.add_child(ingredients)
	for item in recipe["inputs"]:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 6)
		chip.add_child(_icon(item, 30))
		var amount := Label.new()
		amount.add_theme_font_size_override("font_size", 22)
		chip.add_child(amount)
		ingredients.add_child(chip)
		needs[item] = amount

	var button := Button.new()
	button.text = "Craft"
	button.custom_minimum_size = Vector2(140, 64)
	button.add_theme_font_size_override("font_size", 26)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var recipe_id: String = recipe["id"]
	button.pressed.connect(func() -> void: craft_requested.emit(recipe_id))
	box.add_child(button)

	_rows[recipe_id] = {"button": button, "needs": needs, "station": station_label}
	return row


## Update every row from the player's inventory (an array of null / {item, count}).
func refresh(inventory: Array) -> void:
	_inventory = inventory
	_update_rows()


## Tell the menu which kinds of station are within reach right now.
func set_nearby(kinds: Array) -> void:
	if kinds.size() == _nearby.size() and kinds.all(func(k: String) -> bool: return k in _nearby):
		return  # unchanged
	_nearby = kinds.duplicate()
	_update_rows()


func _update_rows() -> void:
	var have := {}
	for slot in _inventory:
		if slot != null:
			have[slot["item"]] = have.get(slot["item"], 0) + slot["count"]
	for recipe in Recipes.RECIPES:
		var row: Dictionary = _rows[recipe["id"]]
		var affordable := true
		for item in recipe["inputs"]:
			var need: int = recipe["inputs"][item]
			var got: int = have.get(item, 0)
			var label: Label = row["needs"][item]
			label.text = "%d/%d" % [got, need]
			label.add_theme_color_override("font_color", GOOD if got >= need else BAD)
			affordable = affordable and got >= need
		var station: String = recipe["station"]
		var at_station := station == "" or station in _nearby
		if station != "":
			var station_name := Items.display_name(Structures.item_for_kind(station))
			var label: Label = row["station"]
			label.text = "%s nearby" % station_name if at_station else Structures.needs_text(station)
			label.add_theme_color_override("font_color", GOOD if at_station else BAD)
		row["button"].disabled = not (affordable and at_station)
