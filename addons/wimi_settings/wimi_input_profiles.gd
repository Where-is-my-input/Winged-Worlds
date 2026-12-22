class_name WimiInputProfiles
extends RefCounted
## Bindings for local multiplayer: every player reads the game's actions
## through a profile of their own instead of the shared InputMap. Two players
## on one keyboard each get a keyboard profile, every pad a pad profile:
##
##   var profiles := WimiInputProfiles.new()
##   profiles.actions = PackedStringArray(["left", "right", "up", "down", "jump"])
##   profiles.reserve(WimiInputEvents.Slot.KEYBOARD, [KEY_ESCAPE])
##   profiles.reserve(WimiInputEvents.Slot.PAD, [JOY_BUTTON_START])
##   profiles.add_profile("keyboard_1", WimiInputEvents.Slot.KEYBOARD, [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE], "keyboard")
##   profiles.add_profile("keyboard_2", WimiInputEvents.Slot.KEYBOARD, [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_K], "keyboard")
##   profiles.add_profile("pad_1", WimiInputEvents.Slot.PAD, [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
##       JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A])
##   profiles.load_file("user://controls.cfg")
##   # per frame, per player:
##   if profiles.held("pad_1", "jump", device): ...
##   var move := profiles.movement("pad_1", device, "left", "right", "up", "down")
##
## The rules:
##
## - an action has exactly one input in each profile, and a profile never
##   gives one input to two actions: binding an input another action of the
##   same profile has swaps the two;
## - reserved inputs (a pause key, Start) can't be bound; a pad profile binds
##   buttons and the axes in `bindable_axes` (the triggers), which count as
##   held past `trigger_deadzone`; keyboard profiles bind keys, and mouse
##   buttons when `mouse_buttons` is on;
## - profiles that share a device (`shares`: two players on one keyboard)
##   can't take one another's inputs: bind() says TAKEN;
## - a profile in the file that breaks a rule (a malformed or reserved input,
##   one input saved twice) reads as its defaults, and profiles sharing a
##   device whose inputs overlap all go back to theirs together;
## - the player's own inputs win over a default: an action the file doesn't
##   mention (new in this build, or shipping on another input now) whose
##   default a saved action has takes the default that action left, as if the
##   two had been swapped. Bindings of actions this build doesn't have are kept
##   and written back.
##
## Profiles are named by the game (a String id), and can be added at any
## time: a file can hold the bindings of a profile the game has not added yet
## (a pad not plugged in this session, named by its GUID), which are kept as
## they are, written back on save, and applied when add_profile() adds it.
##
## Nothing here touches the InputMap; WimiSettings keeps a single player's
## InputMap bindings, and the two can live side by side. Labels come from
## WimiInputEvents.label(binding(...)).

## Something changed: a binding, a reset, a deadzone, or a file read.
signal changed

## What bind() did.
enum Bind {
	## Bound (any action that had the input took this action's old one).
	OK,
	## Not this profile's kind of input, reserved, or no such profile or action.
	REFUSED,
	## A profile sharing the device already uses it.
	TAKEN,
}

const FILE_VERSION := 1
const META := "meta"
const PROFILES := "profiles"
const DEADZONES := "deadzones"
## The most bindings of actions this build doesn't have kept per profile, and
## the longest such name: a file is anyone's to edit.
const MAX_UNKNOWN_ACTIONS := 64
const MAX_UNKNOWN_NAME := 64
## What _stored() gives for no binding (a constant, so read-only too).
const _NO_BINDING := {}

## The actions every profile binds, in order (defaults are given in this order).
var actions := PackedStringArray()
## Pad axes a pad profile may bind, pushed positive (the triggers). Bound
## this way an axis counts as held past `trigger_deadzone`.
var bindable_axes: Array[int] = [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
## Whether keyboard profiles may bind mouse buttons.
var mouse_buttons := true
## Pad buttons that don't count while another is held: {button: blocker},
## e.g. {JOY_BUTTON_BACK: JOY_BUTTON_START} keeps Back quiet during a
## Start + Back chord.
var blocked_while: Dictionary = {}
## How far the left stick must lean before movement() follows it rather than
## the four movement actions.
var stick_deadzone := 0.2
## How far a trigger (any axis bound as a button) must be pushed to count as held.
var trigger_deadzone := 0.4
## What reset_all() and a file without deadzones give. Setting one sets the
## deadzone too, so set them before loading.
var default_stick_deadzone := 0.2:
	set(value):
		default_stick_deadzone = value
		stick_deadzone = value
var default_trigger_deadzone := 0.4:
	set(value):
		default_trigger_deadzone = value
		trigger_deadzone = value
## The ranges the deadzones are held to (x min, y max).
var stick_deadzone_range := Vector2(0.1, 0.6)
var trigger_deadzone_range := Vector2(0.1, 0.9)
## The file load_file() and save_file() use when given no path.
var file_path := ""

## Slot -> Array of plain-data inputs no profile of that slot may bind.
var _reserved: Dictionary = {}
## id -> {"slot": int, "shares": String, "defaults": Array, "inputs": Array,
## "unknown": {action: plain data} for actions this build doesn't have}
## (inputs and defaults: one plain-data dictionary per action, read-only and
## shared between the two, so held() can read them without a copy).
var _profiles: Dictionary = {}
var _order := PackedStringArray()
## id -> {action: plain data}: what the last file said for profiles not added
## yet, kept to be applied when they are and written back meanwhile.
var _saved: Dictionary = {}


# --- set-up ------------------------------------------------------------------

## Makes `inputs` (Key or JoyButton constants per `slot`, InputEvents or plain
## data) unbindable for every profile of `slot`.
func reserve(slot: int, inputs: Array) -> void:
	var list: Array = _reserved.get(slot, [])
	for spec: Variant in inputs:
		var data := spec_data(slot, spec)
		if not data.is_empty() and not list.has(data):
			list.append(data)
	_reserved[slot] = list


## Whether `event` is reserved for profiles of `slot`.
func is_reserved(slot: int, event: InputEvent) -> bool:
	var data := WimiInputEvents.to_dict(event)
	return not data.is_empty() and (_reserved.get(slot, []) as Array).has(data)


## Adds (or replaces) the profile `id` of `slot` (WimiInputEvents.Slot
## KEYBOARD or PAD), with one default input per action: a Key (keyboard) or
## JoyButton (pad) constant, an InputEvent or plain data. Profiles with the
## same non-empty `shares` are on one device and never hold the same input.
## Bindings a file read earlier holds for `id` apply now, by the same rules
## as load_file(). False, adding nothing, when the defaults don't fit.
func add_profile(id: String, slot: int, defaults: Array, shares: String = "") -> bool:
	if id.is_empty() or slot == WimiInputEvents.Slot.NONE or defaults.size() != actions.size():
		push_warning("WimiInputProfiles: %s needs one default input per action" % id)
		return false
	var inputs: Array = []
	for spec: Variant in defaults:
		var data := spec_data(slot, spec)
		if data.is_empty() or not _fits(slot, data) or inputs.has(data):
			push_warning("WimiInputProfiles: %s's default %s is not a bindable input of its own" % [id, spec])
			return false
		data.make_read_only()
		inputs.append(data)
	_profiles[id] = {"slot": slot, "shares": shares, "defaults": inputs, "inputs": inputs.duplicate(), "unknown": {}}
	if not _order.has(id):
		_order.append(id)
	if _saved.has(id):
		_apply_saved(id)
	_settle_shared(shares)
	changed.emit()
	return true


## Forgets profile `id`; its bindings, if rebound, are kept for the file and
## for when it is added again.
func remove_profile(id: String) -> void:
	if not _profiles.has(id):
		return
	var kept := _file_data(id)
	if not kept.is_empty():
		_saved[id] = kept
	_profiles.erase(id)
	_order.remove_at(_order.find(id))
	changed.emit()


## Whether the file kept bindings for a profile `id` that is not added (a
## pad not plugged in, or a profile an older build named differently).
func has_saved(id: String) -> bool:
	return _saved.has(id) and not _profiles.has(id)


## Moves the bindings kept for `from_id` (a profile not added, such as one an
## older build called "pad_2") over to the name `to_id`, for when the game
## adds that profile (now, if it already could, is up to the game: add it
## after). False, changing nothing, when there is nothing kept for `from_id`,
## or when `to_id` is a profile already, or already has bindings kept; so no
## pad ever takes bindings from, or over, another.
func rename_saved(from_id: String, to_id: String) -> bool:
	if from_id == to_id or not has_saved(from_id) or _profiles.has(to_id) or _saved.has(to_id):
		return false
	_saved[to_id] = _saved[from_id]
	_saved.erase(from_id)
	return true


func has_profile(id: String) -> bool:
	return _profiles.has(id)


## The profiles added, in the order they were.
func profile_ids() -> PackedStringArray:
	return _order.duplicate()


## The profile's WimiInputEvents.Slot (NONE for no such profile).
func profile_slot(id: String) -> int:
	return int((_profiles[id] as Dictionary)["slot"]) if _profiles.has(id) else WimiInputEvents.Slot.NONE


## The profiles on the same device as `id`, `id` among them.
func shared_with(id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not _profiles.has(id):
		return out
	var shares: String = (_profiles[id] as Dictionary)["shares"]
	if shares.is_empty():
		out.append(id)
		return out
	for other in _order:
		if (_profiles[other] as Dictionary)["shares"] == shares:
			out.append(other)
	return out


## Plain data for a spec as add_profile() and reserve() take them: an int is
## a physical key for KEYBOARD and a pad button for PAD. Empty if malformed.
static func spec_data(slot: int, spec: Variant) -> Dictionary:
	var event: InputEvent = null
	if spec is InputEvent:
		event = spec
	elif typeof(spec) == TYPE_INT:
		if slot == WimiInputEvents.Slot.KEYBOARD:
			event = WimiInputEvents.key(spec as Key) if int(spec) > 0 else null
		elif slot == WimiInputEvents.Slot.PAD and int(spec) >= 0 and int(spec) < JOY_BUTTON_MAX:
			event = WimiInputEvents.pad_button(spec as JoyButton)
	else:
		event = WimiInputEvents.from_dict(spec)
	return {} if event == null else WimiInputEvents.to_dict(event)


# --- reading -----------------------------------------------------------------

## `action`'s input in profile `id`, for any device; null if there is none.
func binding(id: String, action: String) -> InputEvent:
	var data := binding_data(id, action)
	return null if data.is_empty() else WimiInputEvents.from_dict(data)


## The same as plain data (WimiInputEvents.to_dict()); empty if none.
func binding_data(id: String, action: String) -> Dictionary:
	var index := actions.find(action)
	if not _profiles.has(id) or index < 0:
		return {}
	return ((_profiles[id] as Dictionary)["inputs"] as Array)[index].duplicate()


## What `action` ships with in profile `id`; null if there is none.
func default_binding(id: String, action: String) -> InputEvent:
	var index := actions.find(action)
	if not _profiles.has(id) or index < 0:
		return null
	return WimiInputEvents.from_dict(((_profiles[id] as Dictionary)["defaults"] as Array)[index])


## The action of profile `id` that `event` is bound to, or "".
func action_for(id: String, event: InputEvent) -> String:
	var data := WimiInputEvents.to_dict(event)
	if data.is_empty() or not _profiles.has(id):
		return ""
	var index := ((_profiles[id] as Dictionary)["inputs"] as Array).find(data)
	return actions[index] if index >= 0 else ""


## Whether profile `id` differs from its defaults.
func is_rebound(id: String) -> bool:
	return not _rebound_data(id).is_empty()


## Whether profile `id`'s `action` is held now. `device` is the pad a pad
## profile reads (keyboard profiles read the keyboard and mouse). A button
## in `blocked_while` doesn't count while its blocker is held; an axis counts
## past `trigger_deadzone`.
func held(id: String, action: String, device: int = -1) -> bool:
	var data := _stored(id, action)
	match data.get("type", ""):
		"key":
			if data.has("physical"):
				return Input.is_physical_key_pressed(int(data["physical"]) as Key)
			if data.has("keycode"):
				return Input.is_key_pressed(int(data["keycode"]) as Key)
			return Input.is_key_label_pressed(int(data.get("label", 0)) as Key)
		"mouse_button":
			return Input.is_mouse_button_pressed(int(data["button"]) as MouseButton)
		"joy_button":
			if device < 0:
				return false
			var button := int(data["button"])
			if blocked_while.has(button) and Input.is_joy_button_pressed(device, int(blocked_while[button]) as JoyButton):
				return false
			return Input.is_joy_button_pressed(device, button as JoyButton)
		"joy_axis":
			if device < 0:
				return false
			return Input.get_joy_axis(device, int(data["axis"]) as JoyAxis) * float(data["dir"]) > trigger_deadzone
	return false


## Profile `id`'s movement from four of its actions. Keys give each axis -1,
## 0 or 1. A pad profile follows `device`'s left stick once it leans past
## `stick_deadzone`, else those actions (its d-pad), and is held to length 1.
func movement(id: String, device: int, left: String, right: String, up: String, down: String) -> Vector2:
	var digital := Vector2(float(held(id, right, device)) - float(held(id, left, device)), float(held(id, down, device)) - float(held(id, up, device)))
	if profile_slot(id) != WimiInputEvents.Slot.PAD:
		return digital
	var stick := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)) if device >= 0 else Vector2.ZERO
	if stick.length() < stick_deadzone:
		stick = digital
	return stick.limit_length()


# --- rebinding ---------------------------------------------------------------

## Whether profile `id` may bind `event`: its kind of input, not reserved.
func bindable(id: String, event: InputEvent) -> bool:
	var data := WimiInputEvents.to_dict(event)
	return _profiles.has(id) and not data.is_empty() and _fits(profile_slot(id), data)


## Binds `event` to `action` in profile `id`. An action of the same profile
## that had it takes `action`'s old input. See Bind.
func bind(id: String, action: String, event: InputEvent) -> Bind:
	var index := actions.find(action)
	if index < 0 or not bindable(id, event):
		return Bind.REFUSED
	var data := WimiInputEvents.to_dict(event)
	data.make_read_only()
	for other in shared_with(id):
		if other != id and ((_profiles[other] as Dictionary)["inputs"] as Array).has(data):
			return Bind.TAKEN
	var inputs: Array = (_profiles[id] as Dictionary)["inputs"]
	var previous: Dictionary = inputs[index]
	var clash := inputs.find(data)
	if clash >= 0:
		inputs[clash] = previous
	inputs[index] = data
	changed.emit()
	return Bind.OK


## Profile `id` back to its defaults, and every profile sharing its device
## too (one alone could take an input the other has).
func reset(id: String) -> void:
	for other in shared_with(id):
		var profile: Dictionary = _profiles[other]
		profile["inputs"] = (profile["defaults"] as Array).duplicate()
		profile["unknown"] = {}
	changed.emit()


## Every profile and both deadzones back to their defaults. Bindings kept for
## profiles not added are dropped too.
func reset_all() -> void:
	for id in _order:
		var profile: Dictionary = _profiles[id]
		profile["inputs"] = (profile["defaults"] as Array).duplicate()
		profile["unknown"] = {}
	_saved.clear()
	stick_deadzone = default_stick_deadzone
	trigger_deadzone = default_trigger_deadzone
	changed.emit()


func set_stick_deadzone(value: float) -> void:
	stick_deadzone = clampf(value, stick_deadzone_range.x, stick_deadzone_range.y) if is_finite(value) else stick_deadzone
	changed.emit()


func set_trigger_deadzone(value: float) -> void:
	trigger_deadzone = clampf(value, trigger_deadzone_range.x, trigger_deadzone_range.y) if is_finite(value) else trigger_deadzone
	changed.emit()


# --- the file ------------------------------------------------------------------

## Reads `path` (`file_path` when empty), or its backup, over the defaults.
## False, changing nothing, when there is no usable file.
func load_file(path: String = "") -> bool:
	var config := WimiStorage.read_config_or_null(path if not path.is_empty() else file_path, true, 1024 * 1024, true, _is_complete)
	if config == null:
		return false
	from_config(config)
	return true


## Whether `config` holds all that to_config() always writes. A file that was cut short still parses, so it is
## taken for the last key the module writes: `[deadzones] trigger`. A file from before this node (no
## `[meta] version`) is taken as it is. load_file() and save_file() pass over a file that is not complete and
## read the backup instead; a game that writes more after it overrides this.
func _is_complete(config: ConfigFile) -> bool:
	return not config.has_section_key(META, "version") or config.has_section_key(DEADZONES, "trigger")


## Writes `path` (`file_path` when empty) atomically, keeping a .bak. A file from a newer build (its `[meta]
## version` above FILE_VERSION) is never overwritten: ERR_FILE_UNRECOGNIZED comes back and nothing is written.
func save_file(path: String = "") -> Error:
	return WimiStorage.write_config(path if not path.is_empty() else file_path, to_config(), true, "", FILE_VERSION, _is_complete)


## Everything as a ConfigFile: [meta] version, [profiles] id = {action:
## input} with only the inputs that differ from the defaults (so a default
## changed in a later build still reaches players who never touched it)
## and those read for actions this build doesn't have,
## and [deadzones] stick and trigger.
func to_config() -> ConfigFile:
	var config := ConfigFile.new()
	config.set_value(META, "version", FILE_VERSION)
	var written := {}
	for id: String in _saved:
		if not (_saved[id] as Dictionary).is_empty():
			written[id] = (_saved[id] as Dictionary).duplicate(true)
	for id in _order:
		written.erase(id)
		var kept := _file_data(id)
		if not kept.is_empty():
			written[id] = kept
	for id: String in written:
		config.set_value(PROFILES, id, written[id])
	config.set_value(DEADZONES, "stick", stick_deadzone)
	config.set_value(DEADZONES, "trigger", trigger_deadzone)
	return config


## Every profile back to its defaults, then `config` over them (see the
## rules at the top), and emits `changed`.
func from_config(config: ConfigFile) -> void:
	_saved.clear()
	if config.has_section(PROFILES):
		for id in config.get_section_keys(PROFILES):
			var entry: Variant = config.get_value(PROFILES, id)
			# Anything but a dictionary is a profile broken as a whole: its defaults.
			_saved[id] = entry if typeof(entry) == TYPE_DICTIONARY else {}
	var shared := PackedStringArray()
	for id in _order:
		var profile: Dictionary = _profiles[id]
		profile["inputs"] = (profile["defaults"] as Array).duplicate()
		profile["unknown"] = {}
		if _saved.has(id):
			_apply_saved(id)
		if not shared.has(profile["shares"]):
			shared.append(profile["shares"])
	for shares in shared:
		_settle_shared(shares)
	stick_deadzone = _read_deadzone(config.get_value(DEADZONES, "stick", default_stick_deadzone), default_stick_deadzone, stick_deadzone_range)
	trigger_deadzone = _read_deadzone(config.get_value(DEADZONES, "trigger", default_trigger_deadzone), default_trigger_deadzone, trigger_deadzone_range)
	changed.emit()


# --- inside ------------------------------------------------------------------

## The stored binding of `action` in `id` itself (not a copy, and read-only:
## every stored input is), or an empty dictionary. held() runs for every
## action of every player each tick, so it reads this rather than copying.
func _stored(id: String, action: String) -> Dictionary:
	var profile: Variant = _profiles.get(id)
	var index := actions.find(action)
	if profile == null or index < 0:
		return _NO_BINDING
	return ((profile as Dictionary)["inputs"] as Array)[index]


func _fits(slot: int, data: Dictionary) -> bool:
	if (_reserved.get(slot, []) as Array).has(data):
		return false
	match str(data.get("type", "")):
		"key":
			return slot == WimiInputEvents.Slot.KEYBOARD
		"mouse_button":
			return slot == WimiInputEvents.Slot.KEYBOARD and mouse_buttons
		"joy_button":
			return slot == WimiInputEvents.Slot.PAD
		"joy_axis":
			return slot == WimiInputEvents.Slot.PAD and bindable_axes.has(int(data["axis"])) and int(data["dir"]) > 0
	return false


## Puts the saved bindings of `id` over its defaults, or leaves the defaults
## when any of them is malformed, not bindable, or gives one input twice. The
## defaults of actions the file doesn't mention give way to them (see the
## rules at the top). The saved entry is used up.
func _apply_saved(id: String) -> void:
	var saved: Dictionary = _saved[id]
	_saved.erase(id)
	var profile: Dictionary = _profiles[id]
	var defaults: Array = profile["defaults"]
	var inputs: Array = defaults.duplicate()
	var unknown := {}
	# The saved input of each action that has one -> its place in `actions`.
	var holders := {}
	for action: Variant in saved:
		var index := actions.find(str(action))
		if index < 0:
			_keep_unknown(unknown, str(action), saved[action])
			continue
		var event := WimiInputEvents.from_dict(saved[action])
		if event == null:
			return
		var data := WimiInputEvents.to_dict(event)
		if not _fits(int(profile["slot"]), data) or holders.has(data):
			return
		data.make_read_only()
		holders[data] = index
		inputs[index] = data
	for index in inputs.size():
		if holders.get(inputs[index], index) == index:
			continue
		# A default the player gave to another action: this one takes the default
		# that action left or, when that was given away too, the next one's.
		# Saved inputs and defaults never repeat, so this ends on a free one.
		var free: Dictionary = defaults[index]
		while holders.has(free):
			free = defaults[holders[free]]
		inputs[index] = free
	profile["inputs"] = inputs
	profile["unknown"] = unknown


## Adds a binding of an action this build doesn't have to `unknown`, when it is
## a well-formed one and there is room.
static func _keep_unknown(unknown: Dictionary, action: String, input: Variant) -> void:
	if unknown.size() >= MAX_UNKNOWN_ACTIONS or action.length() > MAX_UNKNOWN_NAME:
		return
	var event := WimiInputEvents.from_dict(input)
	if event != null:
		unknown[action] = WimiInputEvents.to_dict(event)


## Profiles sharing a device whose inputs overlap all go back to their defaults.
func _settle_shared(shares: String) -> void:
	if shares.is_empty():
		return
	var seen: Array = []
	var members := PackedStringArray()
	var overlap := false
	for id in _order:
		if (_profiles[id] as Dictionary)["shares"] != shares:
			continue
		members.append(id)
		for data: Dictionary in (_profiles[id] as Dictionary)["inputs"]:
			if seen.has(data):
				overlap = true
			seen.append(data)
	if overlap:
		for id in members:
			var profile: Dictionary = _profiles[id]
			profile["inputs"] = (profile["defaults"] as Array).duplicate()


## {action: input} for each action of `id` that differs from its default.
func _rebound_data(id: String) -> Dictionary:
	var out := {}
	if not _profiles.has(id):
		return out
	var profile: Dictionary = _profiles[id]
	for i in actions.size():
		if (profile["inputs"] as Array)[i] != (profile["defaults"] as Array)[i]:
			out[actions[i]] = ((profile["inputs"] as Array)[i] as Dictionary).duplicate()
	return out


## What the file keeps of profile `id`: its _rebound_data(), and the bindings
## read for actions this build doesn't have.
func _file_data(id: String) -> Dictionary:
	var out := _rebound_data(id)
	if _profiles.has(id):
		out.merge((_profiles[id] as Dictionary)["unknown"] as Dictionary)
	return out


static func _read_deadzone(value: Variant, fallback: float, range_limits: Vector2) -> float:
	if (typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT) or not is_finite(float(value)):
		return fallback
	return clampf(float(value), range_limits.x, range_limits.y)
