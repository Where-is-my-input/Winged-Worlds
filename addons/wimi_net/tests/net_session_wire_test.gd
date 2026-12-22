extends "net_case.gd"
## What wire 1 (wimi_net 1.4) adds to a session: the guest knows the id the host
## knows it by (my_id), even when its peer reports another one (Understand's
## Steam playtest of 2026-12-03, its tests/shifted_id_peer.gd) over ENet, a
## loopback pair and the fake Steam; each player's public data on the roster
## (set_my_info, info_validator, the size cap and rate limit); the ping; and
## peers from before 1.4 left alone.


## A session with an RPC a guest calls: who the host says asked.
class AskingSession extends WimiNetSession:
	var senders: Array = []

	@rpc("any_peer", "call_remote", "reliable")
	func ask() -> void:
		senders.append(request_sender())


## A guest from before 1.4: its join has no wire and no public data, and it has
## no WimiWire child to send pings to.
class OldGuest extends WimiNetSession:
	func _ready() -> void:
		super._ready()
		var wire := get_node_or_null("WimiWire")
		if wire != null:
			remove_child(wire)
			wire.free()
			_wire = null

	func _on_peer_authenticating(peer_id: int) -> void:
		if multiplayer.is_server() or peer_id != 1:
			super(peer_id)
			return
		(multiplayer as SceneMultiplayer).send_auth(1, var_to_bytes({"kind": "join",
			"protocol": config.protocol_version, "name": local_name(), "key": "", "extra": {}}))


func _quick_config(ping_interval: float = 0.1) -> WimiNetConfig:
	var config := make_config()
	config.ping_interval = ping_interval
	return config


## Lets `seconds` go by (for things that must not happen).
func _pause(seconds: float) -> void:
	await tree.create_timer(seconds).timeout


## The one guest id the host has, 0 for none.
func _guest_id_on(host: WimiNetSession) -> int:
	for id: int in host.players:
		if id > 1:
			return id
	return 0


## A guest whose ENet peer reports its id plus `shift` (the host sees the real one).
func _join_shifted(guest: WimiNetSession, port: int, shift: int) -> ENetMultiplayerPeer:
	var inner := ENetMultiplayerPeer.new()
	check_eq(inner.create_client("127.0.0.1", port), OK, "an ENet client")
	guest.join_custom(WimiShiftedIdPeer.new(inner, inner.get_unique_id() + shift))
	return inner


# --- The guest's id ----------------------------------------------------------------

func test_a_guest_whose_peer_reports_another_id_goes_by_the_hosts() -> void:
	var port := free_port()
	var config := _quick_config()
	var host := make_side("ShiftHost", config, Callable(), AskingSession) as AskingSession
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("ShiftGuest", config, Callable(), AskingSession) as AskingSession
	var inner := _join_shifted(guest, port, 1000)
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	var known := _guest_id_on(host)
	check_eq(known, inner.get_unique_id(), "the host files the guest under its connection's id")
	check_ne(guest.multiplayer.get_unique_id(), known, "while the guest's own peer reports another")
	check_eq(guest.my_id(), known, "my_id() is the host's")
	check(guest.players.has(guest.my_id()), "the guest finds itself on the roster")
	check_eq(guest.name_of(guest.my_id()), "ShiftGuest", "under its own name")
	guest.ask.rpc_id(1)
	check(await wait_until(func() -> bool: return host.senders.size() == 1), "the host heard the request")
	check_eq(host.senders, [guest.my_id()], "and its sender is the guest's my_id()")
	guest.set_my_info({"offer": "pt"})
	check(await wait_until(func() -> bool: return guest.info_of(guest.my_id()).get("offer") == "pt"),
		"the guest's own public data comes back under its my_id()")
	check_eq(host.info_of(known), {"offer": "pt"}, "filed by the host under the same id")
	check(await wait_until(func() -> bool: return guest.ping_ms() >= 0), "its ping is its own")
	check_eq(guest.ping_ms(guest.my_id()), guest.ping_ms(), "asked by id too")


func test_a_shifted_guest_over_loopback_peers() -> void:
	var host := make_side("LoopShiftHost", _quick_config())
	var guest := make_side("LoopShiftGuest", _quick_config())
	var host_peer := WimiLoopbackPeer.new()
	var guest_peer := WimiLoopbackPeer.new()
	host_peer.join(guest_peer, 1, 2)
	host.host_custom(host_peer)
	guest.join_custom(WimiShiftedIdPeer.new(guest_peer, 77))
	host_peer.connect_both()
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	check_eq(guest.multiplayer.get_unique_id(), 77, "its peer says 77")
	check_eq(guest.my_id(), 2, "the host knows it as 2, and so does it")
	check_eq(guest.name_of(guest.my_id()), "LoopShiftGuest", "found on the roster")
	check_eq(host.name_of(2), "LoopShiftGuest", "as on the host's")


func test_a_shifted_guest_over_the_fake_steam() -> void:
	var port := free_port()
	var host_steam := WimiFakeSteam.new(1001, "Ana Steam")
	host_steam.peer_port = port
	var host := make_side("SteamShiftHost", _quick_config(),
		func(net: WimiNetSession) -> void: net.use_steam_service(host_steam))
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "the host is in its lobby")
	var guest_steam := WimiFakeSteam.new(2002, "Bob Steam")
	guest_steam.shift_ids = 500
	var prepare_guest := func(net: WimiNetSession) -> void:
		net.use_steam_service(guest_steam)
		net.my_info = {"offer": "en"}
	var guest := make_side("SteamShiftGuest", _quick_config(), prepare_guest)
	guest.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	var known := _guest_id_on(host)
	check(guest.multiplayer.multiplayer_peer is WimiShiftedIdPeer, "through a peer that reports another id")
	check_eq(guest.multiplayer.get_unique_id(), known + 500, "the guest's peer says another id")
	check_eq(guest.my_id(), known, "my_id() is the host's")
	check_eq(host.player_key_of(known), "steam-2002", "filed under its Steam ID there")
	check_eq(guest.name_of(guest.my_id()), "Bob Steam", "the guest finds itself by its Steam name")
	check_eq(guest.info_of(guest.my_id()), {"offer": "en"}, "and its public data, sent at the door")
	check_eq(host.info_of(known), {"offer": "en"}, "as the host has it")


func test_my_id_out_of_a_session_and_on_the_host() -> void:
	var pair := await connected_pair()
	check_eq(pair[0].my_id(), 1, "the host is 1")
	check_eq(pair[1].my_id(), pair[1].multiplayer.get_unique_id(), "an unshifted guest is its peer's id")
	pair[1].leave_session()
	check_eq(pair[1].my_id(), 1, "out of a session: 1")


# --- Public data -----------------------------------------------------------------

func test_public_data_is_on_everyones_roster() -> void:
	var port := free_port()
	var host := make_side("InfoHost", _quick_config(), func(net: WimiNetSession) -> void:
		net.my_info = {"offer": "pt", "want": "en"})
	var joined_info: Array = []
	host.peer_joined.connect(func(_id: int, info: Dictionary) -> void: joined_info.append(info.get("info")))
	host.host_lan(port, "127.0.0.1")
	check_eq(host.info_of(1), {"offer": "pt", "want": "en"}, "the host's own, set before hosting")
	var guest := make_side("InfoGuest", _quick_config())
	check(guest.set_my_info({"offer": "en", "want": "pt"}), "set before joining")
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	var gid := guest.my_id()
	check_eq(joined_info, [{"offer": "en", "want": "pt"}], "the host hears it as the guest joins")
	check_eq(host.info_of(gid), {"offer": "en", "want": "pt"}, "the host has the guest's")
	check_eq(guest.info_of(1), {"offer": "pt", "want": "en"}, "the guest has the host's")
	check_eq((guest.players[1] as Dictionary).get("name"), "InfoHost", "next to the name")

	var host_heard := record(host.roster_changed)
	var guest_heard := record(guest.roster_changed)
	guest.set_my_info({"offer": "ja", "want": "pt"})
	check(await wait_until(func() -> bool: return host.info_of(gid).get("offer") == "ja"), "a change reaches the host")
	check(await wait_until(func() -> bool: return guest.info_of(gid).get("offer") == "ja"), "and comes back to the guest")
	check(not host_heard.is_empty() and not guest_heard.is_empty(), "roster_changed on both")
	host.set_my_info({"offer": "pt", "want": "ja"})
	check(await wait_until(func() -> bool: return guest.info_of(1).get("want") == "ja"), "the host's change reaches the guest")

	var third := make_side("InfoThird", _quick_config())
	third.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return third.is_guest() and third.players.size() == 3), "a third is in")
	check_eq(third.info_of(gid), {"offer": "ja", "want": "pt"}, "it sees the first guest's")
	check_eq(third.info_of(third.my_id()), {}, "and has none of its own")
	check(not (third.players[third.my_id()] as Dictionary).has("info"), "no info entry for none")

	host_heard.clear()
	guest.set_my_info({"offer": "ja", "want": "pt"})
	await frames(10)
	check_eq(host_heard, [], "the same data again changes nothing")
	guest.set_my_info({})
	check(await wait_until(func() -> bool: return not (host.players[gid] as Dictionary).has("info")),
		"cleared: the entry goes")


func test_a_game_without_public_data_sees_the_same_roster() -> void:
	var pair := await connected_pair()
	var host := pair[0]
	var guest := pair[1]
	check_eq((host.players[guest.my_id()] as Dictionary).keys(), ["name", "key", "steam_id", "extra"],
		"the host's entry as it always was")
	for id: int in guest.players:
		check_eq((guest.players[id] as Dictionary).keys(), ["name"], "the guest's entry for %d as it always was" % id)


func test_the_games_check_corrects_or_turns_away_public_data() -> void:
	var port := free_port()
	var seen: Array = []
	var check_info := func(peer_id: int, info: Dictionary) -> Variant:
		seen.append(peer_id)
		if info.get("offer") == "xx":
			return null
		var fixed := info.duplicate()
		fixed["offer"] = String(info.get("offer", "")).to_lower()
		return fixed
	var host := make_side("CheckHost", _quick_config(), func(net: WimiNetSession) -> void:
		net.info_validator = check_info)
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("CheckGuest", _quick_config(), func(net: WimiNetSession) -> void:
		net.my_info = {"offer": "PT"})
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	var gid := guest.my_id()
	check_has(seen, gid, "the check saw the guest's at the door")
	check_eq(host.info_of(gid), {"offer": "pt"}, "corrected at the door")
	check(await wait_until(func() -> bool: return guest.info_of(gid) == {"offer": "pt"}), "and the guest is shown the correction")
	guest.set_my_info({"offer": "xx"})
	await _pause(0.5)
	check_eq(host.info_of(gid), {"offer": "pt"}, "a change the game turns away is not kept")
	guest.set_my_info({"offer": "EN"})
	check(await wait_until(func() -> bool: return guest.info_of(gid) == {"offer": "en"}), "the next is, corrected")


func test_public_data_is_capped_and_rate_limited() -> void:
	var config := _quick_config(0.0)
	config.info_rate = 0.0
	config.info_burst = 3.0
	var pair := await connected_pair(config, config)
	var host := pair[0]
	var guest := pair[1]
	var gid := guest.my_id()
	var big := {}
	for i in 60:
		big["key%d" % i] = "value%d" % i
	check(not guest.set_my_info(big), "too big: not sent")
	check_eq(guest.my_info, {}, "nor kept")
	# A guest that skips set_my_info and floods the host.
	var heard := record(host.roster_changed)
	guest._wire.info.rpc_id(1, big)
	for i in 10:
		guest._wire.info.rpc_id(1, {"n": i})
	await _pause(0.5)
	check_eq(host.info_of(gid), {"n": 1}, "only the burst (3, the oversized one counted) gets through, the rest dropped")
	check_eq(heard.size(), 2, "one roster each change")
	check(not host.info_of(gid).has("key0"), "the oversized one never got in")


func test_a_huge_change_is_dropped_before_it_is_gone_through() -> void:
	var config := _quick_config(0.0)
	var pair := await connected_pair(config, config)
	var host := pair[0]
	var guest := pair[1]
	var gid := guest.my_id()
	# Cleaned, both would fit max_info_bytes: only the first is worth cleaning.
	guest._wire.info.rpc_id(1, {"t": "x".repeat(1000)})
	var cut := {"t": "x".repeat(config.max_info_text)}
	check(await wait_until(func() -> bool: return host.info_of(gid) == cut), "long text is cut")
	guest._wire.info.rpc_id(1, {"n": 1, "t": "x".repeat(config.max_auth_bytes)})
	guest._wire.info.rpc_id(1, {"n": 2, "k".repeat(config.max_auth_bytes): 1})
	await _pause(0.5)
	check_eq(host.info_of(gid), cut, "over max_auth_bytes: dropped whole")
	guest._wire.info.rpc_id(1, {"n": 3})
	check(await wait_until(func() -> bool: return host.info_of(gid) == {"n": 3}), "the next is heard")


func test_a_guest_paces_its_changes_and_the_last_one_arrives() -> void:
	var config := _quick_config(0.0)
	config.info_rate = 5.0
	config.info_burst = 2.0
	var pair := await connected_pair(config, config)
	var host := pair[0]
	var guest := pair[1]
	var heard := record(host.roster_changed)
	for i in 20:
		guest.set_my_info({"n": i})
	check(await wait_until(func() -> bool: return host.info_of(guest.my_id()) == {"n": 19}), "the latest arrives")
	check_le(heard.size(), 3, "in a few changes, not twenty (%d)" % heard.size())


# --- The ping --------------------------------------------------------------------

func test_the_host_measures_each_guests_ping() -> void:
	var pair := await connected_pair(_quick_config(), _quick_config())
	var host := pair[0]
	var guest := pair[1]
	var gid := guest.my_id()
	check_eq(host.ping_ms(1), 0, "the host's own is 0")
	check(await wait_until(func() -> bool: return host.ping_ms(gid) >= 0), "the host knows the guest's")
	check(await wait_until(func() -> bool: return guest.ping_ms() >= 0), "and the guest its own")
	check_between(host.ping_ms(gid), 0, 2000, "a localhost round trip")
	check_eq(guest.ping_ms(1), 0, "the host's, from a guest")
	guest.leave_session()
	check_eq(guest.ping_ms(), -1, "out of a session: unknown")


func test_no_ping_when_turned_off() -> void:
	var pair := await connected_pair(_quick_config(0.0), _quick_config(0.0))
	await _pause(0.6)
	check_eq(pair[0].ping_ms(pair[1].my_id()), -1, "never measured")
	check_eq(pair[1].ping_ms(), -1, "nor told")


func test_pings_go_at_the_interval_not_every_frame() -> void:
	var host := make_side("RateHost", _quick_config(0.2))
	var guest := make_side("RateGuest", _quick_config(0.2))
	var host_peer := WimiLoopbackPeer.new()
	var guest_peer := WimiLoopbackPeer.new()
	host_peer.join(guest_peer, 1, 2)
	host.host_custom(host_peer)
	guest.join_custom(guest_peer)
	host_peer.connect_both()
	check(await wait_until(func() -> bool: return guest.ping_ms() >= 0), "measured")
	var before := host_peer.sent.size()
	var frames_before := Engine.get_process_frames()
	await _pause(1.0)
	var pings := host_peer.sent.size() - before
	check_between(pings, 3, 7, "about one ping per 0.2 s in a second (%d over %d frames)"
		% [pings, Engine.get_process_frames() - frames_before])


func test_a_ping_reply_the_guest_doesnt_owe_is_ignored() -> void:
	var config := _quick_config(30.0)
	var pair := await connected_pair(config, config)
	var host := pair[0]
	var guest := pair[1]
	check(await wait_until(func() -> bool: return host.ping_ms(guest.my_id()) >= 0), "the first ping, soon after joining")
	var gid := guest.my_id()
	var measured := host.ping_ms(gid)
	guest._wire.pong.rpc_id(1, Time.get_ticks_msec() - 5000)
	guest._wire.pong.rpc_id(1, "late")
	await _pause(0.3)
	check_eq(host.ping_ms(gid), measured, "made-up replies change nothing")
	# A ping the guest owes, and a reply to another one.
	host._ping_out[gid] = Time.get_ticks_msec()
	guest._wire.pong.rpc_id(1, Time.get_ticks_msec() - 5000)
	await _pause(0.3)
	check_eq(host.ping_ms(gid), measured, "a reply to a ping never sent changes nothing")
	check(host._ping_out.has(gid), "the ping is still owed")


func test_shared_pings_reach_the_other_guests() -> void:
	var config := _quick_config()
	config.share_pings = true
	var port := free_port()
	var host := make_side("ShareHost", config)
	host.host_lan(port, "127.0.0.1")
	var a := make_side("ShareA", config)
	a.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return a.is_guest() and a.players.size() == 2), "A is in")
	var b := make_side("ShareB", config)
	b.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return b.is_guest() and b.players.size() == 3), "B is in")
	check(await wait_until(func() -> bool: return b.ping_ms(a.my_id()) >= 0), "B knows A's ping")
	check(await wait_until(func() -> bool: return a.ping_ms(b.my_id()) >= 0), "and A knows B's")


func test_without_sharing_a_guest_knows_only_its_own() -> void:
	var port := free_port()
	var host := make_side("OwnHost", _quick_config())
	host.host_lan(port, "127.0.0.1")
	var a := make_side("OwnA", _quick_config())
	a.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return a.is_guest() and a.players.size() == 2), "A is in")
	var b := make_side("OwnB", _quick_config())
	b.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return b.ping_ms() >= 0 and a.ping_ms() >= 0), "each knows its own")
	await _pause(0.3)
	check_eq(b.ping_ms(a.my_id()), -1, "not A's")


# --- Peers from before 1.4 -------------------------------------------------------

func test_a_guest_from_before_is_let_in_and_never_pinged() -> void:
	var port := free_port()
	var host := make_side("NewHost", _quick_config())
	host.my_info = {"offer": "pt"}
	host.host_lan(port, "127.0.0.1")
	var old := make_side("OldOne", _quick_config(), Callable(), OldGuest)
	old.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return old.is_guest() and host.players.size() == 2), "the old guest is in")
	var oid := _guest_id_on(host)
	check_eq(host.info_of(oid), {}, "with no public data")
	await _pause(0.6)
	check_eq(host.ping_ms(oid), -1, "never pinged: it has nothing to answer with")
	check(not host._ping_out.has(oid), "no ping owed")
	check_eq(old.name_of(1), "NewHost", "the roster reaches it")


func test_a_guest_of_a_host_from_before_keeps_its_changes_to_itself() -> void:
	var pair := await connected_pair(_quick_config(0.0), _quick_config(0.0))
	var host := pair[0]
	var guest := pair[1]
	# What a 1.3 host's welcome leaves a guest with: no wire, no id.
	guest._host_wire = 0
	guest.set_my_info({"offer": "pt"})
	await _pause(0.3)
	check_eq(host.info_of(guest.my_id()), {}, "nothing sent to a host that can't read it")


func test_the_session_nodes_own_rpcs_are_those_of_before() -> void:
	# Godot numbers a node's RPCs in name order and checks the set between peers
	# ("rpc node checksum"): the wire-1 messages live on the WimiWire child, so
	# a build on 1.3 and one on 1.4 still talk.
	var names: Array = []
	for key: Variant in ((WimiNetSession as Script).get_rpc_config() as Dictionary):
		names.append(String(key))
	names.sort()
	check_eq(names, ["_receive_roster", "_snapshot_part"], "the same two as in 1.3")
	var net := make_side("WireChild")
	check(net.get_node_or_null("WimiWire") is WimiNetSession.WimiWire, "the new ones are on a child")
