class_name LanFinder
extends Node
## Finds games on the same network, so nobody has to type an address: an open
## game calls out once a second, and whoever looks keeps those heard lately.

signal changed

const PORT := NetSession.PORT + 1
const EVERY := 1.0
## A game not heard for this long is gone, in ms.
const KEEP := 3500

## Game id -> {"address", "heard"}.
var games := {}

var _calls: PacketPeerUDP = null
var _ears: PacketPeerUDP = null
var _id := randi()
var _wait := 0.0


func call_out(on: bool) -> void:
	if on == (_calls != null):
		return
	_calls = null
	if on:
		_calls = PacketPeerUDP.new()
		_calls.set_broadcast_enabled(true)
		_wait = 0.0


func look(on: bool) -> void:
	if on == (_ears != null):
		return
	if _ears:
		_ears.close()
	_ears = null
	games.clear()
	if on:
		_ears = PacketPeerUDP.new()
		# Taken by another copy of the game on this PC: that one looks, this one doesn't.
		if _ears.bind(PORT) != OK:
			_ears = null


func addresses() -> Array[String]:
	var found: Array[String] = []
	for id: int in games:
		found.append(games[id]["address"])
	found.sort()
	return found


func _process(delta: float) -> void:
	_wait -= delta
	if _calls and _wait <= 0.0:
		_wait = EVERY
		for address in _everyone():
			_calls.set_dest_address(address, PORT)
			_calls.put_packet(_words(_id).to_utf8_buffer())
	if _ears:
		_listen()


func _listen() -> void:
	var before := addresses()
	while _ears.get_available_packet_count() > 0:
		var said := _ears.get_packet()
		var from := _ears.get_packet_ip()
		if said.size() > 64:
			continue
		var id := said.get_string_from_ascii().get_slice(" ", 2).to_int()
		if said.get_string_from_ascii() != _words(id) or (games.size() >= 8 and not games.has(id)):
			continue
		# A game on this PC is heard twice; one address is enough.
		var address: String = games[id]["address"] if games.has(id) else from
		games[id] = {"address": address, "heard": Time.get_ticks_msec()}
	for id: int in games.keys():
		if Time.get_ticks_msec() - int(games[id]["heard"]) > KEEP:
			games.erase(id)
	if addresses() != before:
		changed.emit()


## Where to call: this PC, and every network it is on.
static func _everyone() -> PackedStringArray:
	var found := PackedStringArray(["255.255.255.255", "127.0.0.1"])
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127."):
			found.append(address.left(address.rfind(".")) + ".255")
	return found


## Only games of this version call each other.
static func _words(id: int) -> String:
	return "WingedWorlds %d %d" % [NetSession.PROTOCOL, id] # l10n-skip: heard by other games only
