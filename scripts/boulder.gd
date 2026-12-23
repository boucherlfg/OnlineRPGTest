extends Node2D
## A pixel-art boulder (body, shade, highlight) that shakes when hit, bursts into
## fragments when broken, and leaves a small pile of rubble until it comes back.
## The node's origin is the base of the boulder, so it depth-sorts with characters.

const WorldMap = preload("res://scripts/world_map.gd")

const W := 14
const H := 11
const PIXEL := 3.0

const MASKS := {
	"body": [
		"....######....",
		"..##########..",
		".############.",
		".############.",
		"##############",
		"##############",
		"##############",
		"##############",
		".############.",
		"..##########..",
		"...########...",
	],
	"shade": [
		"..............",
		"..............",
		"...........#..",
		"...........##.",
		"..........####",
		"........######",
		"......########",
		".....#########",
		"....########..",
		"....########..",
		"....#######...",
	],
	"light": [
		"..............",
		"...###........",
		"..##..........",
		"..#...........",
		"..............",
		"..............",
		"..............",
		"..............",
		"..............",
		"..............",
		"..............",
	],
	"flecks": [
		"..............",
		"..............",
		".....#...#....",
		"..#....#......",
		"......#...#.#.",
		".##.....#.....",
		".....#....#...",
		"..#......#....",
		"......#...#...",
		"..............",
		"..............",
	],
	"glints": [
		"..............",
		"..............",
		"......#.......",
		"..............",
		"..............",
		"........#.....",
		"..............",
		"...#..........",
		"..............",
		"..............",
		"..............",
	],
	"rubble": [
		"..............",
		"..............",
		"..............",
		"..............",
		"..............",
		"..............",
		"..............",
		"..............",
		"...##....##...",
		"..####..####..",
		"...###..###...",
	],
}

const STONE := Color("#8b8f94")
const SHADE := Color("#666a71")
const LIGHT := Color("#bcc0c5")

# Colours per boulder kind (see WorldMap.boulder_kind). Ore boulders add flecks.
const PALETTES := {
	"stone": {"body": STONE, "shade": SHADE, "light": LIGHT},
	"iron": {"body": STONE, "shade": SHADE, "light": LIGHT,
		"flecks": Color("#b5653a"), "glints": Color("#e0a070")},
	"coal": {"body": Color("#4c4f55"), "shade": Color("#32343a"), "light": Color("#767980"),
		"flecks": Color("#15161a"), "glints": Color("#a0a6b0")},
}

static var _textures := {}

var _vis: Node2D
var _body: Sprite2D
var _shade: Sprite2D
var _light: Sprite2D
var _flecks: Sprite2D
var _glints: Sprite2D
var _rubble: Sprite2D
var _color := STONE
var _broken := false


static func _texture(part: String) -> ImageTexture:
	if not _textures.has(part):
		var rows: Array = MASKS[part]
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		for y in H:
			for x in W:
				if rows[y][x] == "#":
					img.set_pixel(x, y, Color.WHITE)
		_textures[part] = ImageTexture.create_from_image(img)
	return _textures[part]


func setup(cell: Vector2i) -> void:
	# Base of the boulder sits near the bottom of its cell.
	position = WorldMap.cell_center(cell) + Vector2(0, 16)
	_vis = Node2D.new()
	add_child(_vis)
	var palette: Dictionary = PALETTES[WorldMap.boulder_kind(cell)]
	_color = palette["body"]
	_body = _add_layer("body", palette["body"])
	_shade = _add_layer("shade", palette["shade"])
	if palette.has("flecks"):  # ore boulders: speckled with their ore
		_flecks = _add_layer("flecks", palette["flecks"])
		_glints = _add_layer("glints", palette["glints"])
	_light = _add_layer("light", palette["light"])
	_rubble = _add_layer("rubble", _color.darkened(0.1))
	_rubble.hide()


func _add_layer(part: String, color: Color) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _texture(part)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.offset = Vector2(0, -H / 2.0)  # origin = bottom centre of the sprite
	s.scale = Vector2(PIXEL, PIXEL)
	s.modulate = color
	_vis.add_child(s)
	return s


## A hit: shake and chip off a few fragments.
func hit() -> void:
	var tw := create_tween()
	tw.tween_property(_vis, "position:x", 3.0, 0.04)
	tw.tween_property(_vis, "position:x", -2.0, 0.05)
	tw.tween_property(_vis, "position:x", 0.0, 0.05)
	_burst(5)


## Show the boulder intact (false) or broken into rubble (true).
func set_broken(broken: bool, with_effect := false) -> void:
	_broken = broken
	_body.visible = not broken
	_shade.visible = not broken
	_light.visible = not broken
	if _flecks != null:
		_flecks.visible = not broken
		_glints.visible = not broken
	_rubble.visible = broken
	queue_redraw()
	if broken and with_effect:
		_burst(16)


func _burst(amount: int) -> void:
	var p := CPUParticles2D.new()
	p.position = Vector2(0, -20)
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.7
	p.explosiveness = 0.95
	p.direction = Vector2(0, -1)
	p.spread = 90.0
	p.initial_velocity_min = 50.0
	p.initial_velocity_max = 120.0
	p.gravity = Vector2(0, 320)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 5.0
	p.color = _color
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


func _draw() -> void:
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 12.0 if _broken else 22.0, Color(0, 0, 0, 0.25))
