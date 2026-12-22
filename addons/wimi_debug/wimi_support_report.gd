class_name WimiSupportReport
extends RefCounted
## A diagnostics report a player saves and attaches to a bug report by hand:
## the build, engine and OS, plus whatever the game adds (mode, seeds,
## settings, network counters), with what would identify the player scrubbed
## out. Nothing is uploaded; the player reads it before sharing it.
##
##   var path := WimiSupportReport.save({"mode": mode, "seed": seed, "settings": prefs})
##   OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path))
##
## Scrubbed from every string, key and number in the report: the user data
## folder, the game's folder and the home folder (as "<user data>", "<game
## folder>", "<home>"), and Steam IDs ("<steam id 1>", the same number
## wherever the same ID appears). Persona names, chat and raw packets can't
## be told apart from other text: keep them out of `fields`.

const SCHEMA := 1
const DIRECTORY := "user://support_reports"
## Reports kept in the folder; the oldest go as new ones are saved.
const KEEP := 5
## A report bigger than this isn't saved (a game putting too much in it).
const MAX_BYTES := 16384
const NOTE := "Add what happened, what you expected and the steps to make it happen again before sharing. Nothing is uploaded automatically."
## SteamID64s of individual accounts: 7656119 and ten more digits.
const STEAM_ID_LOW := 76561190000000000
const STEAM_ID_HIGH := 76561199999999999


## The report: schema, build (`build`, else the project's
## application/config/version), engine, OS and its version, locale and debug
## flag, then the game's `fields` (which may replace any of them), then a note
## to the player; all scrubbed.
static func data(fields: Dictionary = {}, build: String = "") -> Dictionary:
	var out := {
		"schema": SCHEMA,
		"build": build if not build.is_empty() else str(ProjectSettings.get_setting("application/config/version", "")),
		"engine": Engine.get_version_info().get("string", ""),
		"os": OS.get_name(),
		"os_version": OS.get_version(),
		"locale": OS.get_locale(),
		"debug": OS.is_debug_build(),
	}
	for key: Variant in fields:
		out[key] = fields[key]
	out["note"] = TranslationServer.translate(NOTE)
	return scrub(out)


## Saves the report (see data) as a new JSON file in `directory` and removes
## the oldest past `keep`. The file's path, or "" when it couldn't be written
## or came out bigger than MAX_BYTES.
static func save(fields: Dictionary = {}, build: String = "", directory: String = DIRECTORY, keep: int = KEEP) -> String:
	var bytes := JSON.stringify(data(fields, build), "\t").to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		return ""
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return ""
	var path := directory.path_join("report_%d_%010d.json" % [int(Time.get_unix_time_from_system()), Time.get_ticks_msec()])
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return ""
	file.store_buffer(bytes)
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		DirAccess.remove_absolute(path + ".tmp")
		return ""
	# The oldest go by name (the time it was saved), never the one just
	# saved: a clock set back would make it look oldest.
	var names: Array[String] = []
	for name in DirAccess.get_files_at(directory):
		if name.begins_with("report_") and name.ends_with(".json") and name != path.get_file():
			names.append(name)
	names.sort()
	while names.size() > maxi(keep, 1) - 1:
		DirAccess.remove_absolute(directory.path_join(names.pop_front()))
	return path


## `value` with private paths and Steam IDs replaced, in strings, dictionary
## keys and numbers, through nested dictionaries, arrays and packed arrays
## (which come out as plain arrays). Each Steam ID becomes "<steam id N>",
## the same N wherever the same ID appears.
static func scrub(value: Variant) -> Variant:
	var context := {
		"paths": _private_paths(),
		"steam_id": RegEx.create_from_string("7656119[0-9]{10}"),
		"ids": {},
	}
	return _scrub(value, context)


static func _scrub(value: Variant, context: Dictionary) -> Variant:
	match typeof(value):
		TYPE_STRING, TYPE_STRING_NAME:
			var text := String(value)
			for pair: Array in (context["paths"] as Array):
				text = text.replacen(String(pair[0]), String(pair[1]))
			var matches := (context["steam_id"] as RegEx).search_all(text)
			var tags: Array[String] = []
			for found in matches:
				tags.append(_tag(found.get_string(), context))
			for i in range(matches.size() - 1, -1, -1):
				text = text.substr(0, matches[i].get_start()) + tags[i] + text.substr(matches[i].get_end())
			return text
		TYPE_INT:
			var number := int(value)
			if number >= STEAM_ID_LOW and number <= STEAM_ID_HIGH:
				return _tag(str(number), context)
			return number
		TYPE_DICTIONARY:
			var out := {}
			var source: Dictionary = value
			for key: Variant in source:
				out[_scrub(key, context)] = _scrub(source[key], context)
			return out
		TYPE_FLOAT:
			# A Steam ID that went through JSON comes back a float, rounded.
			var real := float(value)
			if real >= STEAM_ID_LOW and real <= STEAM_ID_HIGH:
				return _tag(str(int(real)), context)
			return real
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			# Packed arrays come out as plain ones, scrubbed item by item.
			var out: Array = []
			for item: Variant in value:
				out.append(_scrub(item, context))
			return out
	return value


## The placeholder for one Steam ID: the next number for a new one.
static func _tag(id: String, context: Dictionary) -> String:
	var ids: Dictionary = context["ids"]
	if not ids.has(id):
		ids[id] = "<steam id %d>" % (ids.size() + 1)
	return String(ids[id])


## [folder, placeholder] pairs, longest folder first (the user data folder
## sits inside the home folder), each with forward and back slashes.
static func _private_paths() -> Array:
	var found := {
		OS.get_user_data_dir(): "<user data>",
		OS.get_executable_path().get_base_dir(): "<game folder>",
		OS.get_environment("USERPROFILE"): "<home>",
		OS.get_environment("HOME"): "<home>",
	}
	var pairs: Array = []
	for folder: String in found:
		var trimmed := folder.strip_edges().trim_suffix("/").trim_suffix("\\")
		# Too short to be a private folder ("/", "C:"): replacing it would
		# wreck the report.
		if trimmed.length() < 4:
			continue
		pairs.append([trimmed.replace("\\", "/"), found[folder]])
		pairs.append([trimmed.replace("/", "\\"), found[folder]])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return String(a[0]).length() > String(b[0]).length())
	return pairs
