class_name WorldHalves
extends HBoxContainer
## The two worlds side by side, each with its character and a card that says who
## plays it and how: the light one left, the dark one right.

var who: Array[Label] = []
var how: Array[Label] = []


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	add_child(_half("alya"))
	add_child(_half("yael"))


## One world: its character, who plays it and how.
func _half(art: String) -> Control:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	var figure := TextureRect.new()
	var frame := AtlasTexture.new()
	frame.atlas = load(WorldLook.ART % art)
	var sheet := Vector2i(frame.atlas.get_size())
	frame.region = Rect2i(CharacterLook.ROOM, Vector2i(sheet.x / CharacterLook.FRAMES, sheet.y) - CharacterLook.ROOM * 2)
	figure.texture = frame
	figure.flip_h = art == "alya"
	figure.texture_filter = TEXTURE_FILTER_NEAREST
	figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	figure.custom_minimum_size = Vector2(frame.region.size.x * 4.0, 176)
	figure.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(figure)
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	card.custom_minimum_size = Vector2(520, 150)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(card)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(words)
	var name_ := WimiUiFactory.label("", &"TitleLabel", false, HORIZONTAL_ALIGNMENT_CENTER)
	name_.add_theme_font_size_override("font_size", GameFont.TEXT)
	var lines_ := WimiUiFactory.label("", &"", true, HORIZONTAL_ALIGNMENT_CENTER)
	for label: Label in [name_, lines_]:
		# Players' names, and lines already translated.
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	words.add_child(name_)
	words.add_child(lines_)
	who.append(name_)
	how.append(lines_)
	return column
