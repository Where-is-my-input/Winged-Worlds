extends WimiTestCase
## WimiSettingsMenu driven the way a player would: buttons pressed, keys,
## clicks and pad buttons sent. Each test gives the menu its own WimiSettings
## pointed at a file under temp_dir(), and puts the InputMap back afterwards.
## (Ported from sTRAINded's tests/unit/test_settings_menu.gd.)

const MenuScene := preload("res://addons/wimi_settings/wimi_settings_menu.tscn")
const KB := WimiInputEvents.Slot.KEYBOARD
const PAD := WimiInputEvents.Slot.PAD
const ACTIONS := {
	"wm_move_forward": [KEY_W, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "dir": -1}],
	"wm_jump": [KEY_SPACE, {"type": "joy_button", "button": JOY_BUTTON_A}],
	"wm_interact": [KEY_E, {"type": "joy_button", "button": JOY_BUTTON_Y}],
	"wm_drop": [KEY_G],
}

var _before: Dictionary
var _path := ""
var _master_db := 0.0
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
	_before =WimiInputActions.snapshot(ACTIONS.keys())
	WimiInputActions.register(ACTIONS, true)
	_path = temp_dir().path_join("menu_settings.cfg")
	WimiStorage.delete(_path)
	_master_db = AudioServer.get_bus_volume_db(0)


func after_each() -> void:
	TranslationServer.set_locale(_locale)
	WimiInputActions.restore(_before)
	AudioServer.set_bus_volume_db(0, _master_db)
	AudioServer.set_bus_mute(0, false)


func _settings(policy: WimiSettings.ConflictPolicy = WimiSettings.ConflictPolicy.ALLOW) -> WimiSettings:
	var settings := WimiSettings.new()
	settings.name = "MenuTestSettings"
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.audio_buses = ["Master", "NoSuchBus"]
	settings.conflict_policy = policy
	settings.bindable_groups = [
		{"title": "Movement", "actions": [["wm_move_forward", "Move forward"], ["wm_jump", "Jump"]]},
		{"title": "Hands", "actions": [["wm_interact", "Interact"], ["wm_drop", "Drop"]]},
	]
	settings.deadzone_groups = {"move": ["wm_move_forward"]}
	settings.definitions = {
		"look_sensitivity": {"default": 1.0, "min": 0.25, "max": 3.0, "label": "Look sensitivity"},
		"subtitles": {"default": true, "label": "Subtitles"},
		"difficulty": {"default": 1, "choices": [0, 1, 2], "choice_labels": ["Easy", "Normal", "Hard"], "label": "Difficulty"},
		"hidden": 5,
	}
	add_node(settings)
	return settings


func _menu(settings: WimiSettings) -> WimiSettingsMenu:
	var menu: WimiSettingsMenu = MenuScene.instantiate()
	menu.settings = settings
	add_node(menu)
	menu.open()
	return menu


func _key(physical: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = physical
	event.keycode = physical
	event.pressed = true
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := WimiInputEvents.pad_button(button)
	event.pressed = true
	return event


func _hint(menu: WimiSettingsMenu) -> String:
	return (menu.find_child("Hint", true, false) as Label).text


# --- layout ------------------------------------------------------------------

func test_every_rebindable_action_has_a_row_showing_its_inputs() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	for action in settings.bindable_actions():
		for slot: int in [KB, PAD]:
			var button := menu.binding_button(action, slot)
			if check(button != null, "%s has a button in column %d" % [action, slot]):
				check_eq(button.text, settings.binding_label(action, slot), "%s shows its inputs" % action)
	check_eq(menu.binding_button("wm_drop", PAD).text, "-", "an empty column")


func test_the_tabs_and_their_widgets() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	var tabs: TabContainer = menu.find_child("Tabs", true, false)
	var titles: Array[String] = []
	for i in tabs.get_tab_count():
		titles.append(tabs.get_tab_title(i))
	check_eq(titles, ["General", "Audio", "Display", "Controls"] as Array[String], "four tabs")
	check(menu.find_child("Value_subtitles", true, false) is CheckButton, "a bool is a switch")
	check(menu.find_child("Value_difficulty", true, false) is OptionButton, "choices are a drop-down")
	check(menu.find_child("Value_look_sensitivity", true, false) is HSlider, "a range is a slider")
	check(menu.find_child("Value_hidden", true, false) == null, "a value without a label is not shown")
	check(menu.find_child("Volume_Master", true, false) is HSlider, "a volume slider")
	check(menu.find_child("Volume_NoSuchBus", true, false) == null, "none for a missing bus")
	check(menu.find_child("Deadzone_move", true, false) is HSlider, "a deadzone slider")


func test_widgets_are_live() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	(menu.find_child("Value_look_sensitivity", true, false) as HSlider).value = 1.5
	check_near(settings.get_float("look_sensitivity"), 1.5, 0.0001, "a value slider")
	(menu.find_child("Value_difficulty", true, false) as OptionButton).item_selected.emit(2)
	check_eq(settings.get_int("difficulty"), 2, "a choice")
	(menu.find_child("Value_subtitles", true, false) as CheckButton).button_pressed = false
	check_eq(settings.get_bool("subtitles"), false, "a switch")
	(menu.find_child("Volume_Master", true, false) as HSlider).value = 40.0
	check_near(settings.get_volume("Master"), 0.4, 0.0001, "a volume")
	(menu.find_child("WindowMode", true, false) as OptionButton).item_selected.emit(1)
	check_eq(settings.window_mode, WimiSettings.WindowMode.BORDERLESS, "window mode")
	var fps: OptionButton = menu.find_child("MaxFps", true, false)
	fps.item_selected.emit(fps.get_item_index(60))
	check_eq(settings.max_fps, 60, "frame cap")
	(menu.find_child("Deadzone_move", true, false) as HSlider).value = 35.0
	check_near(InputMap.action_get_deadzone("wm_move_forward"), 0.35, 0.001, "a deadzone")


func test_a_value_can_sit_on_the_display_or_audio_tab() -> void:
	var settings := _settings()
	settings.define("quality", 2, {"choices": [0, 1, 2], "choice_labels": ["Low", "Medium", "High"],
		"label": "Graphics quality", "tab": "Display"})
	settings.define("show_fps", false, {"label": "Show FPS", "tab": "Display"})
	settings.define("voice_chat", true, {"label": "Voice chat", "tab": "Audio"})
	settings.define("odd", 3, {"min": 0, "max": 5, "label": "Odd", "tab": "Nowhere"})
	var menu := _menu(settings)
	var tabs: TabContainer = menu.find_child("Tabs", true, false)
	var page_of := func(widget: String) -> String:
		var node := menu.find_child(widget, true, false)
		for i in tabs.get_tab_count():
			var page := tabs.get_tab_control(i)
			if node != null and page.is_ancestor_of(node):
				return tabs.get_tab_title(i)
		return ""
	check_eq(page_of.call("Value_quality"), "Display", "a graphics choice sits with the display settings")
	check_eq(page_of.call("Value_show_fps"), "Display", "so does a switch")
	check_eq(page_of.call("Value_voice_chat"), "Audio", "a value can join the volumes")
	check_eq(page_of.call("Value_odd"), "General", "an unknown tab is General")
	check_eq(page_of.call("Value_subtitles"), "General", "and so is no tab")
	var msaa := menu.find_child("Msaa", true, false)
	var quality := menu.find_child("Value_quality", true, false)
	check(quality.get_parent() == msaa.get_parent() and quality.get_index() > msaa.get_index(), "in the display grid, after its own rows")
	(menu.find_child("Value_quality", true, false) as OptionButton).item_selected.emit(0)
	check_eq(settings.get_int("quality"), 0, "and it is as live there")
	settings.set_value("show_fps", true)
	check((menu.find_child("Value_show_fps", true, false) as CheckButton).button_pressed, "and follows the settings")


func test_widgets_follow_the_settings() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	settings.set_volume("Master", 0.25)
	settings.set_value("difficulty", 0)
	settings.set_max_fps(77)
	check_eq((menu.find_child("Volume_Master", true, false) as HSlider).value, 25.0, "the slider moved")
	check_eq((menu.find_child("Value_difficulty", true, false) as OptionButton).selected, 0, "the choice moved")
	var fps: OptionButton = menu.find_child("MaxFps", true, false)
	check_eq(fps.get_item_id(fps.selected), 77, "a cap not on offer is added")


func test_finds_the_settings_by_path() -> void:
	var settings := _settings()
	var menu: WimiSettingsMenu = MenuScene.instantiate()
	menu.settings_path = settings.get_path()
	add_node(menu)
	check(menu.settings == settings, "found")
	var lonely: WimiSettingsMenu = MenuScene.instantiate()
	lonely.settings_path = ^"/root/NoSettingsHere"
	add_node(lonely)
	lonely.open()
	check(lonely.find_child("Missing", true, false) != null, "without settings it says so")
	lonely.close()


func test_values_on_the_controls_tab_and_a_column_the_game_keeps() -> void:
	var settings := _settings(WimiSettings.ConflictPolicy.SWAP)
	settings.reserved_slots = {"wm_interact": PAD}
	var speed := {"default": 1.0, "min": 0.25, "max": 3.0, "step": 0.05, "percent": true, "tab": "Controls"}
	settings.define("turn_speed", 1.0, speed.merged({"label": "Turn speed", "group": "Hands"}))
	settings.define("invert", false, {"label": "Invert", "tab": "Controls", "group": "Hands"})
	settings.define("hold_time", 1.0, speed.merged({"label": "Hold time", "group": "No such group"}))
	var menu := _menu(settings)
	var page := menu.binding_button("wm_jump", KB).get_parent().get_parent()
	var order: Array[int] = []
	for node: Control in [menu.binding_button("wm_jump", KB), menu.find_child("Value_turn_speed", true, false), menu.binding_button("wm_interact", KB), menu.binding_button("wm_drop", KB), menu.find_child("Value_hold_time", true, false), menu.find_child("Deadzone_move", true, false)]:
		check_eq(node.get_parent().get_parent(), page, "%s is on the Controls tab" % node.name)
		order.append(node.get_parent().get_index())
	var sorted := order.duplicate()
	sorted.sort()
	check_eq(order, sorted, "a group's values over its bindings, the others after them all")

	var slider := menu.find_child("Value_turn_speed", true, false) as HSlider
	var shown := slider.get_parent().get_child(slider.get_index() + 1) as Label
	check_eq(shown.text, "100%", "a percentage")
	(menu.find_child("Tabs", true, false) as TabContainer).current_tab = 3
	var scroll := page.get_parent() as ScrollContainer
	await frames(2)
	for row: String in ["Value_turn_speed", "Value_hold_time", "Deadzone_move"]:
		var control := menu.find_child(row, true, false) as Control
		var label := control.get_parent().get_child(control.get_index() - 1) as Label
		scroll.scroll_vertical = 0
		await frames(1)
		scroll.scroll_vertical = int(label.global_position.y - scroll.global_position.y - scroll.size.y + label.size.y / 2.0)
		await frames(1)
		control.grab_focus()
		await frames(2)
		check(scroll.get_global_rect().grow(1.0).encloses(label.get_global_rect()), "%s has its whole row in sight" % row)
	slider.value = 1.35
	check_near(settings.get_float("turn_speed"), 1.35, 0.0001, "the slider sets it")
	check_eq(shown.text, "135%", "and says so")
	(menu.find_child("Value_invert", true, false) as CheckButton).button_pressed = true
	check(settings.get_bool("invert"), "so does a switch")

	var kept := menu.binding_button("wm_interact", PAD)
	check(kept.disabled and kept.focus_mode == Control.FOCUS_NONE, "the kept column can't be picked")
	check_eq(kept.text, settings.binding_label("wm_interact", PAD), "but it shows what it is")
	kept.gui_input.emit(_pad(JOY_BUTTON_X))
	check(InputMap.event_is_action(_pad(JOY_BUTTON_Y), "wm_interact"), "nor cleared")
	menu.binding_button("wm_jump", PAD).pressed.emit()
	menu._input(_pad(JOY_BUTTON_Y))
	check(menu.is_capturing(), "another action can't have its button")
	menu._input(_pad(JOY_BUTTON_B))
	check(not menu.is_capturing(), "and waits for one that is free")

	(menu.find_child("ResetControls", true, false) as Button).pressed.emit()
	check_eq(settings.get_float("turn_speed"), 1.0, "the tab's reset takes its values back")
	check_eq(settings.get_bool("invert"), false, "all of them")
	check_eq(slider.value, 1.0, "and shows it")
	settings.bindable_groups = [{"title": "", "actions": []}]
	var bare: WimiSettingsMenu = MenuScene.instantiate()
	bare.settings = settings
	add_node(bare)
	check(bare.find_child("Value_turn_speed", true, false) != null, "with nothing to rebind the tab is there for its values")


# --- rebinding ---------------------------------------------------------------

func test_pressing_a_binding_then_a_key_rebinds_it() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	var button := menu.binding_button("wm_jump", KB)
	button.pressed.emit()
	check(menu.is_capturing(), "waiting for a key")
	check_eq(button.text, "...", "the button says so")
	menu._input(_key(KEY_J))
	check(not menu.is_capturing(), "done")
	check(InputMap.event_is_action(_key(KEY_J), "wm_jump"), "J jumps now")
	check_eq(button.text, "J", "and the button shows the new key")
	check_has(_hint(menu), "Jump: J", "the hint confirms")


func test_a_clash_is_pointed_out() -> void:
	var menu := _menu(_settings())
	menu.binding_button("wm_jump", KB).pressed.emit()
	menu._input(_key(KEY_W))
	check_has(_hint(menu), "Move forward", "the other action is named")


func test_a_swap_is_explained() -> void:
	var settings := _settings(WimiSettings.ConflictPolicy.SWAP)
	var menu := _menu(settings)
	menu.binding_button("wm_jump", KB).pressed.emit()
	menu._input(_key(KEY_E))
	check_has(_hint(menu), "swapped with Interact", "the swap is named")
	check_eq(menu.binding_button("wm_interact", KB).text, "Space", "and shown")


func test_escape_while_waiting_leaves_the_binding_alone() -> void:
	var menu := _menu(_settings())
	menu.binding_button("wm_jump", KB).pressed.emit()
	menu._input(_key(KEY_ESCAPE))
	check(not menu.is_capturing(), "cancelled")
	check(InputMap.event_is_action(_key(KEY_SPACE), "wm_jump"), "Space still jumps")
	check(menu.is_open(), "and the screen stays open")


func test_the_other_device_cancels() -> void:
	var menu := _menu(_settings())
	menu.binding_button("wm_jump", KB).pressed.emit()
	menu._input(_pad(JOY_BUTTON_A))
	check(not menu.is_capturing(), "a pad button cancels a keyboard capture")
	check(InputMap.event_is_action(_key(KEY_SPACE), "wm_jump"), "Space still jumps")
	menu.binding_button("wm_jump", PAD).pressed.emit()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	menu._input(click)
	check(not menu.is_capturing(), "a click cancels a pad capture")
	check(InputMap.event_is_action(_pad(JOY_BUTTON_A), "wm_jump"), "A still jumps")


func test_a_pad_binds_buttons_and_sticks() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	menu.binding_button("wm_jump", PAD).pressed.emit()
	menu._input(_key(KEY_K))
	check(menu.is_capturing(), "a key does not bind the pad column")
	menu._input(_pad(JOY_BUTTON_B))
	check(InputMap.event_is_action(_pad(JOY_BUTTON_B), "wm_jump"), "B jumps")
	menu.binding_button("wm_interact", PAD).pressed.emit()
	var drift := InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_RIGHT_Y
	drift.axis_value = 0.3
	menu._input(drift)
	check(menu.is_capturing(), "a resting stick does not bind itself")
	var push := InputEventJoypadMotion.new()
	push.axis = JOY_AXIS_RIGHT_Y
	push.axis_value = 0.8
	menu._input(push)
	check_eq(settings.binding_label("wm_interact", PAD), "Right stick down", "a full push does")
	check_eq(settings.get_binding("wm_interact", PAD).device, -1, "for any pad")


func test_right_click_delete_and_the_pad_clear_a_binding() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	menu.binding_button("wm_drop", KB).gui_input.emit(click)
	check(settings.get_binding("wm_drop", KB) == null, "right-click")
	var delete := InputEventKey.new()
	delete.keycode = KEY_DELETE
	delete.pressed = true
	menu.binding_button("wm_interact", KB).gui_input.emit(delete)
	check(settings.get_binding("wm_interact", KB) == null, "Delete")
	menu.binding_button("wm_interact", PAD).gui_input.emit(_pad(JOY_BUTTON_X))
	check(settings.get_binding("wm_interact", PAD) == null, "the pad's clear button")
	check_eq(menu.binding_button("wm_interact", PAD).text, "-", "and the button shows it")
	(menu.find_child("ResetControls", true, false) as Button).pressed.emit()
	check(InputMap.event_is_action(_key(KEY_E), "wm_interact"), "reset brings them back")


# --- opening and closing -----------------------------------------------------

func test_closing_saves_and_tells_whoever_opened_it() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	(menu.find_child("Value_look_sensitivity", true, false) as HSlider).value = 2.0
	var closed_count := [0]
	menu.closed.connect(func() -> void: closed_count[0] += 1)
	menu.close()
	check(not menu.is_open(), "closed")
	check_eq(closed_count[0], 1, "whoever opened it is told")
	check(WimiStorage.exists(_path), "and the file is written")
	check_eq(WimiStorage.read_config(_path).get_value("game", "look_sensitivity"), 2.0, "with the change")


func test_ui_cancel_closes_and_shoulders_switch_tabs() -> void:
	var menu := _menu(_settings())
	var tabs: TabContainer = menu.find_child("Tabs", true, false)
	check_eq(tabs.current_tab, 0, "starts on the first tab")
	menu._unhandled_input(_pad(JOY_BUTTON_RIGHT_SHOULDER))
	check_eq(tabs.current_tab, 1, "RB: next tab")
	menu._unhandled_input(_pad(JOY_BUTTON_LEFT_SHOULDER))
	check_eq(tabs.current_tab, 0, "LB: previous tab")
	menu.binding_button("wm_jump", KB).pressed.emit()
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	menu._unhandled_input(cancel)
	check(menu.is_open(), "not while capturing")
	menu._input(_key(KEY_ESCAPE))
	menu._unhandled_input(cancel)
	check(not menu.is_open(), "ui_cancel closes")


# --- FXAA and tooltips (from sTRAINded P10.2) --------------------------------

func test_fxaa_has_a_switch_on_the_display_tab() -> void:
	var settings := _settings()
	var menu := _menu(settings)
	var fxaa := menu.find_child("Fxaa", true, false) as CheckButton
	if not check(fxaa != null, "an FXAA switch"):
		return
	check_eq(fxaa.button_pressed, settings.fxaa, "showing the setting")
	fxaa.button_pressed = not settings.fxaa
	check_eq(settings.fxaa, fxaa.button_pressed, "live")
	settings.set_fxaa(not settings.fxaa)
	check_eq(fxaa.button_pressed, settings.fxaa, "and following the settings")
	var plain: WimiSettingsMenu = MenuScene.instantiate()
	plain.show_fxaa = false
	plain.settings = settings
	add_node(plain)
	check(plain.find_child("Fxaa", true, false) == null, "show_fxaa off: no switch")


func test_a_values_tooltip_is_over_its_row() -> void:
	var settings := _settings()
	settings.define("outlines", false, {"label": "Outlines", "tooltip": "A thin dark line round shapes.", "section": "graphics", "tab": "Display"})
	var menu := _menu(settings)
	var check_button := menu.find_child("Value_outlines", true, false) as CheckButton
	if not check(check_button != null, "a switch for the value"):
		return
	check_eq(check_button.tooltip_text, "A thin dark line round shapes.", "with its tooltip")
	var label := check_button.get_parent().get_child(check_button.get_index() - 1) as Label
	check_eq(label.tooltip_text, check_button.tooltip_text, "on its label too")
	check_button.button_pressed = true
	check_eq(settings.get_bool("outlines"), true, "and live")
	check_eq((menu.find_child("Value_subtitles", true, false) as Control).tooltip_text, "", "no tooltip where none is given")


# --- window size presets and language (from MountainBall's M1.11) ------------

func _settings_with_sizes_and_languages() -> WimiSettings:
	var settings := WimiSettings.new()
	settings.file_path = _path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.audio_buses = ["Master"]
	settings.window_sizes = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
	settings.language_codes = PackedStringArray(["en", "pt_BR", "ja"])
	settings.language_names = PackedStringArray(["English", "Português (Brasil)", "日本語"])
	add_node(settings)
	return settings


func test_the_language_row_offers_the_system_and_each_language() -> void:
	var settings := _settings_with_sizes_and_languages()
	var menu := _menu(settings)
	var tabs: TabContainer = menu.find_child("Tabs", true, false)
	check_eq(tabs.get_tab_title(0), "General", "a General tab for the language alone")
	var language := menu.find_child("Language", true, false) as OptionButton
	if not check(language != null, "a language drop-down"):
		return
	check_eq(language.item_count, 4, "the system's and three more")
	check_eq(language.get_item_text(2), "Português (Brasil)", "named in its own language")
	check_eq(language.selected, 0, "showing the system's")
	language.item_selected.emit(3)
	check_eq(settings.language, "ja", "choosing applies it")
	language.item_selected.emit(0)
	check_eq(settings.language, "", "the first item is the system's")
	settings.set_language("pt_BR")
	check_eq(language.selected, 2, "and it follows the settings")


func test_the_window_size_row_follows_the_window_mode() -> void:
	var settings := _settings_with_sizes_and_languages()
	var menu := _menu(settings)
	var size := menu.find_child("WindowSize", true, false) as OptionButton
	if not check(size != null, "a window size drop-down"):
		return
	check_eq(size.get_item_text(1), "1600 × 900", "its presets by size")
	check(not size.disabled, "enabled while windowed")
	size.item_selected.emit(2)
	check_eq(settings.window_size, 2, "live")
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	check(size.disabled, "disabled in fullscreen, which has no window to size")
	settings.set_window_size(0)
	check_eq(size.selected, 0, "following the settings")


func test_without_presets_or_languages_the_rows_are_not_there() -> void:
	var menu := _menu(_settings())
	check(menu.find_child("Language", true, false) == null, "no language row")
	check(menu.find_child("WindowSize", true, false) == null, "no window size row")


func test_a_wider_panel_gives_the_long_pad_names_room() -> void:
	var widths: Array[float] = []
	for panel_width: float in [820.0, 1060.0]:
		var menu := _menu(_settings())
		menu.panel_size.x = panel_width
		menu._rebuild()
		menu.open()
		(menu.find_children("*", "TabContainer", true, false)[0] as TabContainer).current_tab = 3
		await frames(3)
		widths.append(menu.binding_button("wm_jump", PAD).size.x)
	check_gt(widths[1], widths[0] + 150.0, "most of the extra width")


# --- a game's own buttons and focus, reserved inputs (from Delivery Desimulator's N15) ---

func test_a_games_own_button_sits_beside_back() -> void:
	var settings := _settings()
	var menu: WimiSettingsMenu = MenuScene.instantiate()
	menu.settings = settings
	var log_of: Array[String] = []
	var in_match := [false]
	menu.closed.connect(func() -> void: log_of.append("closed"))
	check(menu.add_game_button("EndRound", "End round", func() -> void: log_of.append("ended"), func() -> bool: return in_match[0]) == null, "added before the menu is built")
	add_node(menu)
	var stays := menu.add_game_button("Credits", "Credits", func() -> void: log_of.append("credits"), Callable(), false)
	menu.open()
	var ends := menu.find_child("EndRound", true, false) as Button
	if not check(ends != null and stays != null, "both are there"):
		return
	check(not ends.visible and stays.visible, "one waits for its time")
	check_eq(stays.get_parent(), menu.back_button().get_parent(), "on Back's row, under every tab")
	menu.close()
	log_of.clear()
	in_match[0] = true
	menu.open()
	check(ends.visible, "asked again at each opening")
	check_lt(ends.get_index(), stays.get_index(), "in the order they were added")
	check_lt(stays.get_index(), menu.back_button().get_index(), "before Back")
	stays.pressed.emit()
	check(menu.is_open(), "one that doesn't close the menu")
	ends.pressed.emit()
	check(not menu.is_open(), "one that does")
	check_eq(log_of, ["credits", "closed", "ended"] as Array[String], "which closes it before it is called")
	var other := _settings()
	menu.settings = other
	menu.open()
	check((menu.find_child("EndRound", true, false) as Button).visible, "the menu built again keeps them")


func test_a_pads_cancel_button_and_reserved_inputs_while_a_binding_waits() -> void:
	var settings := _settings()
	settings.reserved_actions = ["wm_interact"]
	settings.bindable_groups = [{"title": "", "actions": [["wm_jump", "Jump"], ["wm_drop", "Drop"]]}]
	var menu := _menu(settings)
	menu.cancel_pad_buttons = [JOY_BUTTON_B]
	var waits: Array[bool] = []
	menu.capture_changed.connect(func(waiting: bool) -> void: waits.append(waiting))
	for slot: int in [KB, PAD]:
		menu.binding_button("wm_jump", slot).pressed.emit()
		check_has(_hint(menu), "Esc or B", "the hint names the button")
		menu._input(_pad(JOY_BUTTON_B))
		check(not menu.is_capturing(), "B gives up in column %d" % slot)
	check(InputMap.event_is_action(_pad(JOY_BUTTON_A), "wm_jump"), "A still jumps")
	check_eq(waits, [true, false, true, false] as Array[bool], "whoever listens is told of each")
	waits.clear()
	menu.binding_button("wm_jump", PAD).pressed.emit()
	menu._input(_pad(JOY_BUTTON_Y))
	check(menu.is_capturing(), "a reserved button leaves it waiting")
	check_has(_hint(menu), "Y", "and says which it was")
	menu._input(_pad(JOY_BUTTON_LEFT_SHOULDER))
	check_eq(settings.binding_label("wm_jump", PAD, WimiInputEvents.PadStyle.XBOX), "LB", "another one binds")
	check_eq(waits, [true, false] as Array[bool], "one wait in all")
	check(InputMap.event_is_action(_pad(JOY_BUTTON_Y), "wm_interact"), "the reserved one is where it was")


## A menu shown by something of the game's own.
class OwnPanelMenu:
	extends WimiSettingsMenu

	var calls: Array[String] = []

	func _show_menu() -> void:
		calls.append("show")
		visible = true

	func _hide_menu() -> void:
		calls.append("hide")
		visible = false


func test_a_game_can_show_the_menu_its_own_way() -> void:
	var menu := OwnPanelMenu.new()
	menu.settings = _settings()
	add_node(menu)
	menu.tab_container().current_tab = 3
	menu.open()
	check(not menu.tab_container().get_tab_bar().has_focus(), "the focus is the game's to give")
	check_has(_hint(menu), "Select a binding", "opened on Controls, it says how to change one")
	menu.settings.alt_enter_fullscreen = true
	menu.tab_container().current_tab = 2
	check_has(_hint(menu), "Alt+Enter", "and on Display, what the keys do that switch to fullscreen")
	menu.close()
	check_eq(menu.calls, ["show", "hide"] as Array[String], "shown and hidden through it")


## A pick of the row sets every option of its preset, and the row follows the options
## back: "Custom" when they are none of the presets'.
func test_the_quality_row() -> void:
	var plain := MenuScene.instantiate() as WimiSettingsMenu
	plain.settings = _settings()
	add_node(plain)
	check(plain.find_child("Quality", true, false) == null, "no presets, no row")

	var settings := _settings()
	settings.quality_presets = [
		{"name": "Low", "values": {"shadows": false, "render_scale": 0.7}},
		{"name": "High", "values": {"shadows": true, "render_scale": 1.0}},
	]
	settings.define_many({"shadows": {"default": true, "label": "Shadows", "tab": "Display"}})
	var menu := MenuScene.instantiate() as WimiSettingsMenu
	menu.settings = settings
	add_node(menu)
	menu.open()
	var row := menu.find_child("Quality", true, false) as OptionButton
	if not check(row != null, "a row with presets"):
		return
	check_eq([row.item_count, row.get_item_text(row.selected)], [3, "High"], "on what the options are")
	check(row.is_item_disabled(2), "Custom can't be picked")
	row.select(0)
	row.item_selected.emit(0)
	check_eq([settings.get_bool("shadows"), settings.render_scale], [false, 0.7], "Low sets both")
	check(not (menu.find_child("Value_shadows", true, false) as CheckButton).button_pressed, "and their rows show it")
	(menu.find_child("Value_shadows", true, false) as CheckButton).button_pressed = true
	check_eq(row.get_item_text(row.selected), "Custom", "one of them changed: custom")
	settings.set_render_scale(1.0)
	check_eq(row.get_item_text(row.selected), "High", "all of them as High has them: High")

	var hidden := MenuScene.instantiate() as WimiSettingsMenu
	hidden.show_quality = false
	hidden.settings = settings
	add_node(hidden)
	check(hidden.find_child("Quality", true, false) == null, "a game can leave the row out")
