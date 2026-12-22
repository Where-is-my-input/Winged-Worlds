class_name WimiSteamBans
extends RefCounted
## The Steam accounts a host has banned from its sessions: turned away at the
## door of every session this PC hosts on Steam (WimiNetSession.bans), and
## their connections closed before they can claim a peer id
## (WimiSteamService.refuse_accounts).
##
## Bounded: MAX_BANS at most, the oldest let go of first, so a flood of bans
## can't grow the list without end; a file bigger than MAX_FILE_BYTES (never
## one this wrote) isn't read at all. Saved atomically through WimiStorage.
##
##   var bans := WimiSteamBans.new("user://steam_bans.json")
##   bans.load_file()
##   session.bans = bans
##   if bans.add(steam_id): bans.save()

const MAX_BANS := 1000
## A list of MAX_BANS is about 50 KB: a file past this was never the game's.
const MAX_FILE_BYTES := 262144
## The longest a Steam ID may be written, digits (a 64-bit number has 19).
const MAX_ID_DIGITS := 19
## The file's own version, for a later change of shape.
const VERSION := 1

## Steam ID -> when it was banned (Unix seconds).
var banned: Dictionary = {}
## The file this list is read from and written to; "" keeps it in memory.
var path: String = ""
## How save() writes the file (see WimiStorage.write_json). `keep_backup`: the
## list it replaces is kept as `<path>.bak`, which read() falls back to when the
## file is lost or broken. `sort_keys`: each object's keys in order, as Godot's
## own JSON.stringify writes them unless told not to, for a game whose ban file
## must stay byte for byte what its own code wrote before it moved onto this.
var keep_backup: bool = true
var sort_keys: bool = false


func _init(file: String = "") -> void:
	path = file


## Whether `steam_id` is banned.
func has(steam_id: int) -> bool:
	return steam_id > 0 and banned.has(steam_id)


func size() -> int:
	return banned.size()


## Bans `steam_id` as of `at` (Unix seconds; now if 0). False if it was banned
## already, or is no Steam ID. With MAX_BANS already, the oldest goes.
func add(steam_id: int, at: int = 0) -> bool:
	if steam_id <= 0 or banned.has(steam_id):
		return false
	banned[steam_id] = at if at > 0 else int(Time.get_unix_time_from_system())
	while banned.size() > MAX_BANS:
		banned.erase(_oldest())
	return true


## Lifts the ban on `steam_id`. False if it wasn't banned.
func remove(steam_id: int) -> bool:
	return steam_id > 0 and banned.erase(steam_id)


## Reads the list from `path`: nothing for a file that isn't there, can't be
## read, or isn't one (see read).
func load_file() -> void:
	banned = read(path)


## Writes the list to `path`, whole and atomically: OK, or why not.
func save() -> Error:
	if path.is_empty():
		return ERR_FILE_BAD_PATH
	var ids: Array = banned.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		return int(banned[a]) < int(banned[b]) or (int(banned[a]) == int(banned[b]) and a < b))
	var entries: Array = []
	for id: int in ids:
		# As a string: JSON's numbers would round a 64-bit id.
		entries.append({"steam": str(id), "at": int(banned[id])})
	return WimiStorage.write_json(path, {"version": VERSION, "bans": entries}, "\t", keep_backup, sort_keys)


## The bans in the file at `from` (or its backup): {Steam ID: Unix seconds},
## MAX_BANS of the newest at most. Whatever in it isn't a ban (a number for an
## id, letters, a negative one, one too long) is left out; a file too big, or
## not JSON, is none at all.
static func read(from: String) -> Dictionary:
	var out := {}
	if from.is_empty():
		return out
	var parsed: Variant = WimiStorage.read_json(from, MAX_FILE_BYTES)
	var entries: Variant = (parsed as Dictionary).get("bans") if parsed is Dictionary else null
	if not entries is Array:
		return out
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var id := steam_id_of((entry as Dictionary).get("steam"))
		if id <= 0:
			continue
		var at: Variant = (entry as Dictionary).get("at")
		out[id] = int(at) if typeof(at) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(at)) and float(at) > 0.0 else 0
	while out.size() > MAX_BANS:
		var oldest := -1
		for id: int in out:
			if oldest < 0 or int(out[id]) < int(out[oldest]):
				oldest = id
		out.erase(oldest)
	return out


## A Steam ID as the file writes it (digits alone, MAX_ID_DIGITS at most), or 0
## for anything else.
static func steam_id_of(raw: Variant) -> int:
	if not raw is String:
		return 0
	var text: String = raw
	if text.is_empty() or text.length() > MAX_ID_DIGITS:
		return 0
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 48 or c > 57:
			return 0
	var id := text.to_int()
	return id if id > 0 else 0


## The Steam ID banned first.
func _oldest() -> int:
	var oldest := -1
	for id: int in banned:
		if oldest < 0 or int(banned[id]) < int(banned[oldest]) \
				or (int(banned[id]) == int(banned[oldest]) and id < oldest):
			oldest = id
	return oldest
