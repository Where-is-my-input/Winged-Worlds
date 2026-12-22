class_name WimiLagProxy
extends RefCounted
## A bad internet connection between a client and its host, for tests and
## netcode tuning: a UDP relay on a thread of its own. The client connects to
## `listen_port` instead of the host, and every datagram either way is held
## back, jittered, sometimes dropped and now and then let overtake the one
## before, then passed on. It works under ENet, not over it, so every channel
## (unreliable snapshots, reliable RPCs and their resends) meets the same
## weather a real connection would.
##
##   var proxy := WimiLagProxy.new()
##   proxy.start(24100, host_port, WimiLagProxy.PROFILES["far"])
##   client.join_lan("127.0.0.1", 24100)
##   ...
##   proxy.stop()                       # always: it owns a thread and two sockets
##
## A profile describes one direction; both directions get the same, each with
## its own dice:
##   delay_ms    the least a datagram takes
##   jitter_ms   up to this much more, at random; datagrams still arrive in
##               order unless reordered, so a slow one holds up those behind it
##   loss        the share dropped outright
##   reorder     the share that skip the queue (sent on their own delay)
##   spike_every seconds, on average, between hiccups when for spike_len_ms
##               everything takes spike_ms longer, then lands at once; 0: none

## "home" is a friend across town; "far" a friend in the next country; "bad"
## the same on a congested evening over Wi-Fi.
const PROFILES := {
	"lan": {"delay_ms": 0.0, "jitter_ms": 0.0, "loss": 0.0, "reorder": 0.0, "spike_every": 0.0},
	"home": {"delay_ms": 25.0, "jitter_ms": 10.0, "loss": 0.005, "reorder": 0.0, "spike_every": 0.0},
	"far": {"delay_ms": 50.0, "jitter_ms": 25.0, "loss": 0.01, "reorder": 0.005, "spike_every": 8.0,
		"spike_ms": 120.0, "spike_len_ms": 250.0},
	"bad": {"delay_ms": 70.0, "jitter_ms": 40.0, "loss": 0.03, "reorder": 0.01, "spike_every": 4.0,
		"spike_ms": 200.0, "spike_len_ms": 400.0},
}

## How often the relay looks for datagrams, microseconds: well under a physics
## tick, so the delay it adds is the profile's and not its own.
const POLL_USEC := 250

var _listen := PacketPeerUDP.new()
var _upstream := PacketPeerUDP.new()
var _thread: Thread = null
var _mutex := Mutex.new()
var _running: bool = false
var _profile: Dictionary = PROFILES["lan"]
## The client's address, learnt from its first datagram.
var _client_ip: String = ""
var _client_port: int = 0
## Per direction, 0 up (client to host) and 1 down: [[due usec, bytes]...] in
## due order, and the last due handed out, which the next one in order may not
## land before.
var _queues: Array = [[], []]
var _last_due: Array[int] = [0, 0]
var _spike_until: Array[int] = [0, 0]
var _rng := RandomNumberGenerator.new()
var _stats := {"sent": [0, 0], "dropped": [0, 0], "reordered": [0, 0], "spikes": [0, 0]}


## Relays `listen_port` on 127.0.0.1 to the host's `server_port` there. False
## (and nothing left open) if either socket could not be opened.
func start(listen_port: int, server_port: int, profile: Dictionary = PROFILES["lan"], seed_value: int = 69) -> bool:
	if _running:
		return false
	_rng.seed = seed_value
	_profile = profile.duplicate()
	if _listen.bind(listen_port, "127.0.0.1") != OK:
		_listen.close()
		return false
	if _upstream.bind(0, "127.0.0.1") != OK:
		_listen.close()
		_upstream.close()
		return false
	_upstream.set_dest_address("127.0.0.1", server_port)
	_running = true
	_thread = Thread.new()
	_thread.start(_loop)
	return true


## Stops the relay thread and closes both sockets. Safe to call twice.
func stop() -> void:
	_mutex.lock()
	_running = false
	_mutex.unlock()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	_listen.close()
	_upstream.close()


func is_running() -> bool:
	_mutex.lock()
	var running := _running
	_mutex.unlock()
	return running


## Changes the weather from here on; what is already in flight keeps its own.
func set_profile(profile: Dictionary) -> void:
	_mutex.lock()
	_profile = profile.duplicate()
	_mutex.unlock()


## {sent: [up, down], dropped, reordered, spikes} so far.
func stats() -> Dictionary:
	_mutex.lock()
	var copy: Dictionary = _stats.duplicate(true)
	_mutex.unlock()
	return copy


func _loop() -> void:
	while true:
		_mutex.lock()
		var running: bool = _running
		var profile: Dictionary = _profile
		_mutex.unlock()
		if not running:
			return
		var now: int = Time.get_ticks_usec()
		while _listen.get_available_packet_count() > 0:
			var bytes: PackedByteArray = _listen.get_packet()
			_client_ip = _listen.get_packet_ip()
			_client_port = _listen.get_packet_port()
			_hold(0, bytes, now, profile)
		while _upstream.get_available_packet_count() > 0:
			_hold(1, _upstream.get_packet(), now, profile)
		_flush(now)
		OS.delay_usec(POLL_USEC)


## Queues `bytes` going `way` (0 up, 1 down) for when the profile says it
## lands, or drops it.
func _hold(way: int, bytes: PackedByteArray, now: int, profile: Dictionary) -> void:
	_mutex.lock()
	if _rng.randf() < float(profile.get("loss", 0.0)):
		(_stats["dropped"] as Array)[way] += 1
		_mutex.unlock()
		return
	var every: float = float(profile.get("spike_every", 0.0))
	if every > 0.0 and now >= _spike_until[way]:
		# The chance of a hiccup starting with this datagram: about one every
		# `every` seconds at the rate they pass (sixty a second each way).
		if _rng.randf() < 1.0 / (every * 60.0):
			_spike_until[way] = now + int(float(profile.get("spike_len_ms", 0.0)) * 1000.0)
			(_stats["spikes"] as Array)[way] += 1
	var delay_ms: float = float(profile.get("delay_ms", 0.0)) + _rng.randf() * float(profile.get("jitter_ms", 0.0))
	if now < _spike_until[way]:
		delay_ms += float(profile.get("spike_ms", 0.0))
	var due: int = now + int(delay_ms * 1000.0)
	if _rng.randf() < float(profile.get("reorder", 0.0)):
		(_stats["reordered"] as Array)[way] += 1
	else:
		due = maxi(due, _last_due[way])
		_last_due[way] = due
	_mutex.unlock()
	var queue: Array = _queues[way]
	var at: int = queue.size()
	while at > 0 and int((queue[at - 1] as Array)[0]) > due:
		at -= 1
	queue.insert(at, [due, bytes])


func _flush(now: int) -> void:
	for way in 2:
		var queue: Array = _queues[way]
		while not queue.is_empty() and int((queue[0] as Array)[0]) <= now:
			var bytes: PackedByteArray = (queue.pop_front() as Array)[1]
			if way == 0:
				_upstream.put_packet(bytes)
			elif _client_port != 0:
				_listen.set_dest_address(_client_ip, _client_port)
				_listen.put_packet(bytes)
			_mutex.lock()
			(_stats["sent"] as Array)[way] += 1
			_mutex.unlock()
