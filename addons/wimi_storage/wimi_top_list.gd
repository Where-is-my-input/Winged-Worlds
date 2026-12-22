class_name WimiTopList
extends RefCounted
## The best results on this machine: the few best of each board (a level, a difficulty, a
## number of rounds), kept in one file.
##
##   var times := WimiTopList.new(WimiUserFiles.path("user://times.json"), "time_ms", true, 5)
##   var rank := times.add("level_3", {"time_ms": 61250, "name": "Ana"})   # 0: the best; -1: not on it
##   for entry in times.top("level_3"): ...
##
## An entry is a Dictionary of the game's with a number to rank it by. Of two equal ones the
## first to come stays ahead. The file is written through WimiStorage (whole or not at all,
## the save before kept as .bak): {"version": 1, "boards": {"<board>": [entry, ...]}}.

## The file; "" keeps the boards in memory only. A test points it at its own folder, then
## calls reload().
var path: String = ""
## The key of an entry's number, and whether the lowest is the best (times) or the highest.
var by: String = "score"
var lowest_first: bool = false
## The most entries a board keeps.
var keep: int = 5
## Another number leaves files saved under the old one unread.
var version: int = 1
## Checks an entry read from the file: `func(entry: Dictionary) -> Dictionary`, {} to leave it
## out. One without its number is left out before. Set it, then call reload().
var clean: Callable = Callable()

var _boards: Dictionary[String, Array] = {}


func _init(file: String, rank_by: String = "score", lowest_is_best: bool = false, most: int = 5) -> void:
	path = file
	by = rank_by
	lowest_first = lowest_is_best
	keep = maxi(most, 1)
	reload()


## A board's entries, the best first: copies. Empty for one never played.
func top(board: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _boards.get(board, []):
		out.append(entry.duplicate(true))
	return out


func boards() -> PackedStringArray:
	return PackedStringArray(_boards.keys())


## The place a result would have, from 0, or -1 when it wouldn't be on the board.
func rank_of(board: String, number: float) -> int:
	var rank := 0
	for entry: Dictionary in _boards.get(board, []):
		var there := float(entry[by])
		if there == number or (there < number) == lowest_first:
			rank += 1
	return rank if rank < keep else -1


## Puts a result on its board, saves, and says its place, from 0; -1 when it isn't good enough
## (and then nothing is written).
func add(board: String, entry: Dictionary) -> int:
	var number: Variant = entry.get(by)
	if not (number is int or number is float) or is_nan(float(number)):
		push_error("WimiTopList: an entry without a number in \"%s\"" % by)
		return -1
	var rank := rank_of(board, float(number))
	if rank < 0:
		return -1
	var entries: Array = _boards.get(board, [])
	entries.insert(rank, entry.duplicate(true))
	if entries.size() > keep:
		entries.resize(keep)
	_boards[board] = entries
	_save()
	return rank


## Forgets a board, or all of them.
func clear(board: String = "") -> void:
	if board.is_empty():
		_boards.clear()
	else:
		_boards.erase(board)
	_save()


## Reads the file again, as the game started afresh would.
func reload() -> void:
	_boards.clear()
	if path.is_empty():
		return
	var data := WimiStorage.read_json_dict(path)
	if data.get("version", -1) != version or not data.get("boards") is Dictionary:
		return
	var saved: Dictionary = data["boards"]
	for board: Variant in saved:
		if board is String and saved[board] is Array:
			var entries := _read(saved[board] as Array)
			if not entries.is_empty():
				_boards[board as String] = entries


## (JSON gives every number as a float: whole ones come back as ints.)
func _read(entries: Array) -> Array:
	var out: Array = []
	for raw: Variant in entries:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		for key: Variant in entry:
			var value: Variant = entry[key]
			if value is float and value == floorf(value as float) and absf(value as float) < 9.0e15:
				entry[key] = int(value)
		if not (entry.get(by) is int or entry.get(by) is float):
			continue
		if clean.is_valid():
			entry = clean.call(entry)
			if entry.is_empty():
				continue
		out.append(entry)
	# (A stable order whatever the file had.)
	var sorted: Array = []
	for entry: Dictionary in out:
		var at := sorted.size()
		while at > 0 and _beats(entry, sorted[at - 1] as Dictionary):
			at -= 1
		sorted.insert(at, entry)
	return sorted.slice(0, keep)


func _beats(one: Dictionary, other: Dictionary) -> bool:
	var a := float(one[by])
	var b := float(other[by])
	return a < b if lowest_first else a > b


func _save() -> void:
	if path.is_empty():
		return
	var error := WimiStorage.write_json(path, {"version": version, "boards": _boards})
	if error != OK:
		push_warning("WimiTopList: %s wasn't saved (%s)" % [path, error_string(error)])
