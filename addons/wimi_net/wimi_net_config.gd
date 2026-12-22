class_name WimiNetConfig
extends Resource
## Everything game-specific about a WimiNetSession and its Steam service: the
## Steam AppID, the tag every lobby of this game carries, the protocol version,
## ports, player limits, timeouts and every user-facing string. Make one
## `.tres` per game (or set the fields in code) and hand it to the session.
##
##   var config := WimiNetConfig.new()
##   config.app_id = 480              # Spacewar until the game has its own
##   config.game_tag = "MyGame"
##   config.protocol_version = 3      # bump when an RPC or the handshake changes
##   config.texts["session_full"] = "The table is full."
##   session.config = config
##
## Texts: every string shown to a player is looked up by key in `texts`, then
## in DEFAULT_TEXTS (English), and passed through tr(); see text().

## Valve's shared test app (Spacewar) until the game has an AppID of its own.
## steamInitEx puts it in the process environment before Steam starts.
@export var app_id: int = 480
## The value of WimiSteamLobbies.KEY_GAME on every lobby of this game. Every
## Steamworks developer shares AppID 480, so lobbies are filtered on this.
@export var game_tag: String = "WimiGame"
## What this build speaks. Sent by every joiner and put on every Steam lobby, so
## builds that would desync turn each other away at the door.
@export var protocol_version: int = 1
@export var default_port: int = 8910
## Players in one session, the host included (a dedicated server does not
## count itself).
@export_range(1, 250) var max_players: int = 8
## Whether the name a player typed (WimiNetSession.fallback_name) is the one
## shown, over Steam too: their Steam name is used only when they typed none.
## Off (the default), a Steam player is always shown by their Steam name.
@export var prefer_typed_name: bool = false

@export_group("Steam")
## Steam may start at all in this game. It never starts headless, in a
## --script run, or with one of `opt_out_args`, whatever this says.
@export var steam_enabled: bool = true
## User args (after `--`) that keep Steam off in this process.
@export var opt_out_args: PackedStringArray = PackedStringArray(["--no-steam"])
## User args that make this process a dedicated server (Steam stays off).
@export var dedicated_args: PackedStringArray = PackedStringArray(["--server"])
## Where GodotSteam's extension file is when installed (only for diagnostics).
@export var plugin_path: String = "res://addons/godotsteam/godotsteam.gdextension"
## Steam's per-connection send ceiling, bytes/s (Steam's default is 256 KB/s).
@export var steam_send_rate: int = 1024 * 1024
## The most public lobbies one search asks Steam for.
@export var lobby_search_limit: int = 50
## How long a lobby search may take Steam, ms, before it counts as empty.
@export var lobby_search_wait_ms: int = 10000
## How long the list waits for friends' lobby data after the search, ms.
@export var friend_data_wait_ms: int = 1500
## Rich presence "status" while hosting / while in someone's session ("" sets
## none).
@export var presence_hosting: String = "Hosting a session"
@export var presence_joined: String = "In a session"

@export_group("Lobby list")
## The most sessions a list shows.
@export var max_listed: int = 50
@export var max_name_length: int = 24
@export var max_world_length: int = 40
## Lobby data keys beyond WimiSteamLobbies.KEYS that a list reads and cleans
## (returned in each entry's "extra").
@export var extra_lobby_keys: PackedStringArray = PackedStringArray()

@export_group("Between guests")
## Whether guests hear of each other from the host as they connect and drop, and may send to each other through it
## (SceneMultiplayer.server_relay, on by default). Off, a guest's only peer is the host and nobody but the host can
## send it anything; it still knows who is in from the roster. For a game whose guests only ever talk to the host. The
## same on every build.
@export var relay_guests: bool = true

@export_group("ENet")
## Whether every unreliable message is sent, over ENet, whatever the line does.
## Off (the default), ENet drops a share of them on purpose once the round trip
## gets longer than it was, and after one hiccup may go on doing so for a whole
## match (the README has more). Turn it on for a game whose unreliable messages
## are few and small; one that floods a thin link needs the throttle. Steam and
## other peers are not touched.
@export var enet_keep_unreliable: bool = false

## How long ENet waits for a connection that answers nothing before dropping it,
## seconds; 0 (the default) leaves ENet's own 5 to 30, which on a fast line is 5.
## A single frame that takes longer drops the player it happens to, so it should be
## past the longest a slow PC may stand still. One really gone is noticed after
## this to twice this. Each side's is for its own wait: set it on every build.
@export var enet_silence_limit: float = 0.0

@export_group("Timeouts (seconds)")
@export var enet_connect_timeout: float = 8.0
@export var enet_auth_timeout: float = 3.0
## How long Steam has to make a lobby or let this player into one.
@export var steam_answer_timeout: float = 10.0
## How long a Steam connection has to come up (GodotSteam never fails one).
@export var steam_connect_timeout: float = 20.0
## How long a joiner may stand at a Steam host's door.
@export var steam_auth_timeout: float = 10.0
## How long the host keeps looking for a joiner in its Steam lobby (Steam may
## tell the host of a new member after their connection is up).
@export var steam_member_wait: float = 6.0
## How long a turned-away joiner stays connected so the reason reaches them.
@export var refusal_linger: float = 1.0

@export_group("Messages")
## Handshake messages larger than this are refused unread.
@export var max_auth_bytes: int = 4096
## Requests a guest may make per second, and in one burst (token bucket).
@export var request_rate: float = 20.0
@export var request_burst: float = 40.0
## A snapshot is sent in parts of this size. Steam carries messages up to
## WimiSteamService.MAX_MESSAGE_BYTES (512 KB).
@export var snapshot_part_bytes: int = 192 * 1024
@export var max_snapshot_parts: int = 400
## The most a snapshot may unpack to (decompression-bomb guard).
@export var max_snapshot_bytes: int = 64 * 1024 * 1024
## A player's public data on the roster (WimiNetSession.set_my_info): the most
## it may weigh encoded, and the longest text value in it.
@export var max_info_bytes: int = 512
@export var max_info_text: int = 64
## Changes to it a guest may send per second, and in one burst (the host's
## token bucket; a guest paces itself to info_rate, sending its latest).
@export var info_rate: float = 4.0
@export var info_burst: float = 8.0

@export_group("Coming back after a drop (seconds)")
## How long the host holds the place of a player whose connection dropped
## without a goodbye, for the same player (WimiNetSession.player_key, or their
## Steam account) to come back to; 0 (the default) holds none and works as
## before wimi_net 1.9. The same on every build of the game.
@export var rejoin_wait: float = 0.0
## How long the host waits, when somebody at the door has the key (over Steam, the
## account) of a player it still has, to hear from that player's connection. Heard,
## they are two copies of the game sharing a profile, and the newcomer gets a key of
## its own ("key#2"). Silent, it crashed and the host hadn't noticed: it is let go
## of, and they come in as themselves. 0 (the default) asks nobody: with rejoin_wait
## the newcomer always replaces the other, without it they are always two. Works with
## rejoin_wait or alone. Longer than a slow PC stands still, and well inside
## enet_auth_timeout. The same on every build of the game.
@export var rejoin_check: float = 0.0

@export_group("Ping")
## How often the host measures each guest's round trip, seconds (one small
## unreliable message each way per guest); 0 turns it off.
@export var ping_interval: float = 2.0
## Whether every guest also hears everyone's round trip (in the roster, at
## most once per ping_interval and only when one changed). Off: a guest knows
## only its own.
@export var share_pings: bool = false

@export_group("Texts")
## Overrides for DEFAULT_TEXTS, by key.
@export var texts: Dictionary = {}

## Every user-facing string, in English. Placeholders are filled by text().
const DEFAULT_TEXTS := {
	# Steam service.
	"steam_not_started": "Steam isn't started.",
	"steam_plugin_missing": "The Steam plugin isn't installed.",
	"steam_plugin_failed": "The Steam plugin didn't load.",
	"steam_old_editor_dll": "The plugin didn't load: this Godot's own steam_api64.dll (beside the editor, %s) is probably older than the plugin's. Copy addons/godotsteam/win64/steam_api64.dll over it, or use Godot from godotengine.org.",
	"steam_not_running": "Steam isn't running.",
	"steam_needs_update": "Steam needs updating.",
	"steam_wont_start": "Steam would not start.",
	"steam_not_logged_in": "Not logged in to Steam.",
	"steam_off_disabled": "Steam is turned off in this game.",
	"steam_off_opted_out": "Steam is off in this run.",
	"steam_off_server": "Steam is off on a dedicated server.",
	"steam_off_tests": "Steam is off in test runs.",
	"steam_off_headless": "Steam is off without a window.",
	"steam_lobby_failed": "Steam would not make a lobby (error %d).",
	"steam_enter_failed": "Steam would not let you in (%d).",
	"enter_gone": "That session is gone.",
	"enter_not_allowed": "That session isn't open to you.",
	"enter_full": "That session is full.",
	"enter_banned": "You're banned from that session.",
	"enter_limited": "Your Steam account can't join sessions yet.",
	"enter_blocked_you": "Someone in that session has blocked you.",
	"enter_you_blocked": "You've blocked someone in that session.",
	"enter_rate_limited": "Steam says to wait a moment, then try again.",
	# Lobbies.
	"lobby_wrong_game": "That isn't a session of this game.",
	"lobby_wrong_version": "That session is another version of this game.",
	# The door's refusal of another protocol; its values are the host's
	# protocol, then the joiner's. A game that only words lobby_wrong_version
	# gets that here too (TEXT_FALLBACKS).
	"wrong_protocol": "That session is another version of this game.",
	"lobby_closed": "That session has ended.",
	"lobby_someone": "Someone",
	"lobby_friend": "friend",
	# Session.
	"default_player_name": "Player %d",
	"leave_first": "Leave the current session first.",
	"cant_host_port": "Could not host on port %d (%s).",
	"cant_reach": "Could not reach %s (%s).",
	"enter_address": "Type the host's address.",
	"status_opening_lobby": "Opening a Steam lobby...",
	"status_joining_lobby": "Joining the Steam lobby...",
	"status_connecting_to": "Connecting to %s...",
	"status_the_host": "the host",
	"status_hosting_lan": "Others join at your IP address, port %d (open it in your firewall if needed).",
	"status_hosting_steam": "Invite friends with the invite button or from Steam's friends list.",
	"status_connected": "Connected to %s.",
	"status_invite_while_hosting": "Invite received, but you are hosting: leave your session to join another.",
	"steam_no_lobby_answer": "Steam didn't answer: no lobby was made. Try again.",
	"steam_no_join_answer": "Steam didn't answer. Try again.",
	"host_no_answer": "The host didn't answer.",
	"steam_host_no_answer": "The host didn't answer.",
	"steam_no_host_peer": "Steam would not open a connection for the session.",
	"steam_no_client_peer": "Steam would not connect to that session.",
	"steam_host_missing": "That session's host isn't there.",
	"you_left": "You left the session.",
	"left_for_other": "You left to join another session.",
	"host_ended": "The host ended the session.",
	"connection_lost": "The connection to the host was lost.",
	"host_closed_connection": "The host closed the connection.",
	"connection_failed": "Connection failed.",
	"cant_connect": "Could not connect.",
	"unreadable_reply": "The host sent something unreadable.",
	"host_refused": "The host turned you away.",
	"request_unreadable": "The join request was unreadable.",
	"session_full": "The session is full.",
	"steam_no_identity": "Steam couldn't say who you are.",
	"not_in_lobby": "You're not in this session's Steam lobby.",
	"banned": "You're banned from this host's sessions.",
	"snapshot_corrupt": "The host's state arrived corrupted.",
	"describe_connecting": "Connecting...",
	"describe_offline": "Not in a session",
	"describe_hosting": "Hosting · %s · %d/%d players",
	"describe_guest": "In %s's session · %s · %d players",
	"describe_lan": "LAN (port %d)",
	"describe_steam_public": "Steam, public",
	"describe_steam_friends": "Steam, friends only",
	"describe_steam": "Steam",
	"describe_custom": "Custom",
	"describe_lan_guest": "LAN",
}

## Keys a game's `texts` may word under an older key instead: text(key) reads
## the game's entry for the older one when it has none for the key itself.
const TEXT_FALLBACKS := {"wrong_protocol": "lobby_wrong_version"}

static var _default: WimiNetConfig = null


## `config`, or a shared default one when it is null.
static func or_default(config: WimiNetConfig) -> WimiNetConfig:
	if config != null:
		return config
	if _default == null:
		_default = WimiNetConfig.new()
	return _default


## The text for `key` (from `texts`, else DEFAULT_TEXTS, else the key itself),
## translated, with `args` put in when given (see fill).
func text(key: String, args: Array = []) -> String:
	var source := key
	if not texts.has(key) and TEXT_FALLBACKS.has(key) and texts.has(TEXT_FALLBACKS[key]):
		source = String(TEXT_FALLBACKS[key])
	var raw: String = String(texts.get(source, DEFAULT_TEXTS.get(source, source)))
	return fill(tr(raw), args)


## Like `text(key)`, but when the game's own `texts` has no `key`, its `texts`
## entry for `fallback_key` is used before the module's default for `key`. A key
## added to the module later then reads in the game's words without the game
## listing it.
func text_or(key: String, fallback_key: String, args: Array = []) -> String:
	if not texts.has(key) and texts.has(fallback_key):
		return text(fallback_key, args)
	return text(key, args)


## Whether this player has words of their own for `key`: in `texts`, in
## DEFAULT_TEXTS, or as a key of a translation loaded here (tr() knows it). A
## guest reads a host's refusal through text() only for a key it knows.
func has_text(key: String) -> bool:
	if key.is_empty():
		return false
	return texts.has(key) or DEFAULT_TEXTS.has(key) or tr(key) != key


## `template` with `args` put in, never an error whatever they are (a refusal's
## values come from another machine): printf style (%s, %d, %.1f...) when it
## has exactly one placeholder for each argument and each fits its kind; else
## {0}, {1}... (String.format), the style a game's own translation table may
## use; else the template as it is.
static func fill(template: String, args: Array) -> String:
	if args.is_empty():
		return template
	var kinds := _percent_kinds(template)
	if kinds.size() == args.size() and _fits(kinds, args):
		return template % args
	if template.contains("{"):
		return template.format(args)
	return template


## The conversion of each printf placeholder in `template` ("s", "d"...), in
## order; "?" for one fill() won't format (a `*` width, an unknown kind).
static func _percent_kinds(template: String) -> PackedStringArray:
	var kinds := PackedStringArray()
	var i := 0
	var n := template.length()
	while i < n:
		if template[i] != "%":
			i += 1
			continue
		i += 1
		if i < n and template[i] == "%":
			i += 1
			continue
		while i < n and "-+ 0#.0123456789*".contains(template[i]):
			if template[i] == "*":
				kinds.append("?")
			i += 1
		kinds.append(template[i] if i < n and "scdoxXfv".contains(template[i]) else "?")
		i += 1
	return kinds


static func _fits(kinds: PackedStringArray, args: Array) -> bool:
	for i in kinds.size():
		var t := typeof(args[i])
		match kinds[i]:
			"s":
				pass
			"d", "o", "x", "X", "f":
				if t != TYPE_INT and t != TYPE_FLOAT:
					return false
			"c":
				if t != TYPE_INT and not (t == TYPE_STRING and String(args[i]).length() == 1):
					return false
			"v":
				if not t in [TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_VECTOR3, TYPE_VECTOR3I, TYPE_VECTOR4, TYPE_VECTOR4I]:
					return false
			_:
				return false
	return true
