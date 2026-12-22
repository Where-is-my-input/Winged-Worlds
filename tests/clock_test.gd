extends "res://tests/game_case.gd"
## The run's clock: right at the hour, right in the decimals, still while paused.


func shown_at(seconds: float) -> String:
	Global.timer.stop()
	Global.timer.time = seconds
	var screen := await open("res://UI/game_over.tscn")
	return (screen.find_child("lblIGT", true, false) as Label).text


func test_the_clock_reads_right() -> void:
	check_eq(await shown_at(3661.25), "01:01:01.250")
	check_eq(await shown_at(2.046), "00:00:02.046")
	check_eq(await shown_at(2.46), "00:00:02.460")


func test_a_new_game_starts_from_zero() -> void:
	Global.timer.time = 50.0
	Global.newGame()
	check_lt(Global.timer.time, 0.1)
	check(not Global.timer.running, "and waits for the stage")


func test_the_clock_runs_on_in_the_pause_menu() -> void:
	await open_stage(2)
	await key(KEY_ESCAPE)
	var before := Global.timer.time
	await frames(30)
	check_gt(Global.timer.time, before + 0.3, "paused")


func test_the_clock_stops_while_a_stage_loads() -> void:
	var stage := await open_stage(2)
	Global.restart.emit()
	await wait_until(func() -> bool: return get_tree().paused)
	var before := Global.timer.time
	await frames(20)
	check(stage.busy, "still loading")
	check_eq(Global.timer.time, before)
	await wait_until(func() -> bool: return not stage.busy)
	await frames(30)
	check_gt(Global.timer.time, before + 0.3, "playing")


func test_the_clock_stops_when_the_run_is_left() -> void:
	await open_stage(2)
	Global.leaveRun()
	check(not Global.timer.running)


func test_changing_the_music_keeps_the_clock() -> void:
	Global.setBGM(true)
	await settle()
	check(is_instance_valid(Global.timer) and Global.timer.is_inside_tree())
