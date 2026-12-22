extends WimiTestCase
## WimiUserFiles: the player's files in the game, a folder of its own in a script run,
## one for a run and the games it starts, gone when it ends. The runs are real ones, of
## a small project made here.

const MODULE := "res://addons/wimi_storage"
const SAVE := "user://saves/save.json"
## Says what it was given, and starts a game of its own when told to.
const RUN := "extends SceneTree

const Files := preload(\"res://addons/wimi_storage/wimi_user_files.gd\")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var own: String = Files.path(\"user://saves/save.json\")
	var shared: String = Files.shared_path(\"user://maps.json\")
	var file := FileAccess.open(own, FileAccess.WRITE)
	file.store_string(\"mine\")
	file.close()
	var starts := OS.get_cmdline_user_args().has(\"--starts\")
	if starts:
		file = FileAccess.open(shared, FileAccess.WRITE)
		file.store_string(\"the run's\")
		file.close()
	print(\"RUN \", JSON.stringify({\"own\": own, \"shared\": shared, \"dir\": Files.run_dir(), \"script\": Files.is_script_run(),
		\"found\": FileAccess.get_file_as_string(shared), \"players\": Files.is_players(), \"slot\": Files.slot()}))
	if starts:
		var output: Array = []
		OS.execute(OS.get_executable_path(), PackedStringArray([\"--headless\", \"--path\", ProjectSettings.globalize_path(\"res://\"),
			\"--log-file\", ProjectSettings.globalize_path(\"res://child.log\"), \"--quit-after\", \"30\"]), output, true)
		print(str(output[0]).replace(\"GAME\", \"CHILD\"))
	quit()
"
const GAME := "extends Node

const Files := preload(\"res://addons/wimi_storage/wimi_user_files.gd\")


func _ready() -> void:
	print(\"GAME \", JSON.stringify({\"own\": Files.path(\"user://saves/save.json\"), \"dir\": Files.run_dir(), \"script\": Files.is_script_run(),
		\"found\": FileAccess.get_file_as_string(Files.shared_path(\"user://maps.json\")), \"players\": Files.is_players()}))
	get_tree().quit()
"

var _project: String = ""


func before_each() -> void:
	_project = ProjectSettings.globalize_path(temp_dir().path_join("project"))
	DirAccess.make_dir_recursive_absolute(_project.path_join("addons/wimi_storage"))
	for file: String in ["wimi_user_files.gd", "wimi_storage.gd"]:
		_put("addons/wimi_storage/" + file, FileAccess.get_file_as_string(MODULE.path_join(file)))
	_put("run.gd", RUN)
	_put("game.gd", GAME)
	_put("game.tscn", "[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"Script\" path=\"res://game.gd\" id=\"1\"]\n\n[node name=\"Game\" type=\"Node\"]\nscript = ExtResource(\"1\")\n")
	_put("project.godot", "config_version=5\n\n[application]\n\nconfig/name=\"User files\"\nrun/main_scene=\"res://game.tscn\"\n")


func _put(path: String, text: String) -> void:
	var file := FileAccess.open(_project.path_join(path), FileAccess.WRITE)
	file.store_string(text)
	file.close()


## Runs Godot on the small project, no part of this test's own run; what it printed after `word`.
func _godot(arguments: Array[String], words: Array[String]) -> Array[Dictionary]:
	var mine := OS.get_environment(WimiUserFiles.RUN_ENV)
	OS.unset_environment(WimiUserFiles.RUN_ENV)
	var output: Array = []
	OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", _project, "--log-file", _project.path_join("run.log")] + arguments), output, true)
	if not mine.is_empty():
		OS.set_environment(WimiUserFiles.RUN_ENV, mine)
	var said := str(output[0])
	var out: Array[Dictionary] = []
	for word in words:
		var found := {}
		for line in said.split("\n"):
			if line.begins_with(word + " "):
				var parsed: Variant = JSON.parse_string(line.trim_prefix(word + " "))
				if parsed is Dictionary:
					found = parsed
		check(not found.is_empty(), "%s spoke: %s" % [word, "" if not found.is_empty() else said.right(1500)])
		out.append(found)
	return out


func test_the_game_has_the_players_files() -> void:
	_godot(["--import"], [])
	var said := _godot(["--quit-after", "30"], ["GAME"])[0]
	if said.is_empty():
		return
	check_eq(said["own"], SAVE, "the player's own path, as it is")
	check(said["players"] and not said["script"] and said["dir"] == "", "no run, no folder")


func test_a_script_run_has_its_own_and_leaves_nothing() -> void:
	_godot(["--import"], [])
	var both := _godot(["--script", "res://run.gd", "--", "--starts", "--save-slot=a/b"], ["RUN", "CHILD"])
	var run := both[0]
	var child := both[1]
	if run.is_empty() or child.is_empty():
		return
	check(run["script"] and not run["players"], "a script run")
	var dir := String(run["dir"])
	check(dir.get_file().begins_with(WimiUserFiles.RUN_PREFIX), "with a folder: %s" % dir)
	check(String(run["own"]).begins_with(dir) and String(run["own"]).ends_with("/saves/save.json"), "its save is in it: %s" % run["own"])
	check(not String(run["slot"]).is_empty() and not String(run["slot"]).contains("/"), "a slot is a safe name: %s" % run["slot"])
	check(not child["script"] and not child["players"], "the game it started isn't the player's either")
	check_eq(child["dir"], dir, "it is part of the run")
	check(String(child["own"]).begins_with(dir) and child["own"] != run["own"], "with a save of its own: %s" % child["own"])
	check_eq(child["found"], "the run's", "and what the run left for both is there")
	check(not DirAccess.dir_exists_absolute(dir), "nothing is left when it ends")


func test_folders_of_runs_that_are_over_go() -> void:
	if OS.get_name() != "Windows":
		return
	var root := ProjectSettings.globalize_path(temp_dir().path_join("temp"))
	var held: FileAccess = null
	for folder: String in ["wimi-run-11", "wimi-run-22", "wimi-run-33", "wimi-run-44", "wimi-run-mine", "else"]:
		DirAccess.make_dir_recursive_absolute(root.path_join(folder).path_join("saves"))
		if folder == "wimi-run-33":
			continue
		var lock := FileAccess.open(root.path_join(folder).path_join(WimiUserFiles.LOCK_FILE), FileAccess.WRITE)
		if folder == "wimi-run-22":
			held = lock
		else:
			lock.close()
	check_eq(WimiUserFiles.sweep(root, root.path_join("wimi-run-44")), PackedStringArray(["wimi-run-11"]), "only the one whose run is over")
	var left := Array(DirAccess.get_directories_at(root))
	left.sort()
	check_eq(left, ["else", "wimi-run-22", "wimi-run-33", "wimi-run-44", "wimi-run-mine"], "not one that runs, one just made, the caller's own, or another name")
	held.close()
	check_eq(WimiUserFiles.sweep(root), PackedStringArray(["wimi-run-22", "wimi-run-44"]), "once it ends, that one too")


func test_a_save_of_its_own_for_a_slot() -> void:
	check_eq(WimiUserFiles.slotted("user://save.json", "two"), "user://save_two.json", "a file")
	check_eq(WimiUserFiles.slotted("user://careers", "two"), "user://careers_two", "a folder")
	check_eq(WimiUserFiles.slotted("user://save.json", ""), "user://save.json", "no slot")


func test_only_run_folders_are_touched_and_no_link_is_followed() -> void:
	if OS.get_name() != "Windows":
		return
	var root := ProjectSettings.globalize_path(temp_dir().path_join("names"))
	var others: Array[String] = ["wimi-run-", "wimi-run-1x", "wimi-run-+7", "wimi-run--7", "Wimi-Run-9", "my-wimi-run-8", "theirs"]
	for folder in others:
		DirAccess.make_dir_recursive_absolute(root.path_join(folder))
		_write(root.path_join(folder).path_join(WimiUserFiles.LOCK_FILE), "")
	_write(root.path_join("wimi-run-55"), "a file")
	# A junction needs no right a symbolic link would.
	var link := root.path_join("wimi-run-31")
	check_eq(OS.execute("cmd.exe", ["/c", "mklink", "/J", link.replace("/", "\\"), root.path_join("theirs").replace("/", "\\")]), 0, "a link is made")
	check_eq(WimiUserFiles.sweep(root), PackedStringArray(), "none of these is a run's folder")
	check(FileAccess.file_exists(root.path_join("theirs").path_join(WimiUserFiles.LOCK_FILE)), "what the link leads to is whole")
	check_eq(DirAccess.get_directories_at(root).size(), others.size() + 1, "and all are there")
	check(FileAccess.file_exists(root.path_join("wimi-run-55")), "the file too")
	DirAccess.remove_absolute(link)


func test_a_folder_without_a_lock_waits_a_day() -> void:
	if OS.get_name() != "Windows":
		return
	var root := ProjectSettings.globalize_path(temp_dir().path_join("lockless"))
	DirAccess.make_dir_recursive_absolute(root.path_join("wimi-run-104"))
	_write(root.path_join("wimi-run-104/save.json"), "{}")
	var now := int(Time.get_unix_time_from_system())
	check_eq(WimiUserFiles.sweep(root, "", now + WimiUserFiles.STALE_SECONDS - 60), PackedStringArray(), "touched within the day")
	check_eq(WimiUserFiles.sweep(root, "", now + WimiUserFiles.STALE_SECONDS + 60), PackedStringArray(["wimi-run-104"]), "a day later it goes")


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
