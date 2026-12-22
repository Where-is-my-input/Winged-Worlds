class_name NetSession
extends WimiNetSession
## The connection to the other player, on the autoload `Net`: over Steam, or
## directly on a network. What is said over it goes through `link`.

## Two games play together only with the same number. Raise it when a message
## changes, or a stage or a rule does.
## 1: online play (N14).
## 2: 50 stages, plates, crates, slow blocks and gravity (N16).
const PROTOCOL := 2
const PORT := 47283
## The module's messages in the game's own words, one for what is the same to a player.
## Without a %s where the module fills one in: a name or a word there would need its case
## in some languages. Refusals travel as their key, so each player reads them in their own
## language.
const TEXTS := { # l10n-begin
	"host_no_answer": "No answer from that game.",
	"session_full": "That game already has two players.",
	"enter_full": "That game already has two players.",
	"wrong_protocol": "That game is another version. Update both and try again.",
	"lobby_wrong_version": "That game is another version. Update both and try again.",
	"lobby_wrong_game": "That game isn't open to you.",
	"enter_gone": "That game is over.",
	"lobby_closed": "That game is over.",
	"steam_host_missing": "That game is over.",
	"enter_not_allowed": "That game isn't open to you.",
	"enter_banned": "That game isn't open to you.",
	"banned": "That game isn't open to you.",
	"not_in_lobby": "That game isn't open to you.",
	"host_refused": "That game isn't open to you.",
	"enter_limited": "Your Steam account can't join games yet.",
	"enter_blocked_you": "Someone in that game has blocked you.",
	"enter_you_blocked": "You've blocked someone in that game.",
	"enter_rate_limited": "Too many tries. Wait a moment, then try again.",
	"steam_not_started": "Steam isn't available.",
	"steam_plugin_missing": "Steam isn't available.",
	"steam_plugin_failed": "Steam isn't available.",
	"steam_wont_start": "Steam isn't available.",
	"steam_off_disabled": "Steam isn't available.",
	"steam_not_running": "Steam isn't running.",
	"steam_needs_update": "Steam needs updating.",
	"steam_not_logged_in": "Not logged in to Steam.",
	"steam_lobby_failed": "Steam could not open the game (error %d).",
	"steam_enter_failed": "Steam could not join that game (error %d).",
	"steam_no_lobby_answer": "Steam didn't answer. Try again.",
	"steam_no_join_answer": "Steam didn't answer. Try again.",
	"status_opening_lobby": "Opening the game...",
	"status_joining_lobby": "Joining...",
	"status_connecting_to": "Joining...",
	"status_connected": "Connected.",
	"status_hosting_steam": "Invite friends with the button, or from Steam's friends list.",
	"status_invite_while_hosting": "Leave this game first.",
	"leave_first": "Leave this game first.",
	"cant_host_port": "Could not open a game on this network.",
	"cant_reach": "Could not connect.",
	"cant_connect": "Could not connect.",
	"connection_failed": "Could not connect.",
	"steam_no_host_peer": "Could not connect.",
	"steam_no_client_peer": "Could not connect.",
	"steam_no_identity": "Could not connect.",
	"unreadable_reply": "Could not connect.",
	"request_unreadable": "Could not connect.",
	"connection_lost": "The connection was lost.",
	"host_closed_connection": "The connection was lost.",
	"host_ended": "The other player ended the game.",
	"lobby_someone": "Someone",
	"default_player_name": "Player %d",
} # l10n-end

var link := OnlineLink.new()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	config = WimiNetConfig.new()
	config.game_tag = "WingedWorlds"
	config.protocol_version = PROTOCOL
	config.default_port = PORT
	config.max_players = 2
	config.enet_keep_unreliable = true
	# Positions come thirty times a second, but outside this limit; a step or a
	# jump must never be the message that is turned away.
	config.request_rate = 60.0
	config.request_burst = 180.0
	config.texts = TEXTS
	link.name = "Link"
	add_child(link)


## The other player's id, 0 while there is none.
func other() -> int:
	for id: int in players:
		if id != my_id():
			return id
	return 0


## What Steam friends see the player doing.
func _notification(what: int) -> void:
	if what == NOTIFICATION_READY or what == NOTIFICATION_TRANSLATION_CHANGED:
		config.presence_hosting = tr("Playing for two")
		config.presence_joined = config.presence_hosting
