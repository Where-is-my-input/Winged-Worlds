extends "net_case.gd"
## Coming back after a drop (config.rejoin_wait, 1.9): the host holds the place
## of a player who went without a goodbye, the same key (over Steam, the same
## account) gets it back even while the old connection still looks alive, and
## nobody else does.

const ANA_KEY := "ana-key-0123456789"

## Connections "crashed" by _vanish: kept, never polled again, so the other
## side hears nothing of them until it times out.
var _dead: Array[MultiplayerPeer] = []


func after_each() -> void:
	_dead.clear()
	await super.after_each()


func _config(wait: float = 20.0, most: int = 2) -> WimiNetConfig:
	var config := make_config()
	config.rejoin_wait = wait
	config.max_players = most
	config.steam_member_wait = 0.4
	config.texts["busy"] = "Already playing."
	return config


func _host(port: int, wait: float = 20.0, most: int = 2) -> WimiNetSession:
	var host := make_side("Host", _config(wait, most))
	host.host_lan(port, "127.0.0.1")
	return host


## A guest named `player` with `key`, joining 127.0.0.1:`port` (`label` names
## its branch).
func _guest(label: String, port: int, player: String, key: String, config: WimiNetConfig = null) -> WimiNetSession:
	var guest := make_side(label, config if config != null else _config())
	guest.fallback_name = player
	guest.player_key = key
	guest.join_lan("127.0.0.1", port)
	return guest


func _is_in(guest: WimiNetSession, what: String) -> bool:
	return check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.has(guest.my_id())), what)


## The guest's process dies: the host is told nothing.
func _vanish(guest: WimiNetSession) -> void:
	_dead.append(guest.multiplayer.multiplayer_peer)
	guest.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


## The guest's connection closes with no goodbye: the host hears at once.
func _drop(guest: WimiNetSession) -> void:
	guest.multiplayer.multiplayer_peer.close()


func test_off_nothing_is_held_and_nobody_says_goodbye() -> void:
	check_eq(WimiNetConfig.new().rejoin_wait, 0.0, "off by default")
	var port := free_port()
	var host := _host(port, 0.0)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY, _config(0.0))
	await _is_in(ana, "Ana is in")
	var id := ana.my_id()
	var held := record(host.place_held)
	var ended := record(ana.session_ended)
	_drop(ana)
	check(await wait_until(func() -> bool: return not host.players.has(id)), "the host hears")
	check_eq([held, host.held_places()], [[], []], "no place held")
	check(await wait_until(func() -> bool: return not ended.is_empty()), "Ana's session ended")
	var again := _guest("Ana2", port, "Ana", ANA_KEY, _config(0.0))
	await _is_in(again, "Ana is in again")
	check_eq(host.returned_from(again.my_id()), 0, "as a newcomer")
	host.leave_session()
	check_eq(host._lingering, [], "the host's connection closes at once, as before")
	check(await wait_until(func() -> bool: return again.role == WimiNetSession.Role.OFFLINE), "Ana hears")
	check_eq(again.last_end, WimiNetSession.End.HOST_LEFT, "as the host's leaving")


func test_a_drop_holds_the_place_and_the_same_key_gets_it_back() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var was := ana.my_id()
	var left := record(host.peer_left)
	var held := record(host.place_held)
	var back := record(host.player_returned)
	var seen_at_leave: Array = []
	host.peer_left.connect(func(id: int, _i: Dictionary) -> void: seen_at_leave.append(host.held_places().has(id)))
	var seen_at_join: Array = []
	host.peer_joined.connect(func(id: int, _i: Dictionary) -> void: seen_at_join.append(host.returned_from(id)))
	_drop(ana)
	check(await wait_until(func() -> bool: return not held.is_empty()), "the host holds a place")
	check_eq(left.size(), 1, "said to have left, once")
	check_eq(seen_at_leave, [true], "the place is known in peer_left already")
	check_eq(host.held_places(), [was] as Array[int], "whose")
	check_eq(host.held_place(was).get("name"), "Ana", "by name")
	check(host.place_time_left(was) > 15.0 and host.place_time_left(was) <= 20.0, "and for how long")
	check_eq(host.players.size(), 1, "nobody else on the roster")
	var ana2 := _guest("Ana2", port, "Ana", ANA_KEY)
	await _is_in(ana2, "Ana is back")
	var now := ana2.my_id()
	check(now != was, "under another id")
	check_eq([back.size(), (back[0] as Array).slice(0, 2)], [1, [now, was]], "the host knows who came back")
	check_eq(seen_at_join, [was], "in peer_joined already")
	check_eq(host.returned_from(now), was, "and after")
	check_eq(host.name_of(now), "Ana", "the same name, not \"Ana (2)\"")
	check_eq(host.player_key_of(now), ANA_KEY, "the same key, not \"#2\"")
	check_eq([host.held_places(), host.place_time_left(was)], [[] as Array[int], 0.0], "no place held any more")
	# Once more, from the second connection.
	_drop(ana2)
	check(await wait_until(func() -> bool: return host.held_places() == ([now] as Array[int])), "held again")
	var ana3 := _guest("Ana3", port, "Ana", ANA_KEY)
	await _is_in(ana3, "back a second time")
	check_eq(host.returned_from(ana3.my_id()), now, "from the second id")


func test_nobody_else_gets_the_place() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var was := ana.my_id()
	_drop(ana)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	for one: Array in [["Bia", "bia-key", "another key"], ["Ana", "", "Ana's name and no key"],
			["Ana", ANA_KEY + "x", "Ana's name and a near key"]]:
		var other := _guest("Other%d" % _branches.size(), port, String(one[0]), String(one[1]))
		check(await wait_until(func() -> bool: return not other.refusal_key.is_empty()), "%s: refused" % one[2])
		check_eq(other.refusal_key, "session_full", "%s: as a full session" % one[2])
	var old_config := _config()
	old_config.protocol_version = 6
	var old := _guest("OldAna", port, "Ana", ANA_KEY, old_config)
	check(await wait_until(func() -> bool: return not old.refusal_key.is_empty()), "Ana on another version: refused")
	check_eq(old.refusal_key, "wrong_protocol", "for the version")
	check_eq(host.held_places(), [was] as Array[int], "the place is still held")
	var ana2 := _guest("Ana2", port, "Ana", ANA_KEY)
	await _is_in(ana2, "and Ana gets it")


func test_a_dead_connection_is_replaced_before_the_host_notices() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana0", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var left := record(host.peer_left)
	var back := record(host.player_returned)
	# More times than the ENet host has slots (one a player, one spare).
	for i in 4:
		var was := ana.my_id()
		_vanish(ana)
		await frames(5)
		check(host.players.has(was), "%d: the host still thinks she is there" % i)
		ana = _guest("Ana%d" % (i + 1), port, "Ana", ANA_KEY)
		if not await _is_in(ana, "%d: Ana is back" % i):
			return
		check_eq(host.players.keys(), [1, ana.my_id()], "%d: one Ana" % i)
		check_eq(host.name_of(ana.my_id()), "Ana", "%d: with her name" % i)
		check_eq(host.returned_from(ana.my_id()), was, "%d: known as who she was" % i)
		check(await wait_until(func() -> bool: return not host.multiplayer.get_peers().has(was)),
			"%d: the dead connection is closed" % i)
		check_eq([left.size(), back.size()], [i + 1, i + 1], "%d: each left once, came back once" % i)


func test_the_wait_runs_out() -> void:
	var port := free_port()
	var host := _host(port, 0.4)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var was := ana.my_id()
	var ended := record(host.place_ended)
	_drop(ana)
	check(await wait_until(func() -> bool: return not ended.is_empty()), "the wait ends")
	check_eq([ended.size(), (ended[0] as Array)[0], (ended[0] as Array)[2]], [1, was, true], "for Ana, its time out")
	check_eq(host.held_places(), [] as Array[int], "nothing held")
	var bia := _guest("Bia", port, "Bia", "bia-key")
	await _is_in(bia, "the place is anybody's")


func test_the_host_stops_waiting() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var was := ana.my_id()
	var ended := record(host.place_ended)
	_drop(ana)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	check(host.give_up_place(was), "given up")
	check(not host.give_up_place(was), "once")
	check_eq([ended.size(), (ended[0] as Array)[2]], [1, false], "not for the time")
	var ana2 := _guest("Ana2", port, "Ana", ANA_KEY)
	await _is_in(ana2, "Ana may still come in")
	check_eq(host.returned_from(ana2.my_id()), 0, "as a newcomer")


func test_a_place_waits_for_the_one_at_the_door() -> void:
	var port := free_port()
	var host := _host(port, 0.5)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	_drop(ana)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	var ended := record(host.place_ended)
	var slow := make_side("Ana2", _config())
	slow.player_key = ANA_KEY
	slow.welcome_validator = func(_h: String, _e: Dictionary) -> String:
		await tree.create_timer(1.0).timeout
		return ""
	slow.join_lan("127.0.0.1", port)
	await _is_in(slow, "in after the time was over, having asked before")
	check_eq(ended, [], "the wait didn't end under her")
	check(host.returned_from(slow.my_id()) > 0, "in her place")


func test_one_who_gives_up_at_the_door_leaves_the_place_held() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var was := ana.my_id()
	_drop(ana)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	var shy := make_side("Ana2", _config())
	shy.player_key = ANA_KEY
	shy.welcome_validator = func(_h: String, _e: Dictionary) -> String: return "no"
	var failed := record(shy.connection_failed)
	shy.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "gave up")
	check(await wait_until(func() -> bool: return int((host._places[was] as Dictionary)["by"]) == 0), "still held for her")
	await _is_in(_guest("Ana3", port, "Ana", ANA_KEY), "and she gets it next time")


func test_leaving_on_purpose_isnt_a_drop() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var left := record(host.peer_left)
	var held := record(host.place_held)
	var was := ana.my_id()
	var link := (host.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(was)
	var still_open: Array = []
	host.peer_left.connect(func(_id: int, _i: Dictionary) -> void:
		still_open.append(link.get_state() != ENetPacketPeer.STATE_DISCONNECTED))
	ana.leave_session()
	check_eq([ana.role, ana.in_session(), ana.last_end],
		[WimiNetSession.Role.OFFLINE, false, WimiNetSession.End.LEFT], "Ana is out at once")
	check(await wait_until(func() -> bool: return not left.is_empty()), "the host hears")
	check_eq(still_open, [false], "with the connection closed already: she may be waiting on it to quit")
	check(await wait_until(func() -> bool: return ana._lingering.is_empty(), 0.4), "and over on her side too")
	await frames(10)
	check_eq([left.size(), held, host.held_places()], [1, [], [] as Array[int]], "no place held")
	# The other way round: the host ends it.
	var bia := _guest("Bia", port, "Bia", "bia-key")
	await _is_in(bia, "Bia is in")
	var ended := record(bia.session_ended)
	host.leave_session()
	check(await wait_until(func() -> bool: return not ended.is_empty()), "Bia hears")
	check_eq([bia.last_end, ended], [WimiNetSession.End.HOST_LEFT, [[bia.config.text("host_ended")]]], "the host ended it")
	check(await wait_until(func() -> bool: return host._lingering.is_empty(), 0.4), "and the old connection is over with it")


## A goodbye still on its way outlives what the player does next.
func test_a_goodbye_arrives_whatever_comes_right_after() -> void:
	var port := free_port()
	var host := _host(port)
	var elsewhere := free_port()
	var other := make_side("Other", _config())
	other.host_lan(elsewhere, "127.0.0.1")
	var next := {
		"joining elsewhere": func(ana: WimiNetSession) -> void: ana.join_lan("127.0.0.1", elsewhere),
		"hosting": func(ana: WimiNetSession) -> void: ana.host_lan(free_port(), "127.0.0.1"),
		"quitting": func(ana: WimiNetSession) -> void: ana.get_parent().remove_child(ana),
	}
	for what: String in next:
		var ana := _guest("Ana" + what.get_slice(" ", 0), port, "Ana", ANA_KEY)
		await _is_in(ana, "Ana is in")
		var left := record(host.peer_left)
		var held := record(host.place_held)
		var branch := ana.get_parent()
		ana.leave_session()
		var t0 := Time.get_ticks_msec()
		(next[what] as Callable).call(ana)
		check(Time.get_ticks_msec() - t0 < 250, "%s: at once (%d ms)" % [what, Time.get_ticks_msec() - t0])
		check(await wait_until(func() -> bool: return not left.is_empty()), "%s: the host hears" % what)
		await frames(10)
		check_eq([left.size(), held, host.held_places()], [1, [], [] as Array[int]], "%s: she left, she didn't drop" % what)
		if ana.get_parent() == null:
			branch.add_child(ana)
		else:
			ana.leave_session()
			await frames(10)
	# The host: it ends the session and hosts again, on the same port.
	var bia := _guest("Bia", port, "Bia", "bia-key")
	await _is_in(bia, "Bia is in")
	var ended := record(bia.session_ended)
	host.leave_session()
	var t0 := Time.get_ticks_msec()
	host.host_lan(port, "127.0.0.1")
	check(host.is_host(), "the host hosts on the same port at once")
	check(Time.get_ticks_msec() - t0 < 250, "without standing still for long")
	check(await wait_until(func() -> bool: return not ended.is_empty()), "Bia hears")
	check_eq([bia.last_end, ended], [WimiNetSession.End.HOST_LEFT, [[bia.config.text("host_ended")]]], "that the host ended it")
	await _is_in(_guest("Bia2", port, "Bia", "bia-key"), "and gets into the new one")


## A side that stands still for a second (it is loading) reads it all the same,
## and the one who said it is free meanwhile.
func test_a_goodbye_waits_for_a_side_that_is_stalled() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var left := record(host.peer_left)
	tree.multiplayer_poll = false
	ana.leave_session()
	await tree.create_timer(1.0).timeout
	check_eq([left, ana._lingering.size()], [[], 1], "the host hasn't heard, and the goodbye still waits")
	tree.multiplayer_poll = true
	check(await wait_until(func() -> bool: return not left.is_empty()), "the host hears")
	check_eq(host.held_places(), [] as Array[int], "that she left")
	check(await wait_until(func() -> bool: return ana._lingering.is_empty(), 0.4), "and then it is over")
	# The host leaves: its port is held only until everybody has gone.
	var bia := _guest("Bia", port, "Bia", "bia-key")
	await _is_in(bia, "Bia is in")
	tree.multiplayer_poll = false
	host.leave_session()
	await tree.create_timer(0.7).timeout
	check_eq(host._lingering.size(), 1, "Bia hasn't heard yet")
	tree.multiplayer_poll = true
	check(await wait_until(func() -> bool: return host._lingering.is_empty(), 0.4), "she does, and the port is free")
	check_eq(bia.last_end, WimiNetSession.End.HOST_LEFT, "the host left")


## Kicked with the old connection not closed yet, and knocking again: they left.
func test_no_place_for_one_kicked_whose_connection_is_dead() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var was := ana.my_id()
	_vanish(ana)
	host.kick(was)
	await frames(5)
	check(host.players.has(was), "the dead connection hasn't closed yet")
	var held := record(host.place_held)
	ana = _guest("Ana2", port, "Ana", ANA_KEY)
	await _is_in(ana, "she may join again")
	check_eq([held, host.held_places(), host.returned_from(ana.my_id())], [[], [] as Array[int], 0], "as a newcomer")
	# The mark went with the connection it was for.
	_drop(ana)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "a drop of hers is held as anybody's")


## The game that gives the place up, or ends the session, on hearing somebody
## left isn't told afterwards that the place is held.
func test_a_place_given_up_in_peer_left_isnt_said_to_be_held() -> void:
	for leaves: bool in [false, true]:
		var port := free_port()
		var host := make_side("Host%s" % leaves, _config())
		host.host_lan(port, "127.0.0.1")
		var ana := _guest("Ana%s" % leaves, port, "Ana", ANA_KEY)
		await _is_in(ana, "Ana is in")
		var held := record(host.place_held)
		var left := record(host.peer_left)
		host.peer_left.connect(func(id: int, _i: Dictionary) -> void:
			if leaves:
				host.leave_session()
			else:
				host.give_up_place(id))
		_drop(ana)
		check(await wait_until(func() -> bool: return not left.is_empty()), "the host hears")
		await frames(5)
		check_eq([held, host.held_places()], [[], [] as Array[int]], "no place held (the host leaves: %s)" % leaves)


func test_a_guest_knows_a_lost_host_from_one_who_left() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	var ended := record(ana.session_ended)
	host.multiplayer.multiplayer_peer.close()
	check(await wait_until(func() -> bool: return not ended.is_empty()), "Ana hears")
	check_eq([ana.last_end, ended], [WimiNetSession.End.LOST, [[ana.config.text("connection_lost")]]], "the connection was lost")


func test_a_peer_from_before_never_gets_a_goodbye() -> void:
	var port := free_port()
	var host := _host(port)
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	# What a build on wire 1 leaves each side with.
	ana._host_wire = 1
	host._wires[ana.my_id()] = 1
	host.leave_session()
	check_eq(host._lingering, [], "nothing said, nothing waited for")
	check(await wait_until(func() -> bool: return ana.role == WimiNetSession.Role.OFFLINE), "Ana hears")
	check_eq(ana.last_end, WimiNetSession.End.HOST_LEFT, "read as before: the host ended it")


func test_the_game_decides_whose_place_is_held_and_who_gets_in() -> void:
	var port := free_port()
	var host := _host(port, 20.0, 3)
	var playing := [true]
	var asked: Array = []
	host.place_keeper = func(id: int, info: Dictionary) -> bool:
		asked.append([id, info["name"]])
		return bool(playing[0])
	var returning: Array = []
	host.join_validator = func(_id: int, request: Dictionary) -> Variant:
		returning.append(request["returning"])
		return [] if bool(request["returning"]) or not bool(playing[0]) else ["busy"]
	playing[0] = false
	var ana := _guest("Ana1", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in")
	playing[0] = true
	var was := ana.my_id()
	# The old connection still looks alive: she isn't "already playing".
	_vanish(ana)
	ana = _guest("Ana2", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is back in the middle of the game")
	var bia := _guest("Bia", port, "Bia", "bia-key")
	check(await wait_until(func() -> bool: return not bia.refusal_key.is_empty()), "Bia is refused")
	check_eq(bia.refusal_key, "busy", "by the game, there being a place")
	check_eq([asked, returning], [[[was, "Ana"]], [false, true, false]], "what the game was asked")
	# Between games no place is held: the dead connection only makes way.
	playing[0] = false
	was = ana.my_id()
	_vanish(ana)
	ana = _guest("Ana3", port, "Ana", ANA_KEY)
	await _is_in(ana, "Ana is in once more")
	check_eq([host.returned_from(ana.my_id()), host.players.size(), host.name_of(ana.my_id())], [0, 2, "Ana"],
		"as a newcomer, the only Ana")
	host.kick(ana.my_id())
	playing[0] = true
	check(await wait_until(func() -> bool: return host.players.size() == 1), "kicked")
	check_eq(host.held_places(), [] as Array[int], "no place is held for one who was kicked")


func test_two_copies_sharing_a_profile() -> void:
	var port := free_port()
	var host := make_side("Host", _config())
	host.player_key = ANA_KEY
	host.host_lan(port, "127.0.0.1")
	var twin := _guest("Twin1", port, "Ana", ANA_KEY)
	await _is_in(twin, "the second copy is in")
	check_eq(host.player_key_of(twin.my_id()), ANA_KEY + "#2", "told apart from the host's")
	_drop(twin)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	twin = _guest("Twin2", port, "Ana", ANA_KEY)
	await _is_in(twin, "and back")
	check(host.returned_from(twin.my_id()) > 0, "in its place")
	check_eq([host.player_key_of(1), host.player_key_of(twin.my_id())], [ANA_KEY, ANA_KEY + "#2"], "the keys as before")


# --- Crashed, or a second copy? (config.rejoin_check, 1.15) ------------------------

func _asking(wait: float = 0.0, most: int = 4) -> WimiNetConfig:
	var config := _config(wait, most)
	config.rejoin_check = 0.6
	return config


func test_a_crashed_guest_is_told_from_a_second_copy() -> void:
	check_eq(WimiNetConfig.new().rejoin_check, 0.0, "off by default")
	var port := free_port()
	var host := make_side("Host", _asking())
	host.host_lan(port, "127.0.0.1")
	var ana := _guest("Ana", port, "Ana", ANA_KEY, _asking())
	await _is_in(ana, "Ana is in")
	var gone: Array = []
	host.peer_left.connect(func(id: int, _info: Dictionary) -> void: gone.append([id, host.player_key_of(id)]))
	var twin := _guest("Twin", port, "Ana", ANA_KEY, _asking())
	await _is_in(twin, "a second copy with her profile is in")
	check(gone.is_empty() and ana.is_guest(), "and she still is")
	check_eq([host.player_key_of(ana.my_id()), host.player_key_of(twin.my_id())], [ANA_KEY, ANA_KEY + "#2"], "two players")
	# Hers crashes, and she comes back before the host notices.
	var was := ana.my_id()
	_vanish(ana)
	await frames(5)
	check(host.players.has(was), "the host still thinks she is there")
	ana = _guest("Ana2", port, "Ana", ANA_KEY, _asking())
	await _is_in(ana, "she is back")
	check_eq(gone, [[was, ANA_KEY]], "her old self left, once, its key still known")
	check_eq(host.player_key_of(ana.my_id()), ANA_KEY, "she has her own key again")
	check_eq(host.player_key_of(twin.my_id()), ANA_KEY + "#2", "the other copy has the one it had")
	check_eq(host.players.size(), 3, "each counted once")
	check(host.held_places().is_empty(), "no place held: only the question is on")
	check(await wait_until(func() -> bool: return not host.multiplayer.get_peers().has(was)), "the dead connection is closed")
	check_eq(gone.size(), 1, "with no second word of it")


func test_a_connection_that_is_cut_is_gone_at_once() -> void:
	var port := free_port()
	var host := make_side("Host", _asking())
	host.host_lan(port, "127.0.0.1")
	var ana := _guest("Ana", port, "Ana", ANA_KEY, _asking())
	await _is_in(ana, "Ana is in")
	var was := ana.my_id()
	_vanish(ana)
	host._cut(host.multiplayer.multiplayer_peer, was, 0)
	check(not host.multiplayer.get_peers().has(was), "nothing is sent to it from here on")
	check(not host.players.has(was), "and she has left")


func test_the_door_alone_lets_a_joiner_in() -> void:
	# A peer the game made itself: the session keeps the door, but hosts nothing.
	var port := free_port()
	var host := make_side("Host", _asking())
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	check_eq(peer.create_server(port, 4), OK, "hosting")
	host.multiplayer.multiplayer_peer = peer
	var ana := _guest("Ana", port, "Ana", ANA_KEY, _asking())
	check(await wait_until(func() -> bool: return ana.is_guest()), "she is let in")
	check_eq(host.player_key_of(ana.my_id()), ANA_KEY, "under her key")
	peer.close()


func test_two_copies_that_come_in_at_once_are_two() -> void:
	var port := free_port()
	var host := make_side("Host", _asking())
	host.host_lan(port, "127.0.0.1")
	var one := _guest("One", port, "Ana", ANA_KEY, _asking())
	var two := _guest("Two", port, "Ana", ANA_KEY, _asking())
	await _is_in(one, "one is in")
	await _is_in(two, "and the other")
	check_eq(host.players.size(), 3, "both")
	check_ne(host.player_key_of(one.my_id()), host.player_key_of(two.my_id()), "with a key each")


func test_a_held_place_and_the_question_together() -> void:
	var port := free_port()
	var host := make_side("Host", _asking(20.0))
	host.host_lan(port, "127.0.0.1")
	var ana := _guest("Ana", port, "Ana", ANA_KEY, _asking(20.0))
	await _is_in(ana, "Ana is in")
	var twin := _guest("Twin", port, "Ana", ANA_KEY, _asking(20.0))
	await _is_in(twin, "a second copy too, without pushing her out")
	check(ana.is_guest() and host.players.size() == 3, "both are")
	var was := ana.my_id()
	_drop(ana)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "hers drops: its place is held")
	ana = _guest("Ana2", port, "Ana", ANA_KEY, _asking(20.0))
	await _is_in(ana, "she is back")
	check_eq([host.returned_from(ana.my_id()), host.player_key_of(ana.my_id())], [was, ANA_KEY], "in her place, not the other copy's")
	check_eq(host.players.size(), 3, "which is still in")


# --- Over (a fake) Steam --------------------------------------------------------

func _steam_side(label: String, steam_id: int, persona: String, port: int = 0, wait: float = 20.0) -> WimiNetSession:
	var fake := WimiFakeSteam.new(steam_id, persona)
	fake.peer_port = port
	return make_side(label, _config(wait), func(net: WimiNetSession) -> void: net.use_steam_service(fake))


## A Steam host, and Ana (account 2002) in her place.
func _steam_pair() -> Array[WimiNetSession]:
	var host := _steam_side("SHost", 2001, "Rui", free_port())
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "hosting")
	var ana := _steam_side("SAna1", 2002, "Ana")
	ana.player_key = "typed-key"
	ana.join_steam(host.steam_lobby)
	await _is_in(ana, "Ana is in")
	var out: Array[WimiNetSession] = [host, ana]
	return out


func test_over_steam_the_account_is_the_key() -> void:
	var pair := await _steam_pair()
	var host := pair[0]
	var ana := pair[1]
	var was := ana.my_id()
	_drop(ana)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	check_eq(host.steam.lobby_data(host.steam_lobby, WimiSteamLobbies.KEY_PLAYERS), "2", "the lobby still says two")
	# Steam takes a crashed player out of the lobby after a while.
	(ana.steam as WimiFakeSteam).leave_lobby(host.steam_lobby)
	var bia := _steam_side("SBia", 2003, "Ana")
	bia.player_key = "typed-key"
	bia.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return not bia.refusal_key.is_empty()), "another account is refused")
	check_eq(bia.refusal_key, "session_full", "whatever key it claims")
	bia.leave_session()
	check(await wait_until(func() -> bool: return bia.steam_lobby == 0), "Bia is out of the lobby")
	var ana2 := _steam_side("SAna2", 2002, "Ana")
	ana2.player_key = "another-typed-key"
	ana2.join_steam(host.steam_lobby)
	await _is_in(ana2, "Ana is back")
	check_eq([host.returned_from(ana2.my_id()), host.player_key_of(ana2.my_id())], [was, "steam-2002"], "in her place")
	check_eq(host.name_of(ana2.my_id()), "Ana", "with her name")
	# And before the host notices.
	was = ana2.my_id()
	_vanish(ana2)
	var ana3 := _steam_side("SAna3", 2002, "Ana")
	ana3.join_steam(host.steam_lobby)
	await _is_in(ana3, "Ana is back again")
	check_eq([host.returned_from(ana3.my_id()), host.players.size()], [was, 2], "in place of the dead connection")


func test_the_host_stops_waiting_with_her_at_the_steam_door() -> void:
	var pair := await _steam_pair()
	var host := pair[0]
	var was := pair[1].my_id()
	_drop(pair[1])
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	var returning: Array = []
	host.join_validator = func(_id: int, request: Dictionary) -> Variant:
		returning.append(request["returning"])
		return []
	(host.steam as WimiFakeSteam).hide_members = true
	var ana2 := _steam_side("SAna2", 2002, "Ana")
	ana2.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return not returning.is_empty()), "she is at the door")
	host.give_up_place(was)
	(host.steam as WimiFakeSteam).hide_members = false
	await _is_in(ana2, "she gets in")
	check_eq([returning, host.returned_from(ana2.my_id())], [[true, false], 0], "judged again, as a newcomer")
	check_eq(host.players.size(), 2, "with the host")


func test_no_place_is_held_for_a_banned_account() -> void:
	var pair := await _steam_pair()
	var host := pair[0]
	host.bans = WimiSteamBans.new("")
	var ended := record(host.place_ended)
	# Banned with the dead connection still there, and knocking again.
	var was := pair[1].my_id()
	_vanish(pair[1])
	check(host.ban(was), "banned")
	var ana2 := _steam_side("SAna2", 2002, "Ana")
	ana2.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return not ana2.refusal_key.is_empty()), "refused")
	check_eq([ana2.refusal_key, host.held_places(), ended], ["banned", [] as Array[int], []], "no place was held")
	ana2.leave_session()
	# Banned by account while their place is held.
	host.bans.remove(2002)
	var ana3 := _steam_side("SAna3", 2002, "Ana")
	ana3.join_steam(host.steam_lobby)
	await _is_in(ana3, "Ana is in once more")
	_drop(ana3)
	check(await wait_until(func() -> bool: return host.held_places().size() == 1), "held")
	host.bans.add(2002)
	var ana4 := _steam_side("SAna4", 2002, "Ana")
	ana4.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return not ana4.refusal_key.is_empty()), "refused again")
	check_eq([ana4.refusal_key, host.held_places(), ended.size()], ["banned", [] as Array[int], 1], "the place is given up")
