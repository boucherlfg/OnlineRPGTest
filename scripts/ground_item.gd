extends Node2D
## An item pile lying on the ground (logs, branches...). Pixel art, with a
## little bounce when it lands and a count label for piles. Purely visual: the
## server owns pickup. Also builds the matching inventory icons.

const PIXEL := 3.0

const BARK := Color("#6b4a2b")
const WOOD := Color("#d2a96a")
const TWIG := Color("#7d5a35")
const LEAF := Color("#4f9a45")
const MEAT := Color("#b5523b")
const PLANK := Color("#c69a5d")
const PLANK_DARK := Color("#9c7440")
const HANDLE := Color("#8a5a2b")
const FLAME := Color("#f08a24")
const FLAME_CORE := Color("#ffd84a")
const COOKED := Color("#8a4a2a")
const COOKED_LIGHT := Color("#c27a45")
const INGOT := Color("#9aa5b3")
const INGOT_LIGHT := Color("#dfe6ee")
const INGOT_SHADE := Color("#6e7886")
const CLOTH := Color("#efe6d0")
const CROSS := Color("#d64545")
const FLOOR_WOOD := Color("#b88a52")
const FLOOR_DARK := Color("#8f6a3a")
const FLOOR_LIGHT := Color("#d2a870")
const WALL_STONE := Color("#8b8f94")
const WALL_TOP := Color("#c4c8cd")
const WALL_MORTAR := Color("#666a71")
const TABLE_TOP := Color("#c28a4a")
const TABLE_EDGE := Color("#8f5f30")
const TABLE_LEG := Color("#7a4f27")
const FURNACE := Color("#7b7f86")
const FURNACE_DARK := Color("#5a5d63")
const FURNACE_HOLE := Color("#1a1a1c")
const ANVIL := Color("#4a4f58")
const ANVIL_LIGHT := Color("#8f99a6")
const IRON_RUST := Color("#b5653a")
const IRON_GLINT := Color("#e0a070")
const COAL := Color("#2b2d31")
const COAL_LIGHT := Color("#5a5d65")
const DIAMOND := Color("#6fe0f2")
const DIAMOND_LIGHT := Color("#e2fcff")
const DIAMOND_DARK := Color("#3aa9c0")
const FLINT := Color("#4b5661")
const FLINT_LIGHT := Color("#90a1b0")
const BONE_LIGHT := Color("#f0e6d0")
const BONE_SHADE := Color("#c9bca1")
const FUR := Color("#a8896a")
const FUR_LIGHT := Color("#d9c5a5")
const BONE := Color("#f0e6d0")
const PLANT := Color("#5fa84a")
const PLANT_TIP := Color("#b4e590")
const STEM := Color("#3f7a35")
const FLOWER_CENTRE := Color("#e8b53a")
const ROCK := Color("#8b8f94")
const ROCK_SHADE := Color("#656970")
const ROCK_LIGHT := Color("#b9bdc2")

# Shared flower shapes (5x7): stem + leaf, petals, centre.
const FLOWER_STEM := [
	".....",
	".....",
	".....",
	"..#..",
	".##..",
	"..##.",
	"..#..",
]
const FLOWER_PETALS := [
	".###.",
	"#####",
	".###.",
	".....",
	".....",
	".....",
	".....",
]
const FLOWER_MIDDLE := [
	".....",
	"..#..",
	".....",
	".....",
	".....",
	".....",
	".....",
]

# Per item: pixel size and colour layers (drawn back to front).
const ART := {
	"wood_floor": {
		"size": Vector2i(10, 10),
		"layers": [
			{"color": FLOOR_WOOD, "mask": [
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
			]},
			{"color": FLOOR_LIGHT, "mask": [
				"##########",
				"..........",
				"..........",
				"..........",
				"..........",
				"##########",
				"..........",
				"..........",
				"..........",
				"..........",
			]},
			{"color": FLOOR_DARK, "mask": [
				"..........",
				".#......#.",
				"..........",
				"..........",
				"##########",
				"..........",
				"..#.......",
				"..........",
				".......#..",
				"##########",
			]},
		],
	},
	"stone_wall": {
		"size": Vector2i(10, 12),
		"layers": [
			{"color": WALL_STONE, "mask": [
				".########.",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
			]},
			{"color": WALL_TOP, "mask": [
				".########.",
				"##########",
				"##########",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
			]},
			{"color": WALL_MORTAR, "mask": [
				"..........",
				"..........",
				"..........",
				"....#.....",
				"....#.....",
				"##########",
				"..#....#..",
				"..#....#..",
				"##########",
				"....#.....",
				"....#.....",
				"##########",
			]},
		],
	},
	"crafting_table": {
		"size": Vector2i(10, 9),
		"layers": [
			{"color": TABLE_TOP, "mask": [
				"##########",
				"##########",
				"##########",
				"##########",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
			]},
			{"color": TABLE_EDGE, "mask": [
				"..........",
				"..........",
				"..........",
				"##########",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
			]},
			{"color": TABLE_LEG, "mask": [
				"..........",
				"..........",
				"..........",
				"..........",
				".##....##.",
				".##....##.",
				".########.",
				".##....##.",
				".##....##.",
			]},
			{"color": INGOT, "mask": [
				"..........",
				"...###....",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
			]},
			{"color": HANDLE, "mask": [
				"..........",
				"..........",
				"...#......",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
			]},
		],
	},
	"smelting_station": {
		"size": Vector2i(10, 11),
		"layers": [
			{"color": FURNACE, "mask": [
				"......###.",
				"......###.",
				".########.",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
				"##########",
			]},
			{"color": FURNACE_DARK, "mask": [
				"..........",
				"..........",
				"..........",
				"...#...#..",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"...#...#..",
				"##########",
			]},
			{"color": FURNACE_HOLE, "mask": [
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"...####...",
				"...####...",
				"...####...",
				"...####...",
				"..........",
				"..........",
			]},
			{"color": FLAME, "mask": [
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"....##....",
				"...####...",
				"...####...",
				"..........",
				"..........",
			]},
			{"color": FLAME_CORE, "mask": [
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
				"....##....",
				"....##....",
				"..........",
				"..........",
			]},
		],
	},
	"anvil": {
		"size": Vector2i(10, 7),
		"layers": [
			{"color": ANVIL, "mask": [
				"..########",
				"#########.",
				".########.",
				"...####...",
				"...####...",
				"..######..",
				".########.",
			]},
			{"color": ANVIL_LIGHT, "mask": [
				"..########",
				"#######...",
				"..........",
				"..........",
				"..........",
				"..........",
				"..........",
			]},
		],
	},
	"plank": {
		"size": Vector2i(8, 5),
		"layers": [
			{"color": PLANK, "mask": [
				"########",
				"########",
				"########",
				"########",
				"########",
			]},
			{"color": PLANK_DARK, "mask": [
				"..#...#.",
				"........",
				"########",
				"........",
				".#...#..",
			]},
		],
	},
	"torch": {
		"size": Vector2i(5, 9),
		"layers": [
			{"color": HANDLE, "mask": [
				".....",
				".....",
				".....",
				"..#..",
				"..#..",
				"..#..",
				"..#..",
				"..#..",
				"..#..",
			]},
			{"color": FLAME, "mask": [
				"..#..",
				".###.",
				".###.",
				"..#..",
				".....",
				".....",
				".....",
				".....",
				".....",
			]},
			{"color": FLAME_CORE, "mask": [
				".....",
				"..#..",
				"..#..",
				".....",
				".....",
				".....",
				".....",
				".....",
				".....",
			]},
		],
	},
	"cooked_meat": {
		"size": Vector2i(8, 6),
		"layers": [
			{"color": BONE, "mask": [
				"........",
				"........",
				"........",
				"....#...",
				".....#..",
				"......##",
			]},
			{"color": COOKED, "mask": [
				".####...",
				"######..",
				"######..",
				".####...",
				"........",
				"........",
			]},
			{"color": COOKED_LIGHT, "mask": [
				"..##....",
				".#......",
				"........",
				"........",
				"........",
				"........",
			]},
		],
	},
	"iron_ingot": {
		"size": Vector2i(8, 4),
		"layers": [
			{"color": INGOT, "mask": [
				".######.",
				"########",
				"########",
				"########",
			]},
			{"color": INGOT_LIGHT, "mask": [
				".######.",
				"#.......",
				"........",
				"........",
			]},
			{"color": INGOT_SHADE, "mask": [
				"........",
				"........",
				".######.",
				"########",
			]},
		],
	},
	"stone_axe": {
		"size": Vector2i(8, 8),
		"layers": [
			{"color": HANDLE, "mask": [
				"........",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
			]},
			{"color": ROCK, "mask": [
				"..####..",
				"..#####.",
				"..####..",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
			{"color": ROCK_LIGHT, "mask": [
				"..##....",
				"..#.....",
				"........",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
		],
	},
	"iron_axe": {
		"size": Vector2i(8, 8),
		"layers": [
			{"color": HANDLE, "mask": [
				"........",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
			]},
			{"color": INGOT, "mask": [
				"..####..",
				"..#####.",
				"..####..",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
			{"color": INGOT_LIGHT, "mask": [
				"..##....",
				"..#.....",
				"........",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
		],
	},
	"stone_pickaxe": {
		"size": Vector2i(8, 8),
		"layers": [
			{"color": HANDLE, "mask": [
				"........",
				"........",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
			]},
			{"color": ROCK, "mask": [
				".######.",
				"##....##",
				"#......#",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
			{"color": ROCK_LIGHT, "mask": [
				"..###...",
				".#......",
				"........",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
		],
	},
	"iron_pickaxe": {
		"size": Vector2i(8, 8),
		"layers": [
			{"color": HANDLE, "mask": [
				"........",
				"........",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
				"...#....",
			]},
			{"color": INGOT, "mask": [
				".######.",
				"##....##",
				"#......#",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
			{"color": INGOT_LIGHT, "mask": [
				"..###...",
				".#......",
				"........",
				"........",
				"........",
				"........",
				"........",
				"........",
			]},
		],
	},
	"bandage": {
		"size": Vector2i(7, 4),
		"layers": [
			{"color": CLOTH, "mask": [
				".#####.",
				"#######",
				"#######",
				".#####.",
			]},
			{"color": CROSS, "mask": [
				"...#...",
				"..###..",
				"...#...",
				".......",
			]},
		],
	},
	"iron": {
		"size": Vector2i(8, 6),
		"layers": [
			{"color": ROCK, "mask": [
				"..####..",
				".######.",
				"########",
				"########",
				".######.",
				"..####..",
			]},
			{"color": ROCK_SHADE, "mask": [
				"........",
				"........",
				"......##",
				".....###",
				"..#####.",
				"..###...",
			]},
			{"color": IRON_RUST, "mask": [
				"........",
				".#..#...",
				"...#..#.",
				".#...#..",
				"....#...",
				"........",
			]},
			{"color": IRON_GLINT, "mask": [
				"........",
				"........",
				"...#....",
				"........",
				"........",
				"........",
			]},
		],
	},
	"coal": {
		"size": Vector2i(7, 6),
		"layers": [
			{"color": COAL, "mask": [
				"..###..",
				".#####.",
				"#######",
				"#######",
				".#####.",
				"..###..",
			]},
			{"color": COAL_LIGHT, "mask": [
				"..#....",
				".##....",
				"#......",
				".......",
				".......",
				".......",
			]},
		],
	},
	"diamond": {
		"size": Vector2i(7, 7),
		"layers": [
			{"color": DIAMOND_DARK, "mask": [
				".......",
				".......",
				".......",
				"#######",
				".#####.",
				"..###..",
				"...#...",
			]},
			{"color": DIAMOND, "mask": [
				"..###..",
				".#####.",
				"#######",
				".......",
				".......",
				".......",
				".......",
			]},
			{"color": DIAMOND_LIGHT, "mask": [
				"..#....",
				".#.....",
				"#.#....",
				".......",
				".......",
				".......",
				".......",
			]},
		],
	},
	"flint": {
		"size": Vector2i(7, 6),
		"layers": [
			{"color": FLINT, "mask": [
				"...#...",
				"..###..",
				".#####.",
				"#######",
				".######",
				"..###..",
			]},
			{"color": FLINT_LIGHT, "mask": [
				"...#...",
				"..#....",
				".#.....",
				".......",
				".......",
				".......",
			]},
		],
	},
	"bone": {
		"size": Vector2i(8, 4),
		"layers": [
			{"color": BONE_LIGHT, "mask": [
				"##....##",
				"########",
				"########",
				"##....##",
			]},
			{"color": BONE_SHADE, "mask": [
				"........",
				"........",
				".######.",
				"........",
			]},
		],
	},
	"fur": {
		"size": Vector2i(7, 6),
		"layers": [
			{"color": FUR, "mask": [
				"..###..",
				".#####.",
				"#######",
				"#######",
				".#####.",
				"..###..",
			]},
			{"color": FUR_LIGHT, "mask": [
				"..#....",
				".##....",
				"#......",
				".......",
				".......",
				".......",
			]},
		],
	},
	"rabbit_meat": {
		"size": Vector2i(8, 6),
		"layers": [
			{"color": BONE, "mask": [
				"........",
				"........",
				"........",
				"....#...",
				".....#..",
				"......##",
			]},
			{"color": MEAT, "mask": [
				".####...",
				"######..",
				"######..",
				".####...",
				"........",
				"........",
			]},
		],
	},
	"plant": {
		"size": Vector2i(7, 6),
		"layers": [
			{"color": PLANT, "mask": [
				"...#...",
				".#.#.#.",
				".#.#.#.",
				".#####.",
				"..###..",
				"..###..",
			]},
			{"color": PLANT_TIP, "mask": [
				"...#...",
				".#...#.",
				".......",
				".......",
				".......",
				".......",
			]},
		],
	},
	"flower_white": {"size": Vector2i(5, 7), "layers": [
		{"color": STEM, "mask": FLOWER_STEM},
		{"color": Color("#f4f1e6"), "mask": FLOWER_PETALS},
		{"color": FLOWER_CENTRE, "mask": FLOWER_MIDDLE}]},
	"flower_yellow": {"size": Vector2i(5, 7), "layers": [
		{"color": STEM, "mask": FLOWER_STEM},
		{"color": Color("#f2d24b"), "mask": FLOWER_PETALS},
		{"color": Color("#b8731a"), "mask": FLOWER_MIDDLE}]},
	"flower_pink": {"size": Vector2i(5, 7), "layers": [
		{"color": STEM, "mask": FLOWER_STEM},
		{"color": Color("#e8739b"), "mask": FLOWER_PETALS},
		{"color": FLOWER_CENTRE, "mask": FLOWER_MIDDLE}]},
	"flower_blue": {"size": Vector2i(5, 7), "layers": [
		{"color": STEM, "mask": FLOWER_STEM},
		{"color": Color("#9ab8f0"), "mask": FLOWER_PETALS},
		{"color": FLOWER_CENTRE, "mask": FLOWER_MIDDLE}]},
	"log": {
		"size": Vector2i(10, 5),
		"layers": [
			{"color": BARK, "mask": [
				".########.",
				"##########",
				"##########",
				"##########",
				".########.",
			]},
			{"color": WOOD, "mask": [
				"..........",
				"##........",
				"##........",
				"##........",
				"..........",
			]},
		],
	},
	"rock": {
		"size": Vector2i(8, 6),
		"layers": [
			{"color": ROCK, "mask": [
				"..####..",
				".######.",
				"########",
				"########",
				".######.",
				"..####..",
			]},
			{"color": ROCK_SHADE, "mask": [
				"........",
				"........",
				"......##",
				".....###",
				"..#####.",
				"..###...",
			]},
			{"color": ROCK_LIGHT, "mask": [
				"........",
				".##.....",
				"##......",
				"........",
				"........",
				"........",
			]},
		],
	},
	"branch": {
		"size": Vector2i(12, 8),
		"layers": [
			{"color": TWIG, "mask": [
				"............",
				"...#....#...",
				"...#....#...",
				"############",
				".###########",
				"......#.....",
				"......#.....",
				"............",
			]},
			{"color": LEAF, "mask": [
				"..###..###..",
				"............",
				"............",
				"............",
				"............",
				"............",
				"............",
				".....###....",
			]},
		],
	},
}

static var _textures := {}

var _vis: Node2D
var _count_label: Label


## One texture per colour layer of an item (cached).
static func _layer_texture(item: String, layer: int) -> ImageTexture:
	var key := "%s_%d" % [item, layer]
	if not _textures.has(key):
		var size: Vector2i = ART[item]["size"]
		var rows: Array = ART[item]["layers"][layer]["mask"]
		var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		for y in size.y:
			for x in size.x:
				if rows[y][x] == "#":
					img.set_pixel(x, y, Color.WHITE)
		_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


## Public accessor (used by scripts/structure.gd to draw placed buildings).
static func layer_texture(item: String, layer: int) -> ImageTexture:
	return _layer_texture(item, layer)


## Composite, pre-coloured icon for inventory slots.
static func icon_texture(item: String) -> ImageTexture:
	var key := "icon_" + item
	if not _textures.has(key):
		var size: Vector2i = ART[item]["size"]
		var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		for layer in ART[item]["layers"]:
			var rows: Array = layer["mask"]
			for y in size.y:
				for x in size.x:
					if rows[y][x] == "#":
						img.set_pixel(x, y, layer["color"])
		_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


func setup(id: int, item: String, count: int, pos: Vector2) -> void:
	position = pos
	rotation = (float((id * 7919) % 100) / 100.0 - 0.5) * 0.9  # a little variety
	_vis = Node2D.new()
	add_child(_vis)
	var layers: Array = ART[item]["layers"]
	for i in layers.size():
		var s := Sprite2D.new()
		s.texture = _layer_texture(item, i)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.scale = Vector2(PIXEL, PIXEL)
		s.modulate = layers[i]["color"]
		_vis.add_child(s)
	_count_label = Label.new()
	_count_label.position = Vector2(-20, 2)
	_count_label.size = Vector2(40, 22)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_label.add_theme_font_size_override("font_size", 18)
	_count_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_count_label.add_theme_constant_override("outline_size", 5)
	add_child(_count_label)
	set_count(count)
	# Drop in with a bounce.
	_vis.position.y = -26.0
	var tw := create_tween()
	tw.tween_property(_vis, "position:y", 0.0, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Piles of more than one show how many there are.
func set_count(count: int) -> void:
	_count_label.text = "x%d" % count
	_count_label.visible = count > 1
	_vis.scale = Vector2.ONE * (1.0 if count < 5 else 1.25)  # bigger pile = bigger items


func pick_up() -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_vis, "position:y", -14.0, 0.15)
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.chain().tween_callback(queue_free)


func _draw() -> void:
	draw_set_transform(Vector2(0, 7), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 14.0, Color(0, 0, 0, 0.22))
