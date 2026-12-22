extends WimiTestCase


func test_appends_read_back_in_order() -> void:
	var path := temp_dir().path_join("logs/attempts.jsonl")
	check_eq(WimiJsonLines.append(path, {"word": "ねこ", "ok": true}), OK, "the first append creates the file and its folder")
	check_eq(WimiJsonLines.append(path, {"word": "いぬ", "ok": false}), OK, "a second append")
	check_eq(WimiJsonLines.append(path, [1, 2]), OK, "any JSON value")
	var entries := WimiJsonLines.read(path)
	check_eq(entries.size(), 3, "three entries")
	check_eq((entries[0] as Dictionary).get("word"), "ねこ", "oldest first, text kept")
	check_eq((entries[1] as Dictionary).get("ok"), false, "the second as written")
	check_eq(entries[2], [1.0, 2.0], "the array as written")
	check_eq(FileAccess.get_file_as_string(path).count("\n"), 3, "one line per entry")


func test_last_reads_only_the_newest() -> void:
	var path := temp_dir().path_join("events.jsonl")
	for i in 10:
		WimiJsonLines.append(path, {"i": i})
	var newest := WimiJsonLines.read(path, 3)
	check_eq(newest.size(), 3, "three asked, three read")
	check_eq((newest[0] as Dictionary).get("i"), 7.0, "the newest three, oldest of them first")
	check_eq((newest[2] as Dictionary).get("i"), 9.0, "the last written comes last")


func test_a_torn_line_costs_only_itself() -> void:
	var path := temp_dir().path_join("torn.jsonl")
	WimiJsonLines.append(path, {"kept": 1})
	# A game killed mid-append: half a line, no newline.
	var file := FileAccess.open(path, FileAccess.READ_WRITE)
	file.seek_end()
	file.store_string("{\"half\": ")
	file.close()
	WimiJsonLines.append(path, {"kept": 2})
	var entries := WimiJsonLines.read(path)
	check_eq(entries.size(), 2, "the torn line is skipped, nothing else lost")
	check_eq((entries[1] as Dictionary).get("kept"), 2.0, "the append after it starts a line of its own")


func test_missing_file_reads_empty() -> void:
	check(WimiJsonLines.read(temp_dir().path_join("none.jsonl")).is_empty(), "no file, no entries")
