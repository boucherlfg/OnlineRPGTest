extends Node2D
## A small layered pixel-art character. Each body part (skin, hair, shirt,
## pants, shoes) is its own sprite layer tinted with its own colour, so
## every player can look different. Colours derive from the peer id, so all
## clients see the same outfit for the same player.

const W := 10
const H := 16
const PIXEL := 4.0  # screen pixels per sprite pixel
const BOB_SPEED := 6.5  # walk bob rate (hops/s = BOB_SPEED / PI)
const BOB_HEIGHT := 5.0
const BODY_Y := -8.0  # sprite centre relative to the node (feet end up below it)
const TOP := BODY_Y - H * PIXEL / 2.0  # y of the top of the sprite
const FEET := BODY_Y + H * PIXEL / 2.0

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

const AXE_MASKS := {
	"handle": [
		"......",
		"..#...",
		"..#...",
		"..#...",
		"..#...",
		"..#...",
		"..#...",
		"..#...",
	],
	"head": [
		"..###.",
		"..####",
		"..###.",
		"......",
		"......",
		"......",
		"......",
		"......",
	],
}

static var _textures := {}

var player_name := ""
var is_me := false
var moving := false
var chopping := false

var _body: Node2D
var _bubble: Label
var _bubble_time := 0.0
var _t := 0.0
var _walk_grace := 0.0
var _axe: Node2D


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


static func _axe_texture(part: String) -> ImageTexture:
	var key := "axe_" + part
	if not _textures.has(key):
		var rows: Array = AXE_MASKS[part]
		var img := Image.create(6, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 6:
				if rows[y][x] == "#":
					img.set_pixel(x, y, Color.WHITE)
		_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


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
	_body.position = Vector2(0, BODY_Y)
	add_child(_body)
	var look := look_for(id)
	for part in ORDER:
		var s := Sprite2D.new()
		s.texture = _texture(part)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.scale = Vector2(PIXEL, PIXEL)
		s.modulate = look[part]
		_body.add_child(s)
	# Axe held in the right hand; only visible (and swinging) while chopping.
	_axe = Node2D.new()
	_axe.position = Vector2(14, 14)
	_axe.visible = false
	_body.add_child(_axe)
	for part in ["handle", "head"]:
		var a := Sprite2D.new()
		a.texture = _axe_texture(part)
		a.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		a.offset = Vector2(0.5, -3.5)  # pivot at the bottom of the handle
		a.scale = Vector2(3, 3)
		a.modulate = Color("#8a5a2b") if part == "handle" else Color("#b8c0c8")
		_axe.add_child(a)
	_bubble = Label.new()
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.z_index = 10
	_bubble.add_theme_font_size_override("font_size", 18)
	_bubble.add_theme_color_override("font_color", Color(0.1, 0.1, 0.12))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.94)
	box.set_corner_radius_all(10)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	_bubble.add_theme_stylebox_override("normal", box)
	_bubble.hide()
	add_child(_bubble)


## Floating text that rises and fades, e.g. "+1 wood".
func popup(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.z_index = 20
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color("#ffe27a"))
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.02))
	l.add_theme_constant_override("outline_size", 6)
	l.position = Vector2(-30, TOP - 36)
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 40.0, 1.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)


## Show a chat bubble above the character for a few seconds.
func say(text: String) -> void:
	var font := ThemeDB.fallback_font
	var width := clampf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 24.0, 60.0, 240.0)
	# Fix the width first so the text wraps at it (a label never shrinks back
	# once it has grown tall from wrapping at a tiny width).
	_bubble.text = ""
	_bubble.custom_minimum_size = Vector2(width, 0)
	_bubble.size = Vector2(width, 0)
	_bubble.text = text
	_bubble_time = 3.0 + minf(text.length() * 0.06, 5.0)
	_bubble.show()


func _process(delta: float) -> void:
	_t += delta
	# Keep bobbing briefly after `moving` drops, so it doesn't flicker on and
	# off between server snapshots.
	if moving:
		_walk_grace = 0.2
	else:
		_walk_grace = maxf(_walk_grace - delta, 0.0)
	_axe.visible = chopping
	if chopping:
		_axe.rotation = -0.4 + sin(_t * 8.0) * 0.9
	var bob := 0.0
	if _walk_grace > 0.0 and not chopping:
		bob = -absf(sin(_t * BOB_SPEED)) * BOB_HEIGHT
	_body.position = Vector2(0, BODY_Y + bob)
	if _bubble_time > 0.0:
		_bubble_time -= delta
		if _bubble_time <= 0.0:
			_bubble.hide()
		else:
			_bubble.position = Vector2(-_bubble.size.x / 2.0, TOP - 30.0 - _bubble.size.y)


func _draw() -> void:
	# Ground shadow (and a ring under your own character).
	draw_set_transform(Vector2(0, FEET - 2.0), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 20.0, Color(0, 0, 0, 0.3))
	if is_me:
		draw_arc(Vector2.ZERO, 25.0, 0.0, TAU, 32, Color.WHITE, 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_string(ThemeDB.fallback_font, Vector2(-60, TOP - 6.0), player_name,
		HORIZONTAL_ALIGNMENT_CENTER, 120.0, 20)
