extends "net_case.gd"
## WimiNetSession's Steam paths with WimiFakeSteam standing in for Steam:
## hosting and joining a lobby, the checks made on the way, and (with fake
## peers over localhost ENet) the whole door: lobby membership, Steam IDs and
## names, Steam keys, bans and the peer-id spoof guards. Ported from sTRAINded
## tests/unit/test_network_steam.gd.


## A session whose fake Steam never answers on its own: a test emits Steam's
## answers itself.
func _menu(config: WimiNetConfig = null) -> WimiNetSession:
	var fake := WimiFakeSteam.new(1000, "Tester")
	fake.silent = true
	var prepare := func(net: WimiNetSession) -> void:
		net.use_steam_service(fake)
	return make_side("SteamMenu", config, prepare)


## A session on a fake Steam that answers, its "Steam" peers ENet on `port`.
func _steam_side(label: String, steam_id: int, persona: String, port: int = 0,
		config: WimiNetConfig = null) -> WimiNetSession:
	var fake := WimiFakeSteam.new(steam_id, persona)
	fake.peer_port = port
	var prepare := func(net: WimiNetSession) -> void:
		net.use_steam_service(fake)
	return make_side(label, config, prepare)


func _fake(net: WimiNetSession) -> WimiFakeSteam:
	return net.steam as WimiFakeSteam


func test_hosting_on_steam_asks_for_a_lobby_of_the_session_size() -> void:
	var net := _menu()
	var said := record(net.status)
	net.host(WimiNetSession.HostMode.STEAM_FRIENDS)
	check_eq(_fake(net).made, [[false, net.config.max_players, 1]], "a friends-only lobby")
	check_eq(said, [[net.config.text("status_opening_lobby")]], "the menu hears of it")
	check(net.is_connecting(), "connecting meanwhile")
	net.leave_session()
	net.host(WimiNetSession.HostMode.STEAM_PUBLIC)
	check_eq((_fake(net).made[1] as Array)[0], true, "a public one when asked")


func test_hosting_on_steam_without_it_fails_with_the_reason() -> void:
	var net := _menu()
	_fake(net).up = false
	var failed := record(net.connection_failed)
	net.host_steam(false)
	check_eq(failed, [[_fake(net).reason()]], "the reason")
	check_eq(_fake(net).made, [], "no lobby asked for")
	net.join_steam(5)
	check_eq(failed.size(), 2, "joining fails too")


func test_a_lobby_made_for_a_request_let_go_of_is_left() -> void:
	var net := _menu()
	net.host_steam(false)
	net.leave_session()
	_fake(net).lobby_created.emit(55, 1)
	check_eq(_fake(net).dropped, [55], "left as it arrives")
	check_eq(net.steam_lobby, 0, "not this session's")


func test_a_lobby_steam_cant_open_a_connection_for_is_left_and_said() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	net.host_steam(false)
	_fake(net).lobby_created.emit(55, 1)
	check_eq(_fake(net).dropped, [55], "the stand-in hands out no peer, so the lobby goes")
	check_eq(failed, [[net.config.text("steam_no_host_peer")]], "and the menu hears why")
	check(not net.is_steam_session(), "no Steam session")
	check(not net.is_connecting(), "nor a host under way")


func test_steam_refusing_a_lobby_is_said() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	net.host_steam(false)
	_fake(net).lobby_create_failed.emit("Steam would not make a lobby (error 2).", 1)
	check_eq(failed, [["Steam would not make a lobby (error 2)."]], "Steam's reason")
	_fake(net).lobby_create_failed.emit("late", 1)
	check_eq(failed.size(), 1, "an answer to nothing asked is ignored")


func test_joining_checks_the_lobby_before_connecting() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	_fake(net).data = {WimiSteamLobbies.KEY_GAME: "Spacewar"}
	net.join_steam(77)
	check_eq(_fake(net).joined, [77], "into the lobby first")
	_fake(net).lobby_entered.emit(77)
	check_eq(failed, [[net.config.text("lobby_wrong_game")]], "not this game's")
	check_has(_fake(net).left, 77, "and out again")


func test_joining_another_version_is_turned_away() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	var other := make_config(net.config.protocol_version + 1)
	_fake(net).data = WimiSteamLobbies.host_data(other, "Ana", "W", 1)
	net.join_steam(77)
	_fake(net).lobby_entered.emit(77)
	check_eq(failed, [[net.config.text("lobby_wrong_version")]], "another version")


func test_joining_your_own_lobby_is_turned_away() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	_fake(net).data = WimiSteamLobbies.host_data(net.config, "Me", "W", 1)
	_fake(net).owner_override = _fake(net).me
	net.join_steam(77)
	_fake(net).lobby_entered.emit(77)
	check_eq(failed, [[net.config.text("steam_host_missing")]], "the host isn't there")


func test_a_lobby_answer_for_another_join_is_ignored() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	net.join_steam(77)
	_fake(net).lobby_entered.emit(78)
	_fake(net).lobby_enter_failed.emit(78, "That session is full.")
	check_eq(failed, [], "nothing said")
	check(net.is_connecting(), "still joining 77")


func test_steam_refusing_entry_is_said() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	net.join_steam(77)
	_fake(net).lobby_enter_failed.emit(77, "That session is full.")
	check_eq(failed, [["That session is full."]], "Steam's reason")


func test_a_join_request_out_of_a_session_joins_at_once() -> void:
	var net := _menu()
	_fake(net).join_requested.emit(88)
	check_eq(_fake(net).joined, [88], "joined")


func test_an_invite_accepted_twice_joins_once() -> void:
	var net := _menu()
	var failed := record(net.connection_failed)
	_fake(net).join_requested.emit(88)
	_fake(net).join_requested.emit(88)
	check_eq(_fake(net).joined, [88], "asked for once")
	check(net.is_connecting() and failed.is_empty(), "still joining it")
	_fake(net).join_requested.emit(89)
	check_eq(_fake(net).joined, [88, 89], "another lobby's invite takes over")


func test_a_join_request_while_hosting_is_left_alone() -> void:
	var net := _menu()
	net.host_lan(free_port(), "127.0.0.1")
	var said := record(net.status)
	_fake(net).join_requested.emit(88)
	check_eq(_fake(net).joined, [], "the host's own session is never ended for one")
	check_eq(said, [[net.config.text("status_invite_while_hosting")]], "the host is told")


func test_no_steam_session_means_no_invite() -> void:
	var net := _menu()
	check(not net.is_steam_session(), "no Steam session")
	check(not net.invite_friends(), "no invite")


func test_steam_not_answering_gives_up() -> void:
	var config := make_config()
	config.steam_answer_timeout = 0.3
	var net := _menu(config)
	var failed := record(net.connection_failed)
	net.host_steam(true)
	check(await wait_until(func() -> bool: return not failed.is_empty(), 3.0), "given up")
	if not failed.is_empty():
		check_eq(failed[0][0], config.text("steam_no_lobby_answer"), "why")
	check(not net.is_connecting(), "not connecting any more")
	check_has(_fake(net).left, 0, "whatever Steam makes later is let go of")


func test_the_lobby_list_is_cleaned() -> void:
	var net := _steam_side("Lister", 4004, "Lister")
	var ours := WimiSteamLobbies.host_data(net.config, "Ana", "Plains", 2)
	var spacewar := ours.duplicate()
	spacewar[WimiSteamLobbies.KEY_GAME] = "Spacewar"
	var mine := WimiFakeSteam.add_lobby(1001, ours)
	WimiFakeSteam.add_lobby(1002, spacewar)
	var listed := record(net.lobbies_listed)
	net.request_lobbies()
	check(await wait_until(func() -> bool: return not listed.is_empty()), "answered")
	if not listed.is_empty():
		var entries: Array = listed[0][0]
		check_eq(entries.size(), 1, "only this game's session")
		if entries.size() == 1:
			check_eq((entries[0] as Dictionary)["id"], mine, "Ana's")
			check_eq((entries[0] as Dictionary)["host"], "Ana", "cleaned for the list")


func test_hosting_and_joining_over_fake_steam() -> void:
	var port := free_port()
	var host := _steam_side("SteamHost", 1001, "Ana Steam", port)
	var adopted: Array = []
	host.key_adopter = func(old_key: String, new_key: String) -> void: adopted.append([old_key, new_key])
	host.lobby_world = func() -> String: return "Rolling Plains"
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "the host is in its lobby")
	var lobby := host.steam_lobby
	check_eq(host.steam.lobby_data(lobby, WimiSteamLobbies.KEY_GAME), host.config.game_tag, "the lobby says whose")
	check_eq(host.steam.lobby_data(lobby, WimiSteamLobbies.KEY_PLAYERS), "1", "one player")
	check_eq(host.steam.lobby_data(lobby, WimiSteamLobbies.KEY_WORLD), "Rolling Plains", "the game's description")
	check_eq(_fake(host).presence.get("connect"), WimiSteamLobbies.connect_string(lobby), "friends can join through presence")
	check_eq(host.name_of(1), "Ana Steam", "the host is shown by its Steam name")
	check_eq(host.player_key_of(1), "steam-1001", "and filed under its Steam ID")

	var guest := _steam_side("SteamGuest", 2002, "Bob Steam")
	guest.player_key = "oldkey"
	guest.fallback_name = "Typed Name"
	guest.join_steam(lobby)
	check(await wait_until(func() -> bool: return guest.is_guest() and host.players.size() == 2), "the guest is in")
	var guest_id := guest.my_id()
	var info: Dictionary = host.players.get(guest_id, {})
	check_eq(info.get("name"), "Bob Steam", "shown by its Steam name, not the typed one")
	check_eq(info.get("key"), "steam-2002", "filed under its Steam ID")
	check_eq(info.get("steam_id"), 2002, "which Steam vouched for")
	check_eq(adopted, [["oldkey", "steam-2002"]], "its old key's save is offered to the game to move")
	check_eq(host.steam.lobby_data(lobby, WimiSteamLobbies.KEY_PLAYERS), "2", "the lobby counts two")
	check(guest.is_steam_session(), "the guest is in a Steam session")
	check_eq(guest.name_of(1), "Ana Steam", "and knows the host's name")
	check_eq(_fake(guest).presence.get("connect"), WimiSteamLobbies.connect_string(lobby), "its presence names the lobby")
	check(host.invite_friends() and _fake(host).invites == 1, "the host can invite")

	# The spoof guards: a connection claiming the host's id is closed alone; one
	# claiming an id already let in drops both.
	host._on_peer_authenticating(1)
	check_eq(_fake(host).closed_peers, [1], "a claim to id 1 is closed alone")
	var ended := record(guest.session_ended)
	host._on_peer_authenticating(guest_id)
	check_has(_fake(host).closed_handles, 5000 + guest_id, "the earlier connection is closed")
	check(await wait_until(func() -> bool: return host.players.size() == 1 and not ended.is_empty()),
		"and the guest under that id is out")
	host.leave_session()
	check_has(_fake(host).left, lobby, "the host leaves its lobby")


func test_a_joiner_not_in_the_lobby_is_turned_away() -> void:
	var port := free_port()
	var host := _steam_side("DoorHost", 1001, "Ana", port)
	_fake(host).hide_members = true
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "hosting")
	var guest := _steam_side("DoorGuest", 2002, "Bob")
	var failed := record(guest.connection_failed)
	guest.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "turned away")
	if not failed.is_empty():
		check_eq(failed[0][0], guest.config.text("not_in_lobby"), "why: not in the lobby")
	check_eq(host.players.size(), 1, "the host is alone")


func test_the_door_knows_a_friend() -> void:
	var host := _steam_side("FriendHost", 1001, "Ana", free_port())
	_fake(host).friends = [2002]
	host.join_validator = func(peer_id: int, _request: Dictionary) -> Variant:
		return "" if host.is_friend(peer_id) else "Friends only."
	host.host_steam(true)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "hosting")
	var stranger := _steam_side("Stranger", 3003, "Cal")
	var failed := record(stranger.connection_failed)
	stranger.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "a stranger is turned away")
	var bob := _steam_side("Friend", 2002, "Bob")
	bob.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return bob.is_guest() and host.players.size() == 2), "a friend is let in")
	check(host.is_friend(bob.my_id()) and not host.is_friend(1) and not host.is_friend(99), "in the session too")
	check(not bob.is_friend(1), "only the host can tell")


func test_banned_accounts_are_turned_away() -> void:
	var port := free_port()
	var host := _steam_side("BanHost", 1001, "Ana", port)
	host.bans = WimiSteamBans.new()
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "hosting")
	var rude := _steam_side("Rude", 3003, "Rude")
	rude.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return rude.is_guest() and host.players.size() == 2), "in at first")
	var ended := record(rude.session_ended)
	check(host.ban(rude.my_id()), "banned")
	check(host.bans.has(3003), "the account is on the list")
	check(await wait_until(func() -> bool: return not ended.is_empty() and host.players.size() == 1), "and dropped")
	var failed := record(rude.connection_failed)
	rude.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "back again: turned away")
	if not failed.is_empty():
		check_eq(failed[0][0], rude.config.text("banned"), "why: banned")


func test_a_launch_lobby_is_joined_from_the_command_line() -> void:
	var port := free_port()
	var host := _steam_side("LaunchHost", 1001, "Ana", port)
	host.host_steam(true)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "hosting")
	var guest := _steam_side("LaunchGuest", 2002, "Bob")
	_fake(guest).launch = host.steam_lobby
	check_eq(guest.start_from_command_line(PackedStringArray()), "lobby", "the launch lobby is joined")
	check(await wait_until(func() -> bool: return host.players.size() == 2), "and the guest is in")
	check_eq(guest.take_launch_lobby(), 0, "read once")


func test_a_joiner_is_judged_again_after_the_wait_for_the_lobby() -> void:
	var port := free_port()
	var host := _steam_side("LateHost", 1001, "Ana", port)
	var asked: Array = []
	var game_on: Array = [false]
	host.join_validator = func(_id: int, _request: Dictionary) -> Variant:
		asked.append(game_on[0])
		return "A game is on." if game_on[0] else ""
	_fake(host).hide_members = true
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "hosting")
	var guest := _steam_side("LateGuest", 2002, "Bob")
	var failed := record(guest.connection_failed)
	guest.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return asked == [false]), "at the door, welcome so far")
	game_on[0] = true
	_fake(host).hide_members = false
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the game starts meanwhile: turned away")
	if not failed.is_empty():
		check_eq(failed[0][0], "A game is on.", "told why")
	check_eq([asked, host.players.size()], [[false, true], 1], "never in the session")


func test_opening_a_lobby_is_told_from_joining_one() -> void:
	var net := _menu()
	check(not net.is_opening_lobby(), "at rest")
	net.host_steam(false)
	check(net.is_connecting() and net.is_opening_lobby(), "opening its own")
	net.leave_session()
	check(not net.is_opening_lobby(), "called off")
	net.join_steam(77)
	check(net.is_connecting() and not net.is_opening_lobby(), "joining another's")
