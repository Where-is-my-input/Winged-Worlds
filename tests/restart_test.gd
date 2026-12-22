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
