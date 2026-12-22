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
## Every controller there is, for the only player at this machine.
const ANY_PAD := "any"
## The seats: the character in the side view and the one on the grid.
enum Seat { SIDE, GRID }

const SIDE_ACTIONS: Array[StringName] = [&"platformer_up", &"platformer_down", &"platformer_left", &"platformer_right"]
const GRID_ACTIONS: Array[StringName] = [&"topdown_up", &"topdown_down", &"topdown_left", &"topdown_right"]
## What a seat's own actions are called in the Input Map.
const PREFIX := "seat_"
const D_PAD: Array[JoyButton] = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
## The left stick, in the order of D_PAD.
const STICK: Array[Array] = [[JOY_AXIS_LEFT_Y, -1.0], [JOY_AXIS_LEFT_Y, 1.0], [JOY_AXIS_LEFT_X, -1.0], [JOY_AXIS_LEFT_X, 1.0]]

## The controllers plugged in; a test puts its own list here.
var list_pads: Callable = WimiInputEvents.connected_pads

## The device of each seat by its key ([] with one player).
var _seats: Array[String] = []
## The world played here when the other one is played over the network, else -1.
var _online_seat := -1
## How often a player's controller went missing: whoever waits can tell a new loss.
var losses := 0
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
	_online_seat = -1
	_seats = [side, grid]
	_write_actions()
	changed.emit()


## The player here has `which` world, on every device; somebody over the network
## has the other.
func seat_online(which: Seat) -> void:
	_seats.clear()
	_online_seat = which
	_write_actions()
	changed.emit()


func is_online() -> bool:
	return _online_seat >= 0


## Whether the character of `which` world is played on this machine.
func is_mine(which: Seat) -> bool:
	return not is_online() or _online_seat == which


func seat_one() -> void:
	_online_seat = -1
	_seats.clear()
	_write_actions()
	changed.emit()


## The action to read for `action`: itself for one player, its seat's own otherwise.
func action(name_: StringName) -> StringName:
	return StringName(PREFIX + name_) if are_two() or is_online() else name_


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


func is_here(key: String) -> bool:
	return key == KEYBOARD or _pads.device_of(key) >= 0


## The name of the first unplugged controller someone plays on, "" when all are here.
func missing() -> String:
	for key in _seats:
		if not is_here(key):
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
			names.append(GameSettings.input_name(events[0], style))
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
	var here := _seats.filter(is_here)
	if not connected:
		_pads.release(device)
	find_pads()
	_write_actions()
	changed.emit()
	if here.any(func(key: String) -> bool: return not is_here(key)):
		losses += 1
		lost.emit()


func _write_actions() -> void:
	for which: Seat in [Seat.SIDE, Seat.GRID]:
		for name_ in (SIDE_ACTIONS if which == Seat.SIDE else GRID_ACTIONS):
			var own := StringName(PREFIX + name_)
			if are_two():
				WimiInputActions.add(own, _events(which, name_, _seats[which], _seats[0] == _seats[1]),
						InputMap.action_get_deadzone(name_), true)
			elif is_online():
				WimiInputActions.add(own, _events(which, name_, KEYBOARD, false) + _events(which, name_, ANY_PAD, false) if is_mine(which) else [],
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
	if which == Seat.GRID and slot == WimiInputEvents.Slot.PAD:
		found = _with_left_hand(mine.find(name_), found)
	elif not shared:
		var more: Array[InputEvent] = []
		if key == KEYBOARD:
			more = _bound(others[mine.find(name_)], slot)
		elif name_ == &"platformer_up":
			more = [WimiInputEvents.pad_button(JOY_BUTTON_A)]
		# Not one the player already gave to something else in this world.
		more = more.filter(func(event: InputEvent) -> bool:
			return not mine.any(func(taken: StringName) -> bool:
				return _bound(taken, slot).any(func(own: InputEvent) -> bool: return WimiInputEvents.same(own, event))))
		found = found + more if key == KEYBOARD else more + found
	var device := -1 if key in [KEYBOARD, ANY_PAD] else _pads.device_of(key)
	if not key in [KEYBOARD, ANY_PAD] and device < 0:
		return []
	var made: Array[InputEvent] = []
	for event in found:
		var copy: InputEvent = event.duplicate()
		copy.device = device
		made.append(copy)
	return made


## A controller of its own steps with the D-pad and the left stick, whatever is
## bound; a binding on one of those for another way gives in.
static func _with_left_hand(way: int, bound: Array[InputEvent]) -> Array[InputEvent]:
	var left_hand: Array[InputEvent] = []
	for i in D_PAD.size():
		left_hand.append(WimiInputEvents.pad_button(D_PAD[i]))
		left_hand.append(WimiInputEvents.pad_axis(STICK[i][0] as JoyAxis, STICK[i][1] as float))
	var made: Array[InputEvent] = [left_hand[way * 2], left_hand[way * 2 + 1]]
	made.append_array(bound.filter(func(event: InputEvent) -> bool:
		return not left_hand.any(func(taken: InputEvent) -> bool: return WimiInputEvents.same(taken, event))))
	return made


static func _bound(name_: StringName, slot: WimiInputEvents.Slot) -> Array[InputEvent]:
	return InputMap.action_get_events(name_).filter(func(event: InputEvent) -> bool:
		return WimiInputEvents.slot_of(event) == slot)
