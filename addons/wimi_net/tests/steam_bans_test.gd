extends WimiTestCase
## WimiSteamBans: a bounded list of banned Steam accounts, saved atomically.
## Ported from UnsTRUCK scripts/net/steam_bans.gd's behaviour.


func test_add_has_remove() -> void:
	var bans := WimiSteamBans.new()
	check(bans.add(76561197960287930, 100), "banned")
	check(not bans.add(76561197960287930), "only once")
	check(not bans.add(0) and not bans.add(-3), "no Steam ID, no ban")
	check(bans.has(76561197960287930), "has it")
	check(not bans.has(5), "not another")
	check(bans.remove(76561197960287930), "lifted")
	check(not bans.remove(76561197960287930), "only once")
	check_eq(bans.size(), 0, "empty again")
	check_eq(bans.save(), ERR_FILE_BAD_PATH, "a list without a file saves nowhere")


func test_the_list_is_bounded_and_drops_the_oldest() -> void:
	var bans := WimiSteamBans.new()
	for i in WimiSteamBans.MAX_BANS + 5:
		bans.add(1000 + i, 10 + i)
	check_eq(bans.size(), WimiSteamBans.MAX_BANS, "at most MAX_BANS")
	check(not bans.has(1000) and not bans.has(1004), "the oldest went")
	check(bans.has(1005) and bans.has(1000 + WimiSteamBans.MAX_BANS + 4), "the newest stayed")


func test_save_and_load_round_trip() -> void:
	var path := temp_dir().path_join("bans.json")
	var bans := WimiSteamBans.new(path)
	bans.add(76561197960287930, 1700000000)
	bans.add(76561197960287931, 1700000001)
	check_eq(bans.save(), OK, "saved")
	var again := WimiSteamBans.new(path)
	again.load_file()
	check_eq(again.banned, {76561197960287930: 1700000000, 76561197960287931: 1700000001},
		"64-bit ids survive JSON as strings")
	bans.add(76561197960287932, 1700000002)
	bans.save()
	check(FileAccess.file_exists(path + ".bak"), "the previous list is kept as a backup")


func test_a_file_that_isnt_a_ban_list_reads_as_none() -> void:
	var path := temp_dir().path_join("odd.json")
	WimiStorage.write_json(path, {"bans": [{"steam": "123", "at": 5}, {"steam": 456}, {"steam": "12a"},
		{"steam": "-7"}, {"steam": "1".repeat(25)}, "nope", {"steam": "789", "at": "soon"}]})
	check_eq(WimiSteamBans.read(path), {123: 5, 789: 0}, "only real bans are read")
	var big := temp_dir().path_join("big.json")
	WimiStorage.write_text(big, "[" + "1,".repeat(WimiSteamBans.MAX_FILE_BYTES >> 1) + "1]")
	check(WimiSteamBans.read(big).is_empty(), "a file too big is not read")
	check(WimiSteamBans.read(temp_dir().path_join("missing.json")).is_empty(), "a missing file is no bans")
	check_eq(WimiSteamBans.steam_id_of("76561197960287930"), 76561197960287930, "digits")
	check_eq(WimiSteamBans.steam_id_of(76561197960287930), 0, "a number is not how the file writes one")


func test_sort_keys_writes_what_json_stringify_writes() -> void:
	var path := temp_dir().path_join("sorted.json")
	var bans := WimiSteamBans.new(path)
	bans.sort_keys = true
	bans.add(76561197960287931, 1700000001)
	bans.add(76561197960287930, 1700000000)
	check_eq(bans.save(), OK, "saved")
	var entries := [{"steam": "76561197960287930", "at": 1700000000}, {"steam": "76561197960287931", "at": 1700000001}]
	check_eq(FileAccess.get_file_as_string(path), JSON.stringify({"version": 1, "bans": entries}, "\t"),
		"byte for byte what a game's own JSON.stringify(data, \"\\t\") wrote: keys in order, oldest ban first")
	bans.sort_keys = false
	bans.save()
	check_eq(FileAccess.get_file_as_string(path), JSON.stringify({"version": 1, "bans": entries}, "\t", false),
		"by default the keys as given, as before")
	var again := WimiSteamBans.new(path)
	again.load_file()
	check_eq(again.banned, bans.banned, "either reads back the same")


func test_keep_backup_off_leaves_no_backup() -> void:
	var path := temp_dir().path_join("no_backup.json")
	var bans := WimiSteamBans.new(path)
	bans.keep_backup = false
	bans.add(76561197960287930, 1700000000)
	bans.save()
	bans.add(76561197960287931, 1700000001)
	check_eq(bans.save(), OK, "saved again")
	check(not FileAccess.file_exists(path + ".bak"), "no backup kept")
	check(not FileAccess.file_exists(path + ".tmp"), "nothing half written left")
	check_eq(WimiSteamBans.read(path).size(), 2, "the new list written whole")
