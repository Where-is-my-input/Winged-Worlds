extends "net_case.gd"
## WimiNetSession over real ENet on localhost, in one process: two (or more)
## sessions, each in its own branch with its own SceneMultiplayer, as two game
## instances would be. Covers the door (protocol, limit, unique names, the
## game's validators, keys), the roster, leaving both ways, snapshots, request
## rate limits, the command line, a dead host, a dedicated server and a session
## over WimiLoopbackPeer. Ported from Babelteca tests/test_coop.gd.


## A session with an RPC a guest calls, gated by request_sender().
class AskingSession extends WimiNetSession:
	var granted: int = 0
	var denied: int = 0

	@rpc("any_peer", "call_remote", "reliable")
	func ask() -> void:
		if request_sender() != 0:
			granted += 1
		else:
			denied += 1


func test_guest_joins_and_both_see_the_roster() -> void:
	var welcomes: Array = []
	var make_welcome := func(_peer_id: int, info: Dictionary) -> Dictionary:
		return {"seed": 99, "for": info["name"]}
	var on_welcome := func(host_name: String, extra: Dictionary) -> void:
		welcomes.append([host_name, extra])
	var prepare_host := func(net: WimiNetSession) -> void:
		net.welcome_extra = make_welcome
	var prepare_guest := func(net: WimiNetSession) -> void:
		net.player_key = "abc123"
		net.join_extra = func() -> Dictionary: return {"skin": 3}
		net.welcome_received.connect(on_welcome)
	var pair := await connected_pair(null, null, prepare_host, prepare_guest)
	var host := pair[0]
	var guest := pair[1]
	var guest_id := guest.my_id()
	check(guest_id > 1, "the guest has its own peer id")
	check_eq(host.name_of(guest_id), "PairGuest", "the host knows the guest's name")
	check_eq(guest.name_of(1), "PairHost", "the guest knows the host's")
	check_eq(guest.name_of(guest_id), "PairGuest", "and its own")
	check_eq(guest.host_name, "PairHost", "the welcome named the host")
	check_eq(welcomes, [["PairHost", {"seed": 99, "for": "PairGuest"}]], "the host's welcome extra reached the guest")
	check_eq(host.player_key_of(guest_id), "abc123", "the guest is filed under its key")
	check_eq((host.players[guest_id] as Dictionary).get("extra"), {"skin": 3}, "the guest's join extra reached the host")
	check_eq(host.transport, WimiNetSession.Transport.ENET, "over ENet")
	check(host.describe().contains("2/4"), "the host describes the session (%s)" % host.describe())
	check(guest.describe().contains("PairHost"), "the guest describes it (%s)" % guest.describe())
	check(not host.is_connecting() and not guest.is_connecting(), "nobody is still connecting")


func test_door_turns_away_another_build() -> void:
	var port := free_port()
	var host := make_side("BuildHost", make_config(7))
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("BuildGuest", make_config(8))
	var failed := record(guest.connection_failed)
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the guest was told")
	if not failed.is_empty():
		check_eq(failed[0][0], guest.config.text("lobby_wrong_version"), "why: another version")
	check_eq(guest.role, WimiNetSession.Role.OFFLINE, "the guest is not in")
	check(not guest.in_session(), "and has no peer")
	check_eq(host.players.size(), 1, "the host is alone")


func test_a_full_session_refuses_and_names_are_unique() -> void:
	var config := make_config()
	config.max_players = 3
	var port := free_port()
	var host := make_side("FullHost", config)
	host.host_lan(port, "127.0.0.1")
	var first := make_side("FullA", null, func(net: WimiNetSession) -> void: net.fallback_name = "Twin")
	first.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return host.players.size() == 2), "the first twin is in")
	var second := make_side("FullB", null, func(net: WimiNetSession) -> void: net.fallback_name = "Twin")
	second.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return host.players.size() == 3), "the second twin is in")
	var names: Array = []
	for id: int in host.players:
		names.append(host.name_of(id))
	names.sort()
	check_eq(names, ["FullHost", "Twin", "Twin (2)"], "two players of one name are told apart")
	check(await wait_until(func() -> bool: return first.players.size() == 3), "the first twin hears of the second")
	var third := make_side("FullC")
	var failed := record(third.connection_failed)
	third.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the third is told")
	if not failed.is_empty():
		check_eq(failed[0][0], config.text("session_full"), "why: full")
	check_eq(host.players.size(), 3, "still three")


func test_game_validators_can_refuse() -> void:
	var port := free_port()
	var no_cheats := func(_peer_id: int, request: Dictionary) -> String:
		return "No cheaters." if (request["extra"] as Dictionary).get("cheat", false) else ""
	var not_that_host := func(host_name: String, _extra: Dictionary) -> String:
		return "Not that host." if host_name == "CheckHost" else ""
	var host := make_side("CheckHost")
	host.join_validator = no_cheats
	host.host_lan(port, "127.0.0.1")
	var cheater := make_side("Cheater")
	cheater.join_extra = func() -> Dictionary: return {"cheat": true}
	var refused := record(cheater.connection_failed)
	cheater.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not refused.is_empty()), "the host's game refused")
	if not refused.is_empty():
		check_eq(refused[0][0], "No cheaters.", "with its own reason")
	var picky := make_side("Picky")
	picky.welcome_validator = not_that_host
	var gave_up := record(picky.connection_failed)
	picky.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not gave_up.is_empty()), "the guest's game gave up")
	if not gave_up.is_empty():
		check_eq(gave_up[0][0], "Not that host.", "with its own reason")
	await frames(10)
	check_eq(host.players.size(), 1, "nobody got in")


func test_host_leaving_ends_the_session_for_guests() -> void:
	var pair := await connected_pair()
	var host := pair[0]
	var guest := pair[1]
	var ended := record(guest.session_ended)
	host.leave_session()
	check(await wait_until(func() -> bool: return not ended.is_empty()), "the guest heard the end")
	if not ended.is_empty():
		check_eq(ended[0][0], guest.config.text("host_ended"), "why: the host ended it")
	check_eq(guest.role, WimiNetSession.Role.OFFLINE, "the guest is out")
	check(guest.players.is_empty(), "with no roster")
	check(not guest.in_session(), "and no peer")


func test_guest_leaving_is_seen_by_the_host() -> void:
	var pair := await connected_pair()
	var host := pair[0]
	var guest := pair[1]
	var guest_id := guest.my_id()
	var left := record(host.peer_left)
	var ended := record(guest.session_ended)
	guest.leave_session()
	check_eq(ended.size(), 1, "the guest's own session ended")
	check(await wait_until(func() -> bool: return host.players.size() == 1), "the host saw the guest go")
	if not left.is_empty():
		check_eq(left[0][0], guest_id, "peer_left names the guest")
		check_eq((left[0][1] as Dictionary).get("name"), "PairGuest", "with its info")
	check(host.is_host(), "the host carries on")
	# Forgotten once the frame it left in is done (the game may save them then).
	await frames(1)
	check_eq(host.player_key_of(guest_id), "", "the guest's key is free again")


func test_snapshots_arrive_whole() -> void:
	var config := make_config()
	config.snapshot_part_bytes = 1000
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var noise := PackedByteArray()
	for i in 6000:
		noise.append(rng.randi() % 256)
	var state := {"noise": noise, "turn": 12, "names": ["a", "b"]}
	var received: Array = []
	var sent: Array = []
	var prepare_host := func(net: WimiNetSession) -> void:
		net.peer_joined.connect(func(peer_id: int, _info: Dictionary) -> void:
			sent.append(net.send_snapshot(peer_id, state)))
	var prepare_guest := func(net: WimiNetSession) -> void:
		net.snapshot_received.connect(func(value: Variant) -> void: received.append(value))
	var pair := await connected_pair(config, config, prepare_host, prepare_guest)
	var host := pair[0]
	check(not sent.is_empty() and int(sent[0]) >= 6, "a snapshot of several parts went out (%s)" % [sent])
	check(await wait_until(func() -> bool: return received.size() == 1), "the joiner got the host's state")
	if received.size() == 1:
		check_eq(received[0], state, "whole and unchanged")
	state["turn"] = 13
	check(host.broadcast_snapshot(state) > 0, "a broadcast went out")
	check(await wait_until(func() -> bool: return received.size() == 2), "and arrived")
	if received.size() == 2:
		check_eq((received[1] as Dictionary).get("turn"), 13, "the newer state")
	check_eq(pair[1].send_snapshot(1, state), 0, "a guest sends no snapshots")


func test_steam_keys_are_not_accepted_over_enet() -> void:
	var claim_steam := func(net: WimiNetSession) -> void:
		net.player_key = "steam-76561197960287930"
	var pair := await connected_pair(null, null, Callable(), claim_steam)
	var guest_id := pair[1].my_id()
	check_eq(pair[0].player_key_of(guest_id), "peer-%d" % guest_id,
		"a Steam player's saved state is never handed to a key typed over ENet")


func test_requests_are_rate_limited() -> void:
	var config := make_config()
	config.request_rate = 0.0
	config.request_burst = 3.0
	var port := free_port()
	var host := make_side("AskHost", config, Callable(), AskingSession) as AskingSession
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("AskGuest", config, Callable(), AskingSession) as AskingSession
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return host.players.size() == 2 and guest.is_guest()), "connected")
	for i in 8:
		guest.ask.rpc_id(1)
	check(await wait_until(func() -> bool: return host.granted + host.denied == 8), "every request heard")
	check_eq(host.granted, 3, "the burst granted")
	check_eq(host.denied, 5, "the rest dropped")
	check_eq(host.request_sender(), 0, "outside an RPC there is no sender")


func test_command_line_starts_a_session() -> void:
	var port := free_port()
	var host := make_side("CliHost")
	check_eq(host.start_from_command_line(PackedStringArray(["--host-lan", "--port=%d" % port, "--bind=127.0.0.1"])),
		"host", "the host hosts")
	var guest := make_side("CliGuest")
	check_eq(guest.start_from_command_line(PackedStringArray(["--join-lan=127.0.0.1:%d" % port, "--name=Bob"])),
		"join", "the guest joins")
	check(await wait_until(func() -> bool: return host.players.size() == 2), "connected")
	check_eq(host.name_of(guest.my_id()), "Bob", "under the name it was given")
	var idle := make_side("CliIdle")
	check_eq(idle.start_from_command_line(PackedStringArray()), "", "nothing asked, nothing done")


func test_a_host_that_never_answers_times_out() -> void:
	var config := make_config()
	config.enet_connect_timeout = 0.5
	var guest := make_side("Lonely", config)
	var failed := record(guest.connection_failed)
	guest.join_lan("127.0.0.1", free_port())
	check(guest.is_connecting(), "connecting")
	check(await wait_until(func() -> bool: return not failed.is_empty(), 4.0), "given up")
	if not failed.is_empty():
		check_eq(failed[0][0], config.text("host_no_answer"), "why: no answer")
	check(not guest.in_session() and not guest.is_connecting(), "back to no session")


func test_one_session_at_a_time() -> void:
	var port := free_port()
	var host := make_side("OnceHost")
	host.host_lan(port, "127.0.0.1")
	var failed := record(host.connection_failed)
	host.host_lan(free_port(), "127.0.0.1")
	host.join_lan("127.0.0.1", port)
	check_eq(failed.size(), 2, "hosting or joining again is refused")
	if failed.size() == 2:
		check_eq(failed[0][0], host.config.text("leave_first"), "why: leave first")
	var lost := make_side("NoAddress")
	var blank := record(lost.connection_failed)
	lost.join_lan("   ")
	check_eq(blank.size(), 1, "no address, no join")


func test_a_dedicated_server_has_no_local_player() -> void:
	var port := free_port()
	var server := make_side("Server")
	server.host_server(port, "127.0.0.1")
	check(server.is_host() and server.dedicated, "a dedicated host")
	check(server.players.is_empty(), "with nobody on it")
	var guest := make_side("Visitor")
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return server.players.size() == 1 and guest.players.size() == 1),
		"one player, on both sides")
	check_eq(guest.name_of(guest.my_id()), "Visitor", "the guest itself")


func test_a_session_over_loopback_peers() -> void:
	var host := make_side("LoopHost")
	var guest := make_side("LoopGuest")
	var host_peer := WimiLoopbackPeer.new()
	var guest_peer := WimiLoopbackPeer.new()
	host_peer.join(guest_peer, 1, 2)
	host.host_custom(host_peer)
	guest.join_custom(guest_peer)
	host_peer.connect_both()
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	check_eq(host.name_of(2), "LoopGuest", "the host knows it")
	check(host_peer.bytes_sent() > 0 and guest_peer.bytes_sent() > 0, "real packets went both ways")
	check_eq(host.transport, WimiNetSession.Transport.CUSTOM, "a custom transport")
	guest.leave_session()
	check(await wait_until(func() -> bool: return host.players.size() == 1), "the host saw the guest close its end")
