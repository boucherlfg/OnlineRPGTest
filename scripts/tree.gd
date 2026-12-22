extends Node2D
## A small layered pixel-art tree (trunk, foliage, shaded foliage). The node's
## origin is the base of the trunk, so the tree depth-sorts with characters.

const WorldMap = preload("res://scripts/world_map.gd")

const W := 12
const H := 16
const PIXEL := 4.0

const MASKS := {
	"trunk": [
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		".....##.....",
		".....##.....",
		".....##.....",
		".....##.....",
		".....##.....",
		"....####....",
	],
	"foliage": [
		"....####....",
		"..########..",
		".##########.",
		".##########.",
		"############",
		"############",
		".##########.",
		"############",
		".##########.",
		"..########..",
		"....####....",
		"............",
		"............",
		"............",
		"............",
		"............",
	],
	"shade": [
		"............",
		"............",
		"............",
		"..........#.",
		"........####",
		"........####",
		"......#####.",
		"......######",
		".....######.",
		"....######..",
		"....####....",
		"............",
		"............",
		"............",
		"............",
		"............",
	],
}

const TRUNK := Color("#6b4a2b")
const LEAVES := ["#3f8f3f", "#3f8f3f", "#2f7a3a", "#2f7a3a", "#4aa04a", "#6a9a30", "#4aa04a", "#d0802a"]

static var _textures := {}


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
	# Base of the trunk sits near the bottom of its cell.
	position = WorldMap.cell_center(cell) + Vector2(0, 18)
	var leaf := Color(LEAVES[(cell.x * 31 + cell.y * 17) % LEAVES.size()])
	_add_layer("trunk", TRUNK)
	_add_layer("foliage", leaf)
	_add_layer("shade", leaf.darkened(0.25))


func _add_layer(part: String, color: Color) -> void:
	var s := Sprite2D.new()
	s.texture = _texture(part)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.offset = Vector2(0, -H / 2.0)  # origin = bottom centre of the sprite
	s.scale = Vector2(PIXEL, PIXEL)
	s.modulate = color
	add_child(s)


func _draw() -> void:
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 18.0, Color(0, 0, 0, 0.25))
