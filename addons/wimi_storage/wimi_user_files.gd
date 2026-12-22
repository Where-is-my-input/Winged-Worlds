class_name WimiUserFiles
extends RefCounted
## Which file this process may write where the player's save, settings or cache goes: the
## player's own in the game, and a copy of its own in anything run with `--script` (a
## test, a balance simulation, a throwaway tool), so a run by hand never reads or writes
## what the player has.
##
##   var save := WimiStorage.read_json_dict(WimiUserFiles.path("user://save.json"))
##
## - A script run keeps its files in a folder of its own in the system's temp folder,
##   deleted as it quits.
## - The games such a run starts (a host and a client of a test) are part of it: each has
##   path()s of its own, and shared_path() is one file for all of them.
## - A run keeps a lock file open for as long as it lives. The next one deletes the
##   folders of runs that are over: one killed by a timeout never quits cleanly. (On
##   Windows only: elsewhere an open file can be deleted, so nothing tells.) The game
##   itself never looks.
##
## wimi_test's run_tests.sh already gives its runs another user://; this covers every
## run it doesn't start, from inside the game.

## Handed to the games a run starts: the run's folder.
const RUN_ENV := "WIMI_USER_RUN"
## A run's folder is this and the process id that made it.
const RUN_PREFIX := "wimi-run-"
const LOCK_FILE := "run.lock"
const SHARED := "shared"
## A folder with no lock (its run was killed as it made it) is over once nothing in it
## has changed for this long.
const STALE_SECONDS := 24 * 3600

## The run's folder, "" in the player's game; worked out once.
static var _run_dir: String = ""
static var _known: bool = false
## Held by the process that made the folder, which deletes it.
static var _lock: FileAccess = null
static var _cleans_up: bool = false


## Where this process keeps the player's file or folder `player_path` ("user://…"): there
## in the game; in a script run, a copy no other process touches.
static func path(player_path: String) -> String:
	return _in_run(player_path, str(OS.get_process_id()))


## The same, but one for a whole run: what a test leaves there the games it started find,
## and the other way round.
static func shared_path(player_path: String) -> String:
	return _in_run(player_path, SHARED)


## Whether this process may use the player's own files.
static func is_players() -> bool:
	return run_dir().is_empty()


## Whether Godot was started with a script (`-s`, `--script`) instead of the game.
static func is_script_run() -> bool:
	var args := OS.get_cmdline_args()
	if args.has("-s") or args.has("--script"):
		return true
	var main_loop := Engine.get_main_loop()
	return main_loop != null and main_loop.get_script() != null


## The run's own folder (absolute), made the first time it is asked for; "" in the
## player's game. Anything put there goes with the run.
static func run_dir() -> String:
	if not _known:
		_known = true
		var inherited := OS.get_environment(RUN_ENV)
		if not inherited.is_empty() and DirAccess.dir_exists_absolute(inherited):
			_run_dir = inherited
		elif is_script_run():
			_begin()
	if _lock != null and not _cleans_up:
		# Not yet there while the run's own script is being made.
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.root != null:
			_cleans_up = true
			tree.root.tree_exited.connect(clean_up)
	return _run_dir


## Deletes the run's folder, by the process that made it. It happens by itself as the
## run quits.
static func clean_up() -> void:
	if _lock == null:
		return
	_lock.close()
	_lock = null
	OS.unset_environment(RUN_ENV)
	_remove_tree(_run_dir)


## The slot of `-- --save-slot=<slot>`, safe for a file name, or "": two instances of the
## game on one machine, each with a save of its own (see slotted()).
static func slot() -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--save-slot="):
			return WimiStorage.safe_file_name(argument.trim_prefix("--save-slot="))
	return ""


## `player_path` for `slot_name`: user://save.json for "two" is user://save_two.json, and
## itself for "".
static func slotted(player_path: String, slot_name: String) -> String:
	if slot_name.is_empty():
		return player_path
	var extension := player_path.get_extension()
	if extension.is_empty():
		return "%s_%s" % [player_path, slot_name]
	return "%s_%s.%s" % [player_path.get_basename(), slot_name, extension]


## Deletes the folders in `root` whose runs are over, but `own`; their names come back.
## Only folders named as run folders are touched, and links are never followed. Windows
## deletes no file that is open, however its process ended, so a lock that can be deleted
## has nobody behind it; a process id would say less: they are used again. `now`: a Unix
## time, -1 for the clock.
static func sweep(root: String, own: String = "", now: int = -1) -> PackedStringArray:
	var swept := PackedStringArray()
	var dir := DirAccess.open(root) if OS.get_name() == "Windows" and not root.is_empty() else null
	if dir == null:
		return swept
	var time := now if now >= 0 else int(Time.get_unix_time_from_system())
	for folder in dir.get_directories():
		var where := root.path_join(folder)
		if not is_run_folder(folder) or where == own or dir.is_link(folder) or not _is_over(where, time):
			continue
		_remove_tree(where)
		if not DirAccess.dir_exists_absolute(where):
			swept.append(folder)
	return swept


## Whether `folder` is named as a run's folder is: RUN_PREFIX and digits, nothing else.
static func is_run_folder(folder: String) -> bool:
	var id := folder.trim_prefix(RUN_PREFIX)
	return folder.begins_with(RUN_PREFIX) and id.is_valid_int() and not id[0] in ["+", "-"]


static func _in_run(player_path: String, whose: String) -> String:
	var run := run_dir()
	if run.is_empty():
		return player_path
	var folder := run.path_join(whose)
	var inside := player_path.trim_prefix("user://")
	DirAccess.make_dir_recursive_absolute(folder.path_join(inside.get_base_dir()))
	return folder.path_join(inside)


static func _begin() -> void:
	var temp := OS.get_temp_dir().replace("\\", "/")
	var folder := temp.path_join(RUN_PREFIX + str(OS.get_process_id()))
	# A run killed before it quit may have had this process id.
	_remove_tree(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	_lock = FileAccess.open(folder.path_join(LOCK_FILE), FileAccess.WRITE)
	if _lock == null:
		push_error("WimiUserFiles: can't write in %s (%s)" % [folder, error_string(FileAccess.get_open_error())])
	_run_dir = folder
	OS.set_environment(RUN_ENV, folder)
	sweep(temp, folder)


static func _is_over(folder: String, now: int) -> bool:
	var lock := folder.path_join(LOCK_FILE)
	if FileAccess.file_exists(lock):
		return DirAccess.remove_absolute(lock) == OK
	var changed := FileAccess.get_modified_time(folder)
	for file in DirAccess.get_files_at(folder):
		changed = maxi(changed, FileAccess.get_modified_time(folder.path_join(file)))
	return changed > 0 and now - changed >= STALE_SECONDS


## Deletes the folder and what is in it; a link inside is never followed.
static func _remove_tree(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		if not dir.is_link(sub):
			_remove_tree(folder.path_join(sub))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(folder)
