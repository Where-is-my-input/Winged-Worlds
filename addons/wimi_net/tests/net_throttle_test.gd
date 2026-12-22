extends "net_case.gd"
## WimiNetConfig.enet_keep_unreliable over a line that gets worse and stays so
## (a WimiLagProxy): off, ENet drops unreliable messages on purpose, as it
## always did; on, every one is sent, both ways.

const MESSAGES := 120


## A session that counts what it is sent.
class CountingSession extends WimiNetSession:
	var heard: int = 0

	@rpc("any_peer", "call_remote", "unreliable")
	func tell(_n: int) -> void:
		heard += 1

	## Its acks are what ENet times the line by.
	@rpc("any_peer", "call_remote", "reliable")
	func tick(_n: int) -> void:
		pass


var _proxy: WimiLagProxy = null


func after_each() -> void:
	if _proxy != null:
		_proxy.stop()
		_proxy = null
	await super()


func _config(keep: bool) -> WimiNetConfig:
	var config := make_config()
	config.enet_keep_unreliable = keep
	return config


## The share of unreliable packets `net` still sends to `peer_id`, of
## ENetPacketPeer.PACKET_THROTTLE_SCALE.
func _throttle(net: WimiNetSession, peer_id: int) -> int:
	var enet := net.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	return int(enet.get_peer(peer_id).get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE))


## A pair over a good line that turns bad, MESSAGES each way afterwards.
## {host, guest: the throttles; to_guest, to_host: how many arrived}; empty
## when they never met.
func _through_a_worse_line(host_keeps: bool, guest_keeps: bool) -> Dictionary:
	var port := free_port()
	var host := make_side("ThrottleHost", _config(host_keeps), Callable(), CountingSession) as CountingSession
	host.host_lan(port, "127.0.0.1")
	var proxy_port := free_port()
	_proxy = WimiLagProxy.new()
	if not check(_proxy.start(proxy_port, port), "the relay started"):
		return {}
	var guest := make_side("ThrottleGuest", _config(guest_keeps), Callable(), CountingSession) as CountingSession
	guest.join_lan("127.0.0.1", proxy_port)
	if not check(await wait_until(func() -> bool: return guest.is_guest() and host.players.size() == 2),
			"the guest is in"):
		return {}
	var id := guest.my_id()
	_proxy.set_profile({"delay_ms": 250.0})
	# The acks of these come back late, for long enough to be noticed.
	for i in 60:
		host.tick.rpc_id(id, i)
		guest.tick.rpc_id(1, i)
		await tree.create_timer(0.02).timeout
	await tree.create_timer(0.8).timeout
	for i in MESSAGES:
		host.tell.rpc_id(id, i)
		guest.tell.rpc_id(1, i)
		await frames(1)
	await tree.create_timer(1.0).timeout
	return {"host": _throttle(host, id), "guest": _throttle(guest, 1), "to_guest": guest.heard, "to_host": host.heard}


func test_off_enet_drops_messages_on_purpose() -> void:
	check(not WimiNetConfig.new().enet_keep_unreliable, "off unless a game asks")
	var seen := await _through_a_worse_line(false, false)
	if seen.is_empty():
		return
	check_lt(seen["host"], ENetPacketPeer.PACKET_THROTTLE_SCALE, "the host sends fewer")
	check_lt(seen["to_guest"], MESSAGES, "and the guest misses some")


func test_on_every_message_is_sent() -> void:
	var seen := await _through_a_worse_line(true, true)
	if seen.is_empty():
		return
	check_eq(seen["host"], ENetPacketPeer.PACKET_THROTTLE_SCALE, "the host drops none on purpose")
	check_eq(seen["guest"], ENetPacketPeer.PACKET_THROTTLE_SCALE, "nor does the guest")
	check_eq(seen["to_guest"], MESSAGES, "the guest heard them all")
	check_eq(seen["to_host"], MESSAGES, "and the host")


func test_the_hosts_setting_is_enough() -> void:
	var seen := await _through_a_worse_line(true, false)
	if seen.is_empty():
		return
	check_eq(seen["host"], ENetPacketPeer.PACKET_THROTTLE_SCALE, "the host drops none on purpose")
	check_eq(seen["guest"], ENetPacketPeer.PACKET_THROTTLE_SCALE, "the guest was told, and drops none either")
