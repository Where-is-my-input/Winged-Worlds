extends Control
## Two players on one PC: whoever presses first takes the light world, the next
## one the dark world. Then they can swap, start over, or go on.

const MAIN_MENU := "res://UI/main_menu.tscn"
const MODIFIERS: Array[Key] = [KEY_ALT, KEY_SHIFT, KEY_CTRL, KEY_META]

## The devices that joined, the first in the side view.
var joined: Array[String] = []

## Whether the first to join sits on the grid.
var _swapped := false
var _focus := WimiFocus.new()
var _who: Array[Label] = []
var _how: Array[Label] = []
var _ready_button: Button
var _swap: Button
var _back: Button
var _hint: Label


func _ready() -> void:
	theme = GameTheme.build()
	WorldsBackdrop.behind(self)
	var page := MarginContainer.new()
	page.set_anchors_preset(PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_top", 28)
	page.add_theme_constant_override("margin_bottom", 28)
	add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	page.add_child(column)
	var title := PanelContainer.new()
	title.theme_type_variation = &"CardPanel"
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	title.add_child(WimiUiFactory.label("Two players", &"TitleLabel", false, HORIZONTAL_ALIGNMENT_CENTER))
	column.add_child(title)
	var halves := HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_theme_constant_override("separation", 0)
	column.add_child(halves)
	halves.add_child(_half("alya"))
	halves.add_child(_half("yael"))
	var foot := PanelContainer.new()
	foot.theme_type_variation = &"CardPanel"
	foot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(foot)
	var under := VBoxContainer.new()
	under.add_theme_constant_override("separation", 12)
	foot.add_child(under)
	_hint = WimiUiFactory.label("", &"", false, HORIZONTAL_ALIGNMENT_CENTER)
	under.add_child(_hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	under.add_child(row)
	_ready_button = _button(row, "Ready", _go_on)
	_swap = _button(row, "Swap worlds", _swap_worlds)
	_back = _button(row, "Back", _leave)
	_focus.grab_focus = false
	_focus.root = self
	add_child(_focus)
	Global.players.changed.connect(_drop_unplugged)
	_show()


func _input(event: InputEvent) -> void:
	if _undoes(event):
		get_viewport().set_input_as_handled()
		if joined.is_empty():
			_leave()
		else:
			joined.remove_at(0 if _swapped else joined.size() - 1)
			_swapped = false
			_show()
		return
	if joined.size() == 2 or not _joins(event):
		return
	get_viewport().set_input_as_handled()
	var device := Global.players.device_of(event)
	# Two may share the keyboard; a controller is one player's.
	if device.is_empty() or (device != Players.KEYBOARD and device in joined):
		return
	joined.append(device)
	_show()


## Only Esc and B: any other key or button joins, those that go back elsewhere too.
static func _undoes(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	return (key and key.keycode == KEY_ESCAPE) or (button and button.button_index == JOY_BUTTON_B)


static func _joins(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	var key := event as InputEventKey
	if key:
		return not key.alt_pressed and not key.keycode in MODIFIERS
	return event is InputEventJoypadButton


func _drop_unplugged() -> void:
	joined = joined.filter(Global.players.is_here)
	_swapped = _swapped and joined.size() == 2
	_show()


func _show() -> void:
	var all := joined.size() == 2
	for i in 2:
		if i < joined.size():
			var key := joined[i]
			var other := joined[1 - i] if all else ""
			_who[i].text = Global.players.device_name(key)
			_how[i].text = _controls(i as Players.Seat, key, other)
		else:
			_who[i].text = tr("Press a key or a button") if i == joined.size() else "..."
			_how[i].text = ""
	_hint.text = tr("Ready?") if all else tr("To share the keyboard, press a key twice. Esc or B takes it back.")
	# Until both are in, its buttons (LB, RB, A) join like any other.
	_focus.handles_input = all
	for button: Button in [_ready_button, _swap, _back]:
		button.focus_mode = Control.FOCUS_ALL if all else Control.FOCUS_NONE
	for button: Button in [_ready_button, _swap]:
		button.disabled = not all
	if all and not _swap.has_focus():
		_ready_button.grab_focus()


func _controls(which: Players.Seat, key: String, other: String) -> String:
	var players := Global.players
	if which == Players.Seat.SIDE:
		return "\n".join([tr("Move: %s") % players.shown(which, key, other, [&"platformer_left", &"platformer_right"]),
				tr("Jump: %s") % players.shown(which, key, other, [&"platformer_up"])])
	return tr("Step: %s") % players.shown(which, key, other, [&"topdown_up", &"topdown_left", &"topdown_down", &"topdown_right"])


func _swap_worlds() -> void:
	joined.reverse()
	_swapped = not _swapped
	_show()


func _go_on() -> void:
	Global.players.seat_two(joined[0], joined[1])
	_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)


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
	card.custom_minimum_size = Vector2(400, 150)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(card)
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(lines)
	var who := WimiUiFactory.label("", &"TitleLabel", false, HORIZONTAL_ALIGNMENT_CENTER)
	who.add_theme_font_size_override("font_size", 26)
	var how := WimiUiFactory.label("", &"", true, HORIZONTAL_ALIGNMENT_CENTER)
	lines.add_child(who)
	lines.add_child(how)
	_who.append(who)
	_how.append(how)
	return column


func _button(row: Control, text: String, chosen: Callable) -> Button:
	var made := WimiUiFactory.button(text, chosen)
	made.name = text.to_pascal_case()
	made.custom_minimum_size.x = 160
	row.add_child(made)
	return made
