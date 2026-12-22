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
	halves.offset_top = 8.0
	halves.add_theme_constant_override("separation", 0)
	halves.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(halves)
	halves.add_child(_backed(_grid if _grid_left else _side_view))
	halves.add_child(_backed(_side_view if _grid_left else _grid))
	_settings.device.device_changed.connect(_write.unbind(1))
	_settings.bindings_changed.connect(_write)
	Global.players.changed.connect(_write)
	_write()


func _write() -> void:
	if Global.players.is_online():
		_write_online()
		return
	if Global.players.are_two():
		_write_two()
		return
	_side_view.text = "\n".join([
		tr("Move: %s") % _settings.shown_input(["platformer_left", "platformer_right"]),
		tr("Jump: %s") % _settings.shown_input(["platformer_up"]),
	])
	_grid.text = "\n".join([
		tr("Step: %s") % _settings.shown_input(["topdown_up", "topdown_left", "topdown_down", "topdown_right"]),
		tr("Restart: %s   Pause: %s") % [_settings.shown_input(["restart"]), _settings.shown_input(["pause"])],
	])


## The controls over the world played here, and who has the other.
func _write_online() -> void:
	var common := tr("Restart: %s   Pause: %s") % [_settings.shown_input(["restart"]), _settings.shown_input(["pause"])]
	var other := Global.online.other_name()
	if Global.players.is_mine(Players.Seat.SIDE):
		_side_view.text = "\n".join([tr("Move: %s") % _settings.shown_input(["platformer_left", "platformer_right"]) + "   " + tr("Jump: %s") % _settings.shown_input(["platformer_up"]), common])
		_grid.text = other
	else:
		_side_view.text = other
		_grid.text = "\n".join([tr("Step: %s") % _settings.shown_input(["topdown_up", "topdown_left", "topdown_down", "topdown_right"]), common])


## Each half in the words of its own player's device.
func _write_two() -> void:
	var players := Global.players
	var side := players.seat(Players.Seat.SIDE)
	var grid := players.seat(Players.Seat.GRID)
	_side_view.text = "\n".join([
		tr("Move: %s") % players.shown(Players.Seat.SIDE, side, grid, [&"platformer_left", &"platformer_right"]),
		tr("Jump: %s") % players.shown(Players.Seat.SIDE, side, grid, [&"platformer_up"]),
	])
	_grid.text = "\n".join([
		tr("Step: %s") % players.shown(Players.Seat.GRID, grid, side, [&"topdown_up", &"topdown_left", &"topdown_down", &"topdown_right"]),
		tr("Restart: %s   Pause: %s") % [_settings.shown_input(["restart"], grid != Players.KEYBOARD), _settings.shown_input(["pause"], grid != Players.KEYBOARD)],
	])


## A label on a dark backing, so it reads over either world.
static func _backed(label: Label) -> Control:
	var place := CenterContainer.new()
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color("0c0a14", 0.78)
	box.border_color = Color("7a6aa8")
	box.set_border_width_all(2)
	box.set_content_margin_all(8)
	box.content_margin_left = 16
	box.content_margin_right = 16
	panel.add_theme_stylebox_override("panel", box)
	panel.add_child(label)
	place.add_child(panel)
	return place


static func _label() -> Label:
	var label := Label.new()
	label.custom_minimum_size = Vector2(500, 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	return label


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_write()
