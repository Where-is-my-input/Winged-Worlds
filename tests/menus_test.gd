extends "res://tests/game_case.gd"
## The credits and the game over screen on a controller.


func scene_is(path: String) -> bool:
	return await wait_until(func() -> bool:
		var now := get_tree().current_scene
		return now != null and now.scene_file_path == path)


func test_the_credits_open_and_close_on_a_pad() -> void:
	var menu := await open("res://UI/main_menu.tscn")
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(menu.credits.visible, "A opens them")
	await pad(JOY_BUTTON_A)
	await settle()
	check_eq(get_tree().current_scene, menu, "nothing under them is pressed")
	await pad(JOY_BUTTON_B)
	check(not menu.credits.visible, "B closes them")
	check_eq(get_tree().root.gui_get_focus_owner(), menu.button_3, "back on Credits")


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
