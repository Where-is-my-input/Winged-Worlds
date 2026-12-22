extends WimiTestCase
## WimiTopList: the few best of each board, over a restart, a cut-off save and a file that
## somebody edited.

static var _number: int = 0
var _path: String = ""


func before_each() -> void:
	_number += 1
	_path = temp_dir().path_join("top_%d.json" % _number)


func _times() -> WimiTopList:
	return WimiTopList.new(_path, "ms", true, 3)


func _numbers(list: WimiTopList, board: String) -> Array:
	return list.top(board).map(func(entry: Dictionary) -> int: return entry[list.by])


func _write(text: String) -> void:
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_the_best_few_and_their_places() -> void:
	var list := _times()
	check_eq(list.top("a"), [] as Array[Dictionary], "none yet")
	var places: Array[int] = []
	for ms: int in [500, 300, 400, 450, 600, 100]:
		places.append(list.add("a", {"ms": ms, "who": "Ana"}))
	check_eq(places, [0, 0, 1, 2, -1, 0] as Array[int], "each one's place as it came")
	check_eq(_numbers(list, "a"), [100, 300, 400], "the three quickest")
	check_eq([list.rank_of("a", 350), list.rank_of("a", 900), list.rank_of("b", 900)], [2, -1, 0], "where one would be")
	list.add("b", {"ms": 7})
	list.top("a")[0]["ms"] = 9
	check_eq([_numbers(_times(), "a"), _numbers(_times(), "b")], [[100, 300, 400], [7]], "the same after a restart, whatever was done to a copy")
	check_eq(_times().top("a")[0], {"ms": 100, "who": "Ana"}, "whole numbers still whole")


func test_the_highest_first() -> void:
	var list := WimiTopList.new(_path, "score", false, 2)
	for score: float in [1.5, 9.0, 4.25]:
		list.add("a", {"score": score})
	check_eq(list.top("a").map(func(entry: Dictionary) -> float: return entry["score"]), [9.0, 4.25], "for points")


func test_of_two_equal_the_first_stays_ahead() -> void:
	var list := _times()
	for who: String in ["Ana", "Bia", "Caio", "Davi"]:
		list.add("a", {"ms": 5, "who": who})
	var names := func(from: WimiTopList) -> Array: return from.top("a").map(func(entry: Dictionary) -> String: return entry["who"])
	check_eq(names.call(list), ["Ana", "Bia", "Caio"], "first come, first ranked")
	check_eq(names.call(_times()), ["Ana", "Bia", "Caio"], "read back too")


func test_a_file_that_was_cut_off_or_edited() -> void:
	var list := _times()
	list.add("a", {"ms": 30})
	list.add("a", {"ms": 20})
	_write("{\"version\": 1, \"boards\": {\"a\": [{\"ms")
	check_eq(_numbers(_times(), "a"), [30], "cut off: the save before it")
	_write(JSON.stringify({"version": 1, "boards": {"a": [{"ms": 50}, "x", {"who": "nobody"}, {"ms": 10}, {"ms": "3"}, {"ms": 40}, {"ms": 20}], "b": "no board"}}))
	check_eq(_numbers(_times(), "a"), [10, 20, 40], "put in order, the rest left out")
	check_eq(_times().top("b"), [] as Array[Dictionary], "no list, no board")
	_write(JSON.stringify({"version": 2, "boards": {"a": [{"ms": 50}]}}))
	check_eq(_times().top("a"), [] as Array[Dictionary], "another version isn't read")


func test_the_games_own_check_and_forgetting() -> void:
	_write(JSON.stringify({"version": 1, "boards": {"a": [{"ms": 5}, {"ms": -1}], "b": [{"ms": 8}]}}))
	var list := _times()
	list.clean = func(entry: Dictionary) -> Dictionary:
		return {"ms": entry["ms"], "misses": entry.get("misses", 0)} if int(entry["ms"]) > 0 else {}
	list.reload()
	check_eq(list.top("a"), [{"ms": 5, "misses": 0}] as Array[Dictionary], "mended or left out")
	list.clear("a")
	check_eq(_times().boards(), PackedStringArray(["b"]), "one board forgotten")
	list.clear()
	check_eq(_times().boards(), PackedStringArray(), "all of them")


func test_an_entry_without_its_number() -> void:
	check_eq(_times().add("a", {"who": "Ana"}), -1, "is no result")
	check(not FileAccess.file_exists(_path), "and nothing is written")


func test_without_a_file_it_is_kept_in_memory() -> void:
	var list := WimiTopList.new("", "ms", true)
	check_eq(list.add("a", {"ms": 5}), 0, "on its board")
	list.reload()
	check_eq(list.top("a"), [] as Array[Dictionary], "until the game closes")
