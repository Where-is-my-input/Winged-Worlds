extends WimiTestCase
## WimiSettings: bindings, deadzones, volumes, display, values and the file
## they live in. Each test makes its own node pointed at a file under
## temp_dir(), never the real user://settings.cfg. The InputMap and the audio
## buses are shared, so every test puts them back the way it found them.
## (Ported from sTRAINded's tests/unit/test_settings.gd.)

const KB := WimiInputEvents.Slot.KEYBOARD
const PAD := WimiInputEvents.Slot.PAD
const TEST_BUS := "WimiTestBus"
const ACTIONS := {
	"wt_move_forward": [KEY_W, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "dir": -1}, {"type": "joy_button", "button": JOY_BUTTON_DPAD_UP}],
	"wt_move_back": [KEY_S, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "dir": 1}],
	"wt_look_left": [KEY_LEFT, {"type": "joy_axis", "axis": JOY_AXIS_RIGHT_X, "dir": -1}],
	"wt_jump": [KEY_SPACE, {"type": "joy_button", "button": JOY_BUTTON_A}],
	"wt_attack": [{"type": "mouse_button", "button": MOUSE_BUTTON_LEFT}, {"type": "joy_button", "button": JOY_BUTTON_X}],
	"wt_interact": [KEY_E, {"type": "joy_button", "button": JOY_BUTTON_Y}],
	"wt_drive": [KEY_W],
}
const GROUPS: Array[Dictionary] = [
	{"title": "Movement", "actions": [["wt_move_forward", "Move forward"], ["wt_move_back", "Move back"], "wt_jump"]},
	{"title": "Camera", "actions": [["wt_look_left", "Look left"]]},
	{"title": "Actions", "actions": [["wt_attack", "Attack"], ["wt_interact", "Interact"]]},
	{"title": "Vehicle", "actions": [["wt_drive", "Drive"]]},
]

var _before: Dictionary
var _path := ""
var _master_db := 0.0
var _master_mute := false
## The engine's locale when the suite began and when each test did: the language
## tests change it, and a game's own suites run after these in its project and
## read their texts in its own, so each test puts it back.
var _locale_at_start := ""
var _locale := ""


func before_all() -> void:
	_locale_at_start = TranslationServer.get_locale()


func after_all() -> void:
	check_eq(TranslationServer.get_locale(), _locale_at_start, "the suite leaves the locale as it found it")


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	_before = WimiInputActions.snapshot(ACTIONS.keys())
	WimiInputActions.register(ACTIONS, true)
	_path = temp_dir().path_join("settings.cfg")
	WimiStorage.delete(_path)
	_master_db = AudioServer.get_bus_volume_db(0)
	_master_mute = AudioServer.is_bus_mute(0)
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, TEST_BUS)
	AudioServer.set_bus_volume_db(index, -6.0)


func after_each() -> void:
	TranslationServer.set_locale(_locale)
	WimiInputActions.restore(_before)
	AudioServer.set_bus_volume_db(0, _master_db)
	AudioServer.set_bus_mute(0, _master_mute)
	var index := AudioServer.get_bus_index(TEST_BUS)
	if index >= 0:
		AudioServer.remove_bus(index)


func _make(policy: WimiSettings.ConflictPolicy = WimiSettings.ConflictPolicy.ALLOW) -> WimiSettings:
	var settings := WimiSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.audio_buses = ["Master", TEST_BUS, "NoSuchBus"]
	settings.bindable_groups = GROUPS
	settings.conflict_policy = policy
	settings.deadzone_groups = {"move": ["wt_move_forward", "wt_move_back"], "look": ["wt_look_left"]}
	settings.definitions = {
		"look_sensitivity": {"default": 1.0, "min": 0.25, "max": 3.0, "label": "Look sensitivity"},
		"subtitles": {"default": true, "label": "Subtitles"},
		"difficulty": {"default": 1, "choices": [0, 1, 2], "choice_labels": ["Easy", "Normal", "Hard"]},
		"lives": 3,
		"name": "Player",
	}
	add_node(settings)
	return settings


func _pressed_key(physical: Key) -> InputEventKey:
	var event := WimiInputEvents.key(physical)
	event.pressed = true
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := WimiInputEvents.pad_button(button)
	event.pressed = true
	return event


# --- rebinding ---------------------------------------------------------------

func test_rebinding_a_key_changes_what_the_action_answers_to() -> void:
	var settings := _make()
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	check(InputMap.event_is_action(_pressed_key(KEY_J), "wt_jump"), "J jumps now")
	check(not InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_jump"), "and Space no longer does")
	check(InputMap.event_is_action(_pad(JOY_BUTTON_A), "wt_jump"), "the pad's jump is left alone")
	check(settings.is_dirty(), "and there is something to save")
	check(settings.is_rebound("wt_jump", KB) and not settings.is_rebound("wt_jump", PAD), "only the keyboard column is rebound")


func test_attack_can_move_between_the_mouse_and_a_key() -> void:
	var settings := _make()
	settings.set_binding("wt_attack", KB, WimiInputEvents.key(KEY_F))
	check(InputMap.event_is_action(_pressed_key(KEY_F), "wt_attack"), "a key")
	settings.set_binding("wt_attack", KB, WimiInputEvents.mouse_button(MOUSE_BUTTON_MIDDLE))
	check(InputMap.event_is_action(WimiInputEvents.mouse_button(MOUSE_BUTTON_MIDDLE), "wt_attack"), "a mouse button binds in the keyboard column")
	check_eq(settings.binding_label("wt_attack", KB), "Middle mouse", "and is named")


func test_an_input_of_the_wrong_kind_for_its_column_is_refused() -> void:
	var settings := _make()
	var before := settings.binding_label("wt_jump", PAD)
	settings.set_binding("wt_jump", PAD, WimiInputEvents.key(KEY_J))
	check_eq(settings.binding_label("wt_jump", PAD), before, "a key in the pad column")
	settings.set_binding("wt_nothing_like_it", KB, WimiInputEvents.key(KEY_J))
	check(not settings.is_dirty(), "an unknown action changes nothing")


func test_clearing_a_column_leaves_the_action_unbound_there() -> void:
	var settings := _make()
	var fired := [0]
	settings.bindings_changed.connect(func() -> void: fired[0] += 1)
	settings.set_binding("wt_interact", KB, null)
	check(settings.get_binding("wt_interact", KB) == null, "no key")
	check_eq(settings.binding_label("wt_interact", KB), "-", "shown as -")
	check(settings.get_binding("wt_interact", PAD) != null, "the pad still interacts")
	check_eq(fired[0], 1, "bindings_changed fired once")


func test_moving_shows_both_the_stick_and_the_d_pad() -> void:
	var settings := _make()
	check_eq(settings.binding_label("wt_move_forward", PAD), "Left stick up / D-pad up", "two inputs in one column")
	check_eq(settings.binding_label("wt_jump", PAD, WimiInputEvents.PadStyle.PLAYSTATION), "Cross", "in a pad's own naming")
	check_eq(settings.action_label("wt_move_forward"), "Move forward", "labelled from the groups")
	check_eq(settings.action_label("wt_jump"), "Wt Jump", "or by its name")


func test_an_input_bound_for_two_pads_is_named_once() -> void:
	var settings := _make()
	var second := _pad(JOY_BUTTON_A)
	second.device = 1
	InputMap.action_add_event("wt_jump", second)
	check_eq(settings.binding_label("wt_jump", PAD, WimiInputEvents.PadStyle.XBOX), "A", "one button")
	check(not settings.is_rebound("wt_jump", PAD), "and nothing to save")


func test_a_key_already_in_use_is_reported_as_a_clash() -> void:
	var settings := _make()
	check_eq(settings.conflicts_for("wt_jump", KB, WimiInputEvents.key(KEY_W)), PackedStringArray(["wt_move_forward", "wt_drive"]), "W walks and drives")
	check(settings.conflicts_for("wt_jump", KB, WimiInputEvents.key(KEY_J)).is_empty(), "J is free")
	settings.conflicts_within_group = true
	check_eq(settings.conflicts_for("wt_jump", KB, WimiInputEvents.key(KEY_W)), PackedStringArray(["wt_move_forward"]), "driving is another group")
	var clashes := settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_W))
	check_eq(clashes, PackedStringArray(["wt_move_forward"]), "set_binding names the clash")
	check(InputMap.event_is_action(_pressed_key(KEY_W), "wt_move_forward"), "ALLOW keeps both")


func test_swap_hands_the_other_action_the_old_input() -> void:
	var settings := _make(WimiSettings.ConflictPolicy.SWAP)
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_E))
	check(InputMap.event_is_action(_pressed_key(KEY_E), "wt_jump"), "E jumps")
	check(InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_interact"), "and Space interacts")
	check(not InputMap.event_is_action(_pressed_key(KEY_E), "wt_interact"), "E no longer interacts")
	settings.set_binding("wt_jump", PAD, _pad(JOY_BUTTON_DPAD_UP))
	check_eq(settings.binding_label("wt_move_forward", PAD), "Left stick up / A / Cross", "the swapped input takes the clash's place")


func test_swap_last_hands_the_old_input_only_to_an_action_left_with_none() -> void:
	var settings := _make(WimiSettings.ConflictPolicy.SWAP_LAST)
	settings.set_binding("wt_jump", PAD, _pad(JOY_BUTTON_DPAD_UP))
	check_eq(settings.binding_label("wt_move_forward", PAD), "Left stick up", "an action with another input left just loses this one")
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_E))
	check(InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_interact"), "one left with none gets the old input")
	check(not InputMap.event_is_action(_pressed_key(KEY_E), "wt_interact"), "in place of the one it lost")
	# W walks and drives: taking E for walking leaves W with driving, so interacting can't have it.
	settings.set_binding("wt_interact", KB, WimiInputEvents.key(KEY_E))
	settings.set_binding("wt_move_forward", KB, WimiInputEvents.key(KEY_E))
	check(settings.get_binding("wt_interact", KB) == null, "an input another action still has is not handed over")
	check(InputMap.event_is_action(_pressed_key(KEY_W), "wt_drive"), "which keeps it")


func test_unbind_takes_the_input_away_from_the_other_action() -> void:
	var settings := _make(WimiSettings.ConflictPolicy.UNBIND)
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_E))
	check(settings.get_binding("wt_interact", KB) == null, "interact lost its key")
	check(not InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_interact"), "and did not get Space")


func test_reset_puts_the_shipped_layout_back() -> void:
	# A per-device input comes back as that device's, not as "any pad".
	InputMap.action_add_event("wt_interact", _device_button(JOY_BUTTON_B, 1))
	var settings := _make()
	settings.set_binding("wt_move_forward", PAD, WimiInputEvents.pad_button(JOY_BUTTON_Y))
	settings.set_binding("wt_move_forward", KB, WimiInputEvents.key(KEY_I))
	settings.set_binding("wt_interact", PAD, null)
	settings.set_deadzone("move", 0.5)
	settings.reset_bindings()
	check(InputMap.event_is_action(_pressed_key(KEY_W), "wt_move_forward"), "W walks again")
	check_eq(settings.binding_label("wt_move_forward", PAD), "Left stick up / D-pad up", "the stick and d-pad both come back")
	check_near(InputMap.action_get_deadzone("wt_move_forward"), WimiInputActions.DEFAULT_DEADZONE, 0.001, "and the deadzone")
	var devices: Array[int] = []
	for event in settings.get_bindings("wt_interact", PAD):
		devices.append(event.device)
	check_eq(devices, [-1, 1] as Array[int], "the device-specific input keeps its device")
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	settings.reset_action("wt_jump")
	check(InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_jump"), "one action can be reset alone")


func _device_button(button: JoyButton, device: int) -> InputEventJoypadButton:
	var event := WimiInputEvents.pad_button(button)
	event.device = device
	return event


# --- tuning ------------------------------------------------------------------

func test_each_stick_has_its_own_deadzone() -> void:
	var settings := _make()
	settings.set_deadzone("move", 0.4)
	settings.set_deadzone("look", 0.1)
	for action: String in ["wt_move_forward", "wt_move_back"]:
		check_near(InputMap.action_get_deadzone(action), 0.4, 0.001, action)
	check_near(InputMap.action_get_deadzone("wt_look_left"), 0.1, 0.001, "look")
	settings.set_deadzone("move", 5.0)
	check_eq(settings.get_deadzone("move"), settings.max_deadzone, "held in range")
	settings.set_deadzone("nope", 0.3)
	check(not settings.deadzones.has("nope"), "unknown groups are ignored")


func test_volume_turns_its_own_bus_down() -> void:
	var settings := _make()
	check_eq(settings.available_buses(), PackedStringArray(["Master", TEST_BUS]), "missing buses are skipped")
	settings.set_volume("Master", 0.5)
	check_near(AudioServer.get_bus_volume_db(0), linear_to_db(0.5), 0.01, "Master at half")
	settings.set_volume(TEST_BUS, 0.5)
	var index := AudioServer.get_bus_index(TEST_BUS)
	check_near(AudioServer.get_bus_volume_db(index), -6.0 + linear_to_db(0.5), 0.01, "relative to the bus layout's own level")
	settings.set_volume(TEST_BUS, 0.0)
	check(AudioServer.is_bus_mute(index), "all the way down is muted")
	settings.set_volume(TEST_BUS, 7.0)
	check_eq(settings.get_volume(TEST_BUS), 1.0, "held to 0..1")
	check(not AudioServer.is_bus_mute(index), "and unmuted")
	settings.set_volume("NoSuchBus", 0.3)
	check_eq(settings.get_volume("NoSuchBus"), 0.3, "a missing bus is remembered without erroring")


func test_display_settings_are_held_in_range() -> void:
	var settings := _make()
	var seen: Array[String] = []
	settings.setting_changed.connect(func(section: String, key: String, _value: Variant) -> void: seen.append("%s/%s" % [section, key]))
	settings.set_render_scale(0.1)
	check_eq(settings.render_scale, settings.min_render_scale, "render scale floor")
	settings.set_msaa(3)
	check_eq(settings.msaa, Viewport.MSAA_8X, "a real MSAA level")
	settings.set_msaa(99)
	check_eq(settings.msaa, Viewport.MSAA_DISABLED, "nonsense turns it off")
	settings.set_max_fps(-5)
	check_eq(settings.max_fps, 0, "no negative cap")
	settings.set_window_mode(9)
	check_eq(settings.window_mode, WimiSettings.WindowMode.FULLSCREEN, "the last mode")
	settings.set_vsync(not settings.vsync)
	check_has(seen, "display/vsync", "changes are signalled")
	check_has(seen, "display/window_mode", "with their key")


# --- values ------------------------------------------------------------------

func test_values_keep_their_type_and_range() -> void:
	var settings := _make()
	check_eq(settings.get_float("look_sensitivity"), 1.0, "default")
	check(settings.set_value("look_sensitivity", "2.5"), "text converts")
	check_eq(settings.get_value("look_sensitivity"), 2.5, "to a float")
	settings.set_value("look_sensitivity", 100)
	check_eq(settings.get_value("look_sensitivity"), 3.0, "clamped to max")
	settings.set_value("look_sensitivity", NAN)
	check_eq(settings.get_value("look_sensitivity"), 1.0, "NaN falls back to the default")
	settings.set_value("lives", 2.6)
	check_eq(typeof(settings.get_value("lives")), TYPE_INT, "ints stay ints")
	check_eq(settings.get_int("lives"), 3, "rounded")
	settings.set_value("subtitles", "no")
	check_eq(settings.get_bool("subtitles", true), false, "yes/no text is a bool")
	settings.set_value("difficulty", 5)
	check_eq(settings.get_int("difficulty"), 1, "not a choice: the default")
	settings.set_value("difficulty", 2.0)
	check_eq(settings.get_int("difficulty"), 2, "a choice")
	settings.set_value("name", 42)
	check_eq(settings.get_string("name"), "42", "numbers become text")
	settings.set_value("free_form", Vector2(1, 2))
	check_eq(settings.get_value("free_form"), Vector2(1, 2), "undefined keys keep what they are given")
	check_eq(settings.get_value("never_set", "fallback"), "fallback", "and unknown ones the fallback")
	settings.set_value("name", "Ann")
	check_eq(settings.get_int("name", 7), 7, "a typed getter falls back when the type is wrong")


func test_value_signals_fire_only_on_change() -> void:
	var settings := _make()
	var count := [0]
	var on_change := func(section: String, _key: String, _value: Variant) -> void:
		if section == settings.values_section:
			count[0] += 1
	settings.setting_changed.connect(on_change)
	check(settings.set_value("lives", 5), "a change")
	check(not settings.set_value("lives", 5.0), "the same value converted is no change")
	settings.reset_value("lives")
	check_eq(count[0], 2, "set and reset")
	check_eq(settings.get_int("lives"), 3, "reset to the default")


# --- the file ----------------------------------------------------------------

func test_everything_comes_back_from_the_file() -> void:
	var settings := _make()
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	settings.set_binding("wt_attack", PAD, WimiInputEvents.pad_button(JOY_BUTTON_RIGHT_SHOULDER))
	settings.set_value("look_sensitivity", 1.5)
	settings.set_deadzone("look", 0.3)
	settings.set_volume(TEST_BUS, 0.25)
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	settings.set_max_fps(144)
	settings.set_msaa(Viewport.MSAA_4X)
	check_eq(settings.save(), OK, "saved")
	check(not settings.is_dirty(), "and clean")
	# Back to the shipped layout, then read the file over it the way a new
	# launch would.
	settings.reset_bindings()
	var fresh := _make()
	check(InputMap.event_is_action(_pressed_key(KEY_J), "wt_jump"), "the rebound key")
	check_eq(fresh.binding_label("wt_attack", PAD), "RB / R1", "the rebound button")
	check_eq(fresh.binding_label("wt_move_forward", PAD), "Left stick up / D-pad up", "an untouched two-input binding intact")
	check_eq(fresh.get_float("look_sensitivity"), 1.5, "a value")
	check_near(fresh.get_deadzone("look"), 0.3, 0.0001, "a deadzone")
	check_near(InputMap.action_get_deadzone("wt_look_left"), 0.3, 0.0001, "applied")
	check_eq(fresh.get_volume(TEST_BUS), 0.25, "a volume")
	check_eq(fresh.window_mode, WimiSettings.WindowMode.BORDERLESS, "window mode")
	check_eq(fresh.max_fps, 144, "frame cap")
	check_eq(fresh.msaa, Viewport.MSAA_4X, "MSAA")
	check(not fresh.is_dirty(), "a fresh load has nothing to save")


func test_only_rebound_controls_are_written_so_new_defaults_reach_players() -> void:
	var settings := _make()
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	settings.save()
	var bindings: Variant = WimiStorage.read_config(_path).get_value("input", "bindings", {})
	check_eq((bindings as Dictionary).keys(), ["wt_jump"], "only the changed action")
	check_eq(((bindings as Dictionary)["wt_jump"] as Dictionary).keys(), ["keyboard"], "only the changed column")
	# A later build ships interact on R instead of E.
	WimiInputActions.add(&"wt_interact", [KEY_R, {"type": "joy_button", "button": JOY_BUTTON_Y}], 0.2, true)
	_make()
	check(InputMap.event_is_action(_pressed_key(KEY_R), "wt_interact"), "the new default arrives")
	check(InputMap.event_is_action(_pressed_key(KEY_J), "wt_jump"), "next to the player's own change")


func test_an_action_the_file_does_not_mention_keeps_its_default() -> void:
	var config := ConfigFile.new()
	config.set_value("input", "bindings", {"wt_jump": {"keyboard": [{"type": "key", "physical": KEY_J}]}})
	WimiStorage.write_config(_path, config)
	_make()
	check(InputMap.event_is_action(_pressed_key(KEY_J), "wt_jump"), "from the file")
	check(InputMap.event_is_action(_pad(JOY_BUTTON_A), "wt_jump"), "the pad column the file left out")
	check(InputMap.event_is_action(_pressed_key(KEY_E), "wt_interact"), "an action it left out")


func test_a_garbled_file_entry_does_not_unbind_anything_else() -> void:
	var config := ConfigFile.new()
	config.set_value("input", "bindings", {
		"wt_jump": "nonsense",
		"wt_interact": {"keyboard": "E"},
		"wt_attack": {"keyboard": [{"type": "key"}, 7]},
		"wt_move_back": {"keyboard": [], "pad": {"type": "joy_button", "button": JOY_BUTTON_B}},
	})
	config.set_value("audio", TEST_BUS, "loud")
	config.set_value("display", "max_fps", "lots")
	config.set_value("game", "lives", [1, 2])
	WimiStorage.write_config(_path, config)
	var settings := _make()
	check(InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_jump"), "jump")
	check(InputMap.event_is_action(_pressed_key(KEY_E), "wt_interact"), "interact")
	check(InputMap.event_is_action(WimiInputEvents.mouse_button(MOUSE_BUTTON_LEFT), "wt_attack"), "a list of junk keeps the default")
	check(settings.get_binding("wt_move_back", KB) == null, "an empty list is a column cleared on purpose")
	check_eq(settings.binding_label("wt_move_back", PAD), "B / Circle", "a lone dictionary is one input")
	check_eq(settings.get_volume(TEST_BUS), 1.0, "a garbled volume")
	check_eq(settings.max_fps, 0, "a garbled cap")
	check_eq(settings.get_int("lives"), 3, "a garbled value")


func test_save_on_change_and_the_signals() -> void:
	var settings := _make()
	settings.save_on_change = true
	var saves := [0]
	settings.saved.connect(func() -> void: saves[0] += 1)
	settings.set_value("lives", 9)
	check(WimiStorage.exists(_path), "written at once")
	check_eq(saves[0], 1, "saved fired")
	check(not settings.is_dirty(), "and nothing is left unsaved")
	var loads := [0]
	settings.loaded.connect(func() -> void: loads[0] += 1)
	check(settings.load_settings(), "the file loads")
	check_eq(loads[0], 1, "loaded fired")


func test_no_file_loads_nothing() -> void:
	var settings := _make()
	check(not settings.load_settings(), "nothing to load")
	check(not WimiStorage.exists(_path), "and nothing was written")


func test_reset_all() -> void:
	var settings := _make()
	settings.set_volume("Master", 0.2)
	settings.set_value("lives", 1)
	settings.set_max_fps(30)
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	settings.reset_all()
	check_eq(settings.get_volume("Master"), 1.0, "volume")
	check_near(AudioServer.get_bus_volume_db(0), _master_db, 0.01, "applied")
	check_eq(settings.get_int("lives"), 3, "value")
	check_eq(settings.max_fps, int(ProjectSettings.get_setting("application/run/max_fps", 0)), "the project's own frame cap")
	check(InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_jump"), "binding")


func test_profile_paths() -> void:
	check_eq(WimiSettings.profile_path("user://settings.cfg", PackedStringArray()), "user://settings.cfg", "no profile")
	check_eq(WimiSettings.profile_path("user://settings.cfg", PackedStringArray(["--x", "--profile=two"])), "user://settings_two.cfg", "a profile")
	check_eq(WimiSettings.profile_path("user://prefs", PackedStringArray(["--profile=b"])), "user://prefs_b", "no extension")
	check_eq(WimiSettings.profile_path("user://settings.cfg", PackedStringArray(["--profile="])), "user://settings.cfg", "an empty profile")
	check_eq(WimiSettings.profile_path("user://settings.cfg", PackedStringArray(["--profile=a/b"])), "user://settings_a_b.cfg", "never a path")


func test_coerce() -> void:
	check_eq(WimiSettings.coerce("3", 0), 3, "text to int")
	check_eq(WimiSettings.coerce(true, 0.0), 1.0, "bool to float")
	check_eq(WimiSettings.coerce(INF, 2.0), 2.0, "infinity refused")
	check_eq(WimiSettings.coerce("maybe", false), false, "unclear text is the default")
	check_eq(WimiSettings.coerce(0.4, 1, {"min": 1}), 1, "rounded then clamped")
	check_eq(WimiSettings.coerce("x", &"name"), &"x", "text to StringName")
	check_eq(WimiSettings.coerce([1], null), [1], "no default type: anything")


# --- FXAA, sections and tooltips (from sTRAINded P10.2) ----------------------

func test_fxaa_is_a_display_setting_that_round_trips() -> void:
	var settings := _make()
	var project_fxaa := int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa", 0)) == Viewport.SCREEN_SPACE_AA_FXAA
	check_eq(settings.fxaa, project_fxaa, "the project's own setting is the default")
	var seen: Array[String] = []
	settings.setting_changed.connect(func(section: String, key: String, _value: Variant) -> void: seen.append("%s/%s" % [section, key]))
	settings.set_fxaa(not project_fxaa)
	check_has(seen, "display/fxaa", "a change is signalled")
	check_eq(settings.screen_space_aa(), Viewport.SCREEN_SPACE_AA_DISABLED if project_fxaa else Viewport.SCREEN_SPACE_AA_FXAA, "what goes on the window")
	settings.save()
	check_eq(WimiStorage.read_config(_path).get_value("display", "fxaa"), not project_fxaa, "saved under [display]")
	var fresh := _make()
	check_eq(fresh.fxaa, not project_fxaa, "and read back")
	fresh.reset_all()
	check_eq(fresh.fxaa, project_fxaa, "reset to the project's")


func test_a_definition_can_have_its_own_section_and_a_tooltip() -> void:
	var settings := _make()
	settings.define("outlines", false, {"label": "Outlines", "tooltip": "A thin dark line round shapes.", "section": "graphics", "tab": "Display"})
	settings.define("clouds", true, {"label": "Clouds", "section": "graphics"})
	check_eq(settings.section_of("outlines"), "graphics", "its own section")
	check_eq(settings.section_of("lives"), "game", "the others keep values_section")
	check_eq(settings.value_keys("graphics"), PackedStringArray(["outlines", "clouds"]), "listed by section, in order")
	check(settings.value_keys().has("lives") and settings.value_keys().has("outlines"), "and all together")
	check_eq(settings.definition("outlines").get("tooltip"), "A thin dark line round shapes.", "the tooltip is kept")
	var seen: Array[String] = []
	settings.setting_changed.connect(func(section: String, key: String, _value: Variant) -> void: seen.append("%s/%s" % [section, key]))
	settings.set_value("outlines", true)
	settings.set_value("clouds", false)
	check_eq(seen, ["graphics/outlines", "graphics/clouds"] as Array[String], "signalled with their section")
	settings.save()
	var config := WimiStorage.read_config(_path)
	check_eq(config.get_value("graphics", "outlines"), true, "saved under [graphics]")
	check(not config.has_section_key("game", "outlines"), "not under [game]")
	var fresh := _make()
	fresh.define("outlines", false, {"section": "graphics"})
	fresh.define("clouds", true, {"section": "graphics"})
	fresh.load_settings()
	check_eq(fresh.get_bool("outlines"), true, "read back from its section")
	check_eq(fresh.get_bool("clouds", true), false, "both")


func test_default_bindings_are_what_the_action_shipped_with() -> void:
	var settings := _make()
	settings.set_binding("wt_jump", PAD, WimiInputEvents.pad_button(JOY_BUTTON_Y))
	var shipped := settings.default_bindings("wt_jump", PAD)
	check_eq(shipped.size(), 1, "one input")
	check_eq(WimiInputEvents.to_dict(shipped[0]), {"type": "joy_button", "button": JOY_BUTTON_A}, "the shipped A, not the rebound Y")
	shipped[0] = WimiInputEvents.pad_button(JOY_BUTTON_X)
	check_eq(WimiInputEvents.to_dict(settings.default_bindings("wt_jump", PAD)[0]), {"type": "joy_button", "button": JOY_BUTTON_A}, "copies")
	check(settings.default_bindings("wt_nothing", KB).is_empty(), "none for an unknown action")


# --- files from before (from sTRAINded P10.2) --------------------------------

## A game whose settings file used to be `[prefs] volume` and `[controls]
## jump = <a key's physical code>`.
class OldLayoutSettings:
	extends WimiSettings

	var conversions := 0

	func _convert_old_file(old: ConfigFile) -> ConfigFile:
		if not old.has_section("prefs") and not old.has_section("controls"):
			return null
		conversions += 1
		var out := ConfigFile.new()
		out.set_value(AUDIO, "Master", old.get_value("prefs", "volume", 1.0))
		if old.has_section_key("controls", "jump"):
			out.set_value(INPUT, "bindings", {"wt_jump": {"keyboard": [{"type": "key", "physical": int(old.get_value("controls", "jump"))}]}})
		return out


func _old_layout(old_suffix: String = ".old") -> OldLayoutSettings:
	var settings := OldLayoutSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.old_file_suffix = old_suffix
	settings.audio_buses = ["Master"]
	settings.bindable_groups = GROUPS
	return settings


func _write_old(volume: float, jump: Key) -> PackedByteArray:
	var old := ConfigFile.new()
	old.set_value("prefs", "volume", volume)
	old.set_value("controls", "jump", int(jump))
	var text := old.encode_to_text()
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return text.to_utf8_buffer()


func test_an_old_file_is_converted_once_and_kept() -> void:
	var old_bytes := _write_old(0.3, KEY_J)
	var settings := _old_layout()
	var copies: Array[String] = []
	settings.old_file_converted.connect(func(copy: String) -> void: copies.append(copy))
	add_node(settings)
	check_eq(settings.conversions, 1, "converted")
	check_near(settings.get_volume("Master"), 0.3, 0.0001, "a value came through")
	check(InputMap.event_is_action(_pressed_key(KEY_J), "wt_jump"), "and a binding")
	check_eq(copies, [_path + ".old"] as Array[String], "the copy is named")
	check_eq(FileAccess.get_file_as_bytes(_path + ".old"), old_bytes, "and holds the old file byte for byte")
	var now := WimiStorage.read_config(_path)
	check(not WimiSettings.is_old_file(now), "the file is in the new layout now")
	check(not now.has_section("prefs"), "without the old sections")
	check(not settings.is_dirty(), "and saved")
	var again := _old_layout()
	add_node(again)
	check_eq(again.conversions, 0, "a second start reads it as it is")
	check_near(again.get_volume("Master"), 0.3, 0.0001, "with the converted value")
	check(InputMap.event_is_action(_pressed_key(KEY_J), "wt_jump"), "and binding")
	WimiStorage.delete(_path + ".old")


func test_a_kept_copy_is_never_written_over() -> void:
	var first := _write_old(0.3, KEY_J)
	add_node(_old_layout())
	# The player runs an older build, which writes its own layout again.
	var second := _write_old(0.6, KEY_K)
	var settings := _old_layout()
	add_node(settings)
	check_eq(settings.conversions, 1, "converted again")
	check_eq(FileAccess.get_file_as_bytes(_path + ".old"), first, "the first copy is untouched")
	check_eq(FileAccess.get_file_as_bytes(_path + ".old.2"), second, "the second sits beside it")
	_write_old(0.6, KEY_K)
	add_node(_old_layout())
	check(not FileAccess.file_exists(_path + ".old.3"), "the same old file is not copied twice")
	for copy: String in [".old", ".old.2"]:
		WimiStorage.delete(_path + copy)


func test_a_file_without_meta_is_read_as_it_is_without_a_conversion() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "Master", 0.4)
	WimiStorage.write_config(_path, config)
	var before := FileAccess.get_file_as_bytes(_path)
	var settings := _make()
	check_near(settings.get_volume("Master"), 0.4, 0.0001, "read as before")
	check_eq(FileAccess.get_file_as_bytes(_path), before, "the file is not rewritten")
	check(not FileAccess.file_exists(_path + ".old"), "nor copied")
	var old := _old_layout("")
	add_node(old)
	check_eq(old.conversions, 0, "a converter that does not know the file leaves it alone")
	check_eq(FileAccess.get_file_as_bytes(_path), before, "still untouched")


# --- script runs (from sTRAINded P10.2) --------------------------------------

func test_a_script_run_is_told_apart() -> void:
	check(WimiSettings.is_script_run(PackedStringArray(["--headless", "--path", ".", "-s", "res://t.gd"])), "-s")
	check(WimiSettings.is_script_run(PackedStringArray(["--script", "res://t.gd"])), "--script")
	check(not WimiSettings.is_script_run(PackedStringArray(["--path", ".", "--server"])), "the game itself")
	check(WimiSettings.is_script_run(), "this runner is one")
	check_eq(WimiSettings.script_run_path("user://settings.cfg", 42), "user://settings_script_run_42.cfg", "one file per process")


func test_an_isolated_script_run_never_touches_the_players_file() -> void:
	var config := ConfigFile.new()
	config.set_value("meta", "version", WimiSettings.FILE_VERSION)
	config.set_value("input", "bindings", {"wt_jump": {"keyboard": [{"type": "key", "physical": KEY_J}]}})
	WimiStorage.write_config(_path, config)
	var players := FileAccess.get_file_as_bytes(_path)
	var settings := WimiSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.manage_window = false
	settings.isolate_script_runs = true
	settings.bindable_groups = GROUPS
	add_node(settings)
	var own := WimiSettings.script_run_path(_path)
	check_eq(settings.file_path, own, "a file of its own")
	check(InputMap.event_is_action(_pressed_key(KEY_SPACE), "wt_jump"), "the player's binding is not read")
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_K))
	check_eq(settings.save(), OK, "saving works")
	check(FileAccess.file_exists(own), "into its own file")
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_L))
	# Pointed back at the player's file, the way a careless test might leave
	# it: still nothing is saved there, and only its own file is deleted.
	settings.file_path = _path
	settings.get_parent().remove_child(settings)
	check(not WimiStorage.exists(own), "its own file is gone when it leaves the tree")
	check_eq(FileAccess.get_file_as_bytes(_path), players, "and the player's file is untouched")
	check(not FileAccess.file_exists(_path + ".bak"), "not even backed up")
	settings.free()


# --- window size presets and language (from MountainBall's M1.11) ------------

func _with_sizes_and_languages() -> WimiSettings:
	var settings := WimiSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.audio_buses = PackedStringArray()
	settings.window_sizes = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
	settings.language_codes = PackedStringArray(["en", "pt_BR", "ja"])
	settings.language_names = PackedStringArray(["English", "Português (Brasil)", "日本語"])
	add_node(settings)
	return settings


func test_a_window_size_preset_is_fitted_to_the_screen() -> void:
	var roomy := Rect2i(0, 0, 2560, 1400)
	check_eq(WimiSettings.fit_window_size(Vector2i(1920, 1080), roomy, Vector2i(32, 64)), Vector2i(1920, 1080), "never made larger")
	var laptop := Rect2i(0, 0, 1366, 728)
	# Height is the tight side: (728 - 64) / 1080 of the preset, cut to whole pixels.
	var fitted := WimiSettings.fit_window_size(Vector2i(1920, 1080), laptop, Vector2i(32, 64))
	check_eq(fitted, Vector2i(Vector2(1920, 1080) * (664.0 / 1080.0)), "shrunk to fit, keeping its shape")
	check(fitted.x <= 1366 - 32 and fitted.y <= 728 - 64, "inside the margin")
	check_eq(WimiSettings.fit_window_size(Vector2i(1280, 720), Rect2i(0, 0, 1280, 720), Vector2i(32, 64)), Vector2i(Vector2(1280, 720) * (656.0 / 720.0)), "a screen exactly as large still leaves the margin")
	var tiny := WimiSettings.fit_window_size(Vector2i(1280, 720), Rect2i(0, 0, 40, 40), Vector2i(32, 64))
	check(tiny.x > 0 and tiny.y > 0, "a nonsense screen never gives an empty window")


func test_window_size_is_held_to_the_presets_and_round_trips() -> void:
	var settings := _with_sizes_and_languages()
	check_eq(settings.window_size, 0, "the first preset by default")
	var seen: Array[String] = []
	settings.setting_changed.connect(func(section: String, key: String, value: Variant) -> void: seen.append("%s/%s=%s" % [section, key, value]))
	settings.set_window_size(2)
	check_eq(settings.window_size, 2, "picked")
	settings.set_window_size(9)
	check_eq(settings.window_size, 2, "past the last is the last")
	settings.set_window_size(-3)
	check_eq(settings.window_size, 0, "before the first is the first")
	check_eq(seen, ["display/window_size=2", "display/window_size=0"] as Array[String], "signalled once per change")
	check_eq(settings.window_size_label(1), "1600 × 900", "labelled")
	check_eq(settings.window_size_label(7), "", "no label past the end")
	settings.set_window_size(1)
	settings.save()
	check_eq(_with_sizes_and_languages().window_size, 1, "read back")
	var config := WimiStorage.read_config(_path)
	config.set_value("display", "window_size", 99)
	WimiStorage.write_config(_path, config)
	check_eq(_with_sizes_and_languages().window_size, 0, "a preset that is not there is the first")
	config.set_value("display", "window_size", "wide")
	WimiStorage.write_config(_path, config)
	check_eq(_with_sizes_and_languages().window_size, 0, "text is the first preset")


func test_the_default_window_size_is_the_games_choice() -> void:
	var made: Array[WimiSettings] = []
	for index: int in [1, 9]:
		var settings := WimiSettings.new()
		settings.file_path = _path
		settings.use_profile_arg = false
		settings.save_on_quit = false
		settings.manage_window = false
		settings.audio_buses = PackedStringArray()
		settings.window_sizes = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
		settings.default_window_size = index
		add_node(settings)
		made.append(settings)
	var picky := made[0]
	check_eq(picky.window_size, 1, "a player who never picked one has the game's own")
	check_eq(made[1].window_size, 2, "held to the presets")
	picky.set_window_size(0)
	picky.reset_all()
	check_eq(picky.window_size, 1, "a reset goes back to it")
	picky.set_window_size(0)
	picky.save()
	check(picky.load_settings(), "saved and read")
	check_eq(picky.window_size, 0, "the first preset picked on purpose is kept")
	var config := WimiStorage.read_config(_path)
	config.set_value("display", "window_size", 99)
	WimiStorage.write_config(_path, config)
	picky.load_settings()
	check_eq(picky.window_size, 1, "a preset that is not there is the default")


func test_without_presets_or_languages_nothing_about_them_is_saved() -> void:
	var settings := _make()
	settings.set_window_size(2)
	settings.set_language("en")
	check_eq(settings.window_size, 0, "no preset to pick")
	check_eq(settings.language, "", "no language to pick")
	settings.save()
	var config := WimiStorage.read_config(_path)
	check(not config.has_section_key("display", "window_size"), "no window size in the file")
	check(not config.has_section(WimiSettings.LANGUAGE), "no language section")


func test_the_language_is_one_of_the_offered_or_the_systems() -> void:
	var settings := _with_sizes_and_languages()
	check_eq(settings.language, "", "the system's by default")
	var seen: Array[String] = []
	settings.setting_changed.connect(func(section: String, key: String, value: Variant) -> void: seen.append("%s/%s=%s" % [section, key, value]))
	settings.set_language("pt_BR")
	check_eq(settings.language, "pt_BR", "chosen")
	check_eq(TranslationServer.get_locale(), "pt_BR", "and applied to the locale")
	settings.set_language("xx")
	check_eq(settings.language, "", "one not offered is the system's")
	settings.set_language("")
	check_eq(seen, ["language/code=pt_BR", "language/code="] as Array[String], "signalled on change only")
	check_eq(settings.language_name("ja"), "日本語", "named in its own language")
	check_eq(settings.language_name("fr"), "fr", "a code without a name shows itself")
	settings.set_language("ja")
	settings.save()
	var fresh := _with_sizes_and_languages()
	check_eq(fresh.language, "ja", "read back")
	check_eq(TranslationServer.get_locale(), "ja", "and applied by the load")
	var config := WimiStorage.read_config(_path)
	config.set_value("language", "code", "klingon")
	WimiStorage.write_config(_path, config)
	check_eq(_with_sizes_and_languages().language, "", "a language the game does not offer is the system's")
	config.set_value("language", "code", 7)
	WimiStorage.write_config(_path, config)
	check_eq(_with_sizes_and_languages().language, "", "a wrong type is the system's")
	fresh.reset_all()
	check_eq(fresh.language, "", "reset_all goes back to the system's")


func test_a_game_can_apply_the_language_its_own_way() -> void:
	var settings := _with_sizes_and_languages()
	var applied: Array[String] = []
	var own := _OwnLanguage.new()
	own.file_path = _path.get_basename() + "_own.cfg"
	own.use_profile_arg = false
	own.save_on_quit = false
	own.manage_window = false
	own.audio_buses = PackedStringArray()
	own.language_codes = PackedStringArray(["en", "ja"])
	own.applied = applied
	add_node(own)
	check_eq(applied, [""] as Array[String], "applied at start-up, the system's")
	own.set_language("ja")
	check_eq(applied, ["", "ja"] as Array[String], "and on a change, through the game's own hook")
	own.apply_all()
	check_eq(applied.back(), "ja", "and again with everything")
	check(settings != null, "the plain one is unaffected")


func test_a_settings_node_with_an_empty_binding_group_leaves_the_input_map_alone() -> void:
	# What a game does while it keeps its own rebinding: one group with no
	# actions, so nothing is captured, restored, bound or written.
	var snapshot := _input_map_as_data()
	var settings := WimiSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.audio_buses = PackedStringArray()
	settings.bindable_groups = [{"title": "", "actions": []}]
	add_node(settings)
	check(settings.bindable_actions().is_empty(), "no bindable action")
	settings.set_volume("Master", 0.5)
	settings.reset_all()
	settings.save()
	settings.load_settings()
	settings.reset_bindings()
	var config := WimiStorage.read_config(_path)
	check(Dictionary(config.get_value("input", "bindings", {"x": 1})).is_empty(), "no bindings written")
	check(not config.has_section_key("input", "deadzones"), "no deadzones written")
	check_eq(_input_map_as_data(), snapshot, "every action exactly as it was")
	AudioServer.set_bus_volume_db(0, _master_db)
	AudioServer.set_bus_mute(0, _master_mute)


class _OwnLanguage:
	extends WimiSettings
	var applied: Array[String] = []

	func _set_locale(code: String) -> void:
		applied.append(code)


## Every action's events (as plain data) and deadzone, to compare two moments.
func _input_map_as_data() -> Dictionary:
	var out := {}
	for action in InputMap.get_actions():
		var events: Array = []
		for event in InputMap.action_get_events(action):
			events.append(WimiInputEvents.to_dict(event))
		out[action] = {"deadzone": InputMap.action_get_deadzone(action), "events": events}
	return out


func test_a_file_from_a_newer_build_is_read_but_never_overwritten() -> void:
	var newer := ConfigFile.new()
	newer.set_value("meta", "version", WimiSettings.FILE_VERSION + 1)
	newer.set_value("audio", TEST_BUS, 0.4)
	newer.set_value("input", "bindings", {})
	newer.set_value("future", "key", "a newer build's own")
	check_eq(newer.save(_path), OK, "a file from a newer build")
	var bytes := FileAccess.get_file_as_bytes(_path)
	var settings := _make()
	check_eq(settings.get_volume(TEST_BUS), 0.4, "its known settings are read")
	settings.set_volume(TEST_BUS, 0.9)
	check_eq(settings.save(), ERR_FILE_UNRECOGNIZED, "a save is refused")
	check(settings.is_dirty(), "the change is still unsaved")
	check_eq(FileAccess.get_file_as_bytes(_path), bytes, "the file is untouched")
	check(WimiStorage.temps_of(_path).is_empty() and not FileAccess.file_exists(_path + ".bak"), "with no temp or backup beside it")
	check_eq(settings.get_volume(TEST_BUS), 0.9, "the change still applies this session")


func test_a_settings_file_that_was_cut_short_reads_the_backup() -> void:
	var settings := _make()
	settings.set_volume(TEST_BUS, 0.25)
	settings.save()
	settings.set_volume(TEST_BUS, 0.5)
	settings.save()
	var whole := FileAccess.get_file_as_string(_path)
	var good_backup := FileAccess.get_file_as_bytes(_path + ".bak")
	# Everything up to the last section, and a cut in the middle of a line: both parse.
	for keep in [whole.substr(0, whole.find("[input]")), whole.substr(0, whole.length() / 2), whole.substr(0, whole.length() - 4)]:
		var file := FileAccess.open(_path, FileAccess.WRITE)
		file.store_string(keep)
		file.close()
		var fresh := _make()
		check_eq(fresh.get_volume(TEST_BUS), 0.25, "a file cut short (%d of %d bytes) reads the backup" % [keep.length(), whole.length()])
		check_eq(fresh.save(), OK, "...a save over it works")
		check_eq(FileAccess.get_file_as_bytes(_path + ".bak"), good_backup, "...the cut file did not become the backup")
		var file_again := FileAccess.open(_path, FileAccess.WRITE)
		file_again.store_string(whole)
		file_again.close()
		FileAccess.open(_path + ".bak", FileAccess.WRITE).store_buffer(good_backup)


# --- Alt+Enter, reserved inputs and a broken file (from Delivery Desimulator's N15) ---

func _alt_enter(key: Key = KEY_ENTER, alt: bool = true) -> InputEventKey:
	var event := _pressed_key(key)
	event.keycode = key
	event.alt_pressed = alt
	return event


func test_alt_enter_goes_to_the_last_fullscreen_mode_and_back() -> void:
	var settings := WimiSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.manage_window = false
	settings.alt_enter_fullscreen = true
	settings.audio_buses = PackedStringArray()
	settings.bindable_groups = GROUPS
	add_node(settings)
	# A button with the focus would take the Enter for itself.
	var button := Button.new()
	var presses := [0]
	button.pressed.connect(func() -> void: presses[0] += 1)
	add_node(button)
	button.grab_focus()
	Input.parse_input_event(_alt_enter())
	Input.flush_buffered_events()
	check_eq(settings.window_mode, WimiSettings.WindowMode.BORDERLESS, "to fullscreen")
	check_eq(WimiStorage.read_config(_path).get_value("display", "window_mode"), int(WimiSettings.WindowMode.BORDERLESS), "saved at once")
	var up := _alt_enter()
	up.pressed = false
	Input.parse_input_event(up)
	Input.parse_input_event(_alt_enter(KEY_KP_ENTER))
	Input.flush_buffered_events()
	check_eq(settings.window_mode, WimiSettings.WindowMode.WINDOWED, "the other Enter goes back")
	check_eq(presses[0], 0, "the focused button was not pressed")
	settings.set_window_mode(WimiSettings.WindowMode.FULLSCREEN)
	settings._input(_alt_enter())
	settings._input(_alt_enter())
	check_eq(settings.window_mode, WimiSettings.WindowMode.FULLSCREEN, "back to the fullscreen mode used last")
	settings._input(_alt_enter(KEY_ENTER, false))
	var held := _alt_enter()
	held.echo = true
	settings._input(held)
	check_eq(settings.window_mode, WimiSettings.WindowMode.FULLSCREEN, "Enter alone, or held down, does nothing")
	settings.alt_enter_fullscreen = false
	settings._input(_alt_enter())
	check_eq(settings.window_mode, WimiSettings.WindowMode.FULLSCREEN, "nor does it when the game doesn't want it")


func test_a_reserved_input_cannot_be_bound() -> void:
	var settings := _make(WimiSettings.ConflictPolicy.SWAP)
	settings.reserved_actions = ["wt_drive", "no_such_action"]
	InputMap.action_erase_events("wt_drive")
	InputMap.action_add_event("wt_drive", WimiInputEvents.key(KEY_UP))
	InputMap.action_add_event("wt_drive", WimiInputEvents.pad_axis(JOY_AXIS_RIGHT_Y, -1.0))
	check_eq(settings.reserved_by(_pressed_key(KEY_UP)), "wt_drive", "whose it is")
	check_eq(settings.reserved_by(_pressed_key(KEY_DOWN)), "", "nobody's")
	settings.set_binding("wt_jump", KB, _pressed_key(KEY_UP))
	settings.set_binding("wt_jump", PAD, WimiInputEvents.pad_axis(JOY_AXIS_RIGHT_Y, -1.0))
	check_eq(settings.binding_label("wt_jump", KB), "Space", "refused on the keyboard")
	check(InputMap.event_is_action(_pad(JOY_BUTTON_A), "wt_jump"), "and on the pad")
	check(InputMap.event_is_action(_pressed_key(KEY_UP), "wt_drive"), "the reserved action keeps it")
	var printed := InputEventKey.new() # the way Godot's own ui_cancel has Esc
	printed.keycode = KEY_ESCAPE
	InputMap.action_add_event("wt_drive", printed)
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_ESCAPE))
	check_eq(settings.binding_label("wt_jump", KB), "Space", "a key reserved by its name, not its place")
	settings.set_binding("wt_jump", PAD, WimiInputEvents.pad_axis(JOY_AXIS_RIGHT_Y, 1.0))
	check_eq(settings.binding_label("wt_jump", PAD), "Right stick down", "the stick's other way is free")


func test_one_column_of_an_action_can_be_the_games_own() -> void:
	var settings := _make(WimiSettings.ConflictPolicy.SWAP)
	settings.reserved_slots = {"wt_look_left": PAD}
	var stick := WimiInputEvents.pad_axis(JOY_AXIS_RIGHT_X, -1.0)
	settings.set_binding("wt_look_left", PAD, WimiInputEvents.pad_button(JOY_BUTTON_B))
	settings.clear_binding("wt_look_left", PAD)
	settings.set_binding("wt_look_left", PAD, null)
	check_eq(settings.binding_label("wt_look_left", PAD), "Right stick left", "neither changed nor cleared")
	check_eq(settings.reserved_by(stick), "wt_look_left", "it says whose the stick is")
	settings.set_binding("wt_jump", PAD, stick)
	check(InputMap.event_is_action(_pad(JOY_BUTTON_A), "wt_jump"), "no other action takes it")
	check_eq(settings.reserved_by(_pressed_key(KEY_LEFT)), "", "its key is free")
	check_eq(settings.set_binding("wt_jump", KB, _pressed_key(KEY_LEFT)), PackedStringArray(["wt_look_left"]), "and clashes as any")
	check_eq(settings.binding_label("wt_look_left", KB), "Space", "a swap")

	var config := settings.to_config()
	var bindings: Dictionary = config.get_value("input", "bindings")
	check(not (bindings["wt_look_left"] as Dictionary).has("pad"), "the file has only the key")
	(bindings["wt_look_left"] as Dictionary)["pad"] = [WimiInputEvents.to_dict(WimiInputEvents.pad_button(JOY_BUTTON_B))]
	config.set_value("input", "bindings", bindings)
	settings.from_config(config)
	check_eq(settings.binding_label("wt_look_left", KB), "Space", "the key is read back")
	check_eq(settings.binding_label("wt_look_left", PAD), "Right stick left", "a pad's button written in by hand isn't")
	settings.reset_bindings()
	check_eq(settings.binding_label("wt_look_left", KB), "Left", "the reset brings the key back")


func test_a_file_that_cannot_be_read_is_kept_beside_the_new_one() -> void:
	var broken := "[audio]\n\nMaster=0.4\n[input\nbindings={{{".to_utf8_buffer()
	FileAccess.open(_path, FileAccess.WRITE).store_buffer(broken)
	var settings := _make()
	check_eq(settings.get_volume("Master"), 1.0, "the shipped settings")
	check_eq(FileAccess.get_file_as_bytes(_path + ".broken"), broken, "the file as it was, byte for byte")
	check_eq(settings.save(), OK, "a save writes over the broken one")
	check_eq(FileAccess.get_file_as_bytes(_path + ".broken"), broken, "and not over its copy")
	WimiStorage.delete(_path + ".broken")
	WimiStorage.delete(_path)
	add_node(_old_layout())
	check(not FileAccess.file_exists(_path + ".broken"), "no file, no copy")


## A later build, started afresh, that ships interact on J, where the player has jump.
func _ship_interact_on_j() -> void:
	WimiInputActions.register(ACTIONS, true)
	WimiInputActions.add(&"wt_interact", [KEY_J, {"type": "joy_button", "button": JOY_BUTTON_Y}], 0.2, true)


func test_the_players_key_wins_over_a_default_of_a_later_build() -> void:
	var settings := _make(WimiSettings.ConflictPolicy.SWAP)
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	settings.save()
	for time: String in ["loaded", "saved and loaded again"]:
		_ship_interact_on_j()
		settings = _make(WimiSettings.ConflictPolicy.SWAP)
		check_eq(settings.binding_label("wt_jump", KB), "J", "%s: the player's jump stays" % time)
		check_eq(settings.binding_label("wt_interact", KB), "Space", "...interact takes the key jump left, as a swap would")
		check_eq(settings.conflicts_for("wt_jump", KB, WimiInputEvents.key(KEY_J)), PackedStringArray(), "...one owner")
		settings.save()


func test_a_default_that_gives_way_follows_the_conflict_policy() -> void:
	for policy: WimiSettings.ConflictPolicy in [WimiSettings.ConflictPolicy.UNBIND, WimiSettings.ConflictPolicy.SWAP_LAST,
			WimiSettings.ConflictPolicy.ALLOW]:
		WimiInputActions.register(ACTIONS, true)
		WimiStorage.delete(_path)
		var settings := _make(policy)
		settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
		settings.save()
		_ship_interact_on_j()
		settings = _make(policy)
		check_eq(settings.binding_label("wt_jump", KB), "J", "the player's own, always (%d)" % policy)
		var expected := {WimiSettings.ConflictPolicy.UNBIND: WimiInputEvents.NONE_LABEL,
			WimiSettings.ConflictPolicy.SWAP_LAST: "Space", WimiSettings.ConflictPolicy.ALLOW: "J"}
		check_eq(settings.binding_label("wt_interact", KB), expected[policy], "the new default (%d)" % policy)
	# With a key somebody else has now, there is nothing to hand over.
	WimiInputActions.register(ACTIONS, true)
	WimiStorage.delete(_path)
	var taken := _make(WimiSettings.ConflictPolicy.SWAP)
	taken.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	taken.set_binding("wt_attack", KB, WimiInputEvents.key(KEY_SPACE))
	taken.save()
	_ship_interact_on_j()
	taken = _make(WimiSettings.ConflictPolicy.SWAP)
	check_eq(taken.binding_label("wt_attack", KB), "Space", "the player's attack stays")
	check_eq(taken.binding_label("wt_interact", KB), WimiInputEvents.NONE_LABEL, "interact is left without a key, never a shared one")


func test_actions_that_ship_or_were_left_on_one_key_still_share_it() -> void:
	WimiInputActions.add(&"wt_look_left", [KEY_LEFT, KEY_W], 0.2, true)
	var settings := _make(WimiSettings.ConflictPolicy.UNBIND)
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_LEFT))
	check_eq(settings.binding_label("wt_look_left", KB), "W", "look left keeps W, which moving and driving ship on too")
	settings.save()
	WimiInputActions.register(ACTIONS, true)
	WimiInputActions.add(&"wt_look_left", [KEY_LEFT, KEY_W], 0.2, true)
	settings = _make(WimiSettings.ConflictPolicy.UNBIND)
	for action: String in ["wt_look_left", "wt_move_forward", "wt_drive"]:
		check_eq(settings.binding_label(action, KB), "W", "%s: shipped so, loaded so" % action)
	# The player puts one action back by itself, onto a key they gave away.
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_E))
	settings.reset_action("wt_interact")
	settings.save()
	WimiInputActions.register(ACTIONS, true)
	settings = _make(WimiSettings.ConflictPolicy.UNBIND)
	check_eq([settings.binding_label("wt_jump", KB), settings.binding_label("wt_interact", KB)], ["E", "E"], "both as they were left")


func test_bindings_of_actions_this_build_lacks_are_kept() -> void:
	var glide := {"keyboard": [{"type": "key", "physical": KEY_G}], "pad": []}
	var config := ConfigFile.new()
	var bindings := {"wt_glide": glide, "wt_jump": {"keyboard": [{"type": "key", "physical": KEY_J}]},
		"wt_junk": "nonsense", "wt_half": {"keyboard": ["?", {"type": "key", "physical": KEY_H}], "wheel": [1]},
		"x".repeat(200): glide}
	config.set_value("meta", "version", 1)
	config.set_value("input", "bindings", bindings)
	WimiStorage.write_config(_path, config)
	var settings := _make()
	settings.set_binding("wt_interact", KB, WimiInputEvents.key(KEY_R))
	settings.save()
	var written: Dictionary = WimiStorage.read_config(_path).get_value("input", "bindings", {})
	check_eq(written.get("wt_glide"), glide, "written back as it was")
	check_eq(written.get("wt_half"), {"keyboard": [{"type": "key", "physical": KEY_H}]}, "...the well-formed part of one")
	check_eq(written.size(), 4, "...and no junk: %s" % [written.keys()])
	# The build that has it again.
	var before := WimiInputActions.snapshot(["wt_glide"])
	WimiInputActions.add(&"wt_glide", [KEY_T], 0.2, true)
	var groups: Array[Dictionary] = GROUPS.duplicate()
	groups.append({"title": "Air", "actions": ["wt_glide"]})
	settings = WimiSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.bindable_groups = groups
	add_node(settings)
	check_eq(settings.binding_label("wt_glide", KB), "G", "the player's key is there")
	settings.set_binding("wt_glide", KB, WimiInputEvents.key(KEY_B))
	settings.save()
	written = WimiStorage.read_config(_path).get_value("input", "bindings", {})
	check_eq((written.get("wt_glide") as Dictionary).get("keyboard"), [{"type": "key", "physical": KEY_B}], "and changes as any other")
	WimiInputActions.restore(before)
	# A file with far too many, and a reset.
	var many := {}
	for i in 500:
		many["wt_gone_%d" % i] = glide
	config.set_value("input", "bindings", many)
	WimiStorage.write_config(_path, config)
	settings = _make()
	settings.save()
	check_eq((WimiStorage.read_config(_path).get_value("input", "bindings", {}) as Dictionary).size(), WimiSettings.MAX_UNKNOWN_ACTIONS, "a limit")
	settings.reset_bindings()
	settings.save()
	check_eq(WimiStorage.read_config(_path).get_value("input", "bindings", {}), {}, "a reset forgets them")


func test_an_update_never_takes_an_input_the_game_keeps() -> void:
	var settings := _make(WimiSettings.ConflictPolicy.SWAP)
	settings.set_binding("wt_jump", KB, WimiInputEvents.key(KEY_J))
	var saved := settings.to_config()
	_ship_interact_on_j()
	settings = _make(WimiSettings.ConflictPolicy.SWAP)
	settings.reserved_slots = {"wt_interact": KB}
	settings.from_config(saved)
	check_eq(settings.binding_label("wt_interact", KB), "J", "the game's own column stays as it ships")
	check_eq(settings.binding_label("wt_jump", KB), "J", "...and the player's key too: both have it")
	var written: Dictionary = settings.to_config().get_value("input", "bindings", {})
	check(not written.has("wt_interact"), "nothing of the game's own is written")
