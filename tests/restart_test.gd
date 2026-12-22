extends "res://tests/game_case.gd"
## One death counts once, however many hits come with it.


func test_restarts_close_together_count_once() -> void:
	var stage := await open_stage(2)
	for hit in 3:
		Global.restart.emit()
		await physics_frames(4)
	await wait_until(func() -> bool: return not stage.busy)
	check_eq(Global.deaths, 1, "three hits at once are one death")
	check_eq(stage.get_node(PLATFORMER).get_child_count(), 1, "one platformer")
	check_eq(stage.get_node(TOPDOWN).get_child_count(), 1, "one grid")


func test_a_second_death_counts_again() -> void:
	var stage := await open_stage(2)
	for death in 2:
		await key(KEY_R)
		await wait_until(func() -> bool: return not stage.busy)
	check_eq(Global.deaths, 2)


func test_a_goal_while_restarting_does_not_count() -> void:
	var stage := await open_stage(2)
	Global.restart.emit()
	Global.platformFinished.emit(Global.WORLD.PLATFORMER)
	Global.topdownFinished.emit(Global.WORLD.TOPDOWN)
	await wait_until(func() -> bool: return not stage.busy)
	check_eq(Global.currentStage, 0, "the stage goes on")
	check(not stage.platformerFinished and not stage.topdownFinished, "and starts from nothing")


func test_a_trigger_held_and_let_go_restarts_once() -> void:
	var stage := await open_stage(2)
	var pull := func(value: float) -> void:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_TRIGGER_LEFT
		event.axis_value = value
		await _send(event, 2)
	await pull.call(0.7)
	await pull.call(1.0)
	await wait_until(func() -> bool: return not stage.busy)
	for value: float in [0.9, 0.75, 0.6, 0.0]:
		await pull.call(value)
	check(not stage.busy, "letting go is not another pull")
	check_eq(Global.deaths, 1)
