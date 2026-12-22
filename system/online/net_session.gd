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
const TEXTS := {
	"host_no_answer": "No answer from that game.",
	"session_full": "That game already has two players.",
	"wrong_protocol": "That game is another version. Update both and try again.",
}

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
	config.presence_hosting = "Playing for two"
	config.presence_joined = "Playing for two"
	config.texts = TEXTS
	link.name = "Link"
	add_child(link)


## The other player's id, 0 while there is none.
func other() -> int:
	for id: int in players:
		if id != my_id():
			return id
	return 0
