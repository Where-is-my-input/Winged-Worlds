extends WimiTestCase
## The netcode test tools: WimiLoopbackPeer (RPCs with no socket),
## WimiLagProxy (a bad connection over localhost UDP) and WimiSnapshotClock
## (interpolation through late, bunched and stalled snapshots). Ported from
## UnsTRUCK tests/loopback_peer.gd, tests/net_lag_proxy.gd and
## tests/net_lag_units_test.gd (_test_clock_host_stall).

var _branches: Array[Node] = []
var _proxy: WimiLagProxy = null
var _sockets: Array[PacketPeerUDP] = []


## A node with an RPC, at the same path on both sides.
class Echo extends Node:
	var heard: Array = []

	@rpc("any_peer", "call_remote", "reliable")
	func hear(value: Variant) -> void:
		heard.append([multiplayer.get_remote_sender_id(), value])


func after_each() -> void:
	if _proxy != null:
		_proxy.stop()
		_proxy = null
	for socket in _sockets:
		socket.close()
	_sockets.clear()
	for branch in _branches:
		var path := branch.get_path()
		branch.free()
		tree.set_multiplayer(null, path)
	_branches.clear()


func _side(label: String) -> Echo:
	var branch := Node.new()
	branch.name = label
	tree.root.add_child(branch)
	tree.set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	_branches.append(branch)
	var echo := Echo.new()
	echo.name = "Echo"
	branch.add_child(echo)
	return echo


func _udp(port: int = 0) -> PacketPeerUDP:
	var socket := PacketPeerUDP.new()
	_sockets.append(socket)
	if port > 0:
		socket.bind(port, "127.0.0.1")
	return socket


func _free_port() -> int:
	var base := 30000 + int((OS.get_process_id() * 97 + (Time.get_ticks_usec() >> 3)) % 20000)
	for i in 300:
		var probe := PacketPeerUDP.new()
		var ok := probe.bind(base + i, "127.0.0.1") == OK
		probe.close()
		if ok:
			return base + i
	return base


func test_loopback_peers_carry_rpcs_both_ways() -> void:
	var host := _side("LoopA")
	var guest := _side("LoopB")
	var host_peer := WimiLoopbackPeer.new()
	var guest_peer := WimiLoopbackPeer.new()
	host_peer.join(guest_peer, 1, 7)
	host.multiplayer.multiplayer_peer = host_peer
	guest.multiplayer.multiplayer_peer = guest_peer
	host_peer.connect_both()
	await frames(2)
	check_eq(host.multiplayer.get_peers(), PackedInt32Array([7]), "the host sees the guest")
	check_eq(guest.multiplayer.get_unique_id(), 7, "the guest has its id")
	host.hear.rpc_id(7, {"hello": Vector2(1, 2)})
	guest.hear.rpc_id(1, "back")
	check(await wait_until(func() -> bool: return not guest.heard.is_empty() and not host.heard.is_empty()), "both heard")
	check_eq(guest.heard, [[1, {"hello": Vector2(1, 2)}]], "the guest got the host's call")
	check_eq(host.heard, [[7, "back"]], "the host got the guest's")
	check(host_peer.sent.size() > 0 and host_peer.bytes_sent() > 0, "what was put is counted")
	var gone: Array = []
	host.multiplayer.peer_disconnected.connect(func(id: int) -> void: gone.append(id))
	guest_peer.close()
	check(await wait_until(func() -> bool: return not gone.is_empty()), "the host hears the guest's end close")
	check_eq(gone, [7], "by its id")
	host_peer.close()


func test_lag_proxy_relays_both_ways() -> void:
	var server_port := _free_port()
	var server := _udp(server_port)
	var proxy_port := _free_port()
	_proxy = WimiLagProxy.new()
	check(_proxy.start(proxy_port, server_port, WimiLagProxy.PROFILES["home"]), "the relay started")
	check(_proxy.is_running(), "and runs")
	var client := _udp()
	client.set_dest_address("127.0.0.1", proxy_port)
	var started := Time.get_ticks_msec()
	client.put_packet("ping".to_utf8_buffer())
	check(await wait_until(func() -> bool: return server.get_available_packet_count() > 0, 3.0), "the host got it")
	var took_up := Time.get_ticks_msec() - started
	if server.get_available_packet_count() > 0:
		check_eq(server.get_packet().get_string_from_utf8(), "ping", "unchanged")
		server.set_dest_address(server.get_packet_ip(), server.get_packet_port())
		server.put_packet("pong".to_utf8_buffer())
	check(await wait_until(func() -> bool: return client.get_available_packet_count() > 0, 3.0), "the reply came back")
	if client.get_available_packet_count() > 0:
		check_eq(client.get_packet().get_string_from_utf8(), "pong", "through the relay")
	check(took_up >= 20, "held back about the profile's delay (%d ms)" % took_up)
	var stats := _proxy.stats()
	check_eq(stats["sent"], [1, 1], "one each way")
	_proxy.set_profile({"loss": 1.0})
	for i in 5:
		client.put_packet("lost".to_utf8_buffer())
	await frames(10)
	check_eq(server.get_available_packet_count(), 0, "a profile losing everything delivers nothing")
	check_eq((_proxy.stats()["dropped"] as Array)[0], 5, "and counts what it dropped")
	_proxy.stop()
	check(not _proxy.is_running(), "stopped")
	_proxy.stop()


func test_lag_proxy_refuses_a_busy_port() -> void:
	var busy := _free_port()
	_udp(busy)
	var proxy := WimiLagProxy.new()
	check(not proxy.start(busy, busy + 1), "a port in use can't be listened on")
	check(not proxy.is_running(), "and nothing runs")
	proxy.stop()


## A run of the render clock: snapshots every 3 of the host's ticks, landing
## 5-7 of ours later (and `hiccups` every 4 s, held 12 more for 0.4 s), the
## host's game standing still for `stall` of our ticks at 10 s in and then
## catching up 8. What it drew: {back: ticks it went back, past: ticks past the
## newest snapshot from 2 s after the stall on, worst_step, least_step,
## rebased}.
func _clock_run(stall: int, hiccups: bool, seconds: float) -> Dictionary:
	var clock := WimiSnapshotClock.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 69
	var server := 10000
	var in_flight: Array = []
	var newest := -1
	var stall_from := 600
	var stall_left := 0
	var settled_from := stall_from + stall + 120
	var back := 0
	var past := 0
	var worst_step := 0.0
	var least_step := INF
	var last := -1.0
	for local in int(seconds * 60.0):
		var steps := 1
		if local == stall_from:
			stall_left = stall
		if stall_left > 0:
			stall_left -= 1
			steps = 0 if stall_left > 0 else 8
		for i in steps:
			server += 1
			if server % 3 == 0:
				var late := 5 + rng.randi_range(0, 2)
				if hiccups and local % 240 < 24:
					late += 12 - ((local % 240) >> 1)
				in_flight.append([local + late, server])
		var keep: Array = []
		for packet: Array in in_flight:
			if int(packet[0]) <= local:
				clock.heard(int(packet[1]))
				newest = maxi(newest, int(packet[1]))
			else:
				keep.append(packet)
		in_flight = keep
		clock.advance()
		var drawn := clock.render_tick
		if last >= 0.0:
			if drawn < last - 0.0001:
				back += 1
			if local >= settled_from:
				worst_step = maxf(worst_step, drawn - last)
				least_step = minf(least_step, drawn - last)
				if drawn > float(newest) + 0.5:
					past += 1
		last = drawn
	return {"back": back, "past": past, "worst_step": worst_step, "least_step": least_step, "rebased": clock.rebased}


func test_clock_rides_out_hiccups_and_host_stalls() -> void:
	var calm := _clock_run(0, true, 40.0)
	check(int(calm["back"]) == 0 and int(calm["rebased"]) == 0,
		"hiccups alone never set it back nor start its record again (%s)" % calm)
	for stall: int in [60, 120]:
		var run := _clock_run(stall, false, 45.0)
		check_eq(run["back"], 0, "%d-tick stall: the clock never goes back" % stall)
		check(int(run["past"]) <= 30, "%d-tick stall: from 2 s after, at most half a second past the newest snapshot (%d)"
			% [stall, int(run["past"])])
		check(float(run["least_step"]) >= 0.85 and float(run["worst_step"]) <= 1.15,
			"%d-tick stall: a steady pace (%.2f-%.2f ticks a tick)" % [stall, float(run["least_step"]), float(run["worst_step"])])


func test_clock_samples_between_snapshots() -> void:
	var clock := WimiSnapshotClock.new()
	var window := {}
	check(clock.sample(window).is_empty(), "nothing before any snapshot")
	WimiSnapshotClock.add_sample(window, 100, Transform3D(Basis(), Vector3.ZERO), Vector3(60, 0, 0), [0.0])
	WimiSnapshotClock.add_sample(window, 106, Transform3D(Basis(), Vector3(6, 0, 0)), Vector3(60, 0, 0), [1.0])
	WimiSnapshotClock.add_sample(window, 103, Transform3D(Basis(), Vector3(3, 0, 0)), Vector3(60, 0, 0), [0.5])
	WimiSnapshotClock.add_sample(window, 103, Transform3D(Basis(), Vector3(99, 0, 0)), Vector3.ZERO)
	check_eq((window["samples"] as Array).map(func(s: Array) -> int: return int(s[0])), [100, 103, 106],
		"kept in tick order, each tick once")
	clock.render_tick = 101.5
	var mid := clock.sample(window)
	check_near((mid[0] as Transform3D).origin, Vector3(1.5, 0, 0), 0.001, "between two snapshots")
	check_near(float((mid[2] as Array)[0]), 0.25, 0.001, "extras lerped too")
	clock.render_tick = 108.0
	var ahead := clock.sample(window)
	var per_tick := 60.0 / float(Engine.physics_ticks_per_second)
	check_near((ahead[0] as Transform3D).origin, Vector3(6.0 + 2.0 * per_tick, 0, 0), 0.001,
		"carried on along its velocity past the newest")
	clock.render_tick = 99.0
	check(clock.sample(window).is_empty(), "not drawn before its first snapshot")
	WimiSnapshotClock.add_sample(window, 109, Transform3D(Basis(), Vector3(50, 0, 0)), Vector3.ZERO, [], true)
	clock.render_tick = 107.0
	var held := clock.sample(window)
	check(bool(held[4]) and (held[0] as Transform3D).origin.is_equal_approx(Vector3(6, 0, 0)),
		"held where it was until a cut snapshot is reached")
	clock.render_tick = 109.0
	check_eq(clock.sample(window)[5], 109, "the cut reached")
	WimiSnapshotClock.add_look(window, 100, Vector2(0, 0))
	WimiSnapshotClock.add_look(window, 110, Vector2(1, 0))
	clock.render_tick = 105.0
	check_near(clock.sample_look(window), Vector2(0.5, 0), 0.001, "looks between too")
	check_eq(WimiSnapshotClock.newest_look(window), Vector2(1, 0), "the newest look")
	WimiSnapshotClock.clear_samples(window)
	check(clock.sample(window).is_empty(), "cleared")


func test_clock_starts_at_the_first_snapshot() -> void:
	var clock := WimiSnapshotClock.new()
	check_eq(clock.render_tick, -1.0, "not running before a snapshot")
	clock.advance()
	check_eq(clock.render_tick, -1.0, "nor after a tick")
	clock.heard(500)
	check_eq(clock.render_tick, 500.0 - clock.delay_min, "delay_min behind the first")
	check_eq(clock.newest(), 500, "the newest heard")
