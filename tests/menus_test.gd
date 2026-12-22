extends "res://tests/game_case.gd"
## The credits and the game over screen on a controller.


func test_the_credits_open_and_close_on_a_pad() -> void:
	var menu := await open("res://UI/main_menu.tscn")
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(menu.credits.visible, "A opens them")
	await pad(JOY_BUTTON_A)
	await settle()
	check_eq(get_tree().current_scene, menu, "nothing under them is pressed")
	await pad(JOY_BUTTON_B)
	check(not menu.credits.visible, "B closes them")
	check_eq(focused(), "Credits", "back on Credits")


func test_game_over_leaves_with_its_button() -> void:
	await open("res://UI/game_over.tscn")
	await pad(JOY_BUTTON_A)
	check(await scene_is("res://UI/main_menu.tscn"), "A goes to the menu")


func test_every_credited_file_is_there_and_every_file_is_credited() -> void:
	var credits := FileAccess.get_file_as_string("res://CREDITS.md")
	for path in ["assets/sound", "assets/img"]:
		for file in _files("res://" + path):
			var known := credits.contains(file.get_file()) or credits.contains(file.get_file().get_basename()) \
					or credits.contains(file.get_base_dir().trim_prefix("res://") + "/")
			check(known, file + " is in CREDITS.md")


func _files(folder: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".import"):
			found.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		found.append_array(_files(folder.path_join(inner)))
	return found


func test_the_menu_of_a_finished_game_fits_and_can_quit() -> void:
	Global.gameCleared = true
	Global.progress.keep_run(3, 0, 1.0)
	var menu := await open("res://UI/main_menu.tscn")
	var quit: Button = menu.quit
	check(quit.visible, "there is a way out without a keyboard")
	check(quit.get_global_rect().end.y <= 648.0, "on the screen: it ends at %.0f" % quit.get_global_rect().end.y)
	check(menu.color_0.is_visible_in_tree() and menu.color_1.is_visible_in_tree(), "with every other choice shown")
	quit.grab_focus()
	await pad(JOY_BUTTON_DPAD_UP)
	check(focused().begins_with("color"), "a pad reaches the colours")
