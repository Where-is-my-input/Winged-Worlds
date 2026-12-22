extends "res://tests/game_case.gd"
## Any stage can be paused, resumed, restarted and left, on keys or a pad.


func menu() -> PauseMenu:
	return get_tree().current_scene.pause_menu


func test_esc_pauses_and_resumes() -> void:
	await open_stage(2)
	await key(KEY_ESCAPE)
	check(menu().visible and get_tree().paused, "Esc pauses")
	check_eq(focused(), "Resume")
	await key(KEY_ESCAPE)
	check(not menu().visible and not get_tree().paused, "and resumes")


func test_the_button_that_resumes_does_not_move_anyone() -> void:
	await open_stage(2)
	watch_signals(Global)
	await pad(JOY_BUTTON_START)
	check(get_tree().paused, "Start pauses")
	var press := InputEventJoypadButton.new()
	press.button_index = JOY_BUTTON_B
	press.pressed = true
	await _send(press, 10)
	check(not menu().visible, "B resumes")
	check(get_tree().paused, "but the game waits while B is held: it steps right too")
	var release: InputEventJoypadButton = press.duplicate()
	release.pressed = false
	await _send(release, 10)
	check(not get_tree().paused, "and goes on once it is let go")
	check_no_signal(Global, "topdownColorSwap")
	check_no_signal(Global, "platformColorSwap")


func test_restart_from_the_menu() -> void:
	var stage := await open_stage(2)
	await pad(JOY_BUTTON_START)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check_eq(focused(), "Restart")
	await pad(JOY_BUTTON_A)
	check(await wait_until(func() -> bool: return not stage.busy), "the stage loads again")
	check(not get_tree().paused and not menu().visible, "and plays")


func test_leaving_to_the_menu() -> void:
	await open_stage(2)
	await pad(JOY_BUTTON_START)
	await pad(JOY_BUTTON_DPAD_UP)
	if focused() != "MainMenu":
		await pad(JOY_BUTTON_DPAD_DOWN)
		await pad(JOY_BUTTON_DPAD_DOWN)
		await pad(JOY_BUTTON_DPAD_DOWN)
	check(not get_tree().current_scene.pause_menu._stage_select.visible, "stage select is hidden until it is unlocked")
	check_eq(focused(), "MainMenu")
	await pad(JOY_BUTTON_A)
	check(await wait_until(func() -> bool:
		var now := get_tree().current_scene
		return now != null and now.scene_file_path == "res://UI/main_menu.tscn"), "the main menu opens")
	check(not get_tree().paused, "not paused")


func test_no_pause_while_the_stage_loads() -> void:
	var stage := await open_stage(2)
	Global.restart.emit()
	await key(KEY_ESCAPE)
	check(not menu().visible, "Esc waits for the stage")
	await wait_until(func() -> bool: return not stage.busy)
	check(not get_tree().paused, "and the stage plays")


func test_a_stage_can_be_left_with_pause_bound_to_nothing() -> void:
	var settings: GameSettings = get_node("/root/Settings")
	settings.clear_binding("pause", WimiInputEvents.Slot.KEYBOARD)
	settings.clear_binding("pause", WimiInputEvents.Slot.PAD)
	await open_stage(2)
	await key(KEY_ESCAPE)
	check(menu().visible, "Esc still pauses")
	await key(KEY_ESCAPE)
	await wait_until(func() -> bool: return not get_tree().paused)
	await pad(JOY_BUTTON_START)
	check(menu().visible, "and so does Start")
	settings.reset_all()
