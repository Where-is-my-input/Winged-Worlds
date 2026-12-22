extends "net_case.gd"
## hold_roster() and WimiNetConfig.relay_guests: who leaves is the host's secret until it says so, and guests know no
## peer but the host.


func _config() -> WimiNetConfig:
	var config := make_config()
	config.relay_guests = false
	return config


## A host and two guests, everyone on everyone's roster.
func _three(config: WimiNetConfig) -> Array[WimiNetSession]:
	var pair := await connected_pair(config, config)
	var other := make_side("Other", config)
	other.join_lan("127.0.0.1", (pair[0].multiplayer.multiplayer_peer as ENetMultiplayerPeer).host.get_local_port())
	check(await wait_until(func() -> bool:
		return pair[0].players.size() == 3 and pair[1].players.size() == 3 and other.players.size() == 3), "three in")
	var out: Array[WimiNetSession] = [pair[0], pair[1], other]
	return out


func test_who_leaves_is_held_back_until_the_release() -> void:
	var three := await _three(_config())
	var host := three[0]
	var guest := three[1]
	var heard := record(host.peer_left)
	var told := record(guest.peer_left)
	var changed := record(guest.roster_changed)
	var gone := three[2].my_id()
	host.hold_roster()
	check(host.is_holding_roster(), "held")
	three[2].leave_session()
	check(await wait_until(func() -> bool: return heard.size() == 1), "the host's game hears it at once")
	await frames(20)
	check_eq(guest.players.size(), 3, "the other guest still has everyone")
	check(told.is_empty() and changed.is_empty(), "and heard nothing")
	host.release_roster()
	check(await wait_until(func() -> bool: return told.size() == 1), "until the release")
	if not told.is_empty():
		check_eq(int((told[0] as Array)[0]), gone, "then who it was")
	check(not host.is_holding_roster(), "no longer held")


func test_only_a_host_holds_and_leaving_ends_it() -> void:
	var pair := await connected_pair(_config(), _config())
	pair[1].hold_roster()
	check(not pair[1].is_holding_roster(), "a guest has nothing to hold")
	pair[0].hold_roster()
	pair[0].leave_session()
	check(not pair[0].is_holding_roster(), "the next session starts without")


func test_a_steam_lobby_keeps_its_count_while_held() -> void:
	var service := WimiFakeSteam.new()
	service.peer_port = free_port()
	var host := make_side("SteamHost", _config(), func(net: WimiNetSession) -> void: net.use_steam_service(service))
	host.host_steam(true)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "hosting on the fake Steam")
	var count := func() -> String: return service.lobby_data(host.steam_lobby, WimiSteamLobbies.KEY_PLAYERS)
	var before: String = count.call()
	host.hold_roster()
	host.players[99] = {"name": "Someone"}
	host._publish_lobby()
	check_eq(count.call(), before, "the lobby says what it said")
	host.release_roster()
	check_ne(count.call(), before, "and the truth after")


func test_guests_are_not_peers_of_each_other() -> void:
	var three := await _three(_config())
	check_eq(three[1].multiplayer.get_peers(), PackedInt32Array([1]), "a guest's only peer is the host")
	check_eq(three[1].name_of(three[2].my_id()), three[2].local_name(), "it knows the others from the roster")
	var usual := await _three(make_config())
	check_eq(usual[1].multiplayer.get_peers().size(), 2, "without the option they are, as always")
