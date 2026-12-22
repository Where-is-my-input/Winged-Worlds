extends "res://addons/wimi_net/tests/net_case.gd"
## WimiLanFinder: an open game is heard on the network, with whatever else is said there
## left out. All on this PC, as every test run.

var _port: int = 0


func before_each() -> void:
	_port = free_port()


func _finder(config: WimiNetConfig, session: WimiNetSession = null) -> WimiLanFinder:
	var finder := WimiLanFinder.new()
	finder.config = config
	finder.session = session
	finder.port = _port
	add_node(finder)
	return finder


## Said to whoever looks, as another program might.
func _say(what: Variant) -> void:
	var peer := PacketPeerUDP.new()
	peer.set_dest_address("127.0.0.1", _port)
	peer.put_packet((what as String if what is String else JSON.stringify(what)).to_utf8_buffer())


func test_an_open_game_is_found_and_joined() -> void:
	var host := make_side("Ana")
	var caller := _finder(null, host)
	caller.world = "The old mill"
	var looker := _finder(make_config())
	watch_signals(looker)
	check(looker.look(true) and looker.is_looking(), "it looks")
	check(not caller.is_calling(), "nobody hosts yet")
	var game_port := free_port()
	host.host_lan(game_port, "127.0.0.1")
	check_eq([host.hosting_port(), host.hosting_address()], [game_port, "127.0.0.1"], "hosting there")
	check(await wait_until(func() -> bool: return looker.games().size() == 1), "heard")
	check_signal(looker, &"changed", "and said")
	if looker.games().is_empty():
		return
	var found := looker.games()[0]
	check_eq(found, {"address": "127.0.0.1", "port": game_port, "host": "Ana", "world": "The old mill", "players": 1, "max": 4}, "all there is to know")
	check_eq(WimiSteamLobbies.describe(found), "Ana  ·  The old mill  ·  1/4", "in one line")
	var guest := make_side("Bia")
	guest.join_lan(found["address"], found["port"])
	check(await wait_until(func() -> bool: return guest.in_session() and guest.is_guest()), "enough to join it")
	check(await wait_until(func() -> bool: return looker.games().size() == 1 and int(looker.games()[0]["players"]) == 2), "one more plays there")
	host.leave_session()
	check(await wait_until(func() -> bool: return looker.games().is_empty(), 6.0), "closed, it is gone from the list")
	looker.look(false)
	check(not looker.is_looking(), "and nobody looks")


func test_who_is_called_out() -> void:
	var config := make_config()
	config.max_players = 1
	var host := make_side("Full", config)
	var caller := _finder(null, host)
	host.host_lan(free_port(), "127.0.0.1")
	check(host.is_host() and not caller.is_calling(), "not a full one")
	config.max_players = 3
	check(caller.is_calling(), "one with room")
	caller.calls = false
	check(not caller.is_calling(), "not one told to keep quiet")
	check(not _finder(make_config()).is_calling(), "nor no session at all")
	check_eq(WimiLanFinder._everyone("127.0.0.1"), PackedStringArray(["127.0.0.1"]), "a test's own game is this PC's affair")
	check_eq(WimiLanFinder._everyone("192.168.7.20"), PackedStringArray(["192.168.7.255"]), "one on a network, that network's")
	check(WimiLanFinder._everyone("*").has("255.255.255.255"), "one open to all, everybody's")


func test_what_isnt_a_game_of_ours() -> void:
	var looker := _finder(make_config())
	check(looker.look(true), "it looks")
	var good: Array = ["WimiNetTest", 7, "abc", 5000, "Ana", "", 1, 4]
	for wrong: Array in [[0, "Another"], [1, 8], [2, ""], [2, 5], [2, "x".repeat(40)], [3, 0], [3, 70000], [3, "5000"], [6, []], [1, null]]:
		var said := good.duplicate()
		said[wrong[0]] = wrong[1]
		_say(said)
	_say("anything")
	_say("[1,2")
	_say({"a": 1})
	_say(["WimiNetTest", 7])
	_say(["WimiNetTest", 7, "long", 5000, "x".repeat(WimiLanFinder.MAX_BYTES), "", 1, 4])
	await tree.create_timer(0.3).timeout
	check_eq(looker.games(), [] as Array[Dictionary], "nothing of it is a game")
	_say(["WimiNetTest", 7, "abc", 5000, "A\u202Ena\n" + "b".repeat(60), "", 9, 4])
	check(await wait_until(func() -> bool: return looker.games().size() == 1), "this one is")
	if not looker.games().is_empty():
		var found := looker.games()[0]
		check(String(found["host"]).length() <= 24 and not String(found["host"]).contains("\u202E"), "its name made safe to show: %s" % found["host"])
		check_eq(found["players"], 4, "no more players than places")
	for i in WimiLanFinder.MOST + 10:
		_say(["WimiNetTest", 7, "many%d" % i, 5000 + i, "M", "", 1, 4])
	await tree.create_timer(0.3).timeout
	check_eq(looker.games().size(), WimiLanFinder.MOST, "a flood of them has an end")


func test_two_that_look_on_one_pc() -> void:
	var first := _finder(make_config())
	var second := _finder(make_config())
	check(first.look(true), "the first does")
	check(not second.look(true) and not second.is_looking(), "the second says it can't")
	first.look(false)
	check(second.look(true), "until the first is done")
