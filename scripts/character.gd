extends Node2D
## A small layered pixel-art character. Each body part (skin, hair, shirt,
## pants, shoes) is its own sprite layer tinted with its own colour, so
## every player can look different. Colours derive from the peer id, so all
## clients see the same outfit for the same player.

const W := 10
const H := 16
const PIXEL := 3.0  # screen pixels per sprite pixel

const MASKS := {
	"skin": [
		"..........",
		"..######..",
		"..######..",
		"..######..",
		"..######..",
		"..######..",
		"....##....",
		"..........",
		"..........",
		"..........",
		"..........",
		".#......#.",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"eyes": [
		"..........",
		"..........",
		"..........",
		"..........",
		"...#..#...",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"hair": [
		"..######..",
		".########.",
		".##....##.",
		".##....##.",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"shirt": [
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..######..",
		".########.",
		".########.",
		".########.",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"pants": [
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..######..",
		"..######..",
		"..##..##..",
		"..##..##..",
		"..........",
	],
	"shoes": [
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
		".###..###.",
	],
}

# Back-to-front draw order of the layers.
const ORDER := ["skin", "eyes", "shoes", "pants", "shirt", "hair"]

const SKIN := ["#f6d3b3", "#e8b98d", "#c68e62", "#8d5a3b", "#5e3a24"]
const HAIR := ["#2b1b12", "#5a3825", "#a0522d", "#d9b44a", "#c8c8c8", "#b02a2a", "#3a5ccf"]
const SHIRT := ["#d64545", "#3f7fd9", "#3fae5a", "#e0b83a", "#9b59d0", "#e07b3a", "#2fb5b0", "#e86aa6"]
const PANTS := ["#2d3a5a", "#4a4a4a", "#6b4a2b", "#3b6b4a", "#7a7a7a", "#222222"]
const SHOES := ["#1c1c1c", "#6b3a1e", "#e8e8e8", "#b03030"]

static var _textures := {}

var player_name := ""
var is_me := false
var moving := false

var _body: Node2D
var _t := 0.0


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


## Deterministic outfit for a peer id.
static func look_for(id: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 7919 + 13
	return {
		"skin": Color(SKIN[rng.randi() % SKIN.size()]),
		"eyes": Color("#1a1a1a"),
		"hair": Color(HAIR[rng.randi() % HAIR.size()]),
		"shirt": Color(SHIRT[rng.randi() % SHIRT.size()]),
		"pants": Color(PANTS[rng.randi() % PANTS.size()]),
		"shoes": Color(SHOES[rng.randi() % SHOES.size()]),
	}


func setup(id: int, display_name: String) -> void:
	player_name = display_name
	_body = Node2D.new()
	_body.position = Vector2(0, -8)
	add_child(_body)
	var look := look_for(id)
	for part in ORDER:
		var s := Sprite2D.new()
		s.texture = _texture(part)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.scale = Vector2(PIXEL, PIXEL)
		s.modulate = look[part]
		_body.add_child(s)


func _process(delta: float) -> void:
	_t += delta
	var bob := 0.0
	if moving:
		bob = -absf(sin(_t * 14.0)) * 4.0
	_body.position = Vector2(0, -8 + bob)


func _draw() -> void:
	# Ground shadow (and a ring under your own character).
	draw_set_transform(Vector2(0, 16), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 16.0, Color(0, 0, 0, 0.3))
	if is_me:
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 32, Color.WHITE, 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_string(ThemeDB.fallback_font, Vector2(-60, -H * PIXEL / 2.0 - 14), player_name,
		HORIZONTAL_ALIGNMENT_CENTER, 120.0, 20)
