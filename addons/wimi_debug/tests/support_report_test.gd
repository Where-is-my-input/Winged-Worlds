extends WimiTestCase


func test_report_names_the_build_and_holds_the_games_fields() -> void:
	var report := WimiSupportReport.data({"mode": "versus", "seed": 42, "os": "overridden"}, "1.2.3 (abc123)")
	check_eq(report.get("schema"), WimiSupportReport.SCHEMA, "a schema number")
	check_eq(report.get("build"), "1.2.3 (abc123)", "the build given")
	check_eq(report.get("engine"), Engine.get_version_info().get("string"), "the engine version")
	check_eq(report.get("mode"), "versus", "the game's fields")
	check_eq(report.get("seed"), 42, "...as they are")
	check_eq(report.get("os"), "overridden", "a game field may replace a standard one")
	check_has(String(report.get("note", "")), "Nothing is uploaded", "a note to the player")


func test_scrub_hides_private_folders() -> void:
	var data_dir := OS.get_user_data_dir()
	var scrubbed: Variant = WimiSupportReport.scrub({"save": data_dir.path_join("saves/slot_1.json"),
		"windows": data_dir.replace("/", "\\") + "\\logs\\godot.log", "upper": data_dir.to_upper() + "/x"})
	var out: Dictionary = scrubbed
	check_eq(out.get("save"), "<user data>/saves/slot_1.json", "the user data folder, forward slashes")
	check_eq(out.get("windows"), "<user data>\\logs\\godot.log", "...back slashes")
	check_eq(out.get("upper"), "<user data>/x", "...in any case")
	var home := OS.get_environment("USERPROFILE")
	if home.is_empty():
		home = OS.get_environment("HOME")
	if home.length() >= 4:
		var in_home: Variant = WimiSupportReport.scrub(home.path_join("Documents/notes.txt"))
		check(String(in_home).begins_with("<home>"), "the home folder (%s)" % [in_home])
		check(not String(in_home).contains(home), "...gone from the text")


func test_scrub_numbers_steam_ids_consistently() -> void:
	var player := 76561198000000001
	var other := 76561198000000002
	var scrubbed: Variant = WimiSupportReport.scrub({
		"host": player,
		"players": {player: {"ping": 30}, other: {"ping": 80}},
		"log": "kicked %d, then %d rejoined" % [other, player],
		"score": 1500,
		"seed": 12345678901234,
	})
	var out: Dictionary = scrubbed
	check_eq(out.get("host"), "<steam id 1>", "an ID as a number")
	var players: Dictionary = out.get("players", {})
	check_eq(players.size(), 2, "two players stay two, keyed by their placeholders")
	check(players.has("<steam id 1>") and players.has("<steam id 2>"), "the same ID, the same placeholder (%s)" % [players])
	check_eq(out.get("log"), "kicked <steam id 2>, then <steam id 1> rejoined", "IDs inside text")
	check_eq(out.get("score"), 1500, "ordinary numbers stay")
	check_eq(out.get("seed"), 12345678901234, "...big ones too")


func test_save_writes_and_keeps_only_the_newest() -> void:
	var folder := temp_dir().path_join("reports")
	var paths: Array[String] = []
	for i in 4:
		var path := WimiSupportReport.save({"i": i}, "test", folder, 2)
		check(not path.is_empty(), "report %d saved" % i)
		paths.append(path)
		OS.delay_msec(2)  # names carry the time in ms: keep them apart
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(paths[3]))
	check(parsed is Dictionary and (parsed as Dictionary).get("i") == 3.0, "the file is the report, as JSON")
	var left := DirAccess.get_files_at(folder)
	check_eq(left.size(), 2, "only the newest two are kept (%s)" % [left])
	check(FileAccess.file_exists(paths[3]) and FileAccess.file_exists(paths[2]), "...the two saved last")
	check(not FileAccess.file_exists(paths[0]), "...the oldest removed")


func test_an_oversized_report_is_not_saved() -> void:
	var folder := temp_dir().path_join("big")
	var path := WimiSupportReport.save({"dump": "x".repeat(WimiSupportReport.MAX_BYTES)}, "", folder)
	check_eq(path, "", "too big: nothing saved")
	check(not DirAccess.dir_exists_absolute(folder) or DirAccess.get_files_at(folder).is_empty(), "...and no file left")


func test_scrub_reaches_packed_arrays_and_floats() -> void:
	var data_dir := OS.get_user_data_dir()
	var args: Variant = WimiSupportReport.scrub(PackedStringArray(["--path", data_dir.path_join("x")]))
	check(args is Array and (args as Array)[1] == "<user data>/x", "a PackedStringArray's text (%s)" % [args])
	var ids: Variant = WimiSupportReport.scrub(PackedInt64Array([76561198000000001, 7]))
	check(ids is Array and (ids as Array)[0] == "<steam id 1>" and (ids as Array)[1] == 7, "a PackedInt64Array's IDs (%s)" % [ids])
	var parsed: Variant = WimiSupportReport.scrub({"host": 76561198000000001.0, "ratio": 0.5})
	check_eq((parsed as Dictionary).get("host"), "<steam id 1>", "a Steam ID that came back from JSON as a float")
	check_eq((parsed as Dictionary).get("ratio"), 0.5, "ordinary floats stay")


func test_save_never_prunes_the_report_it_just_wrote() -> void:
	var folder := temp_dir().path_join("clock")
	DirAccess.make_dir_recursive_absolute(folder)
	# A report from a clock that was later set back: its name sorts newest.
	var future := folder.path_join("report_9999999999_0000000000.json")
	FileAccess.open(future, FileAccess.WRITE).close()
	var path := WimiSupportReport.save({}, "", folder, 1)
	check(FileAccess.file_exists(path), "the report just saved is kept")
	check(not FileAccess.file_exists(future), "...and the other goes, keep being 1")
