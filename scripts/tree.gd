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
	"stump": [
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
		"............",
		"............",
		"............",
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


var _vis: Node2D  # holds the sprite layers; shaken when the tree is hit
var _trunk: Sprite2D
var _foliage: Sprite2D
var _shade: Sprite2D
var _leaf: Color


func setup(cell: Vector2i) -> void:
	# Base of the trunk sits near the bottom of its cell.
	position = WorldMap.cell_center(cell) + Vector2(0, 18)
	_leaf = Color(LEAVES[(cell.x * 31 + cell.y * 17) % LEAVES.size()])
	_vis = Node2D.new()
	add_child(_vis)
	_trunk = _add_layer("trunk", TRUNK)
	_foliage = _add_layer("foliage", _leaf)
	_shade = _add_layer("shade", _leaf.darkened(0.25))


func _add_layer(part: String, color: Color) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _texture(part)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.offset = Vector2(0, -H / 2.0)  # origin = bottom centre of the sprite
	s.scale = Vector2(PIXEL, PIXEL)
	s.modulate = color
	_vis.add_child(s)
	return s


## An axe hit: shake the tree and shed a few leaves.
func hit() -> void:
	var tw := create_tween()
	tw.tween_property(_vis, "position:x", 4.0, 0.04)
	tw.tween_property(_vis, "position:x", -3.0, 0.06)
	tw.tween_property(_vis, "position:x", 0.0, 0.06)
	_burst(6)


## Show the tree as a stump (felled) or standing again.
func set_felled(felled: bool, with_effect := false) -> void:
	_foliage.visible = not felled
	_shade.visible = not felled
	_trunk.texture = _texture("stump" if felled else "trunk")
	queue_redraw()
	if felled and with_effect:
		_burst(18)


func _burst(amount: int) -> void:
	var p := CPUParticles2D.new()
	p.position = Vector2(0, -46)
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.8
	p.explosiveness = 0.9
	p.direction = Vector2(0, -1)
	p.spread = 80.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 100.0
	p.gravity = Vector2(0, 260)
	p.scale_amount_min = 4.0
	p.scale_amount_max = 6.0
	p.color = _leaf
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


func _draw() -> void:
	var felled := _foliage != null and not _foliage.visible
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 10.0 if felled else 18.0, Color(0, 0, 0, 0.25))
