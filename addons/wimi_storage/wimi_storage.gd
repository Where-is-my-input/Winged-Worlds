@tool
class_name WimiStorage
extends RefCounted
## Crash-safe file IO for saves, settings and records.
##
## Every write goes to `<path>.tmp` and is counted, then the current file is
## renamed to `<path>.bak` and the temp file to `<path>`: an app killed at any
## moment leaves the old file or the new one, never a truncated mix, and one of
## them can be read (between the two renames, the old one as the backup).
## Reads fall back to `<path>.bak` when `<path>` is missing or unreadable.
##
## A power cut (or a system crash) is another matter: Godot can only hand a
## file to the system, not make it reach the disk, which takes the system some
## seconds more. The file saved last may then be found damaged, empty or full
## of zeros. The backup is the file of the save before, never a copy made with
## the new one, so it is on the disk when that save was longer ago than those
## seconds, and a read takes it when the file fails: JSON and ConfigFile notice
## by themselves, bytes and text need a `validator`. Not promised: the last
## save itself, two saves within a few seconds of each other, and files
## written without a backup.
##
##   WimiStorage.write_json("user://save.json", {"coins": 3})
##   var save: Dictionary = WimiStorage.read_json_dict("user://save.json")
##   WimiStorage.write_config("user://settings.cfg", config)
##   var config := WimiStorage.read_config("user://settings.cfg")
##
## A file the player (or a sync) may delete on purpose - settings they reset,
## a level they removed - reads with `backup_if_missing` false: a missing file
## is then read from its backup only when a save of it was cut off (see
## cut_off), and is otherwise gone. Two processes saving one file each give a
## temp of their own (process_temp).
##
## All functions are static; paths may be user://, res:// (editor only) or
## absolute.

## Files larger than this are treated as corrupt on read, and are not copied
## to the backup on write, unless a call gives a limit of its own.
const DEFAULT_MAX_BYTES := 16 * 1024 * 1024
## The names Windows keeps for devices: no file can have one, with an extension either (see safe_file_name).
const DEVICE_NAMES: PackedStringArray = ["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$",
	"COM0", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9", "COM¹", "COM²", "COM³",
	"LPT0", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9", "LPT¹", "LPT²", "LPT³"]
## A temp file of a path (see temps_of) older than this (seconds), beside a
## file just written, is a save cut off long ago: removed (a save in progress
## takes far less). A test may lower it.
static var stale_temp_seconds: int = 600
## Test seam: with a value of 0 or more, the disk behaves as if only that many bytes were still free. The
## temp file of the next writes is cut to what fits and the space is used up, without any error from the
## file (a disk that fills up behind a write's back says nothing at flush or close), so a test can prove
## that a write which came out short never replaces a file. -1 (the default) is a normal disk.
static var simulated_free_bytes: int = -1
## Test seam: a func(step: String) -> bool called while a written file is put in place, after the file there was
## moved out of the way ("moved") and after the new one is in ("placed"). True stops there, as a game killed at
## that moment would (the write says ERR_SKIP).
static var replace_step: Callable = Callable()
## Control, direction and invisible characters (see safe_file_name), and what counts as a letter or number.
static var _unseen := RegEx.create_from_string(
	r"[\x00-\x1F\x7F-\x9F\x{AD}\x{061C}\x{200B}-\x{200F}\x{2028}-\x{202E}\x{2060}-\x{2064}\x{2066}-\x{2069}\x{FEFF}]")
static var _letter := RegEx.create_from_string(r"[\p{L}\p{N}]")


## Writes `bytes` to `path` atomically. With `keep_backup`, the file being
## replaced is kept as `<path>.bak` first, but only when it is itself usable
## (non-empty and no bigger than `backup_max_bytes`), so a corrupt file never
## overwrites a good backup: a game whose files grow past DEFAULT_MAX_BYTES
## (a big map) gives a limit that fits them. `temporary` is the file written
## first, `<path>.tmp` when empty: a name of its own per process (see
## process_temp) keeps two processes saving the same file at once out of each
## other's temp file. A write that fails leaves the file as it was. Without
## `keep_backup`, a backup already there stays, and with none the old file is
## `<path>.bak` only until the new one is in.
static func write_bytes(path: String, bytes: PackedByteArray, keep_backup: bool = true,
		backup_max_bytes: int = DEFAULT_MAX_BYTES, temporary: String = "") -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var error := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if error != OK and error != ERR_ALREADY_EXISTS:
		return error
	var temp := absolute + ".tmp" if temporary.is_empty() else ProjectSettings.globalize_path(temporary)
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	error = file.get_error()
	file.close()
	_fill_disk(temp)
	# A full disk may not say so at flush or close: what reached the temp is counted.
	if error == OK and _length_of(temp) != bytes.size():
		error = ERR_FILE_CANT_WRITE
	if error != OK:
		DirAccess.remove_absolute(temp)
		return error
	return _replace(absolute, temp, keep_backup, backup_max_bytes)


## Writes `text` (UTF-8) to `path` atomically; see write_bytes().
static func write_text(path: String, text: String, keep_backup: bool = true,
		backup_max_bytes: int = DEFAULT_MAX_BYTES, temporary: String = "") -> Error:
	return write_bytes(path, text.to_utf8_buffer(), keep_backup, backup_max_bytes, temporary)


## The bytes of `path`, or of `<path>.bak` when `path` is missing, empty,
## too large or rejected by `validator` (a func(bytes: PackedByteArray) -> bool).
## Returns an empty PackedByteArray when neither is usable. With
## `backup_if_missing` false, a missing `path` is read from its backup only
## when a save of it was cut off (see cut_off).
static func read_bytes(path: String, validator: Callable = Callable(), max_bytes: int = DEFAULT_MAX_BYTES,
		backup_if_missing: bool = true) -> PackedByteArray:
	for candidate: String in _candidates(path, backup_if_missing):
		if not _usable(candidate, max_bytes):
			continue
		var bytes := FileAccess.get_file_as_bytes(candidate)
		if bytes.is_empty():
			continue
		if validator.is_valid() and not bool(validator.call(bytes)):
			continue
		return bytes
	return PackedByteArray()


## The text of `path`, or of `<path>.bak` when `path` is missing, empty, too
## large or rejected by `validator` (a `func(text: String) -> bool`). Returns
## "" when neither is usable. `backup_if_missing`: see read_bytes().
static func read_text(path: String, validator: Callable = Callable(), max_bytes: int = DEFAULT_MAX_BYTES,
		backup_if_missing: bool = true) -> String:
	for candidate: String in _candidates(path, backup_if_missing):
		if not _usable(candidate, max_bytes):
			continue
		var text := FileAccess.get_file_as_string(candidate)
		if text == "":
			continue
		if validator.is_valid() and not bool(validator.call(text)):
			continue
		return text
	return ""


## Adds `line` and a newline to the end of the text file at `path` (UTF-8),
## creating the file and its folder when needed: a CSV or any text log that
## only grows (WimiJsonLines writes through it). What is in the file already
## is never written again, so a game killed mid-append leaves at most a torn
## last line, and the next append starts on a line of its own. An append that
## fails or comes out short (a full disk) is taken back: the file is as it was
## (gone, when it was new) and the error comes back. `line` may hold several
## lines (a new file's header and its first row).
static func append_line(path: String, line: String) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var error := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if error != OK and error != ERR_ALREADY_EXISTS:
		return error
	var is_new := not FileAccess.file_exists(absolute)
	var file := FileAccess.open(absolute, FileAccess.WRITE if is_new else FileAccess.READ_WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var before := file.get_length()
	var text := line + "\n"
	if before > 0:
		file.seek(before - 1)
		if file.get_8() != 10:
			text = "\n" + text
		file.seek_end()
	var bytes := text.to_utf8_buffer()
	file.store_buffer(bytes)
	file.flush()
	error = file.get_error()
	file.close()
	_fill_disk(absolute, before)
	if error == OK and _length_of(absolute) != before + bytes.size():
		error = ERR_FILE_CANT_WRITE
	if error != OK:
		if is_new:
			DirAccess.remove_absolute(absolute)
		else:
			file = FileAccess.open(absolute, FileAccess.READ_WRITE)
			if file != null:
				file.resize(before)
				file.close()
	return error


## Writes `data` as JSON (compact unless `indent` is given) atomically. The
## file being replaced becomes the backup only if it still parses (and is no
## bigger than `backup_max_bytes`, see write_bytes), so a corrupt save never
## overwrites a good backup.
##
## `sort_keys` writes every dictionary's keys in order and `full_precision`
## writes floats with every digit they need to read back exactly (see
## JSON.stringify): for a game whose files must stay byte for byte what its own
## `JSON.stringify(data, indent, true, true)` wrote. Both off by default, which
## is what this always wrote: keys as given, floats in their short form.
## `temporary`: see write_bytes().
static func write_json(path: String, data: Variant, indent: String = "", keep_backup: bool = true,
		sort_keys: bool = false, full_precision: bool = false, backup_max_bytes: int = DEFAULT_MAX_BYTES,
		temporary: String = "") -> Error:
	var keep := keep_backup and _parsed(path, backup_max_bytes) != null
	return write_text(path, JSON.stringify(data, indent, sort_keys, full_precision), keep, backup_max_bytes,
			temporary)


## The parsed JSON of `path` (or its backup), or null when neither parses.
## Each file is parsed once, and one that won't parse is passed over without
## an error in the log. `backup_if_missing`: see read_bytes().
static func read_json(path: String, max_bytes: int = DEFAULT_MAX_BYTES, backup_if_missing: bool = true) -> Variant:
	for candidate: String in _candidates(path, backup_if_missing):
		var parsed: Variant = _parsed(candidate, max_bytes)
		if parsed != null:
			return parsed
	return null


## read_json() when the document is a Dictionary, else {}: the file's, or its
## backup's when the file is missing, too large, or no JSON object.
## `backup_if_missing`: see read_bytes().
static func read_json_dict(path: String, max_bytes: int = DEFAULT_MAX_BYTES,
		backup_if_missing: bool = true) -> Dictionary:
	for candidate: String in _candidates(path, backup_if_missing):
		var parsed: Variant = _parsed(candidate, max_bytes)
		if parsed is Dictionary:
			return parsed
	return {}


## Writes `config` atomically, byte for byte what ConfigFile.save() writes,
## keeping the previous file as a backup (with `keep_backup`) only if it still
## parses. ConfigFile.save may say OK for a write that failed, so the temp
## file is read back first: one that is missing, empty or not all of `config`
## never replaces the file (ERR_FILE_CANT_WRITE). `temporary`: see
## write_bytes(). With `supported_version` above 0, a file that says it was
## written by a newer build (newer_config) is never overwritten: nothing is
## written and ERR_FILE_UNRECOGNIZED comes back, so a downgrade cannot destroy
## a newer build's settings. `complete` (see read_config_or_null()) decides whether the file being
## replaced is whole enough to become the backup.
static func write_config(path: String, config: ConfigFile, keep_backup: bool = true,
		temporary: String = "", supported_version: int = 0, complete: Callable = Callable()) -> Error:
	if supported_version > 0 and newer_config(path, supported_version):
		return ERR_FILE_UNRECOGNIZED
	var keep := keep_backup and _read_config([path], DEFAULT_MAX_BYTES, complete, false) != null
	var absolute := ProjectSettings.globalize_path(path)
	var error := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if error != OK and error != ERR_ALREADY_EXISTS:
		return error
	var temp := absolute + ".tmp" if temporary.is_empty() else ProjectSettings.globalize_path(temporary)
	# ConfigFile's own writer: encode_to_text() leaves a "]" in a section's
	# name as it is, which then never reads back.
	error = config.save(temp)
	if error == OK:
		_fill_disk(temp)
	if error == OK and not _config_written(temp, config):
		error = ERR_FILE_CANT_WRITE
	if error != OK:
		if FileAccess.file_exists(temp):
			DirAccess.remove_absolute(temp)
		return error
	return _replace(absolute, temp, keep, DEFAULT_MAX_BYTES)


## The ConfigFile at `path` (or its backup); an empty ConfigFile when neither
## parses or has any section. `backup_if_missing`, `complete`: see read_config_or_null().
static func read_config(path: String, max_bytes: int = 1024 * 1024, backup_if_missing: bool = true,
		complete: Callable = Callable()) -> ConfigFile:
	var config := read_config_or_null(path, true, max_bytes, backup_if_missing, complete)
	return config if config != null else ConfigFile.new()


## Like read_config(), but null when nothing usable was found. With
## `use_backup` false only `path` itself is tried. `backup_if_missing`: see
## read_bytes().
##
## A file that was cut short still parses (ConfigFile takes the end of a file
## mid-line or mid-value for its end), so a whole file is told from a cut one
## in two ways. ConfigFile.save() ends every file with a newline: a file that
## doesn't is read only when nothing whole is found (the backup first; a file a
## player edited by hand without a final newline is still read, last). And
## `complete`, a `func(config: ConfigFile) -> bool` that says whether the file
## holds everything its writer always writes (its last section's last key, a
## key every file has): a file it rejects is passed over like an unreadable one,
## so a save that stopped half-way is never read as the whole of it, and the
## good backup is read instead.
static func read_config_or_null(path: String, use_backup: bool = true, max_bytes: int = 1024 * 1024,
		backup_if_missing: bool = true, complete: Callable = Callable()) -> ConfigFile:
	var candidates: Array[String] = [path]
	if use_backup:
		candidates = _candidates(path, backup_if_missing)
	return _read_config(candidates, max_bytes, complete, true)


## Whether the ConfigFile at `path` (or its backup, as read_config() would choose) says it was written by a
## build newer than `supported_version`: its `key` in `section` is a whole number above it. A file with no
## version, or one that doesn't read at all, is not newer.
static func newer_config(path: String, supported_version: int, section: String = "meta", key: String = "version") -> bool:
	var config := read_config_or_null(path)
	if config == null:
		return false
	var version: Variant = config.get_value(section, key, 0)
	return version is int and int(version) > supported_version


## Whether `path` or its backup exists.
static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## Removes `path` with its .bak and every temp file of it (see temps_of), so
## a deleted save cannot come back through the backup fallback.
static func delete(path: String) -> void:
	for candidate: String in [path, path + ".bak"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	for temp: String in temps_of(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))


## The temp file this process writes `path` through when it gives one of its
## own (see write_bytes): `<path>.tmp<process id>`.
static func process_temp(path: String) -> String:
	return "%s.tmp%d" % [path, OS.get_process_id()]


## Every temp file of `path` there is: `<path>.tmp`, and any process's
## `<path>.tmp<digits>` (see process_temp).
static func temps_of(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var folder := path.get_base_dir()
	var prefix := path.get_file() + ".tmp"
	if not DirAccess.dir_exists_absolute(folder):
		return out
	for file_name in DirAccess.get_files_at(folder):
		if not file_name.begins_with(prefix):
			continue
		var rest := file_name.substr(prefix.length())
		if rest.is_empty() or (rest.is_valid_int() and not rest.begins_with("-") and not rest.begins_with("+")):
			out.append(folder.path_join(file_name))
	return out


## Whether a save of `path` was cut off: a temp file of it is there (see
## temps_of). A missing file with one beside it was lost between being taken
## away and the new one being renamed in (Windows renames so), and its backup
## is its last good copy; a missing file with none was deleted.
static func cut_off(path: String) -> bool:
	return not temps_of(path).is_empty()


## Removes the backup of `path` when `path` itself is gone and no save of it
## was cut off (see cut_off): a file deleted outside the game, or by a sync,
## whose backup a read with `backup_if_missing` false never reads. Called
## before a file is first written again, so the old backup never stands in
## for the new file later.
static func drop_orphan_backup(path: String) -> void:
	if FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".bak") or cut_off(path):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".bak"))


## Files in `dir` ending in `extension`, newest first, as
## [{"path", "name", "modified"}]. Skips .bak/.tmp siblings, but a file whose
## backup is all that is left (a save cut off between its two renames) is
## listed as itself: reading its path gives the backup. With
## `backup_if_missing` false only when a save of it was cut off (see
## read_bytes), for files the player or a sync may delete.
static func list_files(dir: String, extension: String = ".json", backup_if_missing: bool = true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var access := DirAccess.open(dir)
	if access == null:
		return out
	for file in access.get_files():
		var path := dir.path_join(file)
		var held := path
		if not extension.is_empty() and file.ends_with(extension + ".bak"):
			path = path.trim_suffix(".bak")
			if FileAccess.file_exists(path) or not (backup_if_missing or cut_off(path)):
				continue
		elif not file.ends_with(extension):
			continue
		out.append({"path": path, "name": path.get_file().trim_suffix(extension), "modified": FileAccess.get_modified_time(held)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["modified"]) > int(b["modified"]))
	return out


## A path in `dir` that does not exist yet: `<prefix>_<n><extension>`.
static func new_path(dir: String, prefix: String = "save", extension: String = ".json") -> String:
	var n := 1
	while exists(dir.path_join("%s_%d%s" % [prefix, n, extension])):
		n += 1
	return dir.path_join("%s_%d%s" % [prefix, n, extension])


## A file name (no extension) out of any text a player or a stranger wrote: a save, a level, a replay. The
## letters of every script stay; what some system refuses in a name (folder separators, : * ? " < > | %) becomes
## "_"; control, direction and invisible characters go, and so do dots, spaces and "_" at the ends and repeated
## dots; a name Windows keeps for a device ("CON", "nul.txt") gets a "_" in front. At most `max_length`
## characters. "" when no letter or number is left: the caller has a name for that. Never a path: it holds no
## separator and is neither "." nor "..".
static func safe_file_name(text: String, max_length: int = 60) -> String:
	var name := _unseen.sub(text, "", true).strip_edges().left(max_length).validate_filename()
	while name.contains(".."):
		name = name.replace("..", ".")
	name = name.lstrip("._ ").rstrip("._ ")
	if _letter.search(name) == null:
		return ""
	if DEVICE_NAMES.has(name.get_slice(".", 0).strip_edges().to_upper()):
		name = "_" + name
	return name


## A path in `dir` nobody uses for a file called `name` (see safe_file_name): `<name><extension>`, else
## `<name> (2)<extension>` and on. A file or folder of that name in any case counts (Windows doesn't tell "Casa"
## from "casa"), and so does a `.bak` left alone, which is somebody's save. "" when `limit` of them are taken.
static func free_path(dir: String, name: String, extension: String = ".json", limit: int = 999) -> String:
	var taken := {}
	for entry in DirAccess.get_files_at(dir) + DirAccess.get_directories_at(dir):
		taken[entry.to_lower()] = true
	for n in range(1, limit + 1):
		var file := (name if n == 1 else "%s (%d)" % [name, n]) + extension
		if not taken.has(file.to_lower()) and not taken.has(file.to_lower() + ".bak"):
			return dir.path_join(file)
	return ""


## The user:// folder this game had under another name: `folder_name` beside
## the one it has now (Godot names it after application/config/name, so a
## renamed game starts in an empty one). `folder_name` is the old name as the
## folder has it: a character a folder can't have became "-". For carry_over().
static func renamed_user_dir(folder_name: String) -> String:
	return OS.get_user_data_dir().get_base_dir().path_join(folder_name)


## Copies a renamed game's files from its old user folder `from` (see
## renamed_user_dir) into `to`, once. `items` are paths inside `from`: files,
## and folders (every file in them, subfolders too). Called at startup, before
## anything reads those files:
##
##   WimiStorage.carry_over(WimiStorage.renamed_user_dir("Old Name"), "user://", ["save.json", "replays"])
##
## - `from` is only read: nothing in it is changed, moved or removed.
## - Never over a file that is already in `to`. A file and its .bak go
##   together: when `to` has either with contents of its own, neither is
##   copied, so an old backup never stands in for a new file. Temps of saves
##   cut off (see temps_of) stay behind.
## - Each file is written to a temp first and renamed in whole.
## - `mark` is a file left in `to` once everything is over: with it there
##   nothing is copied again, so a file the player deletes stays deleted.
##   When a copy fails the rest are still copied, the first error comes back
##   and no mark is left: the next call tries again.
## - No `from` folder (a new player), or `from` the same as `to`: OK, and
##   nothing is written.
##
## A copy's modified time is the time of the copy.
static func carry_over(from: String, to: String, items: PackedStringArray, mark: String = ".carried_over") -> Error:
	if from.is_empty() or to.is_empty():
		return OK
	var source := ProjectSettings.globalize_path(from).simplify_path()
	var target := ProjectSettings.globalize_path(to).simplify_path()
	if source == target or not DirAccess.dir_exists_absolute(source) or FileAccess.file_exists(target.path_join(mark)):
		return OK
	var files: Dictionary[String, bool] = {}
	var error := OK
	for item in items:
		if DirAccess.dir_exists_absolute(source.path_join(item)):
			var listed := _files_under(source, item, files)
			if error == OK:
				error = listed
		else:
			files[item.trim_suffix(".bak")] = true
	for file: String in files:
		var carried := _carry_file(source.path_join(file), target.path_join(file))
		if error == OK:
			error = carried
	if error != OK:
		return error
	return write_text(target.path_join(mark), "Files carried over from %s\n" % source, false)


## Puts the written `temp` in the place of `absolute`. The file there becomes
## its backup first, by being renamed, when asked and usable (see write_bytes);
## when no backup is asked for and there is none, it stands as one only until
## the new file is in. Either way a file that was there can be read at every
## moment, as itself or as the backup: Godot's rename on Windows removes the
## target before it moves, so renaming over the file would leave a gap with
## nothing. (Only two processes replacing one file in the same instant can
## still meet such a gap: each one's temp is whole.) And the backup is never a
## fresh copy: its bytes were written by the save before (see the class doc).
##
## Never takes the file away without putting the temp in its place: a temp
## that is gone (a second process writing through the same one renamed it in
## first) is ERR_FILE_NOT_FOUND with the file left as it is, and so is one the
## player marked read-only (ERR_FILE_NO_PERMISSION). When the temp
## can't be put in place the file is put back, and the temp removed.
static func _replace(absolute: String, temp: String, keep_backup: bool, backup_max_bytes: int) -> Error:
	if not FileAccess.file_exists(temp):
		return ERR_FILE_NOT_FOUND
	if FileAccess.file_exists(absolute) and FileAccess.get_read_only_attribute(absolute):
		# Protected on purpose: a rename would go around it.
		DirAccess.remove_absolute(temp)
		return ERR_FILE_NO_PERMISSION
	var backup := absolute + ".bak"
	var keep := keep_backup and _usable(absolute, backup_max_bytes)
	var stand_in := not keep and not FileAccess.file_exists(backup) and _usable(absolute, 1 << 40)
	var moved := false
	if keep or stand_in:
		moved = DirAccess.rename_absolute(absolute, backup) == OK
		if not moved and keep and FileAccess.file_exists(absolute):
			# The file can't be moved (something holds it open), and the older
			# backup may have gone in the trying: a copy takes its place.
			var copied := DirAccess.copy_absolute(absolute, backup)
			if copied != OK:
				DirAccess.remove_absolute(temp)
				return copied
	if _stopped("moved"):
		return ERR_SKIP
	var error := DirAccess.rename_absolute(temp, absolute)
	if error != OK and FileAccess.file_exists(temp):
		# Some platforms refuse to rename over an existing file. Only with the
		# temp still there to take its place.
		if FileAccess.file_exists(absolute):
			DirAccess.remove_absolute(absolute)
		error = DirAccess.rename_absolute(temp, absolute)
	if error != OK:
		if moved and not FileAccess.file_exists(absolute):
			DirAccess.rename_absolute(backup, absolute)
		if FileAccess.file_exists(absolute) and FileAccess.file_exists(temp):
			DirAccess.remove_absolute(temp)
		return error
	if _stopped("placed"):
		return ERR_SKIP
	if stand_in and moved:
		DirAccess.remove_absolute(backup)
	_sweep_temps(absolute)
	return OK


## The replace_step seam: whether the write stops at `step`.
static func _stopped(step: String) -> bool:
	return replace_step.is_valid() and bool(replace_step.call(step))


## Removes the temp files beside `absolute` (just written) older than
## stale_temp_seconds: saves cut off long ago, which would otherwise say one
## was cut off (see cut_off) for good.
static func _sweep_temps(absolute: String) -> void:
	var now := int(Time.get_unix_time_from_system())
	for temp: String in temps_of(absolute):
		if now - FileAccess.get_modified_time(temp) > stale_temp_seconds:
			DirAccess.remove_absolute(temp)


## `path`, and its backup when it may be read: always when `path` is there
## (empty or broken, the backup is the last good copy), and when it's missing
## too with `backup_if_missing` - or, without, only when a save of it was cut
## off (see cut_off).
static func _candidates(path: String, backup_if_missing: bool) -> Array[String]:
	var out: Array[String] = [path]
	if backup_if_missing or FileAccess.file_exists(path) or cut_off(path):
		out.append(path + ".bak")
	return out


## Whether the ConfigFile saved at `temp` is all of `config`: there, not empty
## (unless `config` is), reading back with every section and key.
static func _config_written(temp: String, config: ConfigFile) -> bool:
	if not FileAccess.file_exists(temp):
		return false
	var sections := config.get_sections()
	if sections.is_empty():
		return true
	if not _usable(temp, 1 << 40):
		return false
	var back := ConfigFile.new()
	if back.load(temp) != OK or back.get_sections() != sections:
		return false
	for section in sections:
		if back.get_section_keys(section) != config.get_section_keys(section):
			return false
	return true


## The JSON `path` holds, parsed (null when it is missing, empty, bigger than
## `max_bytes` or no JSON) - quietly: JSON.parse_string would log an error
## for each file that won't parse.
static func _parsed(path: String, max_bytes: int) -> Variant:
	if not _usable(path, max_bytes):
		return null
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return null
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


## The first of `candidates` that parses, has a section and passes `complete`; with `allow_cut`, a file that
## doesn't end with a newline (see read_config_or_null) only when none is whole.
static func _read_config(candidates: Array, max_bytes: int, complete: Callable, allow_cut: bool) -> ConfigFile:
	var cut: ConfigFile = null
	for candidate: String in candidates:
		if not _usable(candidate, max_bytes):
			continue
		var text := FileAccess.get_file_as_string(candidate)
		var config := ConfigFile.new()
		if config.parse(text) != OK or config.get_sections().is_empty():
			continue
		if complete.is_valid() and not bool(complete.call(config)):
			continue
		if text.ends_with("\n"):
			return config
		if cut == null:
			cut = config
	return cut if allow_cut else null


## The size of the file at `path`, -1 when it can't be opened.
static func _length_of(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return -1
	var length := file.get_length()
	file.close()
	return length


## The simulated_free_bytes seam: cuts the written `temp` to what the pretend disk still holds (`already`: the
## bytes that were in the file before, which take no more room).
static func _fill_disk(temp: String, already: int = 0) -> void:
	if simulated_free_bytes < 0:
		return
	var bytes := FileAccess.get_file_as_bytes(temp)
	var written := bytes.size() - already
	var kept := mini(written, simulated_free_bytes)
	simulated_free_bytes -= kept
	if kept == written:
		return
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file != null:
		file.store_buffer(bytes.slice(0, already + kept))
		file.close()


static func _usable(path: String, max_bytes: int) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var length := file.get_length()
	file.close()
	return length > 0 and length <= max_bytes


## Adds every file in the folder `source`/`folder` and its subfolders to
## `out`, as paths inside `source`; a .bak counts as its file, temps are left
## out, links are not followed.
static func _files_under(source: String, folder: String, out: Dictionary[String, bool]) -> Error:
	var access := DirAccess.open(source.path_join(folder))
	if access == null:
		return DirAccess.get_open_error()
	access.include_hidden = true
	for file in access.get_files():
		var at := file.rfind(".tmp")
		var rest := file.substr(at + 4) if at >= 0 else "-"
		if rest.is_empty() or rest.is_valid_int() and rest.to_int() >= 0 and not rest.begins_with("+"):
			continue
		out[folder.path_join(file.trim_suffix(".bak"))] = true
	var error := OK
	for sub in access.get_directories():
		if access.is_link(sub):
			continue
		var listed := _files_under(source, folder.path_join(sub), out)
		if error == OK:
			error = listed
	return error


## carry_over()'s copy of one file and its backup, whichever there are.
static func _carry_file(from: String, to: String) -> Error:
	for suffix: String in ["", ".bak"]:
		# One that is the same as the old one is a carry-over cut off half-way.
		if FileAccess.file_exists(to + suffix) and not _same_bytes(from + suffix, to + suffix):
			return OK
	for suffix: String in ["", ".bak"]:
		if not FileAccess.file_exists(from + suffix) or FileAccess.file_exists(to + suffix):
			continue
		var error := _copy_whole(from + suffix, to + suffix)
		if error != OK:
			return error
	return OK


static func _same_bytes(a: String, b: String) -> bool:
	return FileAccess.file_exists(a) and _length_of(a) == _length_of(b) and FileAccess.get_sha256(a) == FileAccess.get_sha256(b)


## Copies `from` to `to` (absolute, not there yet) through a temp, counted
## before it is renamed in.
static func _copy_whole(from: String, to: String) -> Error:
	var length := _length_of(from)
	if length < 0:
		return ERR_FILE_CANT_READ
	var error := DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	if error != OK and error != ERR_ALREADY_EXISTS:
		return error
	var temp := process_temp(to)
	error = DirAccess.copy_absolute(from, temp)
	if error == OK:
		_fill_disk(temp)
		if _length_of(temp) != length:
			error = ERR_FILE_CANT_WRITE
	if error != OK:
		if FileAccess.file_exists(temp):
			DirAccess.remove_absolute(temp)
		return error
	return _replace(to, temp, false, DEFAULT_MAX_BYTES)
