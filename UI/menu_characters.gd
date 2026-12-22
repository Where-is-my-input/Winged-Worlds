class_name MenuCharacters
extends Control
## The two characters on the main menu, each on a block of one of the player's
## colours. The blocks swap colours, with a hop, as the menu is used.

const HOP_TIME := 0.32
const BIG := 5.0
const MOON := preload("res://assets/img/pixel/moon.png")

var swapped := false
var _time := 0.0
var _hop := 1.0
var _figures: Array[Sprite2D] = []
var _names: Array[Label] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	for art: String in ["alya", "yael"]:
		var figure := Sprite2D.new()
		figure.texture = load(WorldLook.ART % art)
		figure.texture_filter = TEXTURE_FILTER_NEAREST
		figure.hframes = CharacterLook.FRAMES
		figure.scale = Vector2(-BIG if art == "alya" else BIG, BIG)
		add_child(figure)
		_figures.append(figure)


## Who plays each character, over its head; [] for one player.
func name_players(names: Array) -> void:
	for label in _names:
		label.queue_free()
	_names.clear()
	for text: String in names:
		var label := WimiUiFactory.label(text, &"", false, HORIZONTAL_ALIGNMENT_CENTER)
		label.add_theme_constant_override("outline_size", 8)
		label.add_theme_color_override("font_outline_color", Color("0c0a14"))
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.size.x = 240.0
		add_child(label)
		_names.append(label)


func swap() -> void:
	swapped = not swapped
	_hop = 0.0


func _process(delta: float) -> void:
	_time += delta
	_hop = minf(1.0, _hop + delta / HOP_TIME)
	var up := sin(_hop * PI) * 34.0
	for i in _figures.size():
		var figure := _figures[i]
		var foot := _block(i).position + Vector2(_block(i).size.x / 2.0, 0)
		figure.frame = _hop_frame() if _hop < 1.0 else CharacterLook.waiting(_time + i * 3.1)
		figure.position = foot - Vector2(0, (figure.texture.get_height() / 2.0 - CharacterLook.ROOM.y - 1.0) * BIG + up)
	for i in _names.size():
		_names[i].position = Vector2(_block(i).get_center().x - 120.0, _block(i).position.y - 246.0)
	queue_redraw()


func _hop_frame() -> int:
	if _hop > 0.85:
		return CharacterLook.LAND
	return CharacterLook.RISE if _hop < 0.4 else CharacterLook.TOP if _hop < 0.6 else CharacterLook.FALL


func _block(index: int) -> Rect2:
	var middle := size.x * (0.40 if index == 0 else 0.75)
	return Rect2(middle - 96.0, size.y - 96.0, 192.0, 40.0)


func _draw() -> void:
	# The logo's dark wing would be lost against the night.
	draw_texture_rect(MOON, Rect2(1048 - 78, 88 - 78, 156, 156), false)
	for i in 2:
		var light := (i == 0) == swapped
		draw_set_transform(_block(i).get_center())
		BlockLook.paint_solid(self, Rect2(-_block(i).size / 2.0, _block(i).size), Global.color0 if light else Global.color1,
				BlockLook.STEP if i == 0 else BlockLook.JUMP)
	draw_set_transform(Vector2.ZERO)
