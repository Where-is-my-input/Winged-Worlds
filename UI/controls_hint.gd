class_name ControlsHint
extends CanvasLayer
## The controls, written over each world, for the device in use and as the
## player has them bound. The first stage shows it.

var _settings: GameSettings
var _side_view := _label()
var _grid := _label()
## Whether the grid is the left half (some stages swap the two).
var _grid_left := false


func _init(grid_left := false) -> void:
	_grid_left = grid_left


func _ready() -> void:
	layer = 10
	_settings = get_node("/root/Settings")
	var halves := HBoxContainer.new()
	halves.set_anchors_preset(Control.PRESET_FULL_RECT)
	halves.offset_top = 24.0
	halves.add_theme_constant_override("separation", 0)
	halves.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(halves)
	halves.add_child(_grid if _grid_left else _side_view)
	halves.add_child(_side_view if _grid_left else _grid)
	_settings.device.device_changed.connect(_write.unbind(1))
	_settings.bindings_changed.connect(_write)
	_write()


func _write() -> void:
	_side_view.text = "\n".join([
		tr("Move: %s") % _settings.shown_input(["platformer_left", "platformer_right"]),
		tr("Jump: %s") % _settings.shown_input(["platformer_up"]),
	])
	_grid.text = "\n".join([
		tr("Step: %s") % _settings.shown_input(["topdown_up", "topdown_left", "topdown_down", "topdown_right"]),
		tr("Restart: %s   Pause: %s") % [_settings.shown_input(["restart"]), _settings.shown_input(["pause"])],
	])


static func _label() -> Label:
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	label.custom_minimum_size = Vector2(0, 76)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	return label
