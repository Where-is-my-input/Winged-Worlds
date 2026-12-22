extends "res://tests/game_case.gd"
## The run, the unlocks and the colours come back in the next session.


static var _session := 0


func file() -> String:
	return temp_dir().path_join("progress_%d.json" % _session)


func before_each() -> void:
	super()
	_session += 1


## As if the game was closed and opened again.
func next_session() -> void:
	Global.progress = Progress.new(file())
	Global.useColors()


func test_a_run_continues_after_closing_the_game() -> void:
	next_session()
	Global.playStage(0)
	await scene_is(Stages.path(0))
	await wait_playable()
	Global.deaths = 3
	Global.nextStage()
	await scene_is(Stages.path(1))
	await wait_playable()
	Global.deaths = 5
	Global.timer.time = 90.0
	Global.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	next_session()
	Global.newGame()
	await open("res://UI/main_menu.tscn")
	check_eq(focused(), "Continue", "the menu offers it first")
	await pad(JOY_BUTTON_A)
	check(await scene_is(Stages.path(1)), "the second stage opens")
	await wait_playable()
	check_eq(Global.deaths, 5)
	check_near(Global.timer.time, 90.0, 5.0, "with its clock")


func test_a_new_game_keeps_the_old_run_until_a_stage_is_done() -> void:
	Global.progress.keep_run(4, 2, 60.0)
	Global.playStage(0)
	Global.leaveRun()
	check_eq(Global.progress.run()["stage"], 4, "looking at the first stage loses nothing")
	Global.playStage(0)
	Global.nextStage()
	check_eq(Global.progress.run()["stage"], 1, "the new run is the one to continue")


func test_finishing_unlocks_and_leaves_nothing_to_continue() -> void:
	next_session()
	Global.progress.keep_run(18, 2, 60.0)
	await open("res://UI/game_over.tscn")
	next_session()
	check(Global.gameCleared, "still finished in the next session")
	var menu := await open("res://UI/main_menu.tscn")
	check(menu.stage_select.visible and menu.color_0.visible, "stage select and colours are there")
	check(not menu.continue_button.visible, "no run to continue")


func test_colours_are_kept() -> void:
	next_session()
	var menu := await open("res://UI/main_menu.tscn")
	menu.color_0.color_changed.emit(Color("ff8800"))
	menu.color_0.popup_closed.emit()
	next_session()
	check_eq(Global.color0, Color("ff8800"))
	check_eq(Global.color1, Color.BLACK)


func test_a_broken_or_unknown_file_starts_afresh() -> void:
	for text: String in ["{", "[]", '{"version":1,"data":{"run":{"stage":"stage_999"},"color0":7}}',
			'{"version":1,"data":{"run":{"stage":"stage_3","deaths":"x","time":null}}}']:
		_session += 1
		var out := FileAccess.open(file(), FileAccess.WRITE)
		out.store_string(text)
		out.close()
		next_session()
		var run := Global.progress.run()
		check(run.is_empty() or (run["stage"] == 1 and run["deaths"] == 0), text)
		check_eq(Global.color0, Color.WHITE, text)


func test_every_stage_in_the_order_is_there_once() -> void:
	for index in Stages.ORDER.size():
		check(ResourceLoader.exists(Stages.path(index)), Stages.path(index))
		check_eq(Stages.ORDER.count(Stages.ORDER[index]), 1)
	check_eq(Stages.path(Stages.ORDER.size()), "", "then game over")


func test_the_stages_reached_are_kept() -> void:
	next_session()
	Global.progress.reach(1)
	Global.progress.reach(2)
	next_session()
	check(Global.progress.is_open(2) and not Global.progress.is_open(3))
	check(Global.progress.has_choice())


func test_a_stage_put_in_before_one_already_reached_is_open() -> void:
	var progress := Progress.new("")
	progress.reach(5)
	check(range(6).all(progress.is_open), "everything up to it")
	check(not progress.is_open(6), "and nothing after it")
