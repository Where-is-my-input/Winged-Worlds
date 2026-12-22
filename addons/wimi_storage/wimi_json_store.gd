@tool
class_name WimiJsonStore
extends RefCounted
## A versioned JSON document on disk (progress, records, profiles), saved
## atomically through WimiStorage.
##
## The file holds {"version": <int>, "data": {...}}. Loading an older version
## runs `migrate`; a file from a newer build is refused (and never
## overwritten) so a downgrade cannot destroy a player's save.
##
##   var store := WimiJsonStore.new("user://progress.json", 2)
##   store.migrate = func(data: Dictionary, from: int) -> Dictionary:
##       if from < 2: data["stars"] = {}
##       return data
##   store.read()
##   store.set_value("coins", 10)
##   store.write()
##
## An empty `path` keeps everything in memory (handy in tests).

## Where the document lives; "" disables disk IO.
var path: String
## The version this build writes.
var version: int
## The document's contents.
var data: Dictionary = {}
## `func(data: Dictionary, from_version: int) -> Dictionary`, run when an
## older file is loaded. Without it older files load unchanged.
var migrate: Callable
## Why the last read() or write() failed, or "".
var last_error := ""
## True after read() met a file from a newer version; write() then refuses.
var read_only := false


func _init(p_path: String = "", p_version: int = 1) -> void:
	path = p_path
	version = p_version


## Reads the document, or its backup when the file isn't one (it won't parse, or
## has no "data"). Returns true when it loaded or no file exists yet (data is
## then {}); false on a corrupt or newer file (data stays {}).
func read() -> bool:
	data = {}
	last_error = ""
	read_only = false
	if path == "" or not WimiStorage.exists(path):
		return true
	var doc := _document(path)
	if doc.is_empty():
		doc = _document(path + ".bak")
	if doc.is_empty():
		last_error = "unreadable file"
		return false
	var file_version := int(doc.get("version", 0))
	if file_version > version:
		last_error = "file is from a newer version (%d > %d)" % [file_version, version]
		read_only = true
		return false
	data = doc["data"]
	if file_version < version and migrate.is_valid():
		data = migrate.call(data, file_version)
	return true


## Writes the document. Returns false (with last_error) when it could not. A
## file that isn't a document never becomes the backup.
func write() -> bool:
	last_error = ""
	if path == "":
		return true
	if read_only:
		last_error = "refusing to overwrite a newer file"
		return false
	var error := WimiStorage.write_text(path, JSON.stringify({"version": version, "data": data}, "", false),
			not _document(path).is_empty())
	if error != OK:
		last_error = error_string(error)
		return false
	return true


func get_value(key: String, default: Variant = null) -> Variant:
	return data.get(key, default)


func set_value(key: String, value: Variant) -> void:
	data[key] = value


func has_value(key: String) -> bool:
	return data.has(key)


## Clears the data and deletes the file and its backup.
func erase() -> void:
	data = {}
	read_only = false
	if path != "":
		WimiStorage.delete(path)


## The document the file at `at` holds, {} when there is none: no file, one
## that won't parse, or JSON of another shape (a file cleared to `{}`). Only
## that file: never its backup.
static func _document(at: String) -> Dictionary:
	var parsed: Variant = WimiStorage._parsed(at, WimiStorage.DEFAULT_MAX_BYTES)
	if parsed is Dictionary and (parsed as Dictionary).get("data") is Dictionary:
		return parsed
	return {}
