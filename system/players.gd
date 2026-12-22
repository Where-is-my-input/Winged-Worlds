class_name Players
extends Node
## Who plays which world, and on what. Alone, one player drives both with every
## device, on the actions of the Input Map. With two, each world listens only to
## its own player's device: a controller, or the keyboard (which both may share).

## The seats changed, or a controller came or went.
signal changed
## A player's controller was unplugged.
signal lost

const KEYBOARD := "keyboard"
## The seats: the character in the side view and the one on the grid.
enum Seat { SIDE, GRID }

const SIDE_ACTIONS: Array[StringName] = [&"platformer_up", &"platformer_down", &"platformer_left", &"platformer_right"]
const GRID_ACTIONS: Array[StringName] = [&"topdown_up", &"topdown_down", &"topdown_left", &"topdown_right"]
## What a seat's own actions are called in the Input Map.
const PREFIX := "seat_"
const D_PAD: Array[JoyButton] = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

## The controllers plugged in; a test puts its own list here.
var list_pads: Callable = WimiInputEvents.connected_pads

## The device of each seat by its key ([] with one player).
var _seats: Array[String] = []
var _pads := WimiPadRegistry.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	find_pads()
	Input.joy_connection_changed.connect(_pad_changed)
	(get_node("/root/Settings") as GameSettings).bindings_changed.connect(_write_actions)


func are_two() -> bool:
	return not _seats.is_empty()


## Two players: the devices (see device_of()) of the side view and of the grid.
func seat_two(side: String, grid: String) -> void:
	_seats = [side, grid]
	_write_actions()
	changed.emit()


func seat_one() -> void:
	_seats.clear()
	_write_actions()
	changed.emit()


## The action to read for `action`: itself for one player, its seat's own for two.
func action(name_: StringName) -> StringName:
	return StringName(PREFIX + name_) if are_two() else name_


## The key of the device `event` came from, "" for none that can play.
func device_of(event: InputEvent) -> String:
	if event is InputEventKey:
		return KEYBOARD
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if _pads.key_of(event.device).is_empty():
			find_pads()
		return _pads.key_of(event.device)
	return ""


func seat(which: Seat) -> String:
	return _seats[which] if are_two() else ""


## What a player calls the device: "Keyboard", "Controller 1".
func device_name(key: String) -> String:
	if key == KEYBOARD:
		return tr("Keyboard")
	return tr("Controller %d") % (_pads.known().map(func(pad: Dictionary) -> String: return pad["key"]).find(key) + 1)


## The name of the first unplugged controller someone plays on, "" when all are here.
func missing() -> String:
	for key in _seats:
		if key != KEYBOARD and _pads.device_of(key) < 0:
			return device_name(key)
	return ""


## The inputs of `actions` on `key`, as `which` seat would play on it: "A / D", "D-pad".
## `other` is the device of the other seat.
func shown(which: Seat, key: String, other: String, actions: Array[StringName]) -> String:
	var style := WimiInputEvents.PadStyle.XBOX
	if key != KEYBOARD and _pads.device_of(key) >= 0:
		style = WimiInputEvents.pad_style(_pads.device_of(key))
	var names := PackedStringArray()
	var all_d_pad := true
	for name_ in actions:
		var events := _events(which, name_, key, key == other)
		if not events.is_empty():
			names.append(WimiInputEvents.label(events[0], style))
			var button := events[0] as InputEventJoypadButton
			all_d_pad = all_d_pad and button and button.button_index in D_PAD
	if names.is_empty():
		return "-"
	if all_d_pad:
		return tr("D-pad")
	return " / ".join(names)


func find_pads() -> void:
	_pads.sync(list_pads.call() as Array)


func _pad_changed(device: int, connected: bool) -> void:
	var had := missing()
	if not connected:
		_pads.release(device)
	find_pads()
	_write_actions()
	changed.emit()
	if had.is_empty() and not missing().is_empty():
		lost.emit()


func _write_actions() -> void:
	for which: Seat in [Seat.SIDE, Seat.GRID]:
		for name_ in (SIDE_ACTIONS if which == Seat.SIDE else GRID_ACTIONS):
			var own := StringName(PREFIX + name_)
			if are_two():
				WimiInputActions.add(own, _events(which, name_, _seats[which], _seats[0] == _seats[1]),
						InputMap.action_get_deadzone(name_), true)
			elif InputMap.has_action(own):
				InputMap.erase_action(own)


## What moves a seat's character on its device, the first the one to show. The
## player's own bindings always count. A device played by one person has room for
## more: A jumps, and the grid takes a controller's D-pad and left stick, or
## whichever half of the keyboard is at hand.
func _events(which: Seat, name_: StringName, key: String, shared: bool) -> Array[InputEvent]:
	var slot := WimiInputEvents.Slot.KEYBOARD if key == KEYBOARD else WimiInputEvents.Slot.PAD
	var mine := SIDE_ACTIONS if which == Seat.SIDE else GRID_ACTIONS
	var others := GRID_ACTIONS if which == Seat.SIDE else SIDE_ACTIONS
	var found := _bound(name_, slot)
	if not shared:
		var more: Array[InputEvent] = []
		if key == KEYBOARD or which == Seat.GRID:
			more = _bound(others[mine.find(name_)], slot)
		elif name_ == &"platformer_up":
			more = [WimiInputEvents.pad_button(JOY_BUTTON_A)]
		# Not one the player already gave to something else in this world.
		more = more.filter(func(event: InputEvent) -> bool:
			return not mine.any(func(taken: StringName) -> bool:
				return _bound(taken, slot).any(func(own: InputEvent) -> bool: return WimiInputEvents.same(own, event))))
		found = found + more if key == KEYBOARD else more + found
	var device := -1 if key == KEYBOARD else _pads.device_of(key)
	if key != KEYBOARD and device < 0:
		return []
	var made: Array[InputEvent] = []
	for event in found:
		var copy: InputEvent = event.duplicate()
		copy.device = device
		made.append(copy)
	return made


static func _bound(name_: StringName, slot: WimiInputEvents.Slot) -> Array[InputEvent]:
	return InputMap.action_get_events(name_).filter(func(event: InputEvent) -> bool:
		return WimiInputEvents.slot_of(event) == slot)
