extends "res://tests/game_case.gd"
## Every stage opens with both characters, the two worlds flip each other, a
## death restarts both, and the first stage can be finished.

const STAGES := 51


func test_every_stage_opens() -> void:
	for number in range(1, STAGES + 1):
		var stage := await open_stage(number)
		check(platformer() != null, "stage %d has its platformer character" % number)
		check(grid() != null, "stage %d has its grid character" % number)
		check(not stage.get_node(PLATFORMER).find_children("goal*", "", true, false).is_empty(),
				"stage %d has a goal in the platformer" % number)
		check(not stage.get_node(TOPDOWN).find_children("goal*", "", true, false).is_empty(),
				"stage %d has a goal on the grid" % number)


func test_a_jump_flips_the_grid() -> void:
	var stage := await open_stage(2)
	var blocker: Node = stage.get_node(TOPDOWN).get_child(0).get_node("blocker")
	check_eq(blocker.disabled, false, "the first block starts closed")
	var start := grid().position
	await key(KEY_RIGHT)
	await physics_frames(15)
	check_near(grid().position, start, 1.0, "a closed block stops the step")
	await key(KEY_SPACE)
	check_eq(blocker.disabled, true, "a jump opens it")


func test_a_step_flips_the_platforms() -> void:
	var stage := await open_stage(2)
	var platform: Node = stage.get_node(PLATFORMER).get_child(0).get_node("platform")
	check_eq(platform.disabled, true, "the lower platform starts open")
	await key(KEY_SPACE)
	await key(KEY_RIGHT)
	await physics_frames(15)
	check_near(grid().position.x, 64.0, 1.0, "the step went one tile right")
	check_eq(platform.disabled, false, "the step closes the lower platform")


func test_a_death_restarts_both_worlds() -> void:
	await open_stage(2)
	var first_platformer := platformer().get_instance_id()
	var first_grid := grid().get_instance_id()
	grid().call("die")
	check(await wait_until(func() -> bool:
		return platformer() != null and platformer().get_instance_id() != first_platformer),
		"the platformer starts over")
	await wait_playable()
	check_ne(grid().get_instance_id(), first_grid, "so does the grid")
	check_eq(Global.deaths, 1, "one death")


func test_the_first_stage_can_be_finished() -> void:
	await open("res://system/load_screen.tscn")
	check(await wait_playable(), "the first stage starts")
	check_eq(get_tree().current_scene.scene_file_path, "res://stages/stage_2.tscn")
	for turn in 3:
		await pad(JOY_BUTTON_DPAD_UP)
		await physics_frames(10)
		await pad(JOY_BUTTON_B)
		await physics_frames(60)
	await pad(JOY_BUTTON_DPAD_RIGHT, 30)
	check(await wait_until(func() -> bool: return Global.currentStage == 1), "both reach their goal")
	check(await wait_until(func() -> bool:
		var now := get_tree().current_scene
		return now != null and now.scene_file_path == "res://stages/stage_3.tscn"), "the next stage opens")
	await wait_playable()


func test_the_stages_leave_a_clean_log() -> void:
	var errors := WimiErrorLog.new()
	errors.include_engine_errors = true
	OS.add_logger(errors)
	for number in range(1, STAGES + 1):
		await open_stage(number)
		var found := errors.take()
		check_eq(found.size(), 0, "stage %d logs nothing (%s)" % [number, found[0] if found else ""])
	OS.remove_logger(errors)


func test_nothing_from_the_debugger_is_left_in_a_stage() -> void:
	for number in range(1, STAGES + 1):
		var stage := await open_stage(number)
		check(stage.get_node_or_null("debugger") == null, "stage %d" % number)


func test_a_direction_held_while_loading_does_not_go_through_a_wall() -> void:
	# On this stage the grid is the left world, so it moves before anything else does.
	var stage := await open_stage(13)
	var start := grid().position
	Input.action_press("topdown_left")
	Global.restart.emit()
	await wait_until(func() -> bool: return not stage.busy)
	await physics_frames(5)
	Input.action_release("topdown_left")
	check_near(grid().position, start, 0.01, "the wall on the left holds")
