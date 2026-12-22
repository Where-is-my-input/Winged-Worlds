extends "net_case.gd"
## hold_messages() and WimiNetConfig.enet_silence_limit: a guest whose game
## loads for longer than its host waits is kept, hears nothing until it is ready
## and then everything in order; one whose connection nobody services is
## dropped; a host that goes meanwhile is heard.

## How long the hosts here wait for a guest that answers nothing, seconds, and
## how long the guests load.
const LIMIT := 1.0
const LOAD := 3.5


## A session that keeps what it is told.
class ToldSession extends WimiNetSession:
	var told: Array[int] = []

	@rpc("authority", "call_remote", "reliable")
	func tell(n: int) -> void:
		told.append(n)


var _polled: Array[WimiNetSession] = []


## A hold is the whole tree's: the host in this process is polled by hand, as
## its own process would.
func before_each() -> void:
	tree.process_frame.connect(_poll_hosts)


func after_each() -> void:
	tree.process_frame.disconnect(_poll_hosts)
	_polled.clear()
	tree.multiplayer_poll = true
	await super()


func _poll_hosts() -> void:
	if tree.multiplayer_poll:
		return
	for host in _polled:
		if host.in_session():
			host.multiplayer.poll()


func _pair() -> Array[ToldSession]:
	var config := make_config()
	config.enet_silence_limit = LIMIT
	var port := free_port()
	var host := make_side("HoldHost", config, Callable(), ToldSession) as ToldSession
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("HoldGuest", config, Callable(), ToldSession) as ToldSession
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	_polled.append(host)
	var out: Array[ToldSession] = [host, guest]
	return out


func test_a_guest_that_loads_for_long_is_kept() -> void:
	var pair := await _pair()
	var host := pair[0]
	var guest := pair[1]
	guest.hold_messages()
	check(guest.is_holding_messages() and not tree.multiplayer_poll, "held")
	var expected: Array[int] = []
	for i in 35:
		host.tell.rpc_id(guest.my_id(), i)
		expected.append(i)
		await tree.create_timer(LOAD / 35.0).timeout
	check_eq(host.players.size(), 2, "the host still has the guest, %.1f s on" % LOAD)
	check(guest.told.is_empty(), "which was told nothing yet")
	guest.release_messages()
	check(not guest.is_holding_messages() and tree.multiplayer_poll, "released")
	check(await wait_until(func() -> bool: return guest.told.size() >= expected.size()), "then it is told")
	check_eq(guest.told, expected, "everything, in order")
	check(guest.is_guest(), "and it is still in")


func test_a_guest_nobody_services_is_dropped() -> void:
	var pair := await _pair()
	tree.multiplayer_poll = false
	check(await wait_until(func() -> bool: return pair[0].players.size() == 1, LOAD), "the host lets go of it")
	tree.multiplayer_poll = true


func test_the_limit_is_raised_for_a_while() -> void:
	var pair := await _pair()
	for net in pair:
		net.allow_silence(LIMIT * 20.0)
	tree.multiplayer_poll = false
	await tree.create_timer(LOAD).timeout
	check_eq(pair[0].players.size(), 2, "nobody services the guest for %.1f s, and the host still has it" % LOAD)
	tree.multiplayer_poll = true
	pair[0].tell.rpc_id(pair[1].my_id(), 7)
	check(await wait_until(func() -> bool: return pair[1].told == ([7] as Array[int])), "back, it is told as ever")


func test_the_configs_limit_is_back_after() -> void:
	var pair := await _pair()
	pair[0].allow_silence(LIMIT * 20.0)
	pair[0].allow_silence(0.0, pair[1].my_id())
	tree.multiplayer_poll = false
	check(await wait_until(func() -> bool: return pair[0].players.size() == 1, LOAD), "the host lets go of a guest nobody services")
	tree.multiplayer_poll = true


## ENet's own limit is 5 s or more: one that lets go sooner is ours.
func test_a_limit_without_one_in_the_config() -> void:
	check_eq(await _left_unserviced(false), 1, "let go of after the limit asked for")


func test_enets_own_is_back_after() -> void:
	check_eq(await _left_unserviced(true), 2, "kept: ENet waits longer than that")


## The players a host has once nobody serviced its guest for a while, its limit lowered
## and, with `back`, put back.
func _left_unserviced(back: bool) -> int:
	var pair := await connected_pair()
	pair[0].allow_silence(LIMIT, pair[1].my_id())
	if back:
		pair[0].allow_silence(0.0)
	_polled.append(pair[0])
	tree.multiplayer_poll = false
	await wait_until(func() -> bool: return pair[0].players.size() == 1, LOAD)
	tree.multiplayer_poll = true
	return pair[0].players.size()


func test_a_host_that_closes_is_heard_meanwhile() -> void:
	var pair := await _pair()
	var ended := record(pair[1].session_ended)
	pair[1].hold_messages()
	await frames(2)
	pair[0].leave_session()
	check(await wait_until(func() -> bool: return ended.size() == 1, 1.0), "the guest hears that it ended")
	check(not pair[1].in_session() and not pair[1].is_holding_messages(), "and is out, holding nothing")
	check(tree.multiplayer_poll, "with the tree listening again")


func test_a_host_that_vanishes_is_noticed_meanwhile() -> void:
	var pair := await _pair()
	var ended := record(pair[1].session_ended)
	pair[1].hold_messages()
	# Nobody polls it any more: it answers nothing, and says nothing.
	_polled.clear()
	check(await wait_until(func() -> bool: return ended.size() == 1, LIMIT * 2.0 + 2.0), "the guest notices")
	check(not pair[1].is_holding_messages() and tree.multiplayer_poll, "and holds nothing any more")


func test_a_loading_host_lets_nobody_in_until_it_is_ready() -> void:
	var port := free_port()
	var host := make_side("HoldHost")
	host.host_lan(port, "127.0.0.1")
	host.hold_messages()
	var guest := make_side("HoldGuest")
	guest.join_lan("127.0.0.1", port)
	_polled.append(guest)
	await tree.create_timer(1.0).timeout
	check(guest.is_connecting() and host.players.size() == 1, "the guest knocks")
	host.release_messages()
	check(await wait_until(func() -> bool: return guest.is_guest() and host.players.size() == 2), "and is let in after")


func test_off_unless_a_game_asks() -> void:
	make_side("Nowhere").allow_silence(5.0) # out of a session: nothing to do
	check_eq(WimiNetConfig.new().enet_silence_limit, 0.0, "ENet's own limits")
	var net := make_side("Alone")
	check(not net.is_holding_messages(), "nothing held")
	tree.multiplayer_poll = false
	net.release_messages()
	check(not tree.multiplayer_poll, "a game's own multiplayer_poll is left alone")
	tree.multiplayer_poll = true


## With config.rejoin_check a second copy knocks while the first one loads: it reads
## no ping, but says it is there.
func test_a_guest_that_loads_isnt_taken_for_crashed() -> void:
	var config := make_config()
	config.rejoin_check = 1.0
	var port := free_port()
	var host := make_side("LoadHost", config)
	host.host_lan(port, "127.0.0.1")
	var first := make_side("LoadFirst", config)
	first.player_key = "one-profile"
	first.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return first.is_guest() and first.players.size() == 2), "the first is in")
	_polled.append(host)
	first.hold_messages()
	var second := make_side("LoadSecond", config)
	second.player_key = "one-profile"
	var poll := func() -> void: second.multiplayer.poll()
	tree.process_frame.connect(poll)
	second.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return second.is_guest() and host.players.size() == 3), "the second too")
	check_eq([host.player_key_of(first.my_id()), host.player_key_of(second.my_id())], ["one-profile", "one-profile#2"], "as two players")
	tree.process_frame.disconnect(poll)
	first.release_messages()
	await frames(5)
	check(first.is_guest(), "and the first is still in once it has loaded")
