class_name WimiFakeSteam
extends WimiSteamService
## A Steam that is not there, for tests: WimiSteamService's methods and signals
## answered from a little in-process "Steam" every WimiFakeSteam shares (the
## static `world`), and recording what it was asked. Hand it to a session with
## session.use_steam_service(fake). Real Steam is never touched.
##
## Two sessions in one process, each with its own fake (its own `me`), see each
## other's lobbies, data, membership and names. With `peer_port` set, a hosting
## fake's "Steam" peer is an ENet server on 127.0.0.1:peer_port, and a joining
## fake's an ENet client to its lobby owner's port, so the whole Steam path of
## a session (lobby, door, membership wait, Steam IDs, Steam names) runs over
## localhost. Without it, create_host_peer/create_client_peer answer null, as
## sTRAINded's stand-in did.
##
##   WimiFakeSteam.reset_world()                 # in before_each/after_each
##   var host_steam := WimiFakeSteam.new(1001, "Ana")
##   host_steam.peer_port = 24001
##   host_session.use_steam_service(host_steam)
##   host_session.host_steam(false)              # answered next frame
##
## Answers come deferred (a frame later, as Steam's do). With `silent` it never
## answers lobby requests: a test emits lobby_created & co. itself.

## The shared "Steam": {lobbies: {id: {owner, members: Array, data: Dictionary,
## joinable, public, max, port}}, personas: {steam_id: name}, ports: {steam_id:
## host port}, conns: {client peer id: steam_id}, next_lobby}.
static var world: Dictionary = {}

## Whether Steam is "up and logged in".
var up: bool = true
## This fake's Steam ID and name.
var me: int = 1000
var persona: String = "Tester"
## When > 0, the port this fake's host peer listens on (ENet, 127.0.0.1).
var peer_port: int = 0
## Never answer lobby requests (a test answers by emitting signals itself).
var silent: bool = false
## Answers lobby_owner() with this instead of the world's, when > 0.
var owner_override: int = 0
## Pretend joiners are never lobby members (to test the host's membership wait).
var hide_members: bool = false
## Answers peer_steam_id with these first: peer id -> Steam ID.
var steam_ids: Dictionary = {}
## The Steam IDs is_friend() says yes to.
var friends: Array[int] = []
## The lobby launch_lobby() answers, once.
var launch: int = 0
## Whether open_invite_dialog finds an overlay.
var overlay: bool = true
## Whether the player is in Big Picture, or on a Steam Deck: then ask_text has a
## keyboard to show (see type_text).
var big_picture: bool = false
var deck: bool = false
## When not 0, a client peer reports its id plus this (a WimiShiftedIdPeer
## around the ENet one), while the host knows it by the ENet id: Steam's
## joiner whose own id isn't the host's (Understand's 2026-12-03 playtest).
var shift_ids: int = 0
## Lobby data a test sets for lobby_data() of lobbies not in the world.
var data: Dictionary = {}

## What it was asked: [public, max, tag] per create_lobby, lobbies joined, left
## and dropped, presence as set, invite dialogs opened, ids closed with
## close_peer, handles closed, searches made ([public, filters]).
var made: Array = []
var joined: Array = []
var left: Array = []
var dropped: Array = []
var presence: Dictionary = {}
var invites: int = 0
var closed_peers: Array = []
var closed_handles: Array = []
var searches: Array = []
## The on-screen keyboard asked for: [text, title, max_length] each.
var asked_texts: Array = []

var _tag: int = 0
var _launch_taken: bool = false


func _init(steam_id: int = 1000, name_shown: String = "Tester") -> void:
	me = steam_id
	persona = name_shown
	_world()["personas"][me] = persona


## Forgets every lobby, name and connection of the shared "Steam".
static func reset_world() -> void:
	world = {"lobbies": {}, "personas": {}, "ports": {}, "conns": {}, "next_lobby": 109775240000000001}


## Adds a lobby to the shared "Steam" owned by `owner` and returns its id.
static func add_lobby(owner: int, lobby_data: Dictionary, public: bool = true, joinable: bool = true,
		max_members: int = 8) -> int:
	var w := _world()
	var id := int(w["next_lobby"])
	w["next_lobby"] = id + 1
	(w["lobbies"] as Dictionary)[id] = {"owner": owner, "members": [owner], "data": lobby_data.duplicate(),
		"joinable": joinable, "public": public, "max": max_members, "port": 0}
	return id


static func _world() -> Dictionary:
	if world.is_empty():
		reset_world()
	return world


func start() -> void:
	_world()["personas"][me] = persona


func available() -> bool:
	return up


func reason() -> String:
	return "" if up else _config().text("steam_not_running")


func logged_on() -> bool:
	return up


func persona_name() -> String:
	return persona if up else ""


func local_id() -> int:
	return me if up else 0


func persona_of(steam_id: int) -> String:
	return String((_world()["personas"] as Dictionary).get(steam_id, ""))


func is_friend(steam_id: int) -> bool:
	return up and friends.has(steam_id)


func create_lobby(public: bool, max_members: int) -> int:
	_tag += 1
	made.append([public, max_members, _tag])
	if not up:
		lobby_create_failed.emit.call_deferred(reason(), _tag)
	elif not silent:
		_answer_create.call_deferred(_tag, public, max_members)
	return _tag


func join_lobby(lobby_id: int) -> void:
	joined.append(lobby_id)
	if not up:
		lobby_enter_failed.emit.call_deferred(lobby_id, reason())
	elif not silent:
		_answer_join.call_deferred(lobby_id)


func leave_lobby(lobby_id: int) -> void:
	left.append(lobby_id)
	_leave(lobby_id)


func drop_lobby(lobby_id: int) -> void:
	dropped.append(lobby_id)
	_leave(lobby_id)


func set_lobby_data(lobby_id: int, key: String, value: String) -> void:
	var lobby := _lobby_of(lobby_id)
	if not lobby.is_empty():
		(lobby["data"] as Dictionary)[key] = value


func lobby_data(lobby_id: int, key: String) -> String:
	var lobby := _lobby_of(lobby_id)
	var source: Dictionary = lobby["data"] if not lobby.is_empty() else data
	return String(source.get(key, ""))


func set_lobby_joinable(lobby_id: int, joinable: bool) -> void:
	var lobby := _lobby_of(lobby_id)
	if not lobby.is_empty():
		lobby["joinable"] = joinable


func lobby_owner(lobby_id: int) -> int:
	if owner_override > 0:
		return owner_override
	var lobby := _lobby_of(lobby_id)
	return int(lobby.get("owner", 0))


func is_lobby_member(lobby_id: int, steam_id: int) -> bool:
	if hide_members:
		return false
	var lobby := _lobby_of(lobby_id)
	return not lobby.is_empty() and (lobby["members"] as Array).has(steam_id)


func lobby_member_count(lobby_id: int) -> int:
	var lobby := _lobby_of(lobby_id)
	return 0 if lobby.is_empty() else (lobby["members"] as Array).size()


## Every joinable lobby (a public one, or any whose owner is a friend: here,
## any), as Steam's lobbies_listed gives them, with Steam's own filters: the
## `string_filters` (with any, friends' lobbies are left out, as the real
## search does) and `open_slots`. The game tag and protocol are left to the
## game's own filters (WimiSteamLobbies.listable), which are what a test
## checks. Recorded in `searches` as [public, filters], plus open_slots when
## it is > 0.
func request_lobbies(public: bool = true, string_filters: Dictionary = {}, open_slots: int = 0) -> void:
	var asked: Array = [public, string_filters.duplicate()]
	if open_slots > 0:
		asked.append(open_slots)
	searches.append(asked)
	if not up:
		lobbies_listed.emit.call_deferred([])
		return
	var out: Array = []
	var lobbies: Dictionary = _world()["lobbies"]
	for id: int in lobbies:
		var lobby: Dictionary = lobbies[id]
		# A friends-only lobby is listed as a friend's (its owner one); with
		# `public` off, only those.
		var friends_only := not bool(lobby["public"])
		if not bool(lobby["joinable"]) or (not public and not friends_only):
			continue
		if friends_only and not string_filters.is_empty():
			continue
		if open_slots > 0 and int(lobby["max"]) - (lobby["members"] as Array).size() < open_slots:
			continue
		var matches := true
		for key: Variant in string_filters:
			if String((lobby["data"] as Dictionary).get(key, "")) != String(string_filters[key]):
				matches = false
		if matches:
			out.append({"id": id, "friend": friends_only,
				"friend_name": persona_of(int(lobby["owner"])) if friends_only else "",
				"data": (lobby["data"] as Dictionary).duplicate()})
	lobbies_listed.emit.call_deferred(out)


func set_presence(values: Dictionary) -> void:
	presence.merge(values, true)


func clear_presence() -> void:
	presence.clear()


func open_invite_dialog(lobby_id: int) -> bool:
	if not overlay or lobby_id <= 0:
		return false
	invites += 1
	return true


func in_big_picture() -> bool:
	return up and big_picture


func on_steam_deck() -> bool:
	return deck


func has_gamepad_keyboard() -> bool:
	return up and (big_picture or deck)


## The keyboard goes "up" and is recorded; the test types with type_text.
func ask_text(text: String, title: String, max_length: int, done: Callable) -> bool:
	if _text_done.is_valid() or not has_gamepad_keyboard():
		return false
	asked_texts.append([text, title, max_length])
	_text_max = max_length if max_length > 0 else DEFAULT_TEXT_LENGTH
	_text_done = done
	return true


## The player is through with the keyboard ask_text showed: they entered `text`, or
## put it away (`accepted` off).
func type_text(text: String, accepted: bool = true) -> void:
	_on_gamepad_text_input_dismissed(accepted, text)


## An ENet server on 127.0.0.1:peer_port standing in for Steam's relay, or null
## without a port.
func create_host_peer() -> MultiplayerPeer:
	if peer_port <= 0 or not up:
		return null
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	if peer.create_server(peer_port, _config().max_players) != OK:
		return null
	_world()["ports"][me] = peer_port
	return peer


## An ENet client to `owner_id`'s host port, or null when the owner hosts no
## peer. The peer id the host will see is filed under this fake's Steam ID, so the
## host's peer_steam_id can tell who it is (Steam vouches for a connection).
func create_client_peer(owner_id: int) -> MultiplayerPeer:
	var ports: Dictionary = _world()["ports"]
	if not up or owner_id <= 0 or not ports.has(owner_id):
		return null
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client("127.0.0.1", int(ports[owner_id])) != OK:
		return null
	_world()["conns"][peer.get_unique_id()] = me
	peer.refuse_new_connections = true
	if shift_ids != 0:
		# The id the host knows this connection by stays the ENet one.
		return WimiShiftedIdPeer.new(peer, peer.get_unique_id() + shift_ids)
	return peer


func peer_steam_id(peer: MultiplayerPeer, peer_id: int) -> int:
	if steam_ids.has(peer_id):
		return int(steam_ids[peer_id])
	return int((_world()["conns"] as Dictionary).get(peer_id, 0)) if peer != null else 0


func peer_handle(_peer: MultiplayerPeer, peer_id: int) -> int:
	return 5000 + peer_id


func close_connection(handle: int) -> void:
	closed_handles.append(handle)


func close_peer(_peer: MultiplayerPeer, peer_id: int) -> void:
	closed_peers.append(peer_id)


func launch_lobby() -> int:
	if _launch_taken:
		return 0
	_launch_taken = true
	return launch


func init_text_filter() -> bool:
	return false


func filter_text(_context: int, _sender: int, text: String) -> String:
	return text


func _process(_delta: float) -> void:
	set_process(false)


func _exit_tree() -> void:
	var ports: Dictionary = _world()["ports"]
	if int(ports.get(me, 0)) == peer_port:
		ports.erase(me)


func _answer_create(tag: int, public: bool, max_members: int) -> void:
	if not up:
		lobby_create_failed.emit(reason(), tag)
		return
	var id := add_lobby(me, {}, public, true, max_members)
	lobby_created.emit(id, tag)


func _answer_join(lobby_id: int) -> void:
	var lobby := _lobby_of(lobby_id)
	var c := _config()
	if lobby.is_empty():
		lobby_enter_failed.emit(lobby_id, c.text("enter_gone"))
		return
	var members: Array = lobby["members"]
	if not bool(lobby["joinable"]):
		lobby_enter_failed.emit(lobby_id, c.text("enter_not_allowed"))
		return
	if members.size() >= int(lobby["max"]) and not members.has(me):
		lobby_enter_failed.emit(lobby_id, c.text("enter_full"))
		return
	if not members.has(me):
		members.append(me)
	lobby_entered.emit(lobby_id)


func _leave(lobby_id: int) -> void:
	var lobby := _lobby_of(lobby_id)
	if lobby.is_empty():
		return
	var members: Array = lobby["members"]
	members.erase(me)
	if members.is_empty():
		(_world()["lobbies"] as Dictionary).erase(lobby_id)
	elif int(lobby["owner"]) == me:
		# Steam hands an owner's lobby to someone still in it.
		lobby["owner"] = members[0]


func _lobby_of(lobby_id: int) -> Dictionary:
	var lobbies: Dictionary = _world()["lobbies"]
	return lobbies[lobby_id] if lobbies.has(lobby_id) else {}
