extends "net_case.gd"
## WimiNetSession's hooks for a game moving onto it from networking of its own
## (from sTRAINded's P10.6): a welcome check that awaits (the game builds its
## world behind a loading screen before the host's first messages), older
## builds told why in their own words, a leaving player's key still known to
## the game's handlers, invites the game takes itself, and a Steam connection's
## own "no answer" text.


## A bare SceneMultiplayer in its own branch, for a side that isn't a
## WimiNetSession (an older build of a game).
func _bare(label: String) -> SceneMultiplayer:
	var branch := Node.new()
	branch.name = label
	tree.root.add_child(branch)
	var sm := SceneMultiplayer.new()
	tree.set_multiplayer(sm, branch.get_path())
	_branches.append(branch)
	return sm


## Ends `sm`, and lets go of what listens to it: a handler that uses `sm` itself keeps it alive for good.
func _close(sm: SceneMultiplayer) -> void:
	sm.auth_callback = Callable()
	for heard: Signal in [sm.peer_authenticating, sm.peer_authentication_failed, sm.connection_failed, sm.server_disconnected]:
		for connection in heard.get_connections():
			heard.disconnect(connection["callable"])
	if sm.multiplayer_peer != null and not (sm.multiplayer_peer is OfflineMultiplayerPeer):
		sm.multiplayer_peer.close()
	sm.multiplayer_peer = OfflineMultiplayerPeer.new()


func test_a_welcome_check_may_await_and_the_host_waits_for_it() -> void:
	var port := free_port()
	var host := make_side("SlowHost")
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("SlowGuest")
	var seen := {"waited": false, "counted_meanwhile": -1}
	guest.welcome_validator = func(_host_name: String, extra: Dictionary) -> String:
		await frames(8)
		seen["waited"] = true
		seen["counted_meanwhile"] = host.players.size()
		return "" if extra.is_empty() else "unexpected"
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return guest.is_guest() and host.players.size() == 2), "the guest gets in")
	check(bool(seen["waited"]), "after its check had awaited")
	check_eq(seen["counted_meanwhile"], 1, "the host had not counted it in meanwhile")


func test_a_welcome_check_can_still_refuse_after_awaiting() -> void:
	var port := free_port()
	var host := make_side("FussyHost")
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("Fussy")
	guest.welcome_validator = func(_host_name: String, _extra: Dictionary) -> String:
		await frames(3)
		return "Not today."
	var failed := record(guest.connection_failed)
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the guest gave up")
	if not failed.is_empty():
		check_eq(failed[0][0], "Not today.", "with the check's reason")
	await frames(10)
	check_eq(host.players.size(), 1, "nobody got in")
	check(not guest.in_session(), "the guest has no peer left")


func test_a_join_given_up_while_its_welcome_check_awaits_never_goes_in() -> void:
	var port := free_port()
	var host := make_side("GoneHost")
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("GoneGuest")
	var state := {"checking": false, "done": false}
	guest.welcome_validator = func(_host_name: String, _extra: Dictionary) -> String:
		state["checking"] = true
		await frames(6)
		state["done"] = true
		return ""
	var started := record(guest.session_started)
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return bool(state["checking"])), "the check is under way")
	guest.leave_session()
	check(await wait_until(func() -> bool: return bool(state["done"])), "the check finished")
	await frames(10)
	check(started.is_empty(), "the guest never started a session")
	check(not guest.in_session() and not guest.is_connecting(), "and is out")
	check_eq(host.players.size(), 1, "the host never counted it")


func test_an_older_builds_request_gets_the_refusal_it_can_read() -> void:
	var port := free_port()
	var host := make_side("NewHost")
	var asked: Array = []
	host.legacy_refusal = func(data: PackedByteArray) -> PackedByteArray:
		asked.append(bytes_to_var(data))
		return var_to_bytes({"refused": "Update your game."})
	host.host_lan(port, "127.0.0.1")
	var old := _bare("OldGuest")
	var got := {"reply": PackedByteArray(), "dropped": false}
	old.auth_callback = func(_id: int, data: PackedByteArray) -> void:
		got["reply"] = data
	old.peer_authenticating.connect(func(id: int) -> void:
		old.send_auth(id, var_to_bytes({"key": "abc", "protocol": 5})))
	old.peer_authentication_failed.connect(func(_id: int) -> void: got["dropped"] = true)
	old.connection_failed.connect(func() -> void: got["dropped"] = true)
	old.server_disconnected.connect(func() -> void: got["dropped"] = true)
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", port)
	old.multiplayer_peer = peer
	check(await wait_until(func() -> bool: return not (got["reply"] as PackedByteArray).is_empty()),
		"the older build hears back")
	check_eq(asked, [{"key": "abc", "protocol": 5}], "the game's hook was handed its request")
	check_eq(bytes_to_var(got["reply"] as PackedByteArray), {"refused": "Update your game."},
		"in the older build's own format")
	check(await wait_until(func() -> bool: return bool(got["dropped"])), "and it is dropped")
	check_eq(host.players.size(), 1, "never let in")
	_close(old)


func test_without_the_hook_an_older_request_gets_the_usual_refusal() -> void:
	var port := free_port()
	var host := make_side("PlainHost")
	host.legacy_refusal = func(_data: PackedByteArray) -> PackedByteArray:
		return PackedByteArray()
	host.host_lan(port, "127.0.0.1")
	var old := _bare("OldGuest2")
	var got := {"reply": PackedByteArray()}
	old.auth_callback = func(_id: int, data: PackedByteArray) -> void:
		got["reply"] = data
	old.peer_authenticating.connect(func(id: int) -> void:
		old.send_auth(id, var_to_bytes("a bare key")))
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", port)
	old.multiplayer_peer = peer
	check(await wait_until(func() -> bool: return not (got["reply"] as PackedByteArray).is_empty()),
		"the older build hears back")
	var reply := WimiNetProtocol.decode_reply(got["reply"] as PackedByteArray, host.config)
	check_eq(reply.get("kind"), "refusal", "a refusal")
	check_eq(reply.get("reason"), host.config.text("request_unreadable"), "the session's own, as before")
	_close(old)


func test_an_older_hosts_refusal_is_read_by_the_games_hook() -> void:
	var port := free_port()
	var old := _bare("OldHost")
	old.auth_callback = func(id: int, _data: PackedByteArray) -> void:
		old.send_auth(id, var_to_bytes({"refused": "That is another version."}))
	var server := ENetMultiplayerPeer.new()
	server.set_bind_ip("127.0.0.1")
	check_eq(server.create_server(port, 4), OK, "the older host listens")
	old.multiplayer_peer = server
	var reader := make_side("Reader")
	reader.legacy_reply = func(data: PackedByteArray) -> String:
		var v: Variant = bytes_to_var(data) if data.size() >= 4 and data.size() <= 4096 else null
		return "Its host has an older build." if v is Dictionary and (v as Dictionary).has("refused") else ""
	var failed := record(reader.connection_failed)
	reader.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the guest gave up")
	if not failed.is_empty():
		check_eq(failed[0][0], "Its host has an older build.", "with the game's reading of it")
	var plain := make_side("Plain")
	var plain_failed := record(plain.connection_failed)
	plain.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not plain_failed.is_empty()), "without the hook too")
	if not plain_failed.is_empty():
		check_eq(plain_failed[0][0], plain.config.text("unreadable_reply"), "with the session's own words")
	_close(old)


func test_a_leaving_players_key_is_still_known_to_the_games_handlers() -> void:
	var prepare_guest := func(net: WimiNetSession) -> void:
		net.player_key = "abc123"
	var pair := await connected_pair(null, null, Callable(), prepare_guest)
	var host := pair[0]
	var guest := pair[1]
	var guest_id := guest.my_id()
	var heard := {}
	host.peer_left.connect(func(peer_id: int, _info: Dictionary) -> void:
		heard["peer_left"] = host.player_key_of(peer_id))
	# What a game's world connects after the session's own handler.
	host.multiplayer.peer_disconnected.connect(func(peer_id: int) -> void:
		heard["peer_disconnected"] = host.player_key_of(peer_id))
	guest.leave_session()
	check(await wait_until(func() -> bool: return heard.size() == 2), "both handlers heard it")
	check_eq(heard.get("peer_left"), "abc123", "peer_left still knows the key")
	check_eq(heard.get("peer_disconnected"), "abc123", "and so does the game's own peer_disconnected")
	await frames(2)
	check_eq(host.player_key_of(guest_id), "", "forgotten once that frame is done")
	check(not host.keys.in_use("abc123"), "and free for the next to bring it")


func test_an_invite_handler_takes_invites_first() -> void:
	var fake := WimiFakeSteam.new(1000, "Tester")
	fake.silent = true
	var taken: Array = []
	var net := make_side("Invited", null, func(n: WimiNetSession) -> void:
		n.use_steam_service(fake)
		n.invite_handler = func(lobby_id: int) -> bool:
			taken.append(lobby_id)
			return lobby_id == 88)
	fake.join_requested.emit(88)
	check_eq(taken, [88], "the game's handler heard it")
	check_eq(fake.joined, [], "and took it: the session did nothing")
	fake.join_requested.emit(89)
	check_eq(fake.joined, [89], "one the game leaves alone is joined as before")
	check(net.is_connecting(), "joining")


func test_a_steam_connection_that_never_comes_up_has_its_own_words() -> void:
	var config := make_config()
	config.steam_connect_timeout = 0.5
	config.texts["steam_host_no_answer"] = "No answer through Steam."
	# A lobby whose owner says it hosts on a port nothing listens on.
	var lobby := WimiFakeSteam.add_lobby(1001, WimiSteamLobbies.host_data(config, "Ana", "W", 1))
	(WimiFakeSteam.world["ports"] as Dictionary)[1001] = free_port()
	var fake := WimiFakeSteam.new(2002, "Bob")
	var guest := make_side("SteamLonely", config, func(n: WimiNetSession) -> void: n.use_steam_service(fake))
	var failed := record(guest.connection_failed)
	guest.join_steam(lobby)
	check(await wait_until(func() -> bool: return not failed.is_empty(), 5.0), "given up")
	if not failed.is_empty():
		check_eq(failed[0][0], "No answer through Steam.", "in the Steam connection's own words")
	check(not guest.is_connecting(), "not connecting any more")
	check_eq(WimiNetConfig.DEFAULT_TEXTS["steam_host_no_answer"], WimiNetConfig.DEFAULT_TEXTS["host_no_answer"],
		"by default the same words as before")


func _steam_no_answer_text(texts: Dictionary) -> String:
	var config := make_config()
	config.steam_connect_timeout = 0.5
	config.texts = texts
	var lobby := WimiFakeSteam.add_lobby(1001, WimiSteamLobbies.host_data(config, "Ana", "W", 1))
	(WimiFakeSteam.world["ports"] as Dictionary)[1001] = free_port()
	var fake := WimiFakeSteam.new(2002, "Bob")
	var guest := make_side("SteamLonely", config, func(n: WimiNetSession) -> void: n.use_steam_service(fake))
	var failed := record(guest.connection_failed)
	guest.join_steam(lobby)
	await wait_until(func() -> bool: return not failed.is_empty(), 5.0)
	return String(failed[0][0]) if not failed.is_empty() else ""


func test_a_steam_no_answer_falls_back_to_the_games_host_no_answer() -> void:
	check_eq(await _steam_no_answer_text({"host_no_answer": "O host nao respondeu."}), "O host nao respondeu.",
		"only host_no_answer set: its words")
	check_eq(await _steam_no_answer_text({"host_no_answer": "A", "steam_host_no_answer": "B"}), "B",
		"steam_host_no_answer set: that one")
	check_eq(await _steam_no_answer_text({}), WimiNetConfig.DEFAULT_TEXTS["steam_host_no_answer"],
		"neither set: the module's default")


## A game (or its test) may open the server itself and set it on the
## multiplayer: the door still answers, as it did before 1.9.
func test_a_server_the_game_opened_itself_still_has_the_door() -> void:
	var port := free_port()
	var host := make_side("OwnServer")
	host.welcome_extra = func(_id: int, _info: Dictionary) -> Dictionary: return {"seed": 7}
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	check_eq(peer.create_server(port, 4), OK, "the game's own server")
	host.multiplayer.multiplayer_peer = peer
	var guest := make_side("OwnGuest")
	var welcomed := record(guest.welcome_received)
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return guest.is_guest()), "the guest is let in")
	check_eq(welcomed.size(), 1, "with a welcome")
	if not welcomed.is_empty():
		check_eq(welcomed[0][1], {"seed": 7}, "that carries what the game says")
	check(await wait_until(func() -> bool: return host.multiplayer.get_peers().size() == 1), "the host counts it in")
	guest.leave_session()
	peer.close()
