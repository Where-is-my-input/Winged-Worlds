extends WimiTestCase
## WimiSteamLobbies: what a host puts on its lobby, and how lobbies found on
## Steam are checked and cleaned before a list shows or joins them. Every
## Steamworks developer shares Spacewar's AppID, so the list has to throw out
## other games' lobbies and other builds' sessions on its own. And WimiJoinCodes.
## Ported from sTRAINded tests/unit/test_steam_lobbies.gd and Babelteca
## tests/test_net_protocol.gd (test_steam_lobby_checks).

var config: WimiNetConfig


func before_each() -> void:
	config = WimiNetConfig.new()
	config.game_tag = "TrainGame"
	config.protocol_version = 7
	config.max_players = 32


func _lobby(id: Variant, data: Dictionary, friend: bool = false, friend_name: String = "") -> Dictionary:
	return {"id": id, "friend": friend, "friend_name": friend_name, "data": data}


func _ours(host: String = "Ana", players: int = 2) -> Dictionary:
	return WimiSteamLobbies.host_data(config, host, "Rolling Plains", players)


func _other_build() -> WimiNetConfig:
	var other: WimiNetConfig = config.duplicate()
	other.protocol_version = config.protocol_version - 1
	return other


func test_host_data_carries_the_tag_protocol_and_counts() -> void:
	var data := WimiSteamLobbies.host_data(config, "Ana", "Rolling Plains", 3)
	check_eq(data[WimiSteamLobbies.KEY_GAME], "TrainGame", "the game tag")
	check_eq(data[WimiSteamLobbies.KEY_PROTOCOL], "7", "the protocol, as text")
	check_eq(data[WimiSteamLobbies.KEY_HOST], "Ana", "the host")
	check_eq(data[WimiSteamLobbies.KEY_WORLD], "Rolling Plains", "the world")
	check_eq(data[WimiSteamLobbies.KEY_PLAYERS], "3", "players")
	check_eq(data[WimiSteamLobbies.KEY_MAX], "32", "max from the config")
	check_eq(data[WimiSteamLobbies.KEY_STATE], WimiSteamLobbies.STATE_OPEN, "open")
	check(not data.has(WimiSteamLobbies.KEY_CODE), "no code unless given")
	var coded := WimiSteamLobbies.host_data(config, "Ana", "", 1, 8, false, "482913")
	check_eq(coded[WimiSteamLobbies.KEY_CODE], "482913", "a join code")
	check_eq(coded[WimiSteamLobbies.KEY_STATE], WimiSteamLobbies.STATE_CLOSED, "closed")
	check_eq(coded[WimiSteamLobbies.KEY_MAX], "8", "an explicit max")


func test_refusal_names_what_is_wrong_with_a_lobby() -> void:
	check_eq(WimiSteamLobbies.refusal(_ours(), config), "", "our own open session can be joined")
	var other_game := _ours()
	other_game[WimiSteamLobbies.KEY_GAME] = "SomeoneElsesSpacewarTest"
	check_eq(WimiSteamLobbies.refusal(other_game, config), config.text("lobby_wrong_game"), "another game")
	check_eq(WimiSteamLobbies.refusal({}, config), config.text("lobby_wrong_game"), "no data at all")
	check_eq(WimiSteamLobbies.refusal(_ours(), _other_build()), config.text("lobby_wrong_version"), "another version")
	var no_protocol := _ours()
	no_protocol[WimiSteamLobbies.KEY_PROTOCOL] = "seven"
	check_eq(WimiSteamLobbies.refusal(no_protocol, config), config.text("lobby_wrong_version"), "a protocol that isn't one")
	var closed := _ours()
	closed[WimiSteamLobbies.KEY_STATE] = WimiSteamLobbies.STATE_CLOSED
	check_eq(WimiSteamLobbies.refusal(closed, config), config.text("lobby_closed"), "ended")
	var not_text := _ours()
	not_text[WimiSteamLobbies.KEY_GAME] = 42
	check_ne(WimiSteamLobbies.refusal(not_text, config), "", "a tag that isn't text")


func test_refusal_texts_come_from_the_config() -> void:
	config.texts["lobby_closed"] = "Gone, sorry."
	var closed := _ours()
	closed[WimiSteamLobbies.KEY_STATE] = WimiSteamLobbies.STATE_CLOSED
	check_eq(WimiSteamLobbies.refusal(closed, config), "Gone, sorry.", "an overridden text")


func test_listable_keeps_only_this_builds_open_sessions() -> void:
	var other_game := _ours("Bob")
	other_game[WimiSteamLobbies.KEY_GAME] = "Spacewar"
	var old_build := WimiSteamLobbies.host_data(_other_build(), "Cid", "Old", 1)
	var closed := _ours("Dee")
	closed[WimiSteamLobbies.KEY_STATE] = WimiSteamLobbies.STATE_CLOSED
	var raw := [_lobby(1, _ours("Ana")), _lobby(2, other_game), _lobby(3, old_build), _lobby(4, closed),
		"not a lobby", _lobby("5", _ours()), _lobby(-6, _ours()), {"id": 7, "data": "nope"}]
	var listed := WimiSteamLobbies.listable(raw, config)
	check_eq(listed.size(), 1, "only Ana's session is ours, open and on this protocol")
	if listed.size() == 1:
		check_eq(listed[0]["id"], 1, "its id")
		check_eq(listed[0]["host"], "Ana", "its host")
		check_eq(listed[0]["world"], "Rolling Plains", "its world")
		check_eq(listed[0]["players"], 2, "its players")
		check_eq(listed[0]["max"], 32, "its max")


func test_listable_puts_friends_first_and_lists_a_lobby_once() -> void:
	var raw := [_lobby(10, _ours("Zed")), _lobby(11, _ours("Amy")), _lobby(12, _ours("Max"), true, "Max"),
		_lobby(11, _ours("Amy"))]
	var listed := WimiSteamLobbies.listable(raw, config)
	check_eq(listed.size(), 3, "a lobby found twice is listed once")
	check_eq(listed[0]["id"], 12, "a friend's session comes first")
	check(bool(listed[0]["friend"]), "marked as a friend's")
	check_eq(listed[1]["host"], "Amy", "then the rest by host name")
	check_eq(listed[2]["host"], "Zed", "last")


func test_listable_caps_the_list() -> void:
	var raw: Array = []
	for i in config.max_listed + 10:
		raw.append(_lobby(i + 1, _ours("Host %03d" % i)))
	check_eq(WimiSteamLobbies.listable(raw, config).size(), config.max_listed, "at most max_listed")


func test_clean_entry_keeps_numbers_in_range_and_reads_extras() -> void:
	var data := _ours()
	data[WimiSteamLobbies.KEY_PLAYERS] = "9999"
	data[WimiSteamLobbies.KEY_MAX] = "32"
	check_eq(WimiSteamLobbies.clean_entry(_lobby(1, data), config)["players"], 32, "players held to max")
	data[WimiSteamLobbies.KEY_PLAYERS] = "lots"
	check_eq(WimiSteamLobbies.clean_entry(_lobby(1, data), config)["players"], 0, "players that aren't a number")
	config.extra_lobby_keys = PackedStringArray(["mode"])
	data["mode"] = "Co" + String.chr(0x202E) + "op"
	var entry := WimiSteamLobbies.clean_entry(_lobby(1, data), config)
	check_eq((entry["extra"] as Dictionary).get("mode"), "Co op", "an extra key, cleaned")
	data[WimiSteamLobbies.KEY_CODE] = "12345x"
	check_eq(WimiSteamLobbies.clean_entry(_lobby(1, data), config)["code"], "", "a code that isn't one")
	data[WimiSteamLobbies.KEY_CODE] = "482913"
	check_eq(WimiSteamLobbies.clean_entry(_lobby(1, data), config)["code"], "482913", "a code")


func test_a_blank_host_name_falls_back_to_the_friend_or_someone() -> void:
	var data := _ours(String.chr(0x3164) + String.chr(0x3164))
	check_eq(WimiSteamLobbies.clean_entry(_lobby(1, data, true, "Max"), config)["host"], "Max", "the friend's name")
	check_eq(WimiSteamLobbies.clean_entry(_lobby(1, data), config)["host"], config.text("lobby_someone"), "someone")


func test_clean_text_drops_what_draws_nothing_or_turns_text_round() -> void:
	check_eq(WimiSteamLobbies.clean_text("  Ana  ", 24), "Ana", "edges trimmed")
	check_eq(WimiSteamLobbies.clean_text("A" + String.chr(0x202E) + "na", 24), "A na", "a right-to-left override is dropped")
	check_eq(WimiSteamLobbies.clean_text("Bo" + String.chr(0x200B) + "b", 24), "Bo b", "a zero-width space is dropped")
	check_eq(WimiSteamLobbies.clean_text("line\nbreak", 24), "line break", "a line break is a space")
	check_eq(WimiSteamLobbies.clean_text(String.chr(0x2800) + String.chr(0x3164), 24), "", "blank fillers make no name")
	check_eq(WimiSteamLobbies.clean_text("x" + String.chr(0xE000) + "y", 24), "x y", "private use is dropped")
	var e := "e" + String.chr(0x0301)
	check_eq(WimiSteamLobbies.clean_text(e + String.chr(0x0301) + String.chr(0x0301) + String.chr(0x0301), 24),
		e + String.chr(0x0301), "at most two marks on a letter")
	check_eq(WimiSteamLobbies.clean_text(String.chr(0x0301) + "a", 24), "a", "no mark on nothing")
	check_eq(WimiSteamLobbies.clean_text("abcdefghij", 4), "abcd", "cut to length")
	check_eq(WimiSteamLobbies.clean_text(42, 24), "", "not a string is nothing")
	check_eq(WimiSteamLobbies.clean_text("a" + String.chr(0x202e) + "b" + String.chr(1) + "c   d", 24), "a b c d",
		"hidden runs and repeated spaces become one space")
	check_eq(WimiSteamLobbies.clean_text("x".repeat(1000), 2000).length(), WimiSteamLobbies.READ_LIMIT,
		"only READ_LIMIT is read")


func test_describe_reads_as_one_line() -> void:
	var entry := WimiSteamLobbies.clean_entry(_lobby(1, _ours("Ana", 2), true, "Ana"), config)
	check_eq(WimiSteamLobbies.describe(entry, config), "Ana  ·  Rolling Plains  ·  2/32  ·  friend", "one line")


func test_connect_strings_and_launch_arguments_name_the_lobby() -> void:
	var id := 109775241234567890
	check_eq(WimiSteamLobbies.connect_string(id), "+connect_lobby %d" % id, "connect string")
	check_eq(WimiSteamLobbies.lobby_from_connect(WimiSteamLobbies.connect_string(id)), id, "round trip")
	check_eq(WimiSteamLobbies.lobby_from_args(PackedStringArray(["--foo", "+connect_lobby", str(id)])), id, "from args")
	check_eq(WimiSteamLobbies.lobby_from_args(PackedStringArray(["+connect_lobby"])), 0, "no id after it")
	check_eq(WimiSteamLobbies.lobby_from_args(PackedStringArray(["+connect_lobby", "abc"])), 0, "not a number")
	check_eq(WimiSteamLobbies.lobby_from_args(PackedStringArray(["+connect_lobby", "-5"])), 0, "negative")
	check_eq(WimiSteamLobbies.lobby_from_connect(""), 0, "empty")


func test_join_codes_are_made_read_and_shown() -> void:
	for i in 20:
		var code := WimiJoinCodes.make()
		check(WimiJoinCodes.is_code(code) and not WimiJoinCodes.is_plain(code), "a fresh code is six digits, no run")
	check(WimiJoinCodes.is_plain("000000") and WimiJoinCodes.is_plain("123456") and WimiJoinCodes.is_plain("987654"),
		"runs are plain")
	check(not WimiJoinCodes.is_plain("482913"), "a code is not")
	check_eq(WimiJoinCodes.from_text(" 482 913 "), "482913", "spaces")
	check_eq(WimiJoinCodes.from_text("482-913"), "482913", "a dash")
	check_eq(WimiJoinCodes.from_text("482.913"), "482913", "a dot")
	check_eq(WimiJoinCodes.from_text(String.chr(0xFF14) + "82913"), "482913", "a full-width digit")
	check_eq(WimiJoinCodes.from_text("48291"), "", "too short")
	check_eq(WimiJoinCodes.from_text("48291x"), "", "a letter")
	check_eq(WimiJoinCodes.from_text(482913), "", "not text")
	check_eq(WimiJoinCodes.shown("482913"), "482 913", "shown to be read out")


func test_a_code_search_picks_one_session() -> void:
	var with_code := WimiSteamLobbies.host_data(config, "Ana", "", 1, -1, true, "482913")
	var same_code_old := WimiSteamLobbies.host_data(_other_build(), "Old", "", 1, -1, true, "482913")
	var other_code := WimiSteamLobbies.host_data(config, "Bob", "", 1, -1, true, "111222")
	var found := WimiJoinCodes.match_lobbies("482913", [_lobby(1, with_code), _lobby(2, other_code)], config)
	check_eq(found["kind"], "lobby", "one session has it")
	check_eq((found["entry"] as Dictionary).get("id"), 1, "Ana's")
	check_eq(WimiJoinCodes.match_lobbies("482913", [_lobby(1, with_code), _lobby(3, with_code.duplicate())], config)["kind"],
		"several", "two have it: none is picked")
	check_eq(WimiJoinCodes.match_lobbies("482913", [_lobby(4, same_code_old)], config)["kind"], "version",
		"only another build has it")
	check_eq(WimiJoinCodes.match_lobbies("482913", [_lobby(2, other_code)], config)["kind"], "none", "nobody has it")
	check_eq(WimiJoinCodes.match_lobbies("bad", [_lobby(1, with_code)], config)["kind"], "none", "not a code")
