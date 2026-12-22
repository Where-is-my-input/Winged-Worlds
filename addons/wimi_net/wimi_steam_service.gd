class_name WimiSteamService
extends Node
## Steam as a game session uses it: GodotSteam's singleton started under
## config.app_id, its callbacks run each frame, and the little a session asks
## of it - lobbies and their data, the list of them, rich presence, the invite
## overlay, `+connect_lobby` launches, and the SteamMultiplayerPeer a session
## runs over - behind the methods and signals below.
##
## Nothing here names a GodotSteam class. The singleton is looked up
## (Engine.get_singleton("Steam")), the peer made by its class's name
## (ClassDB.instantiate("SteamMultiplayerPeer")) and constants read from
## ClassDB, so a game compiles and runs without the plugin, or with a plugin
## that failed to load. Steam never starts headless, in a --script run (every
## test and tool), on a dedicated server or with --no-steam, whatever the
## caller asks (see refusal_here).
##
## WimiNetSession owns one (session.steam). A test hands the session a
## WimiFakeSteam instead (session.use_steam_service).
##
## Setup: install GodotSteam (the GDExtension) from its official source into
## res://addons/godotsteam/. With the Steam build of the Godot editor, copy the
## plugin's win64/steam_api64.dll over the editor's own if the plugin fails to
## load ("Error 127"). AppID 480 (Spacewar) works for testing with any Steam
## account.

## Steam made the lobby create_lobby asked for under `tag`: this player owns
## it and is in it.
signal lobby_created(lobby_id: int, tag: int)
## ...or would not, and why.
signal lobby_create_failed(reason: String, tag: int)
## This player is in the lobby join_lobby asked for.
signal lobby_entered(lobby_id: int)
## ...or is not, and why.
signal lobby_enter_failed(lobby_id: int, reason: String)
## What request_lobbies found: [{id, friend, friend_name, data}], `data` each of
## WimiSteamLobbies.KEYS (and config.extra_lobby_keys) as the owner set it.
## Nothing is filtered or cleaned here beyond what Steam did (see
## WimiSteamLobbies.listable).
signal lobbies_listed(lobbies: Array)
## The player asked Steam to take them to a lobby: the overlay's or the friends
## list's "Join game", or an invite accepted.
signal join_requested(lobby_id: int)
## This player's connection was closed by a host that refuses their account
## (see refuse_accounts).
signal host_refused
## Steam's text filter's dictionaries changed (see filter_text).
signal text_filter_changed
## The game is quitting and Steam is about to be shut (see _exit_tree): whatever
## runs over it is let go of now, while Steam can still be asked.
signal shutting_down

## The largest message Steam networking sends
## (k_cbMaxSteamNetworkingSocketsMessageSizeSend). ENet fragments anything; over
## Steam every RPC and spawn packet must fit in this.
const MAX_MESSAGE_BYTES := 512 * 1024
## steamInitEx's answers (STEAM_API_INIT_RESULT_*).
const INIT_OK := 0
const INIT_NO_CLIENT := 2
const INIT_VERSION_MISMATCH := 3
## Steam's EResult for "OK", and its "you are in" to a lobby.
const RESULT_OK := 1
const ENTER_SUCCESS := 1
## EFriendRelationship's "friend".
const FRIEND_RELATION_FRIEND := 3
## The end reason a host closes a refused account's connection with (in the
## app-defined range k_ESteamNetConnectionEnd_App_Min..).
const REFUSED_END_REASON := 1117
## EGamepadTextInputMode's plain text and EGamepadTextInputLineMode's one line,
## and how much ask_text takes when it isn't told.
const TEXT_INPUT_NORMAL := 0
const TEXT_LINE_SINGLE := 0
const DEFAULT_TEXT_LENGTH := 256
## What the other answers to a lobby join mean (CHAT_ROOM_ENTER_RESPONSE_*):
## config text keys.
const ENTER_REASONS := {
	2: "enter_gone",
	3: "enter_not_allowed",
	4: "enter_full",
	6: "enter_banned",
	7: "enter_limited",
	10: "enter_blocked_you",
	11: "enter_you_blocked",
	15: "enter_rate_limited",
}

## steamInitEx's answer in this process once init_steam has asked: -1 until
## then. Asked once a process.
static var _init_status: int = -1
static var _init_answer: String = ""

## The game's settings (AppID, tag, texts...). Set before start(); null uses the
## defaults.
var config: WimiNetConfig = null
## Connections refused by refuse_accounts, for stats.
var refused_connections: int = 0

## The singleton, once started; null until then, or for good when it won't.
var _steam: Object = null
## Why Steam is off, "" while it is on ("" also before start: see reason()).
var _reason: String = ""
## The lobby this player is in, 0 for none.
var _lobby: int = 0
## Asked for and not answered yet: the tag of the lobby being made (0 for
## none) and a lobby being joined (0 for none). And the last tag handed out.
var _creating: int = 0
var _joining: int = 0
var _create_tag: int = 0
## Lobbies Steam put this player in as their maker before the answer saying
## whose they are came (see _on_lobby_joined): left once it comes for another.
var _made_unclaimed: Dictionary = {}
## Lobbies joined and let go of before Steam answered, to be left as it does.
var _abandoned: Dictionary = {}
## A search under way (see request_lobbies): the public lobbies Steam found
## (null until it answers), friends' lobbies -> the friend's name, those whose
## data has come, and when the answer came, ms.
var _listing: bool = false
var _list_public: Variant = null
var _list_friends: Dictionary = {}
var _list_arrived: Dictionary = {}
var _list_answered_at: int = 0
var _searching_since: int = 0
## Whether the command line's lobby has been read (see launch_lobby).
var _launch_read: bool = false
## Who waits for the on-screen keyboard's text (see ask_text), and its longest.
var _text_done: Callable = Callable()
var _text_max: int = 0
## A Steam ID -> bool check for connections to refuse (see refuse_accounts).
var _refusing: Callable = Callable()


func _ready() -> void:
	# A lobby made or an invite accepted with the game paused is still heard.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(_steam != null)


## Starts Steam, unless this process is one it never starts in (see
## refusal_here), the config turns it off, or the plugin isn't there. Once a
## process: Steam can't be started again after it said no.
func start() -> void:
	if _steam != null:
		return
	var c := _config()
	if not c.steam_enabled:
		_reason = c.text("steam_off_disabled")
		return
	if not plugin_loaded():
		var installed := FileAccess.file_exists(c.plugin_path)
		_reason = c.text("steam_plugin_failed") if installed else c.text("steam_plugin_missing")
		if installed and old_editor_api():
			push_warning(plugin_diagnosis())
		return
	var refused := refusal_here(c)
	if not refused.is_empty():
		_reason = refused
		print("[steam] the plugin is loaded; Steam stays off: %s" % refused)
		return
	var status := init_steam(c.app_id, c)
	if status != INIT_OK:
		match status:
			INIT_NO_CLIENT:
				_reason = c.text("steam_not_running")
			INIT_VERSION_MISMATCH:
				_reason = c.text("steam_needs_update")
			_:
				_reason = c.text("steam_wont_start")
		print("[steam] not started: %s (%s)" % [_reason, _init_answer])
		return
	_steam = Engine.get_singleton("Steam")
	_reason = ""
	print("[steam] started as AppID %d, %s" % [c.app_id, "logged in" if logged_on() else "not logged in"])
	for wire: Array in [["lobby_created", _on_lobby_created], ["lobby_joined", _on_lobby_joined],
			["lobby_match_list", _on_lobby_match_list], ["lobby_data_update", _on_lobby_data_update],
			["join_requested", _on_join_requested], ["join_game_requested", _on_join_game_requested],
			["network_connection_status_changed", _on_connection_status_changed],
			["filter_text_dictionary_changed", _on_filter_text_dictionary_changed]]:
		# A GodotSteam build without one of these is done without.
		if _steam.has_signal(String(wire[0])):
			_steam.connect(String(wire[0]), wire[1])
	# The relay network is asked for now, so the first session doesn't wait on
	# it; and the send ceiling, before any connection takes the default.
	_steam.call("initRelayNetworkAccess")
	_steam.call("setGlobalConfigValueInt32", _const("NETWORKING_CONFIG_SEND_RATE_MAX"), c.steam_send_rate)
	set_process(true)


## Starts Steam's API in this process, once (asked again, it answers as it
## did), and says how: steamInitEx's status, INIT_OK when Steam is up; -1 when
## the plugin is missing or this is a process Steam never starts in.
static func init_steam(app_id: int = 480, config: WimiNetConfig = null) -> int:
	if _init_status >= 0:
		return _init_status
	if not plugin_loaded() or not refusal_here(config).is_empty():
		return -1
	var steam: Object = Engine.get_singleton("Steam")
	var result: Variant = steam.call("steamInitEx", app_id, false)
	_init_status = int((result as Dictionary).get("status", -1)) if result is Dictionary else -1
	if _init_status < 0:
		_init_status = 99
	_init_answer = str(result)
	return _init_status


## Why Steam must not start in a process like this, "" where it may: never
## when asked not to (an opt-out argument), never on a dedicated server (it has
## no player to be on Steam), never in a test or tool's run, never without a
## window.
static func blocked_reason(opted_out: bool, dedicated: bool, headless: bool, script_run: bool,
		config: WimiNetConfig = null) -> String:
	var c := WimiNetConfig.or_default(config)
	if opted_out:
		return c.text("steam_off_opted_out")
	if dedicated:
		return c.text("steam_off_server")
	if script_run:
		return c.text("steam_off_tests")
	if headless:
		return c.text("steam_off_headless")
	return ""


## Why Steam must not start in this very process, "" in a player's game. Asked
## of the process itself, not of whoever calls start(): an opt-out or
## dedicated-server user argument (config.opt_out_args, config.dedicated_args),
## a headless run, or any -s/--script run (tests and tools).
static func refusal_here(config: WimiNetConfig = null) -> String:
	var c := WimiNetConfig.or_default(config)
	var main_loop := Engine.get_main_loop()
	var args := OS.get_cmdline_args()
	var user := OS.get_cmdline_user_args()
	var script_run := args.has("--script") or args.has("-s") \
		or (main_loop != null and main_loop.get_script() != null)
	return blocked_reason(_has_any(user, c.opt_out_args), _has_any(user, c.dedicated_args),
		DisplayServer.get_name() == "headless", script_run, c)


## Whether GodotSteam is loaded: its singleton, and its peer.
static func plugin_loaded() -> bool:
	return Engine.has_singleton("Steam") and ClassDB.class_exists("SteamMultiplayerPeer")


## Whether this is the Steam build of the Godot editor, whose own older
## steam_api64.dll beside it is what Windows loads for the plugin, which then
## can't find the functions it needs ("Error 127").
static func old_editor_api() -> bool:
	return OS.has_feature("editor") and FileAccess.file_exists(
		OS.get_executable_path().get_base_dir().path_join("steam_api64.dll"))


## What to do when the plugin is installed but didn't load in the Steam build
## of the editor (see old_editor_api). For the developer, not the player.
static func plugin_diagnosis() -> String:
	return ("[steam] the plugin didn't load: this Godot's own steam_api64.dll (beside the editor, %s) is "
		+ "probably older than the plugin's. Copy addons/godotsteam/win64/steam_api64.dll over it, or use "
		+ "Godot from godotengine.org.") % OS.get_executable_path().get_base_dir()


## Whether Steam is started and its player logged in: sessions can be hosted
## and joined.
func available() -> bool:
	return _steam != null and logged_on()


## Why Steam can't be used now (see available), "" when it can.
func reason() -> String:
	if _steam == null:
		return _reason if not _reason.is_empty() else _config().text("steam_not_started")
	return "" if logged_on() else _config().text("steam_not_logged_in")


## Asked afresh each time, so logging in while the game runs is seen.
func logged_on() -> bool:
	return _steam != null and bool(_steam.call("loggedOn"))


## The player's Steam name, "" without Steam.
func persona_name() -> String:
	return String(_steam.call("getPersonaName")) if _steam != null else ""


## The player's Steam ID, 0 without Steam.
func local_id() -> int:
	return int(_steam.call("getSteamID")) if _steam != null else 0


## The Steam name of `steam_id` as this player's Steam knows it, "" without
## (Steam may not know a stranger's yet; it learns it once they share a lobby).
## Someone else's words: clean them where they are shown.
func persona_of(steam_id: int) -> String:
	if _steam == null or steam_id <= 0:
		return ""
	if steam_id == local_id():
		return persona_name()
	var found := String(_steam.call("getFriendPersonaName", steam_id))
	return "" if found == "[unknown]" else found


## Whether `steam_id` is one of this player's Steam friends.
func is_friend(steam_id: int) -> bool:
	if _steam == null or steam_id <= 0:
		return false
	return int(_steam.call("getFriendRelationship", steam_id)) == FRIEND_RELATION_FRIEND


## The language Steam runs the game in ("english", "brazilian"...), "" without.
func game_language() -> String:
	return String(_steam.call("getCurrentGameLanguage")) if _steam != null else ""


## Asks Steam for a lobby of up to `max_members`, friends only or `public`.
## Answered by lobby_created or lobby_create_failed, with the tag this returns.
## GodotSteam waits on one such request at a time: asking again drops the
## answer to the one before, though Steam may still make that lobby and put
## this player in it, which is then left (see _on_lobby_joined).
func create_lobby(public: bool, max_members: int) -> int:
	_create_tag += 1
	var tag := _create_tag
	if not available():
		lobby_create_failed.emit.call_deferred(reason(), tag)
		return tag
	_creating = tag
	_steam.call("createLobby", _const("LOBBY_TYPE_PUBLIC" if public else "LOBBY_TYPE_FRIENDS_ONLY"), max_members)
	return tag


## Asks Steam to put this player in `lobby_id`. Answered by lobby_entered or
## lobby_enter_failed.
func join_lobby(lobby_id: int) -> void:
	if not available():
		lobby_enter_failed.emit.call_deferred(lobby_id, reason())
		return
	_joining = lobby_id
	_steam.call("joinLobby", lobby_id)


## Leaves `lobby_id`, and lets go of anything asked for and not answered: a
## lobby still being made, or joined, is left as soon as Steam says this player
## is in it.
func leave_lobby(lobby_id: int) -> void:
	_creating = 0
	_leave_unclaimed()
	if _joining != 0:
		_abandoned[_joining] = true
		_joining = 0
	drop_lobby(lobby_id)


## Leaves `lobby_id` alone, whatever else is asked for.
func drop_lobby(lobby_id: int) -> void:
	if _steam != null and lobby_id > 0:
		_steam.call("leaveLobby", lobby_id)
	if lobby_id == _lobby:
		_lobby = 0


func set_lobby_data(lobby_id: int, key: String, value: String) -> void:
	if _steam != null:
		_steam.call("setLobbyData", lobby_id, key, value)


func lobby_data(lobby_id: int, key: String) -> String:
	return String(_steam.call("getLobbyData", lobby_id, key)) if _steam != null else ""


## Whether Steam lets anyone else into `lobby_id`; an unjoinable lobby is never
## listed.
func set_lobby_joinable(lobby_id: int, joinable: bool) -> void:
	if _steam != null:
		_steam.call("setLobbyJoinable", lobby_id, joinable)


## The Steam ID of the player who owns `lobby_id`, known only once in it.
func lobby_owner(lobby_id: int) -> int:
	return int(_steam.call("getLobbyOwner", lobby_id)) if _steam != null else 0


## Whether `steam_id` is in `lobby_id` right now, as far as this player's Steam
## knows. A new member can reach the host's Steam a moment after their
## connection does, so a host asks more than once (see WimiNetSession).
func is_lobby_member(lobby_id: int, steam_id: int) -> bool:
	if _steam == null or lobby_id <= 0 or steam_id <= 0:
		return false
	for i in int(_steam.call("getNumLobbyMembers", lobby_id)):
		if int(_steam.call("getLobbyMemberByIndex", lobby_id, i)) == steam_id:
			return true
	return false


## How many are in `lobby_id` right now, as far as this player's Steam knows
## (this player included); 0 outside it.
func lobby_member_count(lobby_id: int) -> int:
	if _steam == null or lobby_id <= 0:
		return 0
	return int(_steam.call("getNumLobbyMembers", lobby_id))


## Looks for sessions, answered by lobbies_listed: every lobby a friend is in
## under this AppID (friends-only lobbies are never in a search), then, with
## `public`, a worldwide search for public lobbies tagged config.game_tag on
## config.protocol_version, and `string_filters` (lobby key -> value, e.g.
## {WimiSteamLobbies.KEY_CODE: code}; with any, friends' lobbies are left out),
## and `open_slots` > 0 keeps only lobbies with at least that many places free
## (a full one is no use to a joiner). A search asked for while one is under
## way starts over.
func request_lobbies(public: bool = true, string_filters: Dictionary = {}, open_slots: int = 0) -> void:
	if not available():
		lobbies_listed.emit.call_deferred([])
		return
	var c := _config()
	_listing = true
	_list_public = null
	_list_friends = {}
	_list_arrived = {}
	if string_filters.is_empty():
		var flag := _const("FRIEND_FLAG_IMMEDIATE")
		for i in int(_steam.call("getFriendCount", flag)):
			var friend_id := int(_steam.call("getFriendByIndex", i, flag))
			var game: Variant = _steam.call("getFriendGamePlayed", friend_id)
			if not game is Dictionary or int((game as Dictionary).get("id", 0)) != c.app_id:
				continue
			var lobby := int((game as Dictionary).get("lobby", 0))
			if lobby > 0 and not _list_friends.has(lobby):
				_list_friends[lobby] = String(_steam.call("getFriendPersonaName", friend_id))
				_steam.call("requestLobbyData", lobby)
	if not public:
		_list_public = []
		_list_answered_at = Time.get_ticks_msec()
		return
	var equal := _const("LOBBY_COMPARISON_EQUAL")
	_steam.call("addRequestLobbyListStringFilter", WimiSteamLobbies.KEY_GAME, c.game_tag, equal)
	_steam.call("addRequestLobbyListNumericalFilter", WimiSteamLobbies.KEY_PROTOCOL, c.protocol_version, equal)
	for key: Variant in string_filters:
		_steam.call("addRequestLobbyListStringFilter", String(key), String(string_filters[key]), equal)
	if open_slots > 0:
		_steam.call("addRequestLobbyListFilterSlotsAvailable", open_slots)
	_steam.call("addRequestLobbyListDistanceFilter", _const("LOBBY_DISTANCE_FILTER_WORLDWIDE"))
	_steam.call("addRequestLobbyListResultCountFilter", c.lobby_search_limit)
	_steam.call("requestLobbyList")
	_searching_since = Time.get_ticks_msec()


## Sets this player's rich presence: each of `values`' keys to its value, ""
## taking the key away. `connect` is what a friend's "Join game" hands Steam.
func set_presence(values: Dictionary) -> void:
	if _steam == null:
		return
	for key: Variant in values:
		_steam.call("setRichPresence", String(key), String(values[key]))


func clear_presence() -> void:
	if _steam != null:
		_steam.call("clearRichPresence")


## Opens the overlay's invite dialog for `lobby_id`. False when the overlay
## isn't there to open (a game Steam didn't start may have none): the friends
## list's own "Invite" is the way then.
func open_invite_dialog(lobby_id: int) -> bool:
	if _steam == null or lobby_id <= 0 or not bool(_steam.call("isOverlayEnabled")):
		return false
	_steam.call("activateGameOverlayInviteDialog", lobby_id)
	return true


## Whether the player is in Steam's Big Picture (a Steam Deck's Gaming Mode is).
## Asked afresh each time: it can be entered and left while the game runs.
func in_big_picture() -> bool:
	return _steam != null and _steam.has_method("isSteamInBigPictureMode") and bool(_steam.call("isSteamInBigPictureMode"))


## Whether this is a Steam Deck: from GodotSteam where it says so, else from the
## environment Steam starts a game in there (SteamDeck=1).
func on_steam_deck() -> bool:
	if _steam != null and _steam.has_method("isSteamRunningOnSteamDeck"):
		return bool(_steam.call("isSteamRunningOnSteamDeck"))
	return OS.get_environment("SteamDeck") == "1"


## Whether ask_text has a keyboard to show: Steam draws its own over a game only
## in Big Picture and on a Steam Deck.
func has_gamepad_keyboard() -> bool:
	return _steam != null and _steam.has_method("showGamepadTextInput") and (in_big_picture() or on_steam_deck())


## Shows Steam's on-screen keyboard to type one line with a pad: starting from
## `text`, under `title`, up to `max_length` characters (0: 256). Whether it is
## up; then `done`, a func(accepted: bool, text: String), is called once, when
## the player is through with it: with what was typed, or with false and "" for
## one put away. False (and `done` never called) without such a keyboard, or
## with one up already. It is a WimiKeypadDialog's external_entry as it stands.
func ask_text(text: String, title: String, max_length: int, done: Callable) -> bool:
	if _text_done.is_valid() or not has_gamepad_keyboard():
		return false
	if _steam.has_signal("gamepad_text_input_dismissed") \
			and not _steam.is_connected("gamepad_text_input_dismissed", _on_gamepad_text_input_dismissed):
		_steam.connect("gamepad_text_input_dismissed", _on_gamepad_text_input_dismissed)
	_text_max = max_length if max_length > 0 else DEFAULT_TEXT_LENGTH
	_text_done = done
	if bool(_steam.call("showGamepadTextInput", TEXT_INPUT_NORMAL, TEXT_LINE_SINGLE, title, _text_max, text)):
		return true
	_text_done = Callable()
	return false


## A session's host end over Steam: a SteamMultiplayerPeer listening, with
## server_relay on so its clients learn of each other through it, as through an
## ENet server. Null if it would not.
func create_host_peer() -> MultiplayerPeer:
	var peer := _new_peer()
	if peer == null or int(peer.call("create_host", 0)) != OK:
		return null
	return peer


## A session's client end over Steam, connecting to `owner_id`'s host, and
## refusing every other connection: GodotSteam's create_client listens too, and
## anyone connecting to it could claim to be the host. Null if it would not.
func create_client_peer(owner_id: int) -> MultiplayerPeer:
	var peer := _new_peer()
	if peer == null or owner_id <= 0 or int(peer.call("create_client", owner_id, 0)) != OK:
		return null
	peer.refuse_new_connections = true
	return peer


## The Steam ID behind the connection `peer` (one this made) has under peer id
## `peer_id`, which Steam vouches for, where the id is only what that
## connection claimed. 0 for none. Asked of the connection itself: GodotSteam's
## get_steam_id_for_peer_id(1) on a host answers with its own.
func peer_steam_id(peer: MultiplayerPeer, peer_id: int) -> int:
	var link := _link(peer, peer_id)
	return int(link.call("get_steam_id")) if link != null else 0


## That connection's handle (see close_connection), 0 for none.
func peer_handle(peer: MultiplayerPeer, peer_id: int) -> int:
	var link := _link(peer, peer_id)
	return int(link.call("get_connection_handle")) if link != null else 0


## Closes the connection with `handle` (see peer_handle): one a peer id no
## longer leads to, because another connection has claimed that id.
func close_connection(handle: int) -> void:
	if _steam != null and handle > 0:
		_steam.call("closeConnection", handle, 0, "", false)


## Closes the connection under `peer_id` alone, the peer itself left open: for
## an id that can't be the connection's own. "1" on a host is one, and
## GodotSteam's disconnect_peer(1) would answer it by closing the host.
func close_peer(peer: MultiplayerPeer, peer_id: int) -> void:
	var link := _link(peer, peer_id)
	if link != null:
		link.call("disconnect_peer", true)


## Refuses every connection coming in to this player's host from a Steam
## account `check` (a func(steam_id: int) -> bool) says to, e.g. a ban list's
## has(): closed as Steam tells of it, before its first message (which would
## claim a peer id) can be read. An empty Callable refuses none.
func refuse_accounts(check: Callable) -> void:
	_refusing = check


## The lobby the game was started to join: `+connect_lobby <id>` on its command
## line (as Steam starts a game for an invite or a friend's "Join game"), or in
## Steam's launch command line. Read once: 0 after the first ask, or with none.
func launch_lobby() -> int:
	if _launch_read:
		return 0
	_launch_read = true
	var lobby := WimiSteamLobbies.lobby_from_args(OS.get_cmdline_args())
	if lobby == 0:
		lobby = WimiSteamLobbies.lobby_from_args(OS.get_cmdline_user_args())
	if lobby == 0 and _steam != null:
		lobby = WimiSteamLobbies.lobby_from_connect(String(_steam.call("getLaunchCommandLine")))
	return lobby


## Readies Steam's text filter (ISteamUtils' InitFilterText) for the language
## Steam runs the game in. Whether filter_text may be asked: false without
## Steam, or with a GodotSteam that hasn't it.
func init_text_filter() -> bool:
	if _steam == null or not _steam.has_method("initFilterText") or not _steam.has_method("filterText"):
		return false
	if _steam.get_method_argument_count("initFilterText") > 0:
		return bool(_steam.call("initFilterText", 0))
	return bool(_steam.call("initFilterText"))


## `text` as Steam's filter shows it to this player by their own Steam settings
## (ISteamUtils' FilterText): `context` Steam's ETextFilteringContext (1 game
## content, 2 chat, 3 name), `sender` the Steam ID of whoever wrote it (0 for
## unknown). "" when Steam hides it whole; as typed without Steam.
func filter_text(context: int, sender: int, text: String) -> String:
	if _steam == null or not _steam.has_method("filterText"):
		return text
	return String(_steam.call("filterText", context, sender, text))


func _process(_delta: float) -> void:
	if _steam == null:
		set_process(false)
		return
	_steam.call("run_callbacks")
	var c := _config()
	# A search Steam never answered: none found.
	if _listing and _list_public == null and Time.get_ticks_msec() - _searching_since > c.lobby_search_wait_ms:
		_on_lobby_match_list([])
	# The list goes out once every friend's lobby's data has come too, or once
	# it has waited long enough for them.
	if _listing and _list_public != null and (_list_arrived.size() >= _list_friends.size()
			or Time.get_ticks_msec() - _list_answered_at > c.friend_data_wait_ms):
		_finish_list()


## Leaving the game, however it is left. The SceneTree takes nodes down
## children first, so this goes before the session that owns it: whatever runs
## over Steam is let go of first (see shutting_down), then this player leaves
## any lobby, shows friends nothing, and Steam shuts.
func _exit_tree() -> void:
	if _steam == null:
		return
	shutting_down.emit()
	leave_lobby(_lobby)
	clear_presence()
	_steam.call("steamShutdown")
	_steam = null


func _config() -> WimiNetConfig:
	return WimiNetConfig.or_default(config)


func _finish_list() -> void:
	_listing = false
	var out: Array = []
	var ids: Array = _list_friends.keys()
	for id: Variant in _list_public as Array:
		if not ids.has(id):
			ids.append(id)
	var keys := WimiSteamLobbies.KEYS.duplicate()
	keys.append_array(_config().extra_lobby_keys)
	for id: Variant in ids:
		var lobby := int(id)
		# A friend's lobby whose data never came has nothing to show.
		if _list_friends.has(lobby) and not _list_arrived.has(lobby):
			continue
		var data := {}
		for key in keys:
			data[key] = String(_steam.call("getLobbyData", lobby, key))
		out.append({"id": lobby, "friend": _list_friends.has(lobby),
			"friend_name": String(_list_friends.get(lobby, "")), "data": data})
	lobbies_listed.emit(out)


func _on_lobby_created(result: int, lobby_id: int) -> void:
	var tag := _creating
	_creating = 0
	_made_unclaimed.erase(lobby_id)
	if tag == 0:
		# Let go of before Steam answered: not wanted.
		if result == RESULT_OK and lobby_id > 0:
			_steam.call("leaveLobby", lobby_id)
		return
	_leave_unclaimed()
	if result != RESULT_OK or lobby_id <= 0:
		lobby_create_failed.emit(_config().text("steam_lobby_failed", [result]), tag)
		return
	_lobby = lobby_id
	lobby_created.emit(lobby_id, tag)


func _leave_unclaimed() -> void:
	if _steam != null:
		for lobby: int in _made_unclaimed:
			_steam.call("leaveLobby", lobby)
	_made_unclaimed.clear()


## Steam says this player is in a lobby: every lobby it enters, the ones it made
## included. Only the one join_lobby asked for is news; one it made that no
## answer has claimed yet waits for the answer, or is left with none to come.
func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if _abandoned.has(lobby_id):
		_abandoned.erase(lobby_id)
		if response == ENTER_SUCCESS:
			_steam.call("leaveLobby", lobby_id)
		return
	if lobby_id != _joining:
		if response == ENTER_SUCCESS and lobby_id != _lobby and lobby_owner(lobby_id) == local_id():
			if _creating != 0:
				_made_unclaimed[lobby_id] = true
			else:
				_steam.call("leaveLobby", lobby_id)
		return
	_joining = 0
	if response != ENTER_SUCCESS:
		var c := _config()
		var why := c.text(String(ENTER_REASONS[response])) if ENTER_REASONS.has(response) \
			else c.text("steam_enter_failed", [response])
		lobby_enter_failed.emit(lobby_id, why)
		return
	_lobby = lobby_id
	lobby_entered.emit(lobby_id)


func _on_lobby_match_list(lobbies: Array) -> void:
	if _listing and _list_public == null:
		_list_public = lobbies
		_list_answered_at = Time.get_ticks_msec()


func _on_lobby_data_update(_success: int, lobby_id: int, _member_id: int) -> void:
	if _listing and _list_friends.has(lobby_id):
		_list_arrived[lobby_id] = true


func _on_join_requested(lobby_id: int, _friend_id: int) -> void:
	if lobby_id > 0:
		join_requested.emit(lobby_id)


## A friend's "Join game" through their rich presence, whose connect string
## names the lobby (see WimiSteamLobbies.connect_string).
func _on_join_game_requested(_friend_id: int, connect_string: String) -> void:
	var lobby := WimiSteamLobbies.lobby_from_connect(connect_string)
	if lobby > 0:
		join_requested.emit(lobby)


## Steam's on-screen keyboard went away. Another game's (Steam names the app) is
## not this one's.
func _on_gamepad_text_input_dismissed(submitted: bool, entered_text: String, app_id: int = 0) -> void:
	if not _text_done.is_valid() or (app_id != 0 and app_id != _config().app_id):
		return
	var done := _text_done
	_text_done = Callable()
	done.call(submitted, entered_text.left(_text_max) if submitted else "")


func _on_filter_text_dictionary_changed(_language: Variant = 0) -> void:
	text_filter_changed.emit()


## Steam says a connection changed state (GodotSteam hands on the handle, the
## connection's info and its old state). One coming in on a listen socket from
## an account refuse_accounts names, connecting or just connected, is closed at
## once - before the peer reads its first message.
func _on_connection_status_changed(handle: Variant, connection: Variant = {}, _old_state: Variant = 0) -> void:
	if not connection is Dictionary or _steam == null:
		return
	var info: Dictionary = connection
	# ESteamNetworkingConnectionState: 1 connecting, 2 finding a route,
	# 3 connected, 4 closed by the other end.
	var state := int(info.get("connection_state", 0))
	if int(info.get("listen_socket", 0)) == 0:
		# This player's own, going out: closed by a host refusing this account.
		if state == 4 and int(info.get("end_reason", 0)) == REFUSED_END_REASON:
			host_refused.emit()
		return
	if not _refusing.is_valid() or state < 1 or state > 3:
		return
	var who := steam_id_of_identity(info.get("identity"))
	if who > 0 and bool(_refusing.call(who)):
		refused_connections += 1
		print("[steam] a connection from refused Steam account %d closed" % who)
		_steam.call("closeConnection", int(handle), REFUSED_END_REASON, "refused", false)


## A connection's remote identity as GodotSteam's callback may give it (a Steam
## ID as a number, or "steamid:7656...") as a Steam ID; 0 for anything else.
static func steam_id_of_identity(identity: Variant) -> int:
	if typeof(identity) == TYPE_INT:
		return maxi(int(identity), 0)
	if not identity is String:
		return 0
	var text := (identity as String).strip_edges()
	if text.begins_with("steamid:"):
		text = text.trim_prefix("steamid:")
	elif text.contains(":"):
		# Another kind of identity (an address): no Steam ID.
		return 0
	return text.to_int() if text.is_valid_int() and text.length() <= 19 and text.to_int() > 0 else 0


## The SteamPacketPeer under `peer_id` in `peer` (one this made), or null.
func _link(peer: MultiplayerPeer, peer_id: int) -> Object:
	if _steam == null or peer == null or not peer.has_method("get_peer"):
		return null
	var link: Variant = peer.call("get_peer", peer_id)
	return link as Object if link is Object and is_instance_valid(link) else null


func _new_peer() -> MultiplayerPeer:
	if _steam == null or not ClassDB.class_exists("SteamMultiplayerPeer"):
		return null
	var peer := ClassDB.instantiate("SteamMultiplayerPeer") as MultiplayerPeer
	if peer != null:
		peer.set("server_relay", true)
	return peer


static func _has_any(args: PackedStringArray, wanted: PackedStringArray) -> bool:
	for arg in wanted:
		if args.has(arg):
			return true
	return false


## A constant of GodotSteam's Steam class, by name.
static func _const(constant: String) -> int:
	return ClassDB.class_get_integer_constant("Steam", constant)
