extends "res://tests/game_case.gd"
## Volumes, the window, the controls: changed, kept, and shown in the stage.

var settings: GameSettings


func before_each() -> void:
	super()
	settings = get_tree().root.get_node("Settings")
	settings.reset_all()


func after_each() -> void:
	settings.reset_all()
	settings.device.use_pad(false)
	await super()


func test_volumes_and_window_are_kept() -> void:
	settings.set_volume("BGM", 0.5)
	settings.set_volume("SFX", 0.0)
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	settings.set_binding("restart", WimiInputEvents.Slot.KEYBOARD, WimiInputEvents.key(KEY_T))
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "effects are silent")
	var kept := settings.to_config()
	settings.reset_all()
	check_near(settings.get_volume("BGM"), 1.0, 0.001)
	settings.from_config(kept)
	check_near(settings.get_volume("BGM"), 0.5, 0.001)
	check_eq(settings.window_mode, WimiSettings.WindowMode.BORDERLESS)
	check(InputMap.event_is_action(WimiInputEvents.key(KEY_T), "restart"), "the new key too")


func test_a_change_is_written_without_closing_the_menu() -> void:
	settings.set_volume("BGM", 0.25)
	check(settings.is_dirty(), "not at once: a slider would write at every step")
	await get_tree().create_timer(GameSettings.SAVE_AFTER + 0.3).timeout
	var kept := ConfigFile.new()
	check_eq(kept.load(settings.file_path), OK, "a browser tab can close without a word")
	check_near(float(str(kept.get_value("audio", "BGM", 1.0))), 0.25, 0.001)


func test_every_sound_has_its_volume() -> void:
	await open_stage(5)
	for player: Node in get_tree().root.find_children("*", "AudioStreamPlayer2D", true, false):
		check_eq(player.get("bus"), &"SFX", str(player.get_path()))


func test_the_main_menu_opens_settings_on_a_pad() -> void:
	var menu := await open("res://UI/main_menu.tscn")
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check_eq(focused(), "Settings")
	await pad(JOY_BUTTON_A)
	check(menu.settings_menu.is_open(), "A opens them")
	await pad(JOY_BUTTON_B)
	check(not menu.settings_menu.is_open(), "B closes them")
	check_eq(focused(), "Settings", "back where it was")


func test_the_pause_menu_opens_settings_and_stays_paused() -> void:
	var stage := await open_stage(2)
	await key(KEY_ESCAPE)
	stage.pause_menu.find_child("Settings", true, false).pressed.emit()
	await settle()
	check(stage.pause_menu._settings_menu.is_open())
	await key(KEY_ESCAPE)
	check(not stage.pause_menu._settings_menu.is_open(), "Esc closes the settings")
	check(get_tree().paused and stage.pause_menu.is_open, "not the pause")
	check_eq(focused(), "Settings")
	await key(KEY_ESCAPE)
	check(not get_tree().paused, "the next one goes on")


func test_the_left_stick_moves_the_platformer() -> void:
	await open_stage(2)
	var start := platformer().position.x
	await stick(JOY_AXIS_LEFT_X, 0.7, 4)
	var half := platformer().position.x - start
	check_gt(half, 10.0, "right")
	await stick(JOY_AXIS_LEFT_X, -1.0, 4)
	check_near(platformer().position.x, start, 1.0, "and back, as fast half pushed as fully")


func test_a_slanted_stick_does_not_jump_and_up_does() -> void:
	await open_stage(2)
	watch_signals(Global)
	await stick(JOY_AXIS_LEFT_Y, -0.7, 5)
	check_no_signal(Global, "platformColorSwap")
	await stick(JOY_AXIS_LEFT_Y, -1.0, 5)
	check_signal(Global, "platformColorSwap")


func test_the_right_stick_steps_one_tile() -> void:
	await open_stage(2)
	await key(KEY_SPACE)
	var start := grid().position
	await stick(JOY_AXIS_RIGHT_X, 0.8, 4)
	await physics_frames(15)
	check_near(grid().position, start + Vector2(64, 0), 0.01, "a whole tile, however far it is pushed")


func test_a_rebound_key_plays() -> void:
	settings.set_binding("topdown_right", WimiInputEvents.Slot.KEYBOARD, WimiInputEvents.key(KEY_L))
	await open_stage(2)
	await key(KEY_SPACE)
	var start := grid().position
	await key(KEY_L)
	await physics_frames(15)
	check_near(grid().position, start + Vector2(64, 0), 0.01)


func hint(stage: Node) -> String:
	var text := ""
	for node: Node in stage.get_children():
		if node is ControlsHint:
			for label: Node in node.find_children("*", "Label", true, false):
				text += (label as Label).text + "\n"
	return text


func test_the_first_stage_shows_the_controls_of_the_device_in_use() -> void:
	var stage := await open_stage(2)
	check(hint(stage).contains("A / D"), "keys: " + hint(stage))
	await pad(JOY_BUTTON_X)
	check(not hint(stage).contains("A / D"), "the pad's once it is used: " + hint(stage))
	await key(KEY_SHIFT)
	settings.set_binding("platformer_up", WimiInputEvents.Slot.KEYBOARD, WimiInputEvents.key(KEY_K))
	check(hint(stage).contains("Jump: K"), "and what the player chose")
	Global.currentStage = 1
	check_eq(hint(await open_stage(3)), "", "only there")
