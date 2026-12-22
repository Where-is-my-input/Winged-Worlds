class_name WimiLanFinder
extends Node
## Finds games on the same network, so that nobody has to type an address: a game that is
## open to others calls out once a second, and whoever looks keeps those heard lately.
##
##   var finder := WimiLanFinder.new()
##   finder.session = Net                       # calls out by itself while Net hosts over LAN
##   add_child(finder)
##   finder.changed.connect(_fill_list)         # games: see `games()`
##   finder.look(true)                          # while the join screen is up
##   ...
##   Net.join_lan(game["address"], game["port"])
##
## Only games with the same WimiNetConfig.game_tag and protocol_version hear each other.
## A call carries the host's name, the port and how many play, to everybody on the network,
## and what is heard is checked and cleaned like a Steam lobby's data: anybody may call.
## In a test run it neither calls nor listens past this PC (WimiNetSession.listen_address()).

## The list of games() is another one: a game came, went, or has more or fewer players.
signal changed

## Seconds between two calls.
const EVERY := 1.0
## A game not heard for this long is gone, ms.
const KEEP_MS := 3500
## The most games kept, and the longest call read.
const MOST := 16
const MAX_BYTES := 512

## The session whose hosting is called out. Without one, `config` is what tells the games
## apart and nothing is called.
@export var session: WimiNetSession = null
@export var config: WimiNetConfig = null
## The UDP port of the calls, the same in every copy of the game; 0: the one after
## config.default_port.
@export var port: int = 0
## Off: `session` hosts without a word. A game that asks its host "open to this network?" sets it.
@export var calls: bool = true
## What to say of the game beside its name and players ("world" of a listed one).
@export var world: String = ""

var _id: String = "%08x%08x" % [randi(), randi()]
## Id -> an entry of games(), with "heard" (ticks, ms).
var _heard: Dictionary = {}
var _mouth: PacketPeerUDP = null
var _ears: PacketPeerUDP = null
var _wait: float = 0.0
var _shown: Array[Dictionary] = []


func _ready() -> void:
	# A paused host is still open.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	look(false)
	_mouth = null


## Starts or stops listening. False when it can't: another copy of the game on this PC looks
## already. Windows may ask about its firewall the first time, as it does for hosting.
func look(on: bool) -> bool:
	if on == (_ears != null):
		return true
	if not on:
		_ears.close()
		_ears = null
		_heard.clear()
		_shown.clear()
		return true
	_ears = PacketPeerUDP.new()
	if _ears.bind(_port(), WimiNetSession.listen_address()) != OK:
		_ears = null
		return false
	return true


func is_looking() -> bool:
	return _ears != null


## The games heard lately, by host's name: {"address", "port", "host", "world", "players",
## "max"}. WimiSteamLobbies.describe() makes a line of one, as of a Steam lobby.
func games() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _heard:
		var entry: Dictionary = (_heard[id] as Dictionary).duplicate()
		entry.erase("heard")
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a["host"], a["address"], a["port"]] < [b["host"], b["address"], b["port"]])
	return out


## Whether the session is open to this network now, and so called out.
func is_calling() -> bool:
	return calls and session != null and session.is_host() and session.transport == WimiNetSession.Transport.ENET \
		and session.players.size() < _config().max_players


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		if is_calling():
			_call_out()
		else:
			_mouth = null
	if _ears != null:
		_listen()


func _call_out() -> void:
	if _mouth == null:
		_mouth = PacketPeerUDP.new()
		_mouth.set_broadcast_enabled(true)
	var said := _words()
	for address in _everyone(session.hosting_address()):
		if _mouth.set_dest_address(address, _port()) == OK:
			_mouth.put_packet(said)


func _words() -> PackedByteArray:
	var c := _config()
	return JSON.stringify([c.game_tag, c.protocol_version, _id, session.hosting_port(),
		session.local_name().left(c.max_name_length), world.left(c.max_world_length),
		session.players.size(), c.max_players]).to_utf8_buffer()


func _listen() -> void:
	while _ears.get_available_packet_count() > 0:
		var said := _ears.get_packet()
		var from := _ears.get_packet_ip()
		if said.size() <= MAX_BYTES:
			_hear(said, from)
	var now := Time.get_ticks_msec()
	for id: String in _heard.keys():
		if now - int((_heard[id] as Dictionary)["heard"]) > KEEP_MS:
			_heard.erase(id)
	var list := games()
	if list != _shown:
		_shown = list
		changed.emit()


func _hear(said: PackedByteArray, from: String) -> void:
	var c := _config()
	var json := JSON.new()
	if json.parse(said.get_string_from_utf8()) != OK or not json.data is Array:
		return
	var parts: Array = json.data
	if parts.size() != 8 or not parts[0] is String or parts[0] != c.game_tag:
		return
	for i: int in [1, 3, 6, 7]:
		if not (parts[i] is float or parts[i] is int):
			return
	if int(parts[1]) != c.protocol_version or not parts[2] is String:
		return
	var id: String = parts[2]
	var on := int(parts[3])
	if id.is_empty() or id.length() > 32 or id == _id or on < 1 or on > 65535:
		return
	if not _heard.has(id) and _heard.size() >= MOST:
		return
	var host := WimiSteamLobbies.clean_text(parts[4], c.max_name_length)
	var most := clampi(int(parts[7]), 0, WimiSteamLobbies.PLAYER_CAP)
	# A game on this PC is heard from several addresses: the first one does.
	var address: String = (_heard[id] as Dictionary)["address"] if _heard.has(id) else from
	_heard[id] = {
		"address": address,
		"port": on,
		"host": host if not host.is_empty() else c.text("lobby_someone"),
		"world": WimiSteamLobbies.clean_text(parts[5], c.max_world_length),
		"players": clampi(int(parts[6]), 0, most),
		"max": most,
		"heard": Time.get_ticks_msec(),
	}


## Where to call for a game that listens on `bound`: this PC, and every network it is on.
static func _everyone(bound: String) -> PackedStringArray:
	if bound == "127.0.0.1":
		return PackedStringArray([bound])
	var out := PackedStringArray() if bound != "*" else PackedStringArray(["127.0.0.1", "255.255.255.255"])
	var on := PackedStringArray([bound]) if bound != "*" else IP.get_local_addresses()
	for address in on:
		if address.count(".") == 3 and not address.begins_with("127."):
			var all := address.left(address.rfind(".")) + ".255"
			if not out.has(all):
				out.append(all)
	return out


func _config() -> WimiNetConfig:
	return WimiNetConfig.or_default(session.config if session != null and session.config != null else config)


func _port() -> int:
	return port if port > 0 else _config().default_port + 1
