class_name WorldsBackdrop
extends HBoxContainer
## The two worlds side by side, empty: behind the menus and while a stage loads.

const SKY := preload("res://assets/img/pixel/sky.png")
const NIGHT := preload("res://assets/img/pixel/night.png")


func _init(grid_left := false) -> void:
	name = "Backdrop"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	for texture: Texture2D in ([NIGHT, SKY] if grid_left else [SKY, NIGHT]):
		var half := TextureRect.new()
		half.texture = texture
		half.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		half.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		half.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		half.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(half)


## Puts it behind everything in `menu`.
static func behind(menu: Control) -> void:
	var backdrop := WorldsBackdrop.new()
	menu.add_child(backdrop)
	menu.move_child(backdrop, 0)
