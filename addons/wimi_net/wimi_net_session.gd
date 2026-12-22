class_name WimiNetSession
extends Node
## A multiplayer session's lifecycle and its door, over ENet (an address and a
## port: LAN, dedicated servers, every test), Steam (a lobby, peer to peer
## through Valve's relays; see WimiSteamService) or any MultiplayerPeer you
## bring (host_custom/join_custom, e.g. WimiLoopbackPeer). It decides who is
## connected and tells the game through signals; the game's own state sync
## hangs off them (peer_joined -> send_snapshot, snapshot_received -> load).
##
## Recommended autoload name: "Net" (a node with this script, or a script that
## extends it). Nothing here names an autoload, so tests can run two sessions
## in one process, each in its own branch with its own SceneMultiplayer:
##
##   var branch := Node.new(); root.add_child(branch)
##   tree.set_multiplayer(SceneMultiplayer.new(), branch.get_path())
##   var net := WimiNetSession.new(); net.name = "Net"; branch.add_child(net)
##
## The door (SceneMultiplayer's auth): nobody is in a session until the host
## lets them in. The joiner sends the protocol it speaks, its name, its
## persistent player key and the game's `join_extra` (WimiNetProtocol); the
## host checks the protocol, the player limit and the game's `join_validator`,
## and answers with a welcome (and `welcome_extra`, and the peer id it knows the
## joiner by: my_id()) or a refusal with the reason. Names are cleaned and made unique ("Ana (2)"). Over Steam the Steam
## ID behind the connection (which Steam vouches for) must be a member of the
## session's lobby (asked again for a while: Steam may tell the host late), the
## player is filed under "steam-<id>" (see WimiPlayerKeys; `key_adopter` moves
## an old ENet key's save over once), and its Steam name is the one shown.
## GodotSteam takes a connection's peer id from what the connection claims, so
## the host closes a connection claiming id 1 and drops both when a second one
## claims an id already let in. Over ENet a claimed "steam-" key is dropped.
##
## Teardown never happens inside SceneMultiplayer's poll callbacks (closing the
## peer there crashes the engine): failures there are handled call_deferred.
##
## Command line (start_from_command_line, after `--`):
##   --host-lan                 host over ENet on config.default_port (or --port=)
##   --join-lan=ADDR[:PORT]     join that host
##   --name=NAME                the name shown when Steam isn't on
##   --server --port=N --bind=ADDR   dedicated server (no local player)
##   +connect_lobby <id>        (Steam's own) join that lobby

enum Transport { NONE, ENET, STEAM, CUSTOM }
enum Role { OFFLINE, HOST, GUEST }
## How a menu hosts.
enum HostMode { STEAM_FRIENDS, STEAM_PUBLIC, LAN }
## How this player's last session ended (see last_end): they left, the host
## did, or the connection was lost with no goodbye.
enum End { NONE, LEFT, HOST_LEFT, LOST }

## Progress on a host or join, for a menu to show.
signal status(text: String)
## Hosting or joining didn't work, and why, in words.
signal connection_failed(reason: String)
## In a session: hosting (as soon as it listens) or let in as a guest.
signal session_started(role: int)
## Out of a session: left, or the host went away (`reason`).
signal session_ended(reason: String)
## Someone is in: on the host as they connect (info = {name, key, steam_id,
## extra}), on guests as the roster says so (info = {name}). Either way with
## "info", their public data (see set_my_info), when they have any.
signal peer_joined(peer_id: int, info: Dictionary)
signal peer_left(peer_id: int, info: Dictionary)
## Host, with config.rejoin_wait: `peer_id` dropped and its place waits for it
## (after its peer_left). See "Coming back after a drop" in the README.
signal place_held(peer_id: int, info: Dictionary)
## Host: the player who was `was` is back as `peer_id`, in the place held for
## them (after its peer_joined).
signal player_returned(peer_id: int, was: int, info: Dictionary)
## Host: nobody is waited for in `peer_id`'s place any more: the time ran out,
## or give_up_place() was called. Not said when the session ends.
signal place_ended(peer_id: int, info: Dictionary, ran_out: bool)
## `players` changed.
signal roster_changed
## Guest: the host's welcome, before the session starts (its `extra` is the
## host's welcome_extra: a seed, a clock...).
signal welcome_received(host_name: String, extra: Dictionary)
## What a Steam search found, cleaned (WimiSteamLobbies.listable entries).
signal lobbies_listed(entries: Array)
## Guest: a snapshot the host sent with send_snapshot arrived whole.
signal snapshot_received(value: Variant)
signal snapshot_failed(reason: String)

## The game's settings. Set before the node enters the tree; null uses the
## defaults.
@export var config: WimiNetConfig = null
## The name shown when Steam isn't there to give one ("Player <n>" if empty);
## with config.prefer_typed_name, the name the player typed, shown over Steam's
## too (Steam's is used only when it is empty).
var fallback_name: String = ""
## This player's persistent key, sent on join (a profile id the game keeps; see
## WimiPlayerKeys). "" for none.
var player_key: String = ""
## A six-digit code put on this host's Steam lobby (see WimiJoinCodes), "" for
## none.
var join_code: String = ""
## More data on this host's Steam lobby, beyond WimiSteamLobbies.host_data:
## key -> text (anything else is turned to text). Set it before hosting, or
## with set_lobby_tags() while hosting, which publishes it at once; a key taken
## out is set to "" on the lobby. A search lists a key back in each entry's
## "extra" when the key is in config.extra_lobby_keys, and can filter on it
## (request_lobbies' string_filters). A key of WimiSteamLobbies.KEYS is the
## session's own and is never overwritten. WimiMatchmaker tags its lobbies so.
var lobby_tags: Dictionary = {}
## This player's public data for the roster (the languages they offer, a
## colour), as last given to set_my_info: sent on join, and after a change.
var my_info: Dictionary = {}
## Guest: the text key and values of the host's last refusal (see
## join_validator), "" and [] when there was none or the host gave no key (a
## build from before wimi_net 1.5, or a plain-text refusal). connection_failed
## already words it in this player's own texts when they know the key; a game
## that keeps its messages as key and values (to word them again in another
## language later) reads them here. Cleared on each new host or join.
var refusal_key: String = ""
var refusal_values: Array = []
## How the last session ended (End): read it in session_ended. LOST is known
## only with config.rejoin_wait on, when the host says goodbye (wimi_net 1.9).
var last_end: int = End.NONE
var role: int = Role.OFFLINE
var transport: int = Transport.NONE
## Hosting without a local player (host_server).
var dedicated: bool = false
var steam: WimiSteamService = null
## The Steam lobby this session runs in, 0 for none.
var steam_lobby: int = 0
## The host's name (guest: as its welcome said; host: local_name()).
var host_name: String = ""
## Everyone in the session: peer id -> {name, key, steam_id, extra} on the
## host (itself included unless dedicated), {name} on guests; each with "info",
## their public data (see set_my_info), only when they have any.
var players: Dictionary = {}
## Host: which saved player each peer is.
var keys: WimiPlayerKeys = WimiPlayerKeys.new()
## Host: a token bucket per guest (see request_sender).
var limiter: WimiRateLimiter = null
## Host: Steam accounts turned away at the door (optional; see ban()).
var bans: WimiSteamBans = null

## Guest: func() -> Dictionary, the game's own fields for the join request.
var join_extra: Callable = Callable()
## Host: func(peer_id: int, request: Dictionary) -> Variant, a refusal reason or
## "" to let them in. `request` is WimiNetProtocol.decode_join's. The reason is
## text in the host's words, or (1.5) a message, [key, value...]: worded by the
## host's config.text(key, values), and sent with its key and values so the
## joiner words it in its own texts or translations (see refusal_key).
var join_validator: Callable = Callable()
## Host, with config.rejoin_wait: func(peer_id: int, info: Dictionary) -> bool,
## whether to hold the place of a player who just dropped. Without it, every
## place is held. Someone returning to one is let past the player limit, and
## reaches join_validator with request["returning"] true.
var place_keeper: Callable = Callable()
## Host: func(peer_id: int, info: Dictionary) -> Dictionary, the game's own
## fields for the welcome (a seed, a clock).
var welcome_extra: Callable = Callable()
## Guest: func(host_name: String, extra: Dictionary) -> String, a reason to
## give up on this host, or "" to go in. It may await (a world to build, a
## loading screen to draw first): the door stays open meanwhile, within
## config.enet_auth_timeout / steam_auth_timeout, and the host sends nothing of
## the session until it has returned. A join given up on in the meantime is not
## gone in.
var welcome_validator: Callable = Callable()
## Host, over Steam: func(old_key: String, new_key: String) -> void, called when
## a joiner who claimed `old_key` is filed under their Steam key instead, so
## the game can move their saved state (see WimiPlayerKeys.adopt).
var key_adopter: Callable = Callable()
## Host: func() -> String, a short description of the session for its Steam
## lobby (a save's name).
var lobby_world: Callable = Callable()
## Host: func(data: PackedByteArray) -> PackedByteArray, for a game that had a
## handshake of its own before it used this one. Called with a join request
## that isn't a WimiNetProtocol one (an older build's), it returns the refusal
## to send back in that build's own format, so the older build can say why (to
## update), or empty bytes for the session's usual refusal, which an older
## build can't read. The joiner is dropped either way.
var legacy_refusal: Callable = Callable()
## Guest: func(data: PackedByteArray) -> String, the other half: a host's reply
## that isn't a WimiNetProtocol one (an older build's refusal) read as the
## reason to give up with, or "" for config.text("unreadable_reply").
var legacy_reply: Callable = Callable()
## func(lobby_id: int) -> bool, a Steam invite accepted (or "Join game" on a
## friend) while the game runs: true when the game has dealt with it itself
## (say, back to its menu first and joining from there), false to let the
## session do as it does without one (a host ignores it; anyone else leaves
## their session and joins).
var invite_handler: Callable = Callable()
## Host: func(peer_id: int, info: Dictionary) -> Variant, a player's public data
## (at join, and each change; the host's own too) already cleaned by
## WimiNetProtocol.clean_info: the Dictionary to keep (`info`, or a corrected
## copy), or anything else (null, false) to turn the change away (at join: to
## keep none). Without it, what clean_info keeps is kept.
var info_validator: Callable = Callable()

## Ping replies later than this count as this, ms.
const MAX_PING_MS := 60000
## How long after a guest is in before the host first measures its ping, ms.
const FIRST_PING_MS := 250
## How long a connection is kept up after a goodbye, for it to arrive, ms: long
## enough for a side that is stalled (loading, a frozen window); the other side
## closes it as soon as it hears.
const GOODBYE_MS := 4000
## How long this side may stand still for the goodbye when the connection can't
## be kept up (hosting again, which may need the port; quitting), ms.
const GOODBYE_DRAIN_MS := 120
## How often ENet looks at the round trip for its throttle, ms (its own default).
const ENET_THROTTLE_INTERVAL_MS := 5000
## How often a player who may have crashed is asked after, and a guest that holds
## messages says it is here, ms (see config.rejoin_check).
const BEAT_MS := 250
## The environment variable with the address a game listens on when it names none: see listen_address().
const BIND_VARIABLE := "WIMI_NET_BIND"

var _steam_hosting: bool = false
var _steam_public: bool = false
var _steam_host_tag: int = 0
var _steam_joining: int = 0
## Host, over Steam: peer id -> {steam_id, handle} for each joiner let in.
var _steam_links: Dictionary = {}
## Host: joiners let in at the door, peer id -> info, until they connect.
var _admitted: Dictionary = {}
## Connecting to a host and not in yet: what a client failure is reported for.
var _client_pending: bool = false
var _port_used: int = 0
## The address hosted on over ENet: "*" for every network.
var _bound_to: String = ""
var _deadline_kind: String = ""
var _deadline_at: int = 0
var _snapshot_id: int = 0
var _assembler: WimiSnapshotAssembler = null
var _roster_seen: bool = false
var _wired: bool = false
## Guest: the peer id the host knows this player by (its welcome's "you"), 0
## until it says (or from a host from before wire 1).
var _assigned_id: int = 0
## Guest: the host's wire (WimiNetProtocol.WIRE); host: peer id -> each guest's.
var _host_wire: int = 0
var _wires: Dictionary = {}
## Host: a token bucket per guest for its public data's changes.
var _info_limiter: WimiRateLimiter = null
## The child the wire-1 messages go through (see WimiWire).
var _wire: WimiWire = null
## Guest: my_info changed and the host hasn't been sent it yet.
var _info_pending: bool = false
var _info_sent_at: int = -1000000
## Host: peer id -> round trip ms, and the stamp of the ping each guest owes;
## guest: the round trips the roster shared (config.share_pings).
var _pings: Dictionary = {}
var _ping_out: Dictionary = {}
var _pings_shared: Dictionary = {}
var _ping_next_at: int = 0
## Guest: its own round trip to the host, as the host measured it; -1 unknown.
var _my_ping: int = -1
## The name _ready made up for fallback_name (none was given): with
## config.prefer_typed_name it is not a typed name.
var _made_up_name: String = ""
## The lobby_tags keys this host last put on its lobby (a key taken out is
## cleared there).
var _tags_published: Array = []
## Host: peer id -> the key it claimed at the door (its registered one may be
## "#2").
var _claims: Dictionary = {}
## Host: the places held, dropped peer id -> {info, claimed, steam_id, until
## (ms), by (the peer at the door for it, 0 for none)}.
var _places: Dictionary = {}
## Host: peer id -> the id it had before it dropped, for those who came back.
var _returned: Dictionary = {}
## Host: peers going for good (kicked, or they said goodbye) whose connection
## hasn't closed yet: no place is held for them.
var _leavers: Dictionary = {}
## The child the goodbye goes through (see WimiGoodbye).
var _goodbye: WimiGoodbye = null
## Connections left with a goodbye still arriving: {peer, until (ms), hosted,
## waiting (the ids told that haven't closed yet)}.
var _lingering: Array[Dictionary] = []
## Between hold_messages() and release_messages().
var _holding: bool = false
## Guest: when it next says it is still here, while it holds messages, ms.
var _beat_at: int = 0
## Host: when each guest last answered, peer id -> ms (see _ask_after).
var _heard: Dictionary = {}
## Between hold_roster() and release_roster(), and what the log wasn't told meanwhile.
var _roster_held: bool = false
var _unsaid: PackedStringArray = []
## Why leave_session is about to be called, when it isn't this player leaving.
var _pending_end: int = End.NONE


func _ready() -> void:
	# A lobby made or a connection coming up is heard with the game paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_config()
	if fallback_name.is_empty():
		fallback_name = config.text("default_player_name", [randi() % 900 + 100])
		_made_up_name = fallback_name
	limiter = WimiRateLimiter.new(config.request_rate, config.request_burst)
	_info_limiter = WimiRateLimiter.new(config.info_rate, config.info_burst)
	_assembler = WimiSnapshotAssembler.new(config.max_snapshot_parts, config.snapshot_part_bytes)
	if steam == null:
		use_steam_service(WimiSteamService.new())
	if _wire == null:
		_wire = WimiWire.new()
		_wire.name = "WimiWire"
		_wire.session = self
		add_child(_wire)
	if _goodbye == null:
		_goodbye = WimiGoodbye.new()
		_goodbye.name = "WimiGoodbye"
		_goodbye.session = self
		add_child(_goodbye)


## Takes over its SceneMultiplayer's door and signals (again, after a move).
func _enter_tree() -> void:
	_ensure_config()
	if _wired:
		return
	var sm := multiplayer as SceneMultiplayer
	if sm == null:
		push_error("WimiNetSession needs a SceneMultiplayer (the default MultiplayerAPI).")
		return
	sm.auth_callback = _on_auth_received
	for wire: Array in _multiplayer_wires():
		var sig: Signal = wire[0]
		sig.connect(wire[1])
	_wired = true


func _exit_tree() -> void:
	release_messages()
	_drain_lingering()
	if not _wired:
		return
	_cancel_steam()
	_leave_steam()
	_close_peer()
	var sm := multiplayer as SceneMultiplayer
	if sm != null and sm.auth_callback == Callable(self, "_on_auth_received"):
		sm.auth_callback = Callable()
	for wire: Array in _multiplayer_wires():
		var sig: Signal = wire[0]
		if sig.is_connected(wire[1]):
			sig.disconnect(wire[1])
	_wired = false


## Swaps in the Steam this session uses: the real one (made in _ready when none
## was given) or a test's WimiFakeSteam. Started here, so a stand-in decides for
## itself whether it is available.
func use_steam_service(service: WimiSteamService) -> void:
	_ensure_config()
	if steam != null:
		for wire: Array in _steam_wires():
			var sig: Signal = Signal(steam, String(wire[0]))
			if sig.is_connected(wire[1]):
				sig.disconnect(wire[1])
		if steam.get_parent() == self:
			remove_child(steam)
		steam.queue_free()
	steam = service
	if steam.config == null:
		steam.config = config
	steam.name = "Steam"
	add_child(steam)
	for wire: Array in _steam_wires():
		steam.connect(String(wire[0]), wire[1])
	steam.start()


# --- Queries -------------------------------------------------------------------

## Whether this machine is in a session, or connecting to one.
func in_session() -> bool:
	return is_inside_tree() and multiplayer.has_multiplayer_peer() \
		and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


func is_connecting() -> bool:
	return _client_pending or _steam_host_tag != 0 or _steam_joining != 0


## Whether it is this machine's own Steam lobby that is_connecting() waits for
## (host_steam), rather than somebody else's session.
func is_opening_lobby() -> bool:
	return _steam_host_tag != 0


func is_host() -> bool:
	return role == Role.HOST


## The port this machine hosts on over ENet, or 0.
func hosting_port() -> int:
	return _port_used if role == Role.HOST and transport == Transport.ENET else 0


## The address it listens on there ("*": every network this PC is on), or "".
func hosting_address() -> String:
	return _bound_to if hosting_port() > 0 else ""


func is_guest() -> bool:
	return role == Role.GUEST


func is_steam_session() -> bool:
	return transport == Transport.STEAM and steam_lobby > 0


## Host: how many are on their way in and not on the roster yet: peers at the
## door (connected, not yet let in or turned away), let in and not yet
## connected, and, over Steam, members of the lobby beyond the roster (in it,
## not yet connected). 0 elsewhere.
func guests_on_the_way() -> int:
	if role != Role.HOST or not in_session():
		return 0
	var door := (multiplayer as SceneMultiplayer).get_authenticating_peers().size() + _admitted.size()
	var in_lobby := 0
	if is_steam_session() and steam != null:
		in_lobby = maxi(0, steam.lobby_member_count(steam_lobby) - players.size())
	return maxi(door, in_lobby)


## Host, over Steam: whether `peer_id`, in the session or still at the door (a
## join_validator may ask), is one of this player's Steam friends, by the account
## Steam says is behind the connection. False when Steam doesn't say.
func is_friend(peer_id: int) -> bool:
	if role != Role.HOST or transport != Transport.STEAM or steam == null or peer_id == 1:
		return false
	return steam.is_friend(steam.peer_steam_id(multiplayer.multiplayer_peer, peer_id))


## This player's peer id in the session, as the host knows it: 1 on the host
## and out of a session; on a guest, the id the host's welcome said. Use it,
## never multiplayer.get_unique_id(): over Steam a guest's peer may report
## another id than the one the host filed it under (`players`, RPC senders,
## node authority on the host). Before the welcome, or from a host from before
## wire 1, it is the peer's own id.
func my_id() -> int:
	if not in_session():
		return 1
	if role != Role.HOST and _assigned_id > 1:
		return _assigned_id
	return multiplayer.get_unique_id()


## `peer_id`'s public data (see set_my_info), {} for none.
func info_of(peer_id: int) -> Dictionary:
	var entry: Dictionary = players.get(peer_id, {})
	var info: Variant = entry.get("info", {})
	return info if info is Dictionary else {}


## `peer_id`'s round trip to the host, ms, measured every config.ping_interval
## (frames on both sides included); -1 while not known. 0 (or none) is this
## player. The host's own is 0. A guest knows its own, and others' only with
## config.share_pings. In a two-player game, ping_ms(the guest's id) is the
## link on both screens.
func ping_ms(peer_id: int = 0) -> int:
	if role == Role.OFFLINE or not in_session():
		return -1
	var who := peer_id if peer_id > 0 else my_id()
	if who == 1:
		return 0
	if role == Role.GUEST and who == my_id():
		return _my_ping
	return int(_pings.get(who, -1))


## Sets this player's public data on the roster (small: config.max_info_bytes;
## text, numbers, bools; see WimiNetProtocol.clean_info): sent with the join,
## and when changed in a session, to the host, which checks it (info_validator,
## info_rate) and shows it to everyone in players[id]["info"] (roster_changed).
## False when it can't be sent (too big, or not plain data). A game that never
## calls it has the roster it always had.
func set_my_info(info: Dictionary) -> bool:
	var cleaned: Variant = WimiNetProtocol.clean_info(info, config)
	if not cleaned is Dictionary:
		push_warning("[net] set_my_info: over config.max_info_bytes, not sent")
		return false
	my_info = cleaned
	if role == Role.HOST:
		if not dedicated:
			_keep_info(1, my_info)
	elif role == Role.GUEST or _client_pending:
		_info_pending = true
		_flush_info()
	return true


## The name this player is shown as: their Steam name, else fallback_name. With
## config.prefer_typed_name, the name they typed (fallback_name, unless _ready
## made it up), else their Steam name, else the made-up one.
func local_name() -> String:
	if config.prefer_typed_name and fallback_name != _made_up_name:
		var typed := WimiNetProtocol.clean_name(fallback_name, config)
		if not typed.is_empty():
			return typed
	var found := WimiNetProtocol.clean_name(steam.persona_name() if steam != null and steam.available() else "", config)
	if found.is_empty():
		found = WimiNetProtocol.clean_name(fallback_name, config)
	return found if not found.is_empty() else config.text("default_player_name", [1])


## The name of `peer_id` in the session, "" for nobody.
func name_of(peer_id: int) -> String:
	var info: Dictionary = players.get(peer_id, {})
	return String(info.get("name", ""))


## Host: the key `peer_id`'s state is saved under (see WimiPlayerKeys).
func player_key_of(peer_id: int) -> String:
	return keys.key_of(peer_id)


## Host: the players whose place is held, by the peer id they had.
func held_places() -> Array[int]:
	var out: Array[int] = []
	for id: int in _places:
		out.append(id)
	return out


## Host: who had the place held for `peer_id` (as in players), {} when none is.
func held_place(peer_id: int) -> Dictionary:
	return (_places.get(peer_id, {}) as Dictionary).get("info", {})


## Host: how long `peer_id`'s place is still held, seconds; 0 when it isn't.
func place_time_left(peer_id: int) -> float:
	if not _places.has(peer_id):
		return 0.0
	return maxf(0.0, (int((_places[peer_id] as Dictionary)["until"]) - Time.get_ticks_msec()) / 1000.0)


## Host: the peer id `peer_id` had before it dropped and came back, 0 for
## someone who didn't. Known from peer_joined on.
func returned_from(peer_id: int) -> int:
	return int(_returned.get(peer_id, 0))


## Host: stops waiting for `peer_id`, whose place is held: who asks next is a
## newcomer. False when no place was held for it.
func give_up_place(peer_id: int) -> bool:
	return _end_place(peer_id, false)


## One line for a menu: what kind of session this is.
func describe() -> String:
	if is_connecting():
		return config.text("describe_connecting")
	match role:
		Role.HOST:
			var how := ""
			match transport:
				Transport.ENET:
					how = config.text("describe_lan", [_port_used])
				Transport.STEAM:
					how = config.text("describe_steam_public" if _steam_public else "describe_steam_friends")
				_:
					how = config.text("describe_custom")
			return config.text("describe_hosting", [how, players.size(), config.max_players])
		Role.GUEST:
			var how := config.text("describe_steam") if transport == Transport.STEAM \
				else (config.text("describe_custom") if transport == Transport.CUSTOM else config.text("describe_lan_guest"))
			var shown := host_name if not host_name.is_empty() else config.text("status_the_host")
			return config.text("describe_guest", [shown, how, players.size()])
	return config.text("describe_offline")


# --- Hosting -------------------------------------------------------------------

func host(mode: int) -> void:
	match mode:
		HostMode.STEAM_FRIENDS:
			host_steam(false)
		HostMode.STEAM_PUBLIC:
			host_steam(true)
		_:
			host_lan()


## The address to listen on when a game asked for `asked`: that one, and with none ("") every network ("*"), so
## others can join. Except in a test run, which listens on this PC only: Windows asks about the firewall for
## every new program that listens on the network, and the questions pile up unseen behind headless runs. A test
## run is `--script` or `-s`, or whatever BIND_VARIABLE says (wimi_test's bash runners set it, for the games they
## start without --script).
static func listen_address(asked: String = "", args: PackedStringArray = OS.get_cmdline_args(),
		set_to: String = OS.get_environment(BIND_VARIABLE)) -> String:
	if not asked.is_empty():
		return asked
	if set_to == "*" or set_to.is_valid_ip_address():
		return set_to
	return "127.0.0.1" if args.has("-s") or args.has("--script") else "*"


## Hosts over ENet on `port` (config.default_port when 0), listening on
## `bind_address` ("*" for every network; "" for what listen_address() says).
func host_lan(port: int = 0, bind_address: String = "") -> void:
	if not _can_start(true):
		return
	var at := port if port > 0 else config.default_port
	var peer := ENetMultiplayerPeer.new()
	var bound := listen_address(bind_address)
	peer.set_bind_ip(bound)
	# One connection past the limit, so a joiner too many reaches the door and
	# hears why (the door counts players, not connections).
	var clients := maxi(1, config.max_players - (0 if dedicated else 1)) + 1
	var err := peer.create_server(at, clients)
	if err != OK:
		dedicated = false
		connection_failed.emit(config.text("cant_host_port", [at, error_string(err)]))
		return
	_port_used = at
	_bound_to = bound
	_use_transport(Transport.ENET)
	multiplayer.multiplayer_peer = peer
	_begin_hosting()


## A dedicated server over ENet: hosts without a local player (not in
## `players`, not counted against config.max_players).
func host_server(port: int = 0, bind_address: String = "") -> void:
	if not _can_start(true):
		return
	dedicated = true
	host_lan(port, bind_address)


## Hosts in a Steam lobby: friends only, or `public` (listed for anyone). The
## session starts once Steam has made the lobby.
func host_steam(public: bool) -> void:
	if not _can_start(true):
		return
	if not steam.available():
		connection_failed.emit(steam.reason())
		return
	_steam_public = public
	_steam_host_tag = steam.create_lobby(public, config.max_players)
	_set_deadline("host", config.steam_answer_timeout)
	status.emit(config.text("status_opening_lobby"))


## Hosts over a MultiplayerPeer the caller made and set up as a server
## (WebSocket, WebRTC, WimiLoopbackPeer...).
func host_custom(peer: MultiplayerPeer) -> void:
	if not _can_start(true):
		return
	_use_transport(Transport.CUSTOM)
	multiplayer.multiplayer_peer = peer
	_begin_hosting()


# --- Joining -------------------------------------------------------------------

## Joins the ENet host at `address` (and `port`, config.default_port when 0).
func join_lan(address: String, port: int = 0) -> void:
	if not _can_start():
		return
	var target := address.strip_edges()
	if target.is_empty():
		connection_failed.emit(config.text("enter_address"))
		return
	var at := port if port > 0 else config.default_port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target, at)
	if err != OK:
		connection_failed.emit(config.text("cant_reach", [target, error_string(err)]))
		return
	_use_transport(Transport.ENET)
	_connect_as_client(peer, config.enet_connect_timeout)
	status.emit(config.text("status_connecting_to", ["%s:%d" % [target, at]]))


## Joins the session in Steam lobby `lobby_id`: into the lobby first, then a
## connection to its owner.
func join_steam(lobby_id: int) -> void:
	if not _can_start():
		return
	if not steam.available():
		connection_failed.emit(steam.reason())
		return
	_steam_joining = lobby_id
	steam.join_lobby(lobby_id)
	_set_deadline("join", config.steam_answer_timeout)
	status.emit(config.text("status_joining_lobby"))


## Joins over a MultiplayerPeer the caller made and set up as a client.
func join_custom(peer: MultiplayerPeer, timeout: float = -1.0) -> void:
	if not _can_start():
		return
	_use_transport(Transport.CUSTOM)
	_connect_as_client(peer, timeout if timeout > 0.0 else config.enet_connect_timeout)


## Asks Steam for sessions (answered by lobbies_listed, cleaned): friends' and,
## with `public`, public ones; `string_filters` narrows the public search (e.g.
## {WimiSteamLobbies.KEY_CODE: code}, or several of a host's lobby_tags) and
## leaves friends' lobbies out; `open_slots` > 0 lists only lobbies with at
## least that many places free.
func request_lobbies(public: bool = true, string_filters: Dictionary = {}, open_slots: int = 0) -> void:
	steam.request_lobbies(public, string_filters, open_slots)


## Host: puts `tags` on this session's Steam lobby now (see lobby_tags); out
## of a Steam session they wait for the next lobby this session hosts.
func set_lobby_tags(tags: Dictionary) -> void:
	lobby_tags = tags.duplicate()
	_publish_lobby()


## Opens Steam's invite dialog for this session's lobby. False when there is no
## overlay to open it in.
func invite_friends() -> bool:
	return is_steam_session() and steam.open_invite_dialog(steam_lobby)


## The lobby the game was started to join (`+connect_lobby <id>`), once; 0.
func take_launch_lobby() -> int:
	return steam.launch_lobby()


# --- Loading with the connection up -----------------------------------------------

## Nothing the others send reaches the game until release_messages(): for a scene
## that takes long to load, spread over frames, and has to be whole before it hears
## of anything. Meanwhile the session services the connection once a frame, so
## nobody takes this player for gone; what arrives waits, and is handed over in
## order the frame after the release. Turning SceneTree.multiplayer_poll off alone
## answers nobody, and a host over ENet drops the player 5 to 30 s later.
##
## A host that closes meanwhile is heard at once, and one that vanishes as soon as
## ever (session_ended). A host with no guests yet lets nobody in: they knock until
## the release. Leaving the session releases it. The hold is the whole tree's
## (SceneTree.multiplayer_poll).
func hold_messages() -> void:
	if _holding:
		return
	_holding = true
	get_tree().multiplayer_poll = false
	# Where the tree's own poll would be: what it defers, a session that ended,
	# is done before any node's _process finds a dead connection.
	get_tree().process_frame.connect(_service_held)


func release_messages() -> void:
	if not _holding:
		return
	_holding = false
	get_tree().process_frame.disconnect(_service_held)
	get_tree().multiplayer_poll = true


func is_holding_messages() -> bool:
	return _holding


## The peer's own poll answers the other side and queues what it sent;
## SceneMultiplayer's, which would hand it to the game, is only run once the
## connection is gone, when it has nothing left to do but say so.
func _service_held() -> void:
	if not in_session():
		return
	var peer := multiplayer.multiplayer_peer
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		if multiplayer.is_server() and multiplayer.get_peers().is_empty():
			return
		_say_still_here()
		peer.poll()
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		multiplayer.poll()


## Guest, holding messages, so it reads no ping: a pong nobody asked for, for a host
## that may want to know somebody is behind this connection (config.rejoin_check). A
## host from before it, or without it, takes no notice.
func _say_still_here() -> void:
	if role != Role.GUEST or config.rejoin_check <= 0.0 or _host_wire < 1 or _wire == null:
		return
	var now := Time.get_ticks_msec()
	if now < _beat_at:
		return
	_beat_at = now + BEAT_MS
	_wire.pong.rpc_id(1, 0)


## From now on ENet waits `seconds` for `peer_id` (0: for everyone) when it answers
## nothing, instead of config.enet_silence_limit: longer while a slow PC may stand
## still, say, loading a scene in one go. 0 goes back to the config's. A guest has one
## to wait for, the host. It is this side's own wait, as the config's is, so both sides
## call it; nothing is sent, and Steam and other peers have no such limit.
func allow_silence(seconds: float, peer_id: int = 0) -> void:
	if not in_session():
		return
	var limit := seconds if seconds > 0.0 else config.enet_silence_limit
	if not multiplayer.is_server():
		if peer_id == 0 or peer_id == MultiplayerPeer.TARGET_PEER_SERVER:
			_limit_silence(MultiplayerPeer.TARGET_PEER_SERVER, limit)
		return
	for id in multiplayer.get_peers():
		if peer_id == 0 or peer_id == id:
			_limit_silence(id, limit)


# --- Keeping a departure to oneself ------------------------------------------------

## Host: from now on no guest is told who left, until release_roster(): for a game in which that somebody went, or
## when, would give something away. The host's own game is told as ever (peer_left). Meanwhile no roster is sent, a
## Steam lobby goes on showing the players it had, and the log says nothing. With config.relay_guests off nothing
## else tells them. For a game that takes nobody in midway: a newcomer would be sent no roster either. Over Steam
## the members of the lobby can still see each other leave it.
func hold_roster() -> void:
	_roster_held = role == Role.HOST


## Host: who is here now goes out to everyone. Leaving the session releases it too.
func release_roster() -> void:
	if not _roster_held:
		return
	_forget_hold()
	_broadcast_roster()
	_publish_lobby()


func is_holding_roster() -> bool:
	return _roster_held


func _forget_hold() -> void:
	_roster_held = false
	for line in _unsaid:
		print(line)
	_unsaid.clear()


# --- Leaving -------------------------------------------------------------------

## Out of the session (a host's leaving ends it for everyone).
func leave_session(reason: String = "") -> void:
	var was_in := role != Role.OFFLINE or in_session() or is_connecting()
	last_end = _pending_end if _pending_end != End.NONE else End.LEFT
	_pending_end = End.NONE
	var told := _say_goodbye()
	_client_pending = false
	_cancel_steam()
	_leave_steam()
	_close_peer(told)
	_reset_roster()
	if was_in:
		session_ended.emit(reason if not reason.is_empty() else config.text("you_left"))


## Host: drops `peer_id` from the session.
func kick(peer_id: int) -> void:
	if role == Role.HOST and in_session() and peer_id > 1:
		_leavers[peer_id] = true
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)


## Host over Steam: bans `peer_id`'s Steam account from this host's sessions
## (needs `bans`; saved at once) and drops them. False when there is no account
## to ban.
func ban(peer_id: int) -> bool:
	if bans == null or role != Role.HOST:
		return false
	var steam_id := int((players.get(peer_id, {}) as Dictionary).get("steam_id", 0))
	if steam_id <= 0 and _steam_links.has(peer_id):
		steam_id = int((_steam_links[peer_id] as Dictionary).get("steam_id", 0))
	if steam_id <= 0:
		return false
	if bans.add(steam_id):
		bans.save()
	kick(peer_id)
	return true


# --- Requests and snapshots ----------------------------------------------------

## Host, inside an RPC a guest called: the guest's peer id when it may ask (a
## player in this session, within config.request_rate / request_burst), else 0.
func request_sender(cost: float = 1.0) -> int:
	if role != Role.HOST:
		return 0
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not players.has(sender):
		return 0
	return sender if limiter.allow(sender, cost) else 0


## Host: sends `value` (anything var_to_bytes encodes, no Objects; never null)
## to `peer_id`, compressed and in parts of config.snapshot_part_bytes; its
## session emits snapshot_received(value). The number of parts sent, 0 when
## this isn't a host in a session or the snapshot is too big.
func send_snapshot(peer_id: int, value: Variant) -> int:
	var parts := _snapshot_parts(value)
	if parts.is_empty() or peer_id <= 1:
		return 0
	_snapshot_id += 1
	for i in parts.size():
		_snapshot_part.rpc_id(peer_id, _snapshot_id, i, parts.size(), parts[i])
	return parts.size()


## Host: send_snapshot to every guest.
func broadcast_snapshot(value: Variant) -> int:
	var parts := _snapshot_parts(value)
	if parts.is_empty():
		return 0
	var sent := 0
	for peer_id: int in players:
		if peer_id > 1:
			_snapshot_id += 1
			for i in parts.size():
				_snapshot_part.rpc_id(peer_id, _snapshot_id, i, parts.size(), parts[i])
			sent += parts.size()
	return sent


func _snapshot_parts(value: Variant) -> Array[PackedByteArray]:
	var none: Array[PackedByteArray] = []
	if role != Role.HOST or not in_session() or value == null:
		return none
	var parts := WimiNetProtocol.split(WimiNetProtocol.pack_variant(value), config.snapshot_part_bytes)
	if parts.size() > config.max_snapshot_parts:
		push_warning("[net] snapshot of %d parts is over config.max_snapshot_parts" % parts.size())
		return none
	return parts


@rpc("authority", "call_remote", "reliable")
func _snapshot_part(id: int, index: int, total: int, part: PackedByteArray) -> void:
	if role != Role.GUEST and not _client_pending:
		return
	var whole := _assembler.add(id, index, total, part)
	if whole.is_empty():
		return
	var value: Variant = WimiNetProtocol.unpack_variant(whole, config.max_snapshot_bytes)
	if value == null:
		snapshot_failed.emit(config.text("snapshot_corrupt"))
		return
	snapshot_received.emit(value)


# --- Command line ----------------------------------------------------------------

## What a command line (user args, after `--`) asks for: {action: "server",
## "host", "join" or "", address, port, bind, name}. A join's own ":PORT" wins
## over --port=. Without --bind=, `bind` is "": see listen_address().
static func parse_command_line(args: PackedStringArray, default_port: int = 8910,
		dedicated_args: PackedStringArray = PackedStringArray(["--server"])) -> Dictionary:
	var out := {"action": "", "address": "", "port": default_port, "bind": "", "name": ""}
	var join_port := 0
	for arg in args:
		if dedicated_args.has(arg):
			out["action"] = "server"
		elif arg == "--host-lan":
			if out["action"] != "server":
				out["action"] = "host"
		elif arg.begins_with("--join-lan="):
			var target := arg.trim_prefix("--join-lan=").strip_edges()
			if target.begins_with("[") and target.contains("]"):
				var close := target.find("]")
				var rest := target.substr(close + 1)
				if rest.begins_with(":") and rest.substr(1).is_valid_int():
					join_port = rest.substr(1).to_int()
				target = target.substr(1, close - 1)
			else:
				var colon := target.rfind(":")
				if colon > 0 and target.find(":") == colon and target.substr(colon + 1).is_valid_int():
					join_port = target.substr(colon + 1).to_int()
					target = target.substr(0, colon)
			out["address"] = target
			if out["action"] == "":
				out["action"] = "join"
		elif arg.begins_with("--port="):
			var text := arg.trim_prefix("--port=")
			if text.is_valid_int() and text.to_int() > 0 and text.to_int() < 65536:
				out["port"] = text.to_int()
		elif arg.begins_with("--bind="):
			out["bind"] = arg.trim_prefix("--bind=")
		elif arg.begins_with("--name="):
			out["name"] = arg.trim_prefix("--name=")
	if out["action"] == "join" and join_port > 0 and join_port < 65536:
		out["port"] = join_port
	return out


## Starts what the command line asks for (see parse_command_line), or joins the
## Steam lobby the game was launched for. Returns what it did: "server",
## "host", "join", "lobby" or "". Call it once the game is ready (deferred).
func start_from_command_line(args: Variant = null) -> String:
	var given: PackedStringArray = OS.get_cmdline_user_args() if args == null else PackedStringArray(args)
	var cmd := parse_command_line(given, config.default_port, config.dedicated_args)
	var wanted_name := WimiNetProtocol.clean_name(cmd["name"], config)
	if not wanted_name.is_empty():
		fallback_name = wanted_name
	var action: String = cmd["action"]
	match action:
		"server":
			# Headless, nothing would cap the frame rate: every frame polls the
			# network, and nothing simulates faster than the physics tick.
			Engine.max_fps = Engine.physics_ticks_per_second
			host_server(int(cmd["port"]), String(cmd["bind"]))
		"host":
			host_lan(int(cmd["port"]), String(cmd["bind"]))
		"join":
			join_lan(String(cmd["address"]), int(cmd["port"]))
		_:
			var lobby := take_launch_lobby()
			if lobby <= 0:
				return ""
			join_steam(lobby)
			return "lobby"
	return action


# --- Internals -------------------------------------------------------------------

func _ensure_config() -> void:
	if config == null:
		config = WimiNetConfig.new()


func _multiplayer_wires() -> Array:
	var sm := multiplayer as SceneMultiplayer
	return [[sm.peer_authenticating, _on_peer_authenticating],
		[sm.peer_authentication_failed, _on_peer_authentication_failed],
		[multiplayer.peer_connected, _on_peer_connected],
		[multiplayer.peer_disconnected, _on_peer_disconnected],
		[multiplayer.connected_to_server, _on_connected_to_server],
		[multiplayer.connection_failed, _on_connection_failed],
		[multiplayer.server_disconnected, _on_server_disconnected]]


func _steam_wires() -> Array:
	return [["lobby_created", _on_steam_lobby_created], ["lobby_create_failed", _on_steam_lobby_create_failed],
		["lobby_entered", _on_steam_lobby_entered], ["lobby_enter_failed", _on_steam_lobby_enter_failed],
		["lobbies_listed", _on_steam_lobbies_listed], ["join_requested", _on_steam_join_requested],
		["shutting_down", _on_steam_shutting_down]]


func _can_start(hosting: bool = false) -> bool:
	if in_session() or is_connecting():
		connection_failed.emit(config.text("leave_first"))
		return false
	refusal_key = ""
	refusal_values = []
	if hosting:
		# The last session's port may be the next one's.
		_drain_lingering(true)
	return true


func _begin_hosting() -> void:
	role = Role.HOST
	players.clear()
	keys.clear()
	_clear_places()
	limiter.clear()
	_assembler.clear()
	_clear_wire_state()
	_ping_next_at = Time.get_ticks_msec() + int(config.ping_interval * 1000.0)
	host_name = local_name()
	if not dedicated:
		var steam_id := steam.local_id() if transport == Transport.STEAM else 0
		var key := WimiPlayerKeys.steam_key(steam_id) if steam_id > 0 else player_key
		players[1] = {"name": host_name, "key": keys.register(1, key), "steam_id": steam_id, "extra": {}}
		var kept: Variant = _checked_info(1, my_info)
		if kept is Dictionary and not (kept as Dictionary).is_empty():
			players[1]["info"] = kept
	print("[net] hosting (%s)" % ["none", "ENet", "Steam", "custom"][transport])
	session_started.emit(Role.HOST)
	match transport:
		Transport.STEAM:
			status.emit(config.text("status_hosting_steam"))
		Transport.ENET:
			status.emit(config.text("status_hosting_lan", [_port_used]))
	roster_changed.emit()


## The connection stays up a moment for those `told` goodbye just now (see
## _say_goodbye); the session is out of it at once either way.
func _close_peer(told: Array[int] = []) -> void:
	release_messages()
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer if in_session() else null
	var hosted := role == Role.HOST
	var others: Array[int] = []
	if peer != null and told.is_empty():
		peer.close()
	elif peer != null and hosted:
		others.assign(Array(multiplayer.get_peers()) + Array((multiplayer as SceneMultiplayer).get_authenticating_peers()))
	if is_inside_tree() and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_steam_links.clear()
	_admitted.clear()
	transport = Transport.NONE
	if peer != null and not told.is_empty():
		_linger(peer, hosted, told, others)


func _reset_roster() -> void:
	_forget_hold()
	var was := role
	role = Role.OFFLINE
	dedicated = false
	players.clear()
	keys.clear()
	_clear_places()
	if limiter != null:
		limiter.clear()
	if _assembler != null:
		_assembler.clear()
	_clear_wire_state()
	host_name = ""
	_roster_seen = false
	if was != Role.OFFLINE:
		roster_changed.emit()


## Lets go of a Steam host or join that hasn't got anywhere yet.
func _cancel_steam() -> void:
	if (_steam_host_tag != 0 or _steam_joining != 0) and steam != null:
		steam.leave_lobby(0)
	_steam_host_tag = 0
	_steam_joining = 0
	_clear_deadline()


## Out of the Steam lobby, if in one. A host marks its lobby closed and
## unjoinable first: Steam would otherwise hand it to a guest and keep listing
## it.
func _leave_steam() -> void:
	if steam_lobby > 0 and steam != null:
		if _steam_hosting:
			steam.set_lobby_data(steam_lobby, WimiSteamLobbies.KEY_STATE, WimiSteamLobbies.STATE_CLOSED)
			steam.set_lobby_joinable(steam_lobby, false)
			steam.refuse_accounts(Callable())
		steam.leave_lobby(steam_lobby)
		steam.clear_presence()
	steam_lobby = 0
	_steam_hosting = false
	_tags_published = []


func _process(_delta: float) -> void:
	if not _lingering.is_empty():
		_tick_lingering()
	if role == Role.HOST:
		if not _places.is_empty():
			_tick_places()
		_tick_pings()
	elif _info_pending:
		_flush_info()
	if _deadline_kind.is_empty() or Time.get_ticks_msec() < _deadline_at:
		return
	var kind := _deadline_kind
	_deadline_kind = ""
	match kind:
		"host":
			_cancel_steam()
			connection_failed.emit(config.text("steam_no_lobby_answer"))
		"join":
			_cancel_steam()
			connection_failed.emit(config.text("steam_no_join_answer"))
		"connect":
			_fail_client(config.text("host_no_answer"))
		"steam_connect":
			_fail_client(config.text_or("steam_host_no_answer", "host_no_answer"))


func _set_deadline(kind: String, seconds: float) -> void:
	_deadline_kind = kind
	_deadline_at = Time.get_ticks_msec() + int(seconds * 1000.0)


func _clear_deadline() -> void:
	_deadline_kind = ""


func _use_transport(kind: int) -> void:
	transport = kind
	_steam_links.clear()
	_admitted.clear()
	if not config.relay_guests:
		(multiplayer as SceneMultiplayer).server_relay = false
	(multiplayer as SceneMultiplayer).auth_timeout = config.steam_auth_timeout if kind == Transport.STEAM \
		else config.enet_auth_timeout


## `deadline`: "connect", or "steam_connect" for a connection through Steam
## (each has its own text when it runs out).
func _connect_as_client(peer: MultiplayerPeer, timeout: float, deadline: String = "connect") -> void:
	players.clear()
	host_name = ""
	_assembler.clear()
	_roster_seen = false
	_clear_wire_state()
	multiplayer.multiplayer_peer = peer
	_client_pending = true
	_set_deadline(deadline, timeout)


## Forgets the ids, wires, pings and pending data of the last session.
func _clear_wire_state() -> void:
	_assigned_id = 0
	_host_wire = 0
	_wires.clear()
	_pings.clear()
	_ping_out.clear()
	_pings_shared.clear()
	_my_ping = -1
	_info_pending = false
	if _info_limiter != null:
		_info_limiter.clear()


## A client that never got in: back to no session, said once.
func _fail_client(reason: String) -> void:
	if not _client_pending:
		return
	_client_pending = false
	_clear_deadline()
	_leave_steam()
	_close_peer()
	_reset_roster()
	connection_failed.emit(reason)


# --- Steam lobbies ---------------------------------------------------------------

func _on_steam_lobby_created(lobby_id: int, tag: int) -> void:
	if tag != _steam_host_tag or _steam_host_tag == 0:
		steam.drop_lobby(lobby_id)
		return
	_steam_host_tag = 0
	_clear_deadline()
	var peer := steam.create_host_peer()
	if peer == null:
		steam.drop_lobby(lobby_id)
		connection_failed.emit(config.text("steam_no_host_peer"))
		return
	_use_transport(Transport.STEAM)
	steam_lobby = lobby_id
	_steam_hosting = true
	multiplayer.multiplayer_peer = peer
	if bans != null:
		steam.refuse_accounts(bans.has)
	steam.set_presence({"connect": WimiSteamLobbies.connect_string(lobby_id), "status": config.presence_hosting})
	print("[steam] hosting in lobby %d" % lobby_id)
	_begin_hosting()
	_publish_lobby()


func _on_steam_lobby_create_failed(reason: String, tag: int) -> void:
	if tag != _steam_host_tag or _steam_host_tag == 0:
		return
	_steam_host_tag = 0
	_clear_deadline()
	connection_failed.emit(reason)


func _on_steam_lobby_entered(lobby_id: int) -> void:
	if lobby_id != _steam_joining or _steam_joining == 0:
		return
	_steam_joining = 0
	_clear_deadline()
	var data := {}
	for key in WimiSteamLobbies.KEYS:
		data[key] = steam.lobby_data(lobby_id, key)
	var why := WimiSteamLobbies.refusal(data, config)
	var owner := steam.lobby_owner(lobby_id)
	if why.is_empty() and (owner <= 0 or owner == steam.local_id()):
		why = config.text("steam_host_missing")
	var peer: MultiplayerPeer = null
	if why.is_empty():
		peer = steam.create_client_peer(owner)
		if peer == null:
			why = config.text("steam_no_client_peer")
	if not why.is_empty():
		steam.leave_lobby(lobby_id)
		connection_failed.emit(why)
		return
	_use_transport(Transport.STEAM)
	steam_lobby = lobby_id
	_connect_as_client(peer, config.steam_connect_timeout, "steam_connect")
	steam.set_presence({"connect": WimiSteamLobbies.connect_string(lobby_id), "status": config.presence_joined})
	var shown := WimiSteamLobbies.clean_text(data.get(WimiSteamLobbies.KEY_HOST, ""), config.max_name_length)
	status.emit(config.text("status_connecting_to", [shown if not shown.is_empty() else config.text("status_the_host")]))


func _on_steam_lobby_enter_failed(lobby_id: int, reason: String) -> void:
	if lobby_id != _steam_joining or _steam_joining == 0:
		return
	_steam_joining = 0
	_clear_deadline()
	connection_failed.emit(reason)


func _on_steam_lobbies_listed(raw: Array) -> void:
	lobbies_listed.emit(WimiSteamLobbies.listable(raw, config))


## A friend's invite accepted, or "Join game" on them, while the game runs. Out
## of a session it joins at once; a guest leaves its session for it; a host's
## own session is never ended for one. The lobby this player is in, or already
## joining (the same invite accepted twice), is no news.
func _on_steam_join_requested(lobby_id: int) -> void:
	if lobby_id == steam_lobby or lobby_id == _steam_joining:
		return
	if invite_handler.is_valid() and bool(invite_handler.call(lobby_id)):
		return
	if role == Role.HOST:
		status.emit(config.text("status_invite_while_hosting"))
		return
	if in_session() or is_connecting():
		leave_session(config.text("left_for_other"))
	join_steam(lobby_id)


## The game is quitting: the lobby is closed and the peer let go of while Steam
## can still be asked (see WimiSteamService._exit_tree).
func _on_steam_shutting_down() -> void:
	_drain_lingering()
	if transport != Transport.STEAM:
		return
	_leave_steam()
	_close_peer()
	_reset_roster()


## What the host's lobby says about the session, kept current as players come
## and go.
func _publish_lobby() -> void:
	if not _steam_hosting or steam_lobby <= 0 or _roster_held:
		return
	var world := ""
	if lobby_world.is_valid():
		world = _text_of(lobby_world.call())
	# A place held is a place taken, for whoever is looking.
	var data := WimiSteamLobbies.host_data(config, local_name(), world, players.size() + _places.size(), config.max_players,
		true, join_code)
	for key: String in data:
		steam.set_lobby_data(steam_lobby, key, String(data[key]))
	var tagged: Array = []
	for key: Variant in lobby_tags:
		var name := str(key)
		if name.is_empty() or WimiSteamLobbies.KEYS.has(name) or tagged.has(name):
			continue
		tagged.append(name)
		steam.set_lobby_data(steam_lobby, name, str(lobby_tags[key]))
	for name: Variant in _tags_published:
		if not tagged.has(name):
			steam.set_lobby_data(steam_lobby, String(name), "")
	_tags_published = tagged


# --- The door ------------------------------------------------------------------

func _on_peer_authenticating(peer_id: int) -> void:
	_keep_unreliable(peer_id)
	if config.enet_silence_limit > 0.0:
		_limit_silence(peer_id, config.enet_silence_limit)
	var sm := multiplayer as SceneMultiplayer
	if not multiplayer.is_server():
		if peer_id != 1:
			return
		var extra := {}
		if join_extra.is_valid():
			var made: Variant = join_extra.call()
			if made is Dictionary:
				extra = made
		_info_pending = false
		sm.send_auth(peer_id, WimiNetProtocol.encode_join(config.protocol_version, local_name(), player_key, extra,
			my_info))
		return
	if transport != Transport.STEAM:
		return
	if peer_id == 1:
		# Closed alone: the peer's own disconnect_peer(1) closes the host.
		steam.close_peer(multiplayer.multiplayer_peer, peer_id)
		return
	if _steam_links.has(peer_id) or players.has(peer_id):
		# A second connection under an id already let in: neither can be told
		# apart from the other by id, so neither is trusted.
		var handle := int((_steam_links.get(peer_id, {}) as Dictionary).get("handle", 0))
		_steam_links.erase(peer_id)
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		steam.close_connection(handle)


## Turns ENet's throttle off on the connection to `peer_id`, when the config says
## so. From the first moment: what it has lost by then only comes back when the
## round trip gets shorter. ENet tells the other end, which does the same.
func _keep_unreliable(peer_id: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not config.enet_keep_unreliable or enet == null:
		return
	# A guest has one connection, the host's.
	if not multiplayer.is_server() and peer_id != MultiplayerPeer.TARGET_PEER_SERVER:
		return
	var link := enet.get_peer(peer_id)
	if link != null:
		link.throttle_configure(ENET_THROTTLE_INTERVAL_MS, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)


## How long ENet waits for the peer at `peer_id` to answer: the least and the most the
## same, so it no longer hangs on the round trip; 0 is ENet's own 5 to 30 s. Each side
## sets its own, for its own wait.
func _limit_silence(peer_id: int, seconds: float) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return
	if not multiplayer.is_server() and peer_id != MultiplayerPeer.TARGET_PEER_SERVER:
		return
	var link := enet.get_peer(peer_id)
	if link != null:
		var limit := int(maxf(seconds, 0.0) * 1000.0)
		link.set_timeout(0, limit, limit)


func _on_auth_received(peer_id: int, data: PackedByteArray) -> void:
	if multiplayer.is_server():
		_judge_joiner(peer_id, data)
		return
	if peer_id != 1:
		return
	# Teardown waits for the frame's end: this runs inside SceneMultiplayer's
	# poll, and closing its peer under it crashes the engine.
	var reply := WimiNetProtocol.decode_reply(data, config)
	match String(reply.get("kind", "")):
		"refusal":
			refusal_key = String(reply.get("key", ""))
			refusal_values = reply.get("values", [])
			_fail_client.call_deferred(_refusal_text(reply))
		"welcome":
			var seen := String(reply["host"])
			var extra: Dictionary = reply["extra"]
			_host_wire = int(reply.get("wire", 0))
			_assigned_id = int(reply.get("you", 0))
			if _assigned_id > 1 and _assigned_id != multiplayer.get_unique_id():
				print("[net] this peer says it is %d, but the host knows it as %d: using the host's"
					% [multiplayer.get_unique_id(), _assigned_id])
			if welcome_validator.is_valid():
				var peer := multiplayer.multiplayer_peer
				# The game's check may await (see welcome_validator); a plain
				# answer comes straight back.
				var answer: Variant = await welcome_validator.call(seen, extra)
				if not is_inside_tree() or not _client_pending or multiplayer.multiplayer_peer != peer:
					# Given up on, or gone some other way, meanwhile.
					return
				var why := _text_of(answer)
				if not why.is_empty():
					_fail_client.call_deferred(why)
					return
			host_name = seen
			welcome_received.emit(seen, extra)
			(multiplayer as SceneMultiplayer).complete_auth(peer_id)
		_:
			var why := ""
			if legacy_reply.is_valid():
				why = _text_of(legacy_reply.call(data))
			_fail_client.call_deferred(why if not why.is_empty() else config.text("unreadable_reply"))


## The host's half: let the joiner in, or tell it why not.
func _judge_joiner(peer_id: int, data: PackedByteArray) -> void:
	var request := WimiNetProtocol.decode_join(data, config)
	if request.is_empty() and legacy_refusal.is_valid():
		var answer: Variant = legacy_refusal.call(data)
		if answer is PackedByteArray and not (answer as PackedByteArray).is_empty():
			_refuse_with(peer_id, answer, "an older build's request")
			return
	if _refuse_for(peer_id, WimiNetProtocol.join_refusal_message(request, config.protocol_version)):
		return
	var was := 0
	# Not on a peer the game made itself, with only the door here: no roster to look in.
	if role == Role.HOST and (config.rejoin_wait > 0.0 or config.rejoin_check > 0.0):
		var alive := {}
		if config.rejoin_check > 0.0:
			var door := multiplayer.multiplayer_peer
			alive = await _ask_after(peer_id, request)
			if not is_inside_tree() or role != Role.HOST or not _still_at_door(door, peer_id):
				return
		was = _take_place(peer_id, request, alive)
		if role != Role.HOST:
			# The game ended the session on hearing the old connection was gone.
			return
	if _refuse_for(peer_id, _game_refusal(peer_id, request, was)):
		return
	var player_name := String(request["name"])
	var claimed := String(request["key"])
	var key := claimed
	var steam_id := 0
	if transport == Transport.STEAM:
		var peer := multiplayer.multiplayer_peer
		steam_id = steam.peer_steam_id(peer, peer_id)
		if steam_id <= 0:
			_refuse(peer_id, "steam_no_identity")
			return
		if bans != null and bans.has(steam_id):
			_refuse(peer_id, "banned")
			if was > 0:
				# Nobody else will come for it.
				_end_place(was, false)
			return
		var member := await _wait_for_member(steam_id)
		if not is_inside_tree() or not _still_at_door(peer, peer_id):
			_free_place(peer_id)
			return
		if not member:
			_refuse(peer_id, "not_in_lobby")
			return
		if was > 0 and int((_places.get(was, {}) as Dictionary).get("by", 0)) != peer_id:
			# The host stopped waiting meanwhile: a newcomer like any other.
			was = 0
		# Asked again: a game may have started, or the last place gone, while
		# this waited for Steam.
		if _refuse_for(peer_id, _game_refusal(peer_id, request, was)):
			return
		_steam_links[peer_id] = {"steam_id": steam_id, "handle": steam.peer_handle(peer, peer_id)}
		key = WimiPlayerKeys.steam_key(steam_id)
		if key_adopter.is_valid() and not claimed.is_empty() and claimed != key:
			key_adopter.call(claimed, key)
		var steam_name := WimiNetProtocol.clean_name(steam.persona_of(steam_id), config)
		if not steam_name.is_empty() and (not config.prefer_typed_name or player_name.is_empty()):
			player_name = steam_name
	elif claimed.begins_with(WimiPlayerKeys.STEAM_PREFIX):
		# A Steam player's saved state is never handed to a key typed over ENet.
		key = ""
	if player_name.is_empty():
		player_name = config.text("default_player_name", [peer_id % 1000])
	if was > 0:
		# The key goes on with them.
		keys.unregister(was)
	_claims[peer_id] = claimed
	var info := {"name": _unique_name(player_name), "key": keys.register(peer_id, key), "steam_id": steam_id,
		"extra": request["extra"]}
	var asked: Variant = request.get("info", {})
	var shown: Variant = _checked_info(peer_id, asked if asked is Dictionary else {})
	if shown is Dictionary and not (shown as Dictionary).is_empty():
		info["info"] = shown
	_admitted[peer_id] = info
	_wires[peer_id] = int(request.get("wire", 0))
	var welcome := {}
	if welcome_extra.is_valid():
		var made: Variant = welcome_extra.call(peer_id, info)
		if made is Dictionary:
			welcome = made
	var sm := multiplayer as SceneMultiplayer
	sm.send_auth(peer_id, WimiNetProtocol.encode_welcome(local_name(), welcome, peer_id))
	sm.complete_auth(peer_id)


## Why a joiner whose request can be read isn't let in: no place left, or the
## game's join_validator (its answer as it is); [] to let them in. `was` is
## whose held place they come back to, 0 for a newcomer.
func _game_refusal(peer_id: int, request: Dictionary, was: int) -> Variant:
	var taken := players.size() + _admitted.size()
	for id: int in _places:
		# One with somebody at the door for it is that somebody's.
		if int((_places[id] as Dictionary)["by"]) == 0:
			taken += 1
	if taken >= config.max_players:
		return ["session_full"]
	if not join_validator.is_valid():
		return []
	request["returning"] = was > 0
	return join_validator.call(peer_id, request)


## `wanted`, or with " (2)", " (3)"... when someone in the session has it.
func _unique_name(wanted: String) -> String:
	var taken := {}
	for id: int in players:
		taken[name_of(id)] = true
	for id: int in _admitted:
		taken[String((_admitted[id] as Dictionary)["name"])] = true
	for id: int in _places:
		if int((_places[id] as Dictionary)["by"]) == 0:
			taken[String(held_place(id).get("name", ""))] = true
	var out := wanted
	var n := 2
	while taken.has(out):
		out = "%s (%d)" % [wanted, n]
		n += 1
	return out


## Whether `steam_id` is in this session's lobby, asking again for a while.
func _wait_for_member(steam_id: int) -> bool:
	var until := Time.get_ticks_msec() + int(config.steam_member_wait * 1000.0)
	while true:
		if steam_lobby > 0 and steam.is_lobby_member(steam_lobby, steam_id):
			return true
		if Time.get_ticks_msec() >= until or transport != Transport.STEAM or not is_inside_tree():
			return false
		await get_tree().create_timer(0.25).timeout
	return false


func _still_at_door(peer: MultiplayerPeer, peer_id: int) -> bool:
	return multiplayer.multiplayer_peer == peer \
		and (multiplayer as SceneMultiplayer).get_authenticating_peers().has(peer_id)


## Turns a joiner away for the text `key` (with `values`): tells it why, in the
## host's words and as the key and values for its own, and drops it a moment
## later, once that has had time to arrive.
func _refuse(peer_id: int, key: String, values: Array = []) -> void:
	var why := config.text(key, values)
	_refuse_with(peer_id, WimiNetProtocol.encode_refusal(why, key, values), why)


## Turns a joiner away for `why`, a join_validator's answer: text, or a message
## ([key, value...]). False (nobody turned away) for "", [] or anything else.
func _refuse_for(peer_id: int, why: Variant) -> bool:
	if why is String and not (why as String).is_empty():
		var text: String = why
		_refuse_with(peer_id, WimiNetProtocol.encode_refusal(text), text)
		return true
	if why is Array and not (why as Array).is_empty():
		var message: Array = why
		var key := WimiNetProtocol.clean_key(message[0])
		if key.is_empty():
			push_warning("[net] a refusal's key must be plain text (letters, digits, _ . -): %s" % [message[0]])
			key = "host_refused"
		_refuse(peer_id, key, WimiNetProtocol.clean_values(message.slice(1)))
		return true
	return false


## _refuse with the refusal's bytes as given (see legacy_refusal); `why` is for
## the log.
func _refuse_with(peer_id: int, answer: PackedByteArray, why: String) -> void:
	print("[net] turned peer %d away: %s" % [peer_id, why])
	keys.unregister(peer_id)
	_free_place(peer_id)
	var peer := multiplayer.multiplayer_peer
	(multiplayer as SceneMultiplayer).send_auth(peer_id, answer)
	get_tree().create_timer(config.refusal_linger).timeout.connect(_drop_refused.bind(peer, peer_id))


func _drop_refused(peer: MultiplayerPeer, peer_id: int) -> void:
	if is_inside_tree() and _still_at_door(peer, peer_id):
		peer.disconnect_peer(peer_id)


func _on_peer_authentication_failed(peer_id: int) -> void:
	if multiplayer.is_server():
		_admitted.erase(peer_id)
		_steam_links.erase(peer_id)
		_free_place(peer_id)
		if not players.has(peer_id):
			_wires.erase(peer_id)
			_claims.erase(peer_id)
			keys.unregister(peer_id)
		return
	_fail_client.call_deferred(config.text("connection_failed"))


# --- Connections and the roster ----------------------------------------------------

func _on_peer_connected(peer_id: int) -> void:
	# Guests also hear of each other through the host's relay: only the host
	# lets players in.
	if not multiplayer.is_server() or role != Role.HOST:
		return
	var info: Dictionary = _admitted.get(peer_id, {})
	_admitted.erase(peer_id)
	if info.is_empty():
		info = {"name": _unique_name(config.text("default_player_name", [peer_id % 1000])),
			"key": keys.register(peer_id, ""), "steam_id": 0, "extra": {}}
	players[peer_id] = info
	var was := _claim_place(peer_id)
	if int(_wires.get(peer_id, 0)) >= 1 and config.ping_interval > 0.0:
		# A newcomer's ping is known soon, not a whole interval later.
		_ping_next_at = mini(_ping_next_at, Time.get_ticks_msec() + FIRST_PING_MS)
	print("[net] %s joined (peer %d)" % [info["name"], peer_id])
	peer_joined.emit(peer_id, info)
	if was > 0:
		player_returned.emit(peer_id, was, info)
	_broadcast_roster()
	roster_changed.emit()
	_publish_lobby()


func _on_peer_disconnected(peer_id: int) -> void:
	_let_go(peer_id, _leavers.has(peer_id))
	_leavers.erase(peer_id)


## Host: `peer_id` is out. Unless `on_purpose` (it said goodbye, or was
## kicked), its place may be held for it (config.rejoin_wait).
func _let_go(peer_id: int, on_purpose: bool) -> void:
	_admitted.erase(peer_id)
	_steam_links.erase(peer_id)
	if role != Role.HOST:
		return
	_free_place(peer_id)
	limiter.forget(peer_id)
	_info_limiter.forget(peer_id)
	_heard.erase(peer_id)
	_wires.erase(peer_id)
	_pings.erase(peer_id)
	_ping_out.erase(peer_id)
	if players.has(peer_id):
		var info: Dictionary = players[peer_id]
		players.erase(peer_id)
		var held := not on_purpose and _hold_place(peer_id, info)
		var line := "[net] %s left (peer %d)%s" % [info["name"], peer_id, ": their place is held" if held else ""]
		if _roster_held:
			_unsaid.append(line)
		else:
			print(line)
		peer_left.emit(peer_id, info)
		if held and _places.has(peer_id):
			# Still: the game may have given it up, or left, on hearing.
			place_held.emit(peer_id, info)
		_broadcast_roster()
		roster_changed.emit()
	_returned.erase(peer_id)
	_claims.erase(peer_id)
	_publish_lobby()
	# The key is forgotten once the frame is done: the game's own handlers of
	# peer_left and of multiplayer.peer_disconnected (connected after this
	# session's, so called after it) may still need to know which saved player
	# just left, to save them.
	_forget_key.call_deferred(peer_id)


func _forget_key(peer_id: int) -> void:
	if not players.has(peer_id) and not _admitted.has(peer_id):
		keys.unregister(peer_id)


func _on_connected_to_server() -> void:
	if not _client_pending:
		return
	_client_pending = false
	_clear_deadline()
	role = Role.GUEST
	session_started.emit(Role.GUEST)
	status.emit(config.text("status_connected", [host_name if not host_name.is_empty() else config.text("status_the_host")]))


## Both are heard inside SceneMultiplayer's poll: the peer is let go of once
## the frame is done with it.
func _on_connection_failed() -> void:
	_fail_client.call_deferred(config.text("cant_connect"))


func _on_server_disconnected() -> void:
	if _client_pending:
		_fail_client.call_deferred(config.text("host_closed_connection"))
		return
	if config.rejoin_wait > 0.0 and _host_wire >= 2:
		# This host says goodbye when it ends the session.
		_end_session.call_deferred(End.LOST, config.text("connection_lost"))
	else:
		_end_session.call_deferred(End.HOST_LEFT, config.text("host_ended"))


## Guest: the session ended without this player leaving it.
func _end_session(how: int, reason: String) -> void:
	if role != Role.GUEST:
		return
	_pending_end = how
	leave_session(reason)


## The roster to every guest: peer id -> name, as it always was, and under the
## text keys "info" (peer id -> public data, when anyone has some) and "ping"
## (peer id -> round trip ms, with config.share_pings), which a reader from
## before wire 1 skips (it reads only number keys).
func _broadcast_roster() -> void:
	if role != Role.HOST or _roster_held or not in_session() or multiplayer.get_peers().is_empty():
		return
	var names := {}
	var infos := {}
	for id: int in players:
		names[id] = name_of(id)
		var info := info_of(id)
		if not info.is_empty():
			infos[id] = info
	if not infos.is_empty():
		names["info"] = infos
	if config.share_pings and not _pings.is_empty():
		names["ping"] = _pings.duplicate()
		_pings_shared = _pings.duplicate()
	for id in multiplayer.get_peers():
		# Not to one let go of or kicked whose connection is still closing.
		if players.has(id) and not _leavers.has(id):
			_receive_roster.rpc_id(id, names)


@rpc("authority", "call_remote", "reliable")
func _receive_roster(names: Dictionary) -> void:
	if role != Role.GUEST and not _client_pending:
		return
	var raw_infos: Variant = names.get("info", {})
	var infos: Dictionary = raw_infos if raw_infos is Dictionary else {}
	var fresh := {}
	for raw_id: Variant in names:
		if typeof(raw_id) != TYPE_INT or int(raw_id) <= 0 or fresh.size() >= 256:
			continue
		var entry := {"name": WimiNetProtocol.clean_name(names[raw_id], config)}
		if infos.has(raw_id):
			var info: Variant = WimiNetProtocol.clean_info(infos[raw_id], config)
			if info is Dictionary and not (info as Dictionary).is_empty():
				entry["info"] = info
		fresh[int(raw_id)] = entry
	var raw_pings: Variant = names.get("ping", {})
	if raw_pings is Dictionary:
		_pings.clear()
		for raw_id: Variant in (raw_pings as Dictionary):
			var ms: Variant = (raw_pings as Dictionary)[raw_id]
			if typeof(raw_id) == TYPE_INT and fresh.has(int(raw_id)) and typeof(ms) == TYPE_INT:
				_pings[int(raw_id)] = clampi(int(ms), 0, MAX_PING_MS)
	var first := not _roster_seen
	_roster_seen = true
	var me := my_id()
	var before := players
	players = fresh
	if not first:
		for id: int in fresh:
			if not before.has(id) and id != me:
				peer_joined.emit(id, fresh[id])
	for id: int in before:
		if not fresh.has(id) and id != me:
			peer_left.emit(id, before[id])
	roster_changed.emit()


# --- Coming back after a drop --------------------------------------------------------
# With config.rejoin_wait > 0 the host holds the place of a player whose
# connection went without a goodbye, and the player with the same key (over
# Steam, the same account) gets it back, whether or not the host had noticed.

## The goodbye, as a child node of its own: WimiWire's RPCs stay the set they
## were, so builds on wire 1 still talk. Sent only to a peer on wire 2.
class WimiGoodbye extends Node:
	var session: WimiNetSession = null

	## Either way: the sender is leaving on purpose (a host, ending it).
	@rpc("any_peer", "call_remote", "reliable")
	func goodbye() -> void:
		session._on_goodbye(multiplayer.get_remote_sender_id())


## Tells the other side this player leaves on purpose. The peers told.
func _say_goodbye() -> Array[int]:
	var told: Array[int] = []
	if config.rejoin_wait <= 0.0 or _goodbye == null or not in_session() or last_end != End.LEFT \
			or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return told
	if role == Role.GUEST and _host_wire >= 2:
		_goodbye.goodbye.rpc_id(1)
		told.append(1)
	elif role == Role.HOST:
		for id: int in players:
			if id > 1 and int(_wires.get(id, 0)) >= 2:
				_goodbye.goodbye.rpc_id(id)
				told.append(id)
	return told


func _on_goodbye(sender: int) -> void:
	if config.rejoin_wait <= 0.0:
		return
	if role == Role.GUEST and sender == 1:
		_end_session.call_deferred(End.HOST_LEFT, config.text("host_ended"))
	elif role == Role.HOST and players.has(sender):
		_leavers[sender] = true
		_see_off.call_deferred(multiplayer.multiplayer_peer, sender)


## Host: `peer_id` said goodbye. Its connection is closed first: it may be
## standing still for that (see _drain_lingering) while the game here takes its
## time over peer_left.
func _see_off(peer: MultiplayerPeer, peer_id: int) -> void:
	if role != Role.HOST or multiplayer.multiplayer_peer != peer:
		return
	_cut(peer, peer_id, _handle_of(peer_id))
	if players.has(peer_id):
		_let_go(peer_id, true)
	_leavers.erase(peer_id)


## Keeps `peer`, which the session just let go of, serviced until each of those
## `told` goodbye has closed its side, or GOODBYE_MS. `others` on it, who got no
## goodbye, are closed at once, as is anybody who connects meanwhile.
func _linger(peer: MultiplayerPeer, hosted: bool, told: Array[int], others: Array[int]) -> void:
	var enet := peer as ENetMultiplayerPeer
	if enet != null:
		enet.refuse_new_connections = true
	var waiting := {}
	for id in told:
		waiting[id] = true
	peer.peer_disconnected.connect(func(id: int) -> void: waiting.erase(id))
	for id in others:
		if not waiting.has(id):
			peer.disconnect_peer(id)
	_lingering.append({"peer": peer, "until": Time.get_ticks_msec() + GOODBYE_MS, "hosted": hosted, "waiting": waiting})
	# Out on the wire now: the game may be quitting.
	peer.poll()


func _tick_lingering() -> void:
	var now := Time.get_ticks_msec()
	for one in _lingering.duplicate():
		if _linger_over(one) or now >= int(one["until"]):
			_let_linger_go(one)
			_lingering.erase(one)


## Services a lingering connection. Whether everybody told has closed it.
func _linger_over(one: Dictionary) -> bool:
	var peer: MultiplayerPeer = one["peer"]
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return true
	peer.poll()
	while peer.get_available_packet_count() > 0:
		# Said to a session that is over.
		peer.get_packet()
	return (one["waiting"] as Dictionary).is_empty() \
		or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED


## The lingering connections (with `hosted_only`, those of sessions this side
## hosted) can't stay: stands still until each is closed on the other side,
## GOODBYE_DRAIN_MS at most, and lets go of them.
func _drain_lingering(hosted_only: bool = false) -> void:
	var going := _lingering.filter(func(one: Dictionary) -> bool: return not hosted_only or bool(one["hosted"]))
	var until := Time.get_ticks_msec() + GOODBYE_DRAIN_MS
	var open := going.duplicate()
	while true:
		open = open.filter(func(one: Dictionary) -> bool: return not _linger_over(one))
		if open.is_empty() or Time.get_ticks_msec() >= until:
			break
		OS.delay_msec(1)
	for one: Dictionary in going:
		_let_linger_go(one)
		_lingering.erase(one)


## Closes a lingering connection. An ENet side that hasn't closed it yet isn't
## told: it may have the goodbye waiting unread (it is stalled), and ENet throws
## away what is unread when a disconnect arrives behind it.
func _let_linger_go(one: Dictionary) -> void:
	var enet := one["peer"] as ENetMultiplayerPeer
	if enet != null and enet.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		for link: ENetPacketPeer in enet.host.get_peers():
			if link.is_active():
				link.reset()
	(one["peer"] as MultiplayerPeer).close()


func _handle_of(peer_id: int) -> int:
	return int((_steam_links.get(peer_id, {}) as Dictionary).get("handle", 0))


## Host: closes `peer_id`'s connection for good, dead or not. Never inside the
## poll. ENet would keep a dead one's slot until it timed out: that one is
## closed without waiting for its answer, and polled out at once, or whatever the game
## sends everyone before the next poll would go to it too, an engine error each.
func _cut(peer: MultiplayerPeer, peer_id: int, handle: int) -> void:
	if not is_inside_tree() or multiplayer.multiplayer_peer != peer:
		return
	var sm := multiplayer as SceneMultiplayer
	if not multiplayer.get_peers().has(peer_id) and not sm.get_authenticating_peers().has(peer_id):
		return
	var enet := peer as ENetMultiplayerPeer
	if enet != null:
		var link := enet.get_peer(peer_id)
		if link != null and link.is_active():
			link.peer_disconnect_now()
			peer.poll()
		return
	peer.disconnect_peer(peer_id)
	if transport == Transport.STEAM and handle != 0:
		steam.close_connection(handle)


## Host: holds `peer_id`'s place, if the game wants it held and its key can
## tell them again.
func _hold_place(peer_id: int, info: Dictionary) -> bool:
	if config.rejoin_wait <= 0.0:
		return false
	var claimed := String(_claims.get(peer_id, ""))
	var steam_id := int(info.get("steam_id", 0))
	if steam_id <= 0 and (claimed.is_empty() or claimed.begins_with(WimiPlayerKeys.STEAM_PREFIX)):
		return false
	if place_keeper.is_valid() and not bool(place_keeper.call(peer_id, info)):
		return false
	_places[peer_id] = {"info": info, "claimed": claimed, "steam_id": steam_id, "by": 0,
		"until": Time.get_ticks_msec() + int(config.rejoin_wait * 1000.0)}
	return true


## Whether the one at the door is the player on record as `steam_id` (what
## Steam said) or, out of Steam, `claimed` (the key they sent).
func _same_player(peer_id: int, request: Dictionary, steam_id: int, claimed: String) -> bool:
	if transport == Transport.STEAM:
		return steam_id > 0 and steam.peer_steam_id(multiplayer.multiplayer_peer, peer_id) == steam_id
	var key := String(request["key"])
	return not key.is_empty() and key == claimed and not key.begins_with(WimiPlayerKeys.STEAM_PREFIX)


## Host: the connections of the same player as the one at the door, `peer_id`.
func _twins_of(peer_id: int, request: Dictionary) -> Array[int]:
	var twins: Array[int] = []
	for id: int in players.keys() + _admitted.keys():
		var info: Dictionary = players.get(id, _admitted.get(id, {}))
		if id != 1 and id != peer_id and not twins.has(id) \
				and _same_player(peer_id, request, int(info.get("steam_id", 0)), String(_claims.get(id, ""))):
			twins.append(id)
	return twins


## Host: which of the same player's connections somebody is still behind (id ->
## true), for config.rejoin_check: each is pinged, and has that long to be heard. One
## still on its way in counts as there: a dead one is out of the door in a moment.
func _ask_after(peer_id: int, request: Dictionary) -> Dictionary:
	var door := multiplayer.multiplayer_peer
	var alive := {}
	var asked := {}
	var ping_at := 0
	while role == Role.HOST and _still_at_door(door, peer_id):
		var now := Time.get_ticks_msec()
		var pending: Array[int] = []
		for id in _twins_of(peer_id, request):
			if alive.has(id):
				continue
			if not asked.has(id):
				asked[id] = now
			if not players.has(id) or int(_heard.get(id, -1)) >= int(asked[id]):
				alive[id] = true
			elif now - int(asked[id]) < int(config.rejoin_check * 1000.0):
				pending.append(id)
		if pending.is_empty():
			break
		if now >= ping_at:
			ping_at = now + BEAT_MS
			for id in pending:
				if int(_wires.get(id, 0)) >= 1:
					_ping_out[id] = now
					_wire.ping.rpc_id(id, now, int(_pings.get(id, -1)))
		await get_tree().process_frame
		if not is_inside_tree():
			break
	return alive


## Host: the place held for the joiner `peer_id`, by the id it had (0 for
## none), kept for it while it is at the door. A connection of the same player
## that is still there is dead, only not timed out yet: it is let go of first,
## unless it is in `alive` (see _ask_after).
func _take_place(peer_id: int, request: Dictionary, alive: Dictionary = {}) -> int:
	for id in _twins_of(peer_id, request):
		if alive.has(id):
			continue
		var info: Dictionary = players.get(id, _admitted.get(id, {}))
		print("[net] %s is back: the old connection (peer %d) is closed" % [info["name"], id])
		_cut.call_deferred(multiplayer.multiplayer_peer, id, _handle_of(id))
		_let_go(id, _leavers.has(id))
		_leavers.erase(id)
		# The key and the name are theirs again at once.
		keys.unregister(id)
	for id: int in _places:
		var place: Dictionary = _places[id]
		if not _same_player(peer_id, request, int(place["steam_id"]), String(place["claimed"])):
			continue
		var before := int(place["by"])
		if before != 0 and before != peer_id:
			_cut.call_deferred(multiplayer.multiplayer_peer, before, _handle_of(before))
		place["by"] = peer_id
		return id
	return 0


## Host: the one at the door for a held place didn't get in: it waits on.
func _free_place(peer_id: int) -> void:
	for id: int in _places:
		if int((_places[id] as Dictionary)["by"]) == peer_id:
			(_places[id] as Dictionary)["by"] = 0


## Host: `peer_id`, just connected, is in the place held for it. Whose it was
## (the id they had), 0 for a newcomer.
func _claim_place(peer_id: int) -> int:
	for id: int in _places:
		if int((_places[id] as Dictionary)["by"]) == peer_id:
			_places.erase(id)
			_returned[peer_id] = id
			return id
	return 0


func _end_place(peer_id: int, ran_out: bool) -> bool:
	if not _places.has(peer_id):
		return false
	var info := held_place(peer_id)
	_places.erase(peer_id)
	print("[net] %s's place is no longer held" % info.get("name", ""))
	_publish_lobby()
	place_ended.emit(peer_id, info, ran_out)
	return true


## A place whose time ran out with its player at the door waits for the door.
func _tick_places() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _places.keys():
		if not _places.has(id):
			continue
		var place: Dictionary = _places[id]
		if int(place["by"]) == 0 and now >= int(place["until"]):
			_end_place(id, true)


func _clear_places() -> void:
	_places.clear()
	_claims.clear()
	_returned.clear()
	_leavers.clear()
	_heard.clear()


# --- Public data and the ping ----------------------------------------------------
# Their messages travel through the session's child WimiWire (_wire), so the
# session node's own RPCs, and a game's on a script that extends it, are the
# set they were before 1.4: Godot numbers a node's RPCs in name order and
# checks the set ("rpc node checksum"), and builds on 1.3 and 1.4 still talk.

## The wire-1 messages, as a child node with RPCs of its own.
class WimiWire extends Node:
	var session: WimiNetSession = null

	## Host -> guest: a stamp to send back, and the guest's own last round trip.
	@rpc("authority", "call_remote", "unreliable")
	func ping(stamp: int, your_ms: int) -> void:
		session._on_ping(stamp, your_ms)

	## Guest -> host: the stamp back.
	@rpc("any_peer", "call_remote", "unreliable")
	func pong(stamp: Variant) -> void:
		session._on_pong(multiplayer.get_remote_sender_id(), stamp)

	## Guest -> host: its public data changed.
	@rpc("any_peer", "call_remote", "reliable")
	func info(data: Variant) -> void:
		session._on_info(multiplayer.get_remote_sender_id(), data)


## Host: `info` (cleaned) as the game keeps it for `peer_id`, or null when its
## info_validator turns it away.
func _checked_info(peer_id: int, info: Dictionary) -> Variant:
	if not info_validator.is_valid():
		return info
	var kept: Variant = info_validator.call(peer_id, info)
	if not kept is Dictionary:
		return null
	return WimiNetProtocol.clean_info(kept, config)


## Host: `peer_id`'s public data is now `info` (if the game agrees); everyone
## hears of a change.
func _keep_info(peer_id: int, info: Dictionary) -> void:
	if not players.has(peer_id):
		return
	var kept: Variant = _checked_info(peer_id, info)
	if not kept is Dictionary:
		return
	var entry: Dictionary = players[peer_id]
	if info_of(peer_id) == kept:
		return
	if (kept as Dictionary).is_empty():
		entry.erase("info")
	else:
		entry["info"] = kept
	_broadcast_roster()
	roster_changed.emit()


## Guest: my_info to the host, at most config.info_rate times a second (the
## latest goes once the time comes). A host from before wire 1 never hears it.
func _flush_info() -> void:
	if role != Role.GUEST or not in_session() or _wire == null:
		return
	if _host_wire < 1:
		_info_pending = false
		return
	var now := Time.get_ticks_msec()
	if now - _info_sent_at < int(1000.0 / maxf(config.info_rate, 0.01)):
		return
	_info_pending = false
	_info_sent_at = now
	_wire.info.rpc_id(1, my_info)


## Host: every config.ping_interval, a ping to each guest that reads one (and,
## with config.share_pings, the roster when a round trip changed).
func _tick_pings() -> void:
	if config.ping_interval <= 0.0 or not in_session() or _wire == null:
		return
	var now := Time.get_ticks_msec()
	if now < _ping_next_at:
		return
	_ping_next_at = now + int(config.ping_interval * 1000.0)
	if config.share_pings and _pings != _pings_shared:
		_broadcast_roster()
	for id: int in players:
		if id > 1 and int(_wires.get(id, 0)) >= 1:
			_ping_out[id] = now
			_wire.ping.rpc_id(id, now, int(_pings.get(id, -1)))


## Guest: the host's ping (see WimiWire.ping).
func _on_ping(stamp: int, your_ms: int) -> void:
	if role != Role.GUEST or _wire == null:
		return
	if your_ms >= 0:
		_my_ping = mini(your_ms, MAX_PING_MS)
	_wire.pong.rpc_id(1, stamp)


## Host: `sender`'s pong. Only the stamp of the ping it owes counts, but any says it
## is there (see _ask_after).
func _on_pong(sender: int, stamp: Variant) -> void:
	if role != Role.HOST:
		return
	if players.has(sender):
		_heard[sender] = Time.get_ticks_msec()
	if typeof(stamp) != TYPE_INT or not _ping_out.has(sender) or int(_ping_out[sender]) != int(stamp):
		return
	_ping_out.erase(sender)
	_pings[sender] = clampi(Time.get_ticks_msec() - int(stamp), 0, MAX_PING_MS)


## Host: `sender`'s public data changed.
func _on_info(sender: int, info: Variant) -> void:
	if role != Role.HOST:
		return
	if sender <= 1 or not players.has(sender) or not _info_limiter.allow(sender):
		return
	# Weighed before it is gone through (the door caps a join the same way): a
	# session sends far less, already cleaned (see set_my_info).
	if WimiNetProtocol.message_bytes(info) > maxi(config.max_auth_bytes, config.max_info_bytes):
		return
	var cleaned: Variant = WimiNetProtocol.clean_info(info, config)
	if cleaned is Dictionary:
		_keep_info(sender, cleaned)


static func _text_of(value: Variant) -> String:
	return value if value is String else ""


## Guest: a host's refusal (WimiNetProtocol.decode_reply) in this player's own
## words when they know its key (config.has_text: the game's texts, the
## module's, or a translation loaded here), else in the host's.
func _refusal_text(reply: Dictionary) -> String:
	var key := String(reply.get("key", ""))
	if config.has_text(key):
		var values: Variant = reply.get("values", [])
		return config.text(key, values if values is Array else [])
	return String(reply.get("reason", ""))
