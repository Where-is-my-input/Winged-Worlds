extends WimiTestCase
## WimiInputProfiles: two players on one keyboard and a pad each, their
## rules (swaps, reserved inputs, shared keys), reading them per device, and
## the file. (From MountainBall's input_bindings.gd, its M1.12.)

const KB := WimiInputEvents.Slot.KEYBOARD
const PAD := WimiInputEvents.Slot.PAD
const ACTIONS: PackedStringArray = ["left", "right", "up", "down", "jump", "shoot", "back"]
const LT := {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "dir": 1}
const KEYS_1 := [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_F, KEY_C]
const KEYS_2 := [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_K, KEY_J, KEY_M]
const BUTTONS := [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, LT, JOY_BUTTON_BACK]
const DEVICE := 6

var _keys_down: Array[Key] = []
var _buttons_down: Array[JoyButton] = []


func after_each() -> void:
	for key in _keys_down:
		_key(key, false)
	for button in _buttons_down:
		_button(button, false)
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		_axis(axis, 0.0)


func _profiles() -> WimiInputProfiles:
	var profiles := WimiInputProfiles.new()
	profiles.actions = ACTIONS
	profiles.reserve(KB, [KEY_ESCAPE, KEY_F9])
	profiles.reserve(PAD, [JOY_BUTTON_START])
	profiles.mouse_buttons = false
	profiles.blocked_while = {JOY_BUTTON_BACK: JOY_BUTTON_START}
	profiles.default_stick_deadzone = 0.22
	profiles.default_trigger_deadzone = 0.4
	check(profiles.add_profile("keyboard_1", KB, KEYS_1, "keyboard"), "keyboard 1 added")
	check(profiles.add_profile("keyboard_2", KB, KEYS_2, "keyboard"), "keyboard 2 added")
	check(profiles.add_profile("pad_1", PAD, BUTTONS), "a pad added")
	return profiles


func _key(physical: Key, down: bool) -> void:
	var event := WimiInputEvents.key(physical)
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if down: _keys_down.append(physical)


func _button(button: JoyButton, down: bool, device: int = DEVICE) -> void:
	var event := WimiInputEvents.pad_button(button)
	event.device = device
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if down: _buttons_down.append(button)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = DEVICE
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key_of(profiles: WimiInputProfiles, id: String, action: String) -> int:
	var event := profiles.binding(id, action)
	return int((event as InputEventKey).physical_keycode) if event is InputEventKey else -1


func test_profiles_start_on_their_defaults() -> void:
	var profiles := _profiles()
	check_eq(profiles.profile_ids(), PackedStringArray(["keyboard_1", "keyboard_2", "pad_1"]), "in the order added")
	check_eq(profiles.profile_slot("pad_1"), PAD, "the pad's slot")
	check_eq(profiles.profile_slot("nobody"), WimiInputEvents.Slot.NONE, "no such profile")
	check_eq(_key_of(profiles, "keyboard_2", "jump"), KEY_K, "keyboard 2 jumps on K")
	check_eq(profiles.binding_data("pad_1", "shoot"), LT, "the pad shoots with the left trigger")
	check_eq(profiles.shared_with("keyboard_1"), PackedStringArray(["keyboard_1", "keyboard_2"]), "the keyboards share a device")
	check_eq(profiles.shared_with("pad_1"), PackedStringArray(["pad_1"]), "the pad shares nothing")
	check_eq(profiles.action_for("keyboard_1", WimiInputEvents.key(KEY_F)), "shoot", "F is keyboard 1's shoot")
	check_eq(profiles.action_for("keyboard_2", WimiInputEvents.key(KEY_F)), "", "and nothing of keyboard 2's")
	check(not profiles.is_rebound("keyboard_1"), "nothing rebound")
	check(profiles.binding("pad_1", "fly") == null and profiles.binding("nobody", "jump") == null, "no such action or profile")
	check_near(profiles.stick_deadzone, 0.22, 0.0001, "the stick deadzone default")


func test_defaults_that_break_the_rules_are_refused() -> void:
	var profiles := _profiles()
	check(not profiles.add_profile("short", KB, [KEY_A]), "one input per action")
	check(not profiles.add_profile("twice", KB, [KEY_A, KEY_A, KEY_W, KEY_S, KEY_SPACE, KEY_F, KEY_C]), "never one input twice")
	check(not profiles.add_profile("reserved", KB, [KEY_ESCAPE, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_F, KEY_C]), "never a reserved one")
	check(not profiles.add_profile("stick", PAD, [WimiInputEvents.pad_axis(JOY_AXIS_LEFT_X, -1.0), JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, LT, JOY_BUTTON_BACK]), "never an axis that is not bindable")
	check(not profiles.has_profile("short") and not profiles.has_profile("stick"), "none of them added")


func test_a_same_profile_conflict_swaps() -> void:
	var profiles := _profiles()
	watch_signals(profiles)
	check_eq(profiles.bind("pad_1", "jump", WimiInputEvents.pad_button(JOY_BUTTON_B)), WimiInputProfiles.Bind.OK, "B is free")
	check_eq(profiles.bind("pad_1", "jump", WimiInputEvents.pad_axis(JOY_AXIS_TRIGGER_LEFT)), WimiInputProfiles.Bind.OK, "the trigger shoot had")
	check_eq(profiles.binding_data("pad_1", "jump"), LT, "jump takes the trigger")
	check_eq(profiles.binding_data("pad_1", "shoot"), {"type": "joy_button", "button": JOY_BUTTON_B}, "and shoot takes jump's B")
	check(profiles.is_rebound("pad_1"), "the pad is rebound")
	check_signal(profiles, "changed", "a change is announced")
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_SPACE)), WimiInputProfiles.Bind.OK, "binding the same key again")
	check(not profiles.is_rebound("keyboard_1"), "changes nothing")


func test_reserved_and_foreign_inputs_are_refused() -> void:
	var profiles := _profiles()
	var refused := WimiInputProfiles.Bind.REFUSED
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_ESCAPE)), refused, "Esc is reserved")
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_F9)), refused, "and F9")
	check_eq(profiles.bind("pad_1", "jump", WimiInputEvents.pad_button(JOY_BUTTON_START)), refused, "Start is reserved on pads")
	check_eq(profiles.bind("pad_1", "jump", WimiInputEvents.key(KEY_Z)), refused, "a key is not a pad's")
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.pad_button(JOY_BUTTON_B)), refused, "a button is not a keyboard's")
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.mouse_button(MOUSE_BUTTON_LEFT)), refused, "no mouse buttons when they are off")
	check_eq(profiles.bind("pad_1", "jump", WimiInputEvents.pad_axis(JOY_AXIS_LEFT_Y, 1.0)), refused, "a stick is not bindable")
	check_eq(profiles.bind("pad_1", "jump", WimiInputEvents.pad_axis(JOY_AXIS_TRIGGER_RIGHT, -1.0)), refused, "nor a trigger pushed the wrong way")
	check_eq(profiles.bind("pad_1", "fly", WimiInputEvents.pad_button(JOY_BUTTON_B)), refused, "no such action")
	check_eq(profiles.bind("pad_9", "jump", WimiInputEvents.pad_button(JOY_BUTTON_B)), refused, "no such profile")
	check(profiles.is_reserved(KB, WimiInputEvents.key(KEY_ESCAPE)) and not profiles.is_reserved(PAD, WimiInputEvents.key(KEY_ESCAPE)), "reserved per slot")
	check(not profiles.is_rebound("keyboard_1") and not profiles.is_rebound("pad_1"), "nothing changed")
	profiles.mouse_buttons = true
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.mouse_button(MOUSE_BUTTON_LEFT)), WimiInputProfiles.Bind.OK, "a click binds when they are on")


func test_players_on_one_keyboard_keep_their_own_keys() -> void:
	var profiles := _profiles()
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_K)), WimiInputProfiles.Bind.TAKEN, "K is keyboard 2's")
	check_eq(_key_of(profiles, "keyboard_1", "jump"), KEY_SPACE, "keyboard 1 keeps Space")
	check_eq(profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_Z)), WimiInputProfiles.Bind.OK, "Z is nobody's")
	check_eq(profiles.bind("keyboard_2", "jump", WimiInputEvents.key(KEY_SPACE)), WimiInputProfiles.Bind.OK, "Space is free again")
	profiles.reset("keyboard_2")
	check_eq(_key_of(profiles, "keyboard_1", "jump"), KEY_SPACE, "resetting one keyboard resets both")
	check_eq(_key_of(profiles, "keyboard_2", "jump"), KEY_K, "keyboard 2 too")
	profiles.bind("pad_1", "jump", WimiInputEvents.pad_button(JOY_BUTTON_Y))
	profiles.reset("keyboard_1")
	check(profiles.is_rebound("pad_1"), "the pad is left alone")
	profiles.reset("pad_1")
	check(not profiles.is_rebound("pad_1"), "and resets on its own")


func test_held_reads_each_profile_from_its_own_device() -> void:
	var profiles := _profiles()
	_key(KEY_SPACE, true)
	check(profiles.held("keyboard_1", "jump"), "Space holds keyboard 1's jump")
	check(not profiles.held("keyboard_2", "jump"), "not keyboard 2's")
	check(not profiles.held("pad_1", "jump", DEVICE), "nor the pad's")
	_key(KEY_SPACE, false)
	check(not profiles.held("keyboard_1", "jump"), "released")
	_button(JOY_BUTTON_A, true)
	check(profiles.held("pad_1", "jump", DEVICE), "A holds the pad's jump")
	check(not profiles.held("pad_1", "jump", DEVICE + 1), "on that pad only")
	check(not profiles.held("pad_1", "jump"), "and not with no pad")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.39)
	check(not profiles.held("pad_1", "shoot", DEVICE), "a trigger inside the deadzone is not held")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.41)
	check(profiles.held("pad_1", "shoot", DEVICE), "just past it, it is")
	profiles.set_trigger_deadzone(0.7)
	check(not profiles.held("pad_1", "shoot", DEVICE), "the deadzone is the profiles' own")
	_button(JOY_BUTTON_BACK, true)
	check(profiles.held("pad_1", "back", DEVICE), "Back holds")
	_button(JOY_BUTTON_START, true)
	check(not profiles.held("pad_1", "back", DEVICE), "but not while Start is held")
	_button(JOY_BUTTON_START, false)
	check(profiles.held("pad_1", "back", DEVICE), "again once Start is let go")


func test_movement_follows_the_stick_past_its_deadzone() -> void:
	var profiles := _profiles()
	_key(KEY_D, true)
	_key(KEY_W, true)
	check_eq(profiles.movement("keyboard_1", -1, "left", "right", "up", "down"), Vector2(1, -1), "keys give a full diagonal")
	check_eq(profiles.movement("keyboard_2", -1, "left", "right", "up", "down"), Vector2.ZERO, "only keyboard 1's keys")
	_button(JOY_BUTTON_DPAD_RIGHT, true)
	_button(JOY_BUTTON_DPAD_DOWN, true)
	check_near(profiles.movement("pad_1", DEVICE, "left", "right", "up", "down"), Vector2(1, 1).normalized(), 0.0001, "the d-pad, held to length 1")
	_axis(JOY_AXIS_LEFT_X, -0.2)
	check_near(profiles.movement("pad_1", DEVICE, "left", "right", "up", "down"), Vector2(1, 1).normalized(), 0.0001, "a stick inside the deadzone leaves the d-pad")
	_axis(JOY_AXIS_LEFT_X, -0.5)
	check_near(profiles.movement("pad_1", DEVICE, "left", "right", "up", "down"), Vector2(-0.5, 0), 0.0001, "past it, the stick")
	profiles.set_stick_deadzone(0.6)
	check_near(profiles.movement("pad_1", DEVICE, "left", "right", "up", "down"), Vector2(1, 1).normalized(), 0.0001, "a wider deadzone")
	_axis(JOY_AXIS_LEFT_X, -1.0)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	check_near(profiles.movement("pad_1", DEVICE, "left", "right", "up", "down").length(), 1.0, 0.0001, "a stick in the corner is held to length 1")


func test_deadzones_are_held_to_their_ranges() -> void:
	var profiles := _profiles()
	profiles.set_stick_deadzone(0.05)
	check_near(profiles.stick_deadzone, 0.1, 0.0001, "the stick's floor")
	profiles.set_trigger_deadzone(2.0)
	check_near(profiles.trigger_deadzone, 0.9, 0.0001, "the trigger's ceiling")
	profiles.set_trigger_deadzone(NAN)
	check_near(profiles.trigger_deadzone, 0.9, 0.0001, "NaN changes nothing")
	profiles.bind("pad_1", "jump", WimiInputEvents.pad_button(JOY_BUTTON_Y))
	profiles.reset_all()
	check(not profiles.is_rebound("pad_1"), "reset_all resets the profiles")
	check_near(profiles.stick_deadzone, 0.22, 0.0001, "and the deadzones")


func test_the_file_round_trips_only_what_changed() -> void:
	var path := temp_dir().path_join("controls.cfg")
	var profiles := _profiles()
	profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_Z))
	profiles.bind("pad_1", "jump", WimiInputEvents.pad_axis(JOY_AXIS_TRIGGER_RIGHT))
	profiles.set_stick_deadzone(0.3)
	check_eq(profiles.save_file(path), OK, "saved")
	var config := ConfigFile.new()
	config.load(path)
	check_eq(config.get_value("meta", "version"), WimiInputProfiles.FILE_VERSION, "a versioned file")
	check_eq(config.get_value("profiles", "keyboard_1"), {"jump": {"type": "key", "physical": KEY_Z}}, "only keyboard 1's jump")
	check(not config.has_section_key("profiles", "keyboard_2"), "keyboard 2 is not written")
	var again := _profiles()
	again.file_path = path
	check(again.load_file(), "read back from file_path")
	check_eq(_key_of(again, "keyboard_1", "jump"), KEY_Z, "keyboard 1's jump")
	check_eq(again.binding_data("pad_1", "jump"), {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "dir": 1}, "the pad's trigger")
	check_near(again.stick_deadzone, 0.3, 0.0001, "the stick deadzone")
	check_near(again.trigger_deadzone, 0.4, 0.0001, "the trigger deadzone")
	check(not again.load_file(temp_dir().path_join("missing.cfg")), "a missing file reads as nothing")
	check_eq(_key_of(again, "keyboard_1", "jump"), KEY_Z, "and changes nothing")


func test_a_profile_that_breaks_a_rule_reads_as_its_defaults() -> void:
	var config := ConfigFile.new()
	config.set_value("profiles", "keyboard_1", {"jump": {"type": "key", "physical": KEY_ESCAPE}})
	config.set_value("profiles", "keyboard_2", {"jump": {"type": "key", "physical": KEY_Z}, "shoot": "garbage"})
	config.set_value("profiles", "pad_1", {"jump": {"type": "joy_button", "button": JOY_BUTTON_B}, "back": {"type": "joy_button", "button": JOY_BUTTON_B}})
	var profiles := _profiles()
	profiles.from_config(config)
	check(not profiles.is_rebound("keyboard_1"), "a reserved key")
	check(not profiles.is_rebound("keyboard_2"), "a malformed input")
	check(not profiles.is_rebound("pad_1"), "one button twice")
	config.set_value("profiles", "pad_1", {"jump": {"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "dir": 1}})
	profiles.from_config(config)
	check(not profiles.is_rebound("pad_1"), "a stick")
	config.set_value("profiles", "pad_1", [1, 2, 3])
	profiles.from_config(config)
	check(not profiles.is_rebound("pad_1"), "not a dictionary at all")
	config.set_value("profiles", "pad_1", {"jump": {"type": "joy_button", "button": JOY_BUTTON_B}, "teleport": {"type": "joy_button", "button": JOY_BUTTON_Y}})
	config.set_value("deadzones", "stick", "wide")
	config.set_value("deadzones", "trigger", 5.0)
	profiles.from_config(config)
	check_eq(profiles.binding_data("pad_1", "jump"), {"type": "joy_button", "button": JOY_BUTTON_B}, "an action this build lacks is skipped, the rest read")
	check_near(profiles.stick_deadzone, 0.22, 0.0001, "a malformed deadzone is the default")
	check_near(profiles.trigger_deadzone, 0.9, 0.0001, "one out of range is held to it")


func test_keyboards_that_overlap_in_the_file_reset_together() -> void:
	var config := ConfigFile.new()
	config.set_value("profiles", "keyboard_1", {"jump": {"type": "key", "physical": KEY_Z}, "shoot": {"type": "key", "physical": KEY_K}})
	config.set_value("profiles", "keyboard_2", {"left": {"type": "key", "physical": KEY_X}})
	config.set_value("profiles", "pad_1", {"jump": {"type": "joy_button", "button": JOY_BUTTON_B}})
	var profiles := _profiles()
	profiles.from_config(config)
	check(not profiles.is_rebound("keyboard_1") and not profiles.is_rebound("keyboard_2"), "keyboard 1 took keyboard 2's K: both are reset")
	check(profiles.is_rebound("pad_1"), "the pad reads as it was")


func test_a_profile_added_later_finds_its_bindings() -> void:
	var path := temp_dir().path_join("later.cfg")
	var config := ConfigFile.new()
	config.set_value("profiles", "pad:030000005e040000e002000000000000", {"jump": {"type": "joy_button", "button": JOY_BUTTON_Y}})
	config.save(path)
	var profiles := _profiles()
	check(profiles.load_file(path), "read")
	check(not profiles.has_profile("pad:030000005e040000e002000000000000"), "a pad not here yet")
	check_eq(profiles.save_file(path), OK, "saved meanwhile")
	var reread := ConfigFile.new()
	reread.load(path)
	check_eq(reread.get_value("profiles", "pad:030000005e040000e002000000000000"), {"jump": {"type": "joy_button", "button": JOY_BUTTON_Y}}, "its bindings are kept")
	check(profiles.add_profile("pad:030000005e040000e002000000000000", PAD, BUTTONS), "it arrives")
	check_eq(profiles.binding_data("pad:030000005e040000e002000000000000", "jump"), {"type": "joy_button", "button": JOY_BUTTON_Y}, "with its own jump")
	profiles.remove_profile("pad:030000005e040000e002000000000000")
	check(not profiles.has_profile("pad:030000005e040000e002000000000000"), "it leaves")
	check(profiles.add_profile("pad:030000005e040000e002000000000000", PAD, BUTTONS), "and comes back")
	check_eq(profiles.binding_data("pad:030000005e040000e002000000000000", "jump"), {"type": "joy_button", "button": JOY_BUTTON_Y}, "still with its jump")


func test_a_profile_kept_under_an_older_name_moves_to_the_pads_own() -> void:
	var path := temp_dir().path_join("renamed.cfg")
	var config := ConfigFile.new()
	config.set_value("profiles", "old_1", {"jump": {"type": "joy_button", "button": JOY_BUTTON_Y}})
	config.set_value("profiles", "old_2", {"jump": {"type": "joy_button", "button": JOY_BUTTON_X}})
	config.save(path)
	var profiles := _profiles()
	profiles.load_file(path)
	check(profiles.has_saved("old_1") and not profiles.has_saved("pad:a"), "the older name has bindings kept, the new one none")
	check(profiles.rename_saved("old_1", "pad:a"), "moved")
	check(not profiles.has_saved("old_1") and profiles.has_saved("pad:a"), "they are under the new name now")
	check(not profiles.rename_saved("old_1", "pad:b"), "nothing left to move from the old name")
	check(not profiles.rename_saved("old_2", "pad:a"), "never over bindings kept for the new name")
	check(not profiles.rename_saved("old_2", "old_2"), "nor onto itself")
	check(profiles.rename_saved("old_2", "old_1"), "a name that is free again takes them")
	check(not profiles.rename_saved("nobody", "pad:c"), "or from a name nobody kept")
	check(profiles.add_profile("pad:a", PAD, BUTTONS), "the pad arrives")
	check_eq(profiles.binding_data("pad:a", "jump"), {"type": "joy_button", "button": JOY_BUTTON_Y}, "with the jump it had under its old name")
	check(not profiles.rename_saved("old_1", "pad:a"), "an added profile is never a target")
	check(not profiles.rename_saved("pad:a", "pad:z"), "nor a source: its bindings are in use")
	check_eq(profiles.save_file(path), OK, "saved")
	var reread := ConfigFile.new()
	reread.load(path)
	check(reread.has_section_key("profiles", "pad:a") and reread.has_section_key("profiles", "old_1") and not reread.has_section_key("profiles", "old_2"), "the file says it under the new names")


func test_a_keyboard_added_later_never_overlaps_the_other() -> void:
	var profiles := WimiInputProfiles.new()
	profiles.actions = ACTIONS
	profiles.add_profile("keyboard_1", KB, KEYS_1, "keyboard")
	profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_K))
	profiles.add_profile("keyboard_2", KB, KEYS_2, "keyboard")
	check_eq(_key_of(profiles, "keyboard_1", "jump"), KEY_SPACE, "keyboard 1 gave K back when keyboard 2 arrived with it")


## What held() should say, from the copy binding() hands out.
func _expected(profiles: WimiInputProfiles, id: String, action: String, device: int) -> bool:
	var event := profiles.binding(id, action)
	if event is InputEventKey:
		return Input.is_physical_key_pressed((event as InputEventKey).physical_keycode)
	if event is InputEventJoypadButton:
		var index := (event as InputEventJoypadButton).button_index
		if index == JOY_BUTTON_BACK and Input.is_joy_button_pressed(device, JOY_BUTTON_START):
			return false
		return Input.is_joy_button_pressed(device, index)
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		return Input.get_joy_axis(device, motion.axis) * motion.axis_value > profiles.trigger_deadzone
	return false


func _mismatches(profiles: WimiInputProfiles, state: String) -> PackedStringArray:
	var out := PackedStringArray()
	for id in profiles.profile_ids():
		for action in ACTIONS:
			if profiles.held(id, action, DEVICE) != _expected(profiles, id, action, DEVICE):
				out.append("%s: %s %s" % [state, id, action])
	return out


func test_held_reads_the_stored_binding_without_copying_and_answers_the_same() -> void:
	var profiles := _profiles()
	profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_Z))
	profiles.bind("pad_1", "jump", WimiInputEvents.pad_axis(JOY_AXIS_TRIGGER_RIGHT))
	profiles.bind("pad_1", "up", WimiInputEvents.pad_button(JOY_BUTTON_BACK))
	var found := _mismatches(profiles, "nothing held")
	for key: Key in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_Z, KEY_F, KEY_C, KEY_LEFT, KEY_K, KEY_J, KEY_M]:
		_key(key, true)
		found.append_array(_mismatches(profiles, OS.get_keycode_string(key)))
		_key(key, false)
	for button in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_BACK, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_START]:
		_button(button, true)
		found.append_array(_mismatches(profiles, "button %d" % button))
		_button(JOY_BUTTON_START, true)
		found.append_array(_mismatches(profiles, "button %d under Start" % button))
		_button(JOY_BUTTON_START, false)
		_button(button, false)
	for value in [0.2, 0.39, 0.41, 0.9]:
		_axis(JOY_AXIS_TRIGGER_LEFT, value)
		_axis(JOY_AXIS_TRIGGER_RIGHT, value)
		found.append_array(_mismatches(profiles, "triggers at %.2f" % value))
	check(found.is_empty(), "held() answers what the binding says: %s" % ", ".join(found))
	var stored: Dictionary = profiles._stored("pad_1", "jump")
	check(stored.is_read_only(), "the stored binding held() reads is read-only")
	check(is_same(stored, profiles._stored("pad_1", "jump")), "and is the same dictionary each time, not a copy")
	var copy := profiles.binding_data("pad_1", "jump")
	check(not copy.is_read_only() and not is_same(copy, stored), "binding_data() still hands out a copy")
	copy["axis"] = JOY_AXIS_TRIGGER_LEFT
	check_eq(profiles.binding_data("pad_1", "jump"), {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "dir": 1}, "which can't change the profile")
	check(profiles._stored("pad_1", "nothing").is_empty() and profiles._stored("nobody", "jump").is_empty(), "no binding reads as empty")
	check(not profiles.held("nobody", "jump", DEVICE), "and is never held")


func test_a_file_from_a_newer_build_is_never_overwritten() -> void:
	var path := temp_dir().path_join("newer_controls.cfg")
	var newer := ConfigFile.new()
	newer.set_value("meta", "version", WimiInputProfiles.FILE_VERSION + 1)
	newer.set_value("profiles", "keyboard_1", {"jump": {"type": "key", "physical": KEY_Z}})
	newer.set_value("deadzones", "trigger", 0.4)
	newer.set_value("future", "key", "a newer build's own")
	check_eq(newer.save(path), OK, "a file from a newer build")
	var bytes := FileAccess.get_file_as_bytes(path)
	var profiles := _profiles()
	check(profiles.load_file(path), "it is read as far as it can be")
	check_eq(_key_of(profiles, "keyboard_1", "jump"), KEY_Z, "its known bindings apply")
	profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_X))
	check_eq(profiles.save_file(path), ERR_FILE_UNRECOGNIZED, "a save is refused")
	check_eq(FileAccess.get_file_as_bytes(path), bytes, "the file is untouched")
	check(WimiStorage.temps_of(path).is_empty() and not FileAccess.file_exists(path + ".bak"), "with no temp or backup beside it")
	check_eq(_key_of(profiles, "keyboard_1", "jump"), KEY_X, "the change still applies this session")


func test_a_controls_file_that_was_cut_short_reads_the_backup() -> void:
	var path := temp_dir().path_join("cut_controls.cfg")
	var profiles := _profiles()
	profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_Z))
	profiles.save_file(path)
	profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_X))
	profiles.set_stick_deadzone(0.4)
	profiles.save_file(path)
	var whole := FileAccess.get_file_as_string(path)
	var good_backup := FileAccess.get_file_as_bytes(path + ".bak")
	for keep in [whole.substr(0, whole.find("[deadzones]")), whole.substr(0, whole.length() - 4)]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(keep)
		file.close()
		var again := _profiles()
		check(again.load_file(path), "a file cut short (%d of %d bytes) reads" % [keep.length(), whole.length()])
		check_eq(_key_of(again, "keyboard_1", "jump"), KEY_Z, "...as the backup")
		check_near(again.stick_deadzone, 0.22, 0.0001, "...with the backup's deadzone")
		check_eq(again.save_file(path), OK, "...a save over it works")
		check_eq(FileAccess.get_file_as_bytes(path + ".bak"), good_backup, "...the cut file did not become the backup")
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_string(whole)
		restore.close()
		var restore_backup := FileAccess.open(path + ".bak", FileAccess.WRITE)
		restore_backup.store_buffer(good_backup)
		restore_backup.close()


## The profiles of a build before "back" was added.
func _older_profiles() -> WimiInputProfiles:
	var profiles := WimiInputProfiles.new()
	profiles.actions = ACTIONS.slice(0, 6)
	profiles.add_profile("keyboard_1", KB, KEYS_1.slice(0, 6), "keyboard")
	profiles.add_profile("keyboard_2", KB, KEYS_2.slice(0, 6), "keyboard")
	return profiles


func test_an_action_added_later_never_costs_the_player_their_layout() -> void:
	var older := _older_profiles()
	check_eq(older.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_C)), WimiInputProfiles.Bind.OK, "jump on C")
	check_eq(older.bind("keyboard_2", "left", WimiInputEvents.key(KEY_X)), WimiInputProfiles.Bind.OK, "player 2 changes one too")
	var profiles := _profiles()
	profiles.from_config(older.to_config())
	check_eq(_key_of(profiles, "keyboard_1", "jump"), KEY_C, "jump is still on C, where back ships now")
	check_eq(_key_of(profiles, "keyboard_1", "back"), KEY_SPACE, "back takes the key jump left")
	check_eq(_key_of(profiles, "keyboard_2", "left"), KEY_X, "the other player's layout is as it was")
	var again := _profiles()
	again.from_config(profiles.to_config())
	check_eq([_key_of(again, "keyboard_1", "jump"), _key_of(again, "keyboard_1", "back")], [KEY_C, KEY_SPACE], "saved and read so")
	# The key it left was given away as well: the next one in line.
	older.bind("keyboard_1", "shoot", WimiInputEvents.key(KEY_SPACE))
	profiles.from_config(older.to_config())
	check_eq([_key_of(profiles, "keyboard_1", "jump"), _key_of(profiles, "keyboard_1", "shoot"), _key_of(profiles, "keyboard_1", "back")],
			[KEY_C, KEY_SPACE, KEY_F], "back takes what shoot left")
	# One of a swapped pair renamed.
	var config := ConfigFile.new()
	config.set_value("profiles", "keyboard_1", {"jump": {"type": "key", "physical": KEY_F}, "fire": {"type": "key", "physical": KEY_SPACE}})
	profiles.from_config(config)
	check_eq([_key_of(profiles, "keyboard_1", "jump"), _key_of(profiles, "keyboard_1", "shoot")], [KEY_F, KEY_SPACE], "the pair stays swapped")


func test_bindings_of_actions_this_build_lacks_are_written_back() -> void:
	var config := ConfigFile.new()
	var teleport := {"type": "key", "physical": KEY_T}
	config.set_value("profiles", "keyboard_1", {"teleport": teleport, "jump": {"type": "key", "physical": KEY_Z}, "junk": 5, "y".repeat(200): teleport})
	config.set_value("profiles", "pad_1", {"teleport": {"type": "joy_button", "button": JOY_BUTTON_Y}})
	var profiles := _profiles()
	profiles.from_config(config)
	check(not profiles.is_rebound("pad_1"), "nothing of this build's is rebound on the pad")
	profiles.remove_profile("pad_1")
	profiles.add_profile("pad_1", PAD, BUTTONS)
	var written := profiles.to_config()
	check_eq(written.get_value("profiles", "keyboard_1"), {"jump": {"type": "key", "physical": KEY_Z}, "teleport": teleport}, "beside the player's jump")
	check_eq(written.get_value("profiles", "pad_1"), {"teleport": {"type": "joy_button", "button": JOY_BUTTON_Y}}, "and alone, through a pad unplugged")
	profiles.reset("keyboard_1")
	check(not profiles.to_config().has_section_key("profiles", "keyboard_1"), "a reset forgets them")
	profiles.reset_all()
	check(not profiles.to_config().has_section("profiles"), "and so does resetting everything")
