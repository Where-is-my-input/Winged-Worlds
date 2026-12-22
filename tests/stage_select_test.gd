extends "res://tests/game_case.gd"
## Stage select on a controller, with only real stages in it.


func before_each() -> void:
	super()
	Global.gameCleared = true


func buttons() -> Array[Node]:
	return get_tree().current_scene.find_child("Stages", true, false).get_children()


func test_every_button_opens_its_stage() -> void:
	await open("res://UI/stage_select.tscn")
	var count := buttons().size()
	check_eq(count, Stages.ORDER.size())
	check_eq((buttons()[0] as Button).text, "1", "stages count from 1")
	for index in count:
		await open("res://UI/stage_select.tscn")
		(buttons()[index] as Button).pressed.emit()
		check(await scene_is(Stages.path(index)), "button %d" % (index + 1))
		await wait_playable()


func test_a_pad_picks_a_stage() -> void:
	await open("res://UI/stage_select.tscn")
	Global.deaths = 7
	check_eq(str(get_tree().root.gui_get_focus_owner().name), "Stage1", "the first stage has the focus")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check_eq(str(get_tree().root.gui_get_focus_owner().name), "Stage7")
	await pad(JOY_BUTTON_A)
	check(await scene_is("res://stages/stage_8.tscn"), "A opens it")
	await wait_playable()
	check_eq(Global.deaths, 0, "the run starts from zero")


func test_a_pad_goes_back() -> void:
	await open("res://UI/stage_select.tscn")
	await pad(JOY_BUTTON_B)
	check(await scene_is("res://UI/main_menu.tscn"), "B goes back")


func test_stages_open_as_they_are_reached() -> void:
	Global.gameCleared = false
	var menu := await open("res://UI/main_menu.tscn")
	check(not menu.stage_select.visible, "nothing to pick yet")
	Global.playStage(0)
	Global.nextStage()
	await scene_is(Stages.path(1))
	await wait_playable()
	menu = await open("res://UI/main_menu.tscn")
	check(menu.stage_select.visible and not menu.color_0.visible, "stage select comes before the colours")
	await open("res://UI/stage_select.tscn")
	var closed := buttons().map(func(button: Button) -> bool: return button.disabled)
	check_eq(closed.slice(0, 3), [false, false, true], "two stages are open")
	check_eq(closed.count(false), 2)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(focused() in ["Stage2", "Back"], "a pad never lands on a closed one: " + focused())
