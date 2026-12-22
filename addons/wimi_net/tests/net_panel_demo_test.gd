extends WimiTestCase
## The demo panel works offline: it hosts over LAN without Steam, a local guest
## joins it from a second session in this process, and leaving closes it all;
## all of it on the panel's own multiplayer, never the root's, which a game that
## installs the module keeps for its own networking.


func test_the_demo_hosts_and_a_local_guest_joins() -> void:
	var demo: Control = (load("res://addons/wimi_net/demo/net_panel_demo.tscn") as PackedScene).instantiate()
	add_node(demo)
	# A game's own networking on the root's multiplayer, listening for peers.
	var root_api: MultiplayerAPI = demo.get_tree().root.multiplayer
	var heard: Array[int] = []
	var listen := func(id: int) -> void: heard.append(id)
	root_api.peer_connected.connect(listen)
	root_api.peer_disconnected.connect(listen)
	await frames(1)
	var session: WimiNetSession = demo.get("session")
	check(session != null, "the panel made its session")
	check(not session.steam.available(), "Steam is off in a test")
	check(session.multiplayer != root_api, "the panel's session has a multiplayer of its own")
	var probe := PacketPeerUDP.new()
	var port := 31000 + OS.get_process_id() % 2000
	while probe.bind(port, "127.0.0.1") != OK:
		port += 1
	probe.close()
	session.config.default_port = port
	session.host(WimiNetSession.HostMode.LAN)
	check(session.is_host(), "hosting over LAN")
	demo.call("_add_local_guest")
	check(await wait_until(func() -> bool: return session.players.size() == 2), "the local guest is in")
	demo.call("_refresh")
	var players: Label = demo.get("_players")
	check_has(players.text, "Local guest 1", "the panel lists it")
	demo.call("_drop_local_guests")
	check(await wait_until(func() -> bool: return session.players.size() == 1), "the guest left")
	session.leave_session()
	check(not session.in_session(), "and the host is out")
	check(root_api.multiplayer_peer is OfflineMultiplayerPeer and heard.is_empty(),
		"the root's multiplayer, a game's own, stayed offline and heard none of it (%s)" % str(heard))
	root_api.peer_connected.disconnect(listen)
	root_api.peer_disconnected.disconnect(listen)
