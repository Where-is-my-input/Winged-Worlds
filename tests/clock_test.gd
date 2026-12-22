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
	check(Global.timer.running, "and counts")


func test_the_clock_stops_while_paused() -> void:
	await open_stage(2)
	await key(KEY_ESCAPE)
	var before := Global.timer.time
	await frames(30)
	check_near(Global.timer.time, before, 0.001, "paused")
	await key(KEY_ESCAPE)
	await frames(30)
	check_gt(Global.timer.time, before + 0.3, "playing")


func test_changing_the_music_keeps_the_clock() -> void:
	Global.setBGM(true)
	await settle()
	check(is_instance_valid(Global.timer) and Global.timer.is_inside_tree())
