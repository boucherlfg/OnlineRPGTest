extends Node2D
## A pixel-art rabbit. Hops when it moves (faster when fleeing), faces the way
## it is going, nods while eating, flashes red when hit, and shows a small
## health bar once it has been hurt. The node's origin is the rabbit's feet.

const W := 12
const H := 9
const PIXEL := 3.0

const MASKS := {
	"ears": [
		"........#.#.",
		"........#.#.",
		"........#.#.",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
	],
	"body": [
		"............",
		"............",
		".......####.",
		".......#####",
		"..#########.",
		".##########.",
		".##########.",
		".#########..",
		"..###..###..",
	],
	"belly": [
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"..######....",
		"..#######...",
		"............",
	],
	"tail": [
		"............",
		"............",
		"............",
		"............",
		"............",
		"#...........",
		"##..........",
		"............",
		"............",
	],
	"tip": [
		"........#.#.",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
		"............",
	],
	"eye": [
		"............",
		"............",
		"............",
		".........#..",
		"............",
		"............",
		"............",
		"............",
		"............",
	],
}

# Back-to-front, with each layer's colour.
const LAYERS := [
	["ears", Color("#8a6d50")],
	["body", Color("#a8896a")],
	["belly", Color("#d9c5a5")],
	["tail", Color("#f4f1e6")],
	["tip", Color("#e8a0a8")],
	["eye", Color("#1a1a1a")],
]

const MAX_HP := 3

static var _textures := {}

var hp := MAX_HP
var mode := 0  # 0 normal, 1 fleeing, 2 eating (set from the server snapshot)
var moving := false

var _vis: Node2D
var _t := randf() * 10.0
var _facing := 1.0
var _hurt_time := 0.0  # health bar stays visible for a while after a hit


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


func _ready() -> void:
	_vis = Node2D.new()
	add_child(_vis)
	for layer in LAYERS:
		var s := Sprite2D.new()
		s.texture = _texture(layer[0])
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.offset = Vector2(0, -H / 2.0)  # origin = bottom centre of the sprite
		s.scale = Vector2(PIXEL, PIXEL)
		s.modulate = layer[1]
		_vis.add_child(s)


## Flash red when hit.
func hurt() -> void:
	_hurt_time = 3.0
	var tw := create_tween()
	_vis.modulate = Color(1.0, 0.35, 0.35)
	tw.tween_property(_vis, "modulate", Color.WHITE, 0.25)
	queue_redraw()


func set_hp(value: int) -> void:
	if value != hp:
		hp = value
		queue_redraw()


## Face the way it is heading (the sprite looks right by default).
func face(dx: float) -> void:
	if absf(dx) > 0.4:
		_facing = signf(dx)


func _process(delta: float) -> void:
	_t += delta
	_vis.scale.x = _facing
	var hop := 0.0
	_vis.position = Vector2.ZERO
	_vis.rotation = 0.0
	if mode == 2:  # eating: nod the head
		_vis.rotation = sin(_t * 12.0) * 0.12 * _facing
	elif moving:
		var rate := 20.0 if mode == 1 else 9.0  # hops faster when fleeing
		hop = -absf(sin(_t * rate)) * (7.0 if mode == 1 else 4.0)
	_vis.position.y = hop
	if _hurt_time > 0.0:
		_hurt_time -= delta
		if _hurt_time <= 0.0:
			queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 14.0, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if hp < MAX_HP and _hurt_time > 0.0:  # a small health bar after being hurt
		var width := 26.0
		var origin := Vector2(-width / 2.0, -H * PIXEL - 10.0)
		draw_rect(Rect2(origin, Vector2(width, 5)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(origin + Vector2(1, 1), Vector2((width - 2.0) * float(hp) / MAX_HP, 3)), Color("#e0463c"))
