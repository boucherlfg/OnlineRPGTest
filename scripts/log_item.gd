extends Node2D
## A log lying on the ground (dropped by a felled tree). Pixel art, with a
## little bounce when it lands. Purely visual: the server owns pickup.

const W := 10
const H := 5
const PIXEL := 3.0

const MASKS := {
	"body": [
		".########.",
		"##########",
		"##########",
		"##########",
		".########.",
	],
	"end": [
		"..........",
		"##........",
		"##........",
		"##........",
		"..........",
	],
}

const BARK := Color("#6b4a2b")
const WOOD := Color("#d2a96a")

static var _textures := {}

var _vis: Node2D
var _count_label: Label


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


## Composite icon (bark + cut end) for inventory slots.
static func icon_texture() -> ImageTexture:
	if not _textures.has("icon"):
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		for y in H:
			for x in W:
				if MASKS["body"][y][x] == "#":
					img.set_pixel(x, y, BARK)
				if MASKS["end"][y][x] == "#":
					img.set_pixel(x, y, WOOD)
		_textures["icon"] = ImageTexture.create_from_image(img)
	return _textures["icon"]


func setup(id: int, count: int, pos: Vector2) -> void:
	position = pos
	rotation = (float((id * 7919) % 100) / 100.0 - 0.5) * 0.9  # a little variety
	_vis = Node2D.new()
	add_child(_vis)
	for part in ["body", "end"]:
		var s := Sprite2D.new()
		s.texture = _texture(part)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.scale = Vector2(PIXEL, PIXEL)
		s.modulate = BARK if part == "body" else WOOD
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
	_vis.scale = Vector2.ONE * (1.0 if count < 5 else 1.25)  # bigger pile = bigger logs


func pick_up() -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_vis, "position:y", -14.0, 0.15)
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.chain().tween_callback(queue_free)


func _draw() -> void:
	draw_set_transform(Vector2(0, 7), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 14.0, Color(0, 0, 0, 0.22))
