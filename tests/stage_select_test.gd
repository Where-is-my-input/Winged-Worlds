extends "res://tests/game_case.gd"
## Stage select on a controller, with only real stages in it.


func buttons() -> Array[Node]:
	return get_tree().current_scene.find_child("Stages", true, false).get_children()


func scene_is(path: String) -> bool:
	return await wait_until(func() -> bool:
		var now := get_tree().current_scene
		return now != null and now.scene_file_path == path)


func test_every_button_opens_its_stage() -> void:
	await open("res://UI/stage_select.tscn")
	var count := buttons().size()
	check_eq(count, 19)
	check_eq((buttons()[0] as Button).text, "1", "stages count from 1")
	for index in count:
		await open("res://UI/stage_select.tscn")
		(buttons()[index] as Button).pressed.emit()
		check(await scene_is("res://stages/stage_%d.tscn" % (index + 2)), "button %d" % (index + 1))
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
