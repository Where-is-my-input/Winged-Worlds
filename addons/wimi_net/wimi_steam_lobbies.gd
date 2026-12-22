class_name WimiSteamLobbies
extends RefCounted
## What a session's Steam lobby says about itself, and how lobbies found on
## Steam are checked and cleaned before anything of theirs is shown or joined.
## All static; the game-specific parts (tag, protocol, lengths, texts) come
## from a WimiNetConfig (null: the defaults).
##
## Every Steamworks developer shares Spacewar's AppID (480), so a friend
## "playing Spacewar" may be in some other game's lobby, and a public search is
## only as good as its filter. Every lobby is checked here again, whoever found
## it, and every string a stranger could have typed is cleaned (clean_text)
## before it is shown.
##
##   var data := WimiSteamLobbies.host_data(config, "Ana", "Rolling Plains", 2)
##   var why := WimiSteamLobbies.refusal(data, config)     # "" when joinable
##   var rows := WimiSteamLobbies.listable(raw, config)     # cleaned, sorted
##   label.text = WimiSteamLobbies.describe(rows[0], config)

## config.game_tag.
const KEY_GAME := "game"
## config.protocol_version of the host's build. Steam's search compares it as a
## number.
const KEY_PROTOCOL := "protocol"
## The host's Steam name.
const KEY_HOST := "host"
## A short description of the session (a save's name, a map...).
const KEY_WORLD := "world"
const KEY_PLAYERS := "players"
const KEY_MAX := "max"
## STATE_OPEN while the session runs, STATE_CLOSED once its host has left.
const KEY_STATE := "state"
## An optional six-digit join code (see WimiJoinCodes).
const KEY_CODE := "code"
## Every key a list reads off a lobby (plus config.extra_lobby_keys).
const KEYS: PackedStringArray = [KEY_GAME, KEY_PROTOCOL, KEY_HOST, KEY_WORLD, KEY_PLAYERS, KEY_MAX, KEY_STATE, KEY_CODE]

const STATE_OPEN := "open"
const STATE_CLOSED := "closed"
## The most players a lobby's numbers are believed up to.
const PLAYER_CAP := 250
## How much of any string is read at all, before cleaning.
const READ_LIMIT := 256
## The most combining marks kept on one letter: a tower of them spills over
## the lines around it.
const MAX_MARKS := 2
## Steam starts a game with `+connect_lobby <id>` for an invite or a friend's
## "Join game" when the game isn't running yet; the same string is the rich
## presence's `connect`.
const CONNECT_ARG := "+connect_lobby"


## The data a host sets on its lobby. `max_players` < 0 takes the config's.
static func host_data(config: WimiNetConfig, host_name: String, world: String, players: int,
		max_players: int = -1, open: bool = true, code: String = "") -> Dictionary:
	var c := WimiNetConfig.or_default(config)
	var most := max_players if max_players >= 0 else c.max_players
	var data := {
		KEY_GAME: c.game_tag,
		KEY_PROTOCOL: str(c.protocol_version),
		KEY_HOST: clean_text(host_name, c.max_name_length),
		KEY_WORLD: clean_text(world, c.max_world_length),
		KEY_PLAYERS: str(clampi(players, 0, most)),
		KEY_MAX: str(most),
		KEY_STATE: STATE_OPEN if open else STATE_CLOSED,
	}
	if not code.is_empty():
		data[KEY_CODE] = code
	return data


## Why a lobby whose data is `data` (each of KEYS as Steam gave it) can't be
## joined by this build, or "" when it can.
static func refusal(data: Dictionary, config: WimiNetConfig = null) -> String:
	var c := WimiNetConfig.or_default(config)
	if field_text(data, KEY_GAME) != c.game_tag:
		return c.text("lobby_wrong_game")
	var sent := field_text(data, KEY_PROTOCOL)
	if not sent.is_valid_int() or sent.to_int() != c.protocol_version:
		return c.text("lobby_wrong_version")
	if field_text(data, KEY_STATE) == STATE_CLOSED:
		return c.text("lobby_closed")
	return ""


## What a list may show out of `raw` (WimiSteamService.lobbies_listed's
## entries): only this game's open sessions on this protocol, each cleaned
## (see clean_entry), each once. Friends' first, then by host name. At most
## config.max_listed.
static func listable(raw: Array, config: WimiNetConfig = null) -> Array[Dictionary]:
	var c := WimiNetConfig.or_default(config)
	var out: Array[Dictionary] = []
	var seen := {}
	for item: Variant in raw:
		if not item is Dictionary:
			continue
		var entry := clean_entry(item, c)
		if entry.is_empty() or seen.has(entry["id"]):
			continue
		seen[entry["id"]] = true
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["friend"]) != bool(b["friend"]):
			return bool(a["friend"])
		return String(a["host"]).naturalnocasecmp_to(String(b["host"])) < 0)
	return out.slice(0, c.max_listed)


## One lobby as a list shows it - {id, friend, friend_name, host, world,
## players, max, code, extra} - or {} when it is no session to join (see
## refusal) or is malformed.
static func clean_entry(raw: Dictionary, config: WimiNetConfig = null) -> Dictionary:
	var c := WimiNetConfig.or_default(config)
	var id: Variant = raw.get("id", 0)
	if typeof(id) != TYPE_INT or int(id) <= 0:
		return {}
	var data_raw: Variant = raw.get("data", {})
	if not data_raw is Dictionary:
		return {}
	var data: Dictionary = data_raw
	if not refusal(data, c).is_empty():
		return {}
	var max_players := clampi(_number(data, KEY_MAX, 0), 0, PLAYER_CAP)
	var host := clean_text(data.get(KEY_HOST, ""), c.max_name_length)
	var friend_name := clean_text(raw.get("friend_name", ""), c.max_name_length)
	var extra := {}
	for key in c.extra_lobby_keys:
		extra[key] = clean_text(data.get(key, ""), c.max_world_length)
	var code := field_text(data, KEY_CODE)
	return {
		"id": int(id),
		"friend": raw.get("friend", false) is bool and bool(raw.get("friend", false)),
		"friend_name": friend_name,
		"host": host if not host.is_empty() else (friend_name if not friend_name.is_empty() else c.text("lobby_someone")),
		"world": clean_text(data.get(KEY_WORLD, ""), c.max_world_length),
		"players": clampi(_number(data, KEY_PLAYERS, 0), 0, max_players if max_players > 0 else PLAYER_CAP),
		"max": max_players,
		"code": code if WimiJoinCodes.is_code(code) else "",
		"extra": extra,
	}


## One line for a listed session (an entry from clean_entry).
static func describe(entry: Dictionary, config: WimiNetConfig = null) -> String:
	var c := WimiNetConfig.or_default(config)
	var parts := PackedStringArray([String(entry.get("host", ""))])
	var world := String(entry.get("world", ""))
	if not world.is_empty():
		parts.append(world)
	var max_players := int(entry.get("max", 0))
	if max_players > 0:
		parts.append("%d/%d" % [int(entry.get("players", 0)), max_players])
	if bool(entry.get("friend", false)):
		parts.append(c.text("lobby_friend"))
	return "  ·  ".join(parts)


## `raw` made safe to show: anything that isn't a String is "", characters that
## draw nothing or turn text around are dropped, runs of them (and of spaces)
## become one space, at most MAX_MARKS combining marks stay on a letter, and
## the result is cut to `max_length`.
static func clean_text(raw: Variant, max_length: int) -> String:
	if not raw is String:
		return ""
	var text: String = (raw as String).substr(0, READ_LIMIT)
	var out := ""
	var spaced := true
	var marks := 0
	for i in text.length():
		var c := text.unicode_at(i)
		if is_hidden(c) or c == 32:
			if not spaced:
				out += " "
			spaced = true
			marks = 0
			continue
		if is_combining(c):
			marks += 1
			if marks > MAX_MARKS or spaced:
				continue
		else:
			marks = 0
		out += text[i]
		spaced = false
	return out.strip_edges().substr(0, max_length).strip_edges()


## The lobby a command line asks to join (`+connect_lobby <id>`), or 0.
static func lobby_from_args(args: PackedStringArray) -> int:
	var at := args.find(CONNECT_ARG)
	if at < 0 or at + 1 >= args.size():
		return 0
	var id := args[at + 1].strip_edges()
	return id.to_int() if id.is_valid_int() and id.to_int() > 0 else 0


## The lobby a rich presence `connect` string names, or 0.
static func lobby_from_connect(connect: String) -> int:
	return lobby_from_args(connect.strip_edges().split(" ", false))


## The rich presence `connect` string (and launch argument) for `lobby_id`.
static func connect_string(lobby_id: int) -> String:
	return "%s %d" % [CONNECT_ARG, lobby_id]


## Whether code point `c` draws nothing, or reorders the text around it:
## control characters, soft hyphen, the bidirectional and zero-width marks, the
## line and paragraph separators, the byte-order mark and interlinear
## annotations; the Hangul fillers and the blank braille pattern, which make a
## name look like no name; and the private use areas.
static func is_hidden(c: int) -> bool:
	return c < 32 or (c >= 127 and c < 160) or c == 0xAD or c == 0x061C or (c >= 0x200B and c <= 0x200F) \
		or (c >= 0x2028 and c <= 0x202E) or (c >= 0x2060 and c <= 0x2069) or c == 0xFEFF \
		or (c >= 0xFFF9 and c <= 0xFFFB) or c == 0x115F or c == 0x1160 or c == 0x3164 or c == 0xFFA0 \
		or c == 0x2800 or (c >= 0xE000 and c <= 0xF8FF) or c >= 0xF0000


## Whether code point `c` is a combining mark, drawn on the letter before it.
static func is_combining(c: int) -> bool:
	return (c >= 0x0300 and c <= 0x036F) or (c >= 0x1AB0 and c <= 0x1AFF) or (c >= 0x1DC0 and c <= 0x1DFF) \
		or (c >= 0x20D0 and c <= 0x20FF) or (c >= 0xFE20 and c <= 0xFE2F)


static func _number(fields: Dictionary, key: String, otherwise: int) -> int:
	var text := field_text(fields, key)
	return text.to_int() if text.is_valid_int() else otherwise


## A field of a lobby's data as a String, "" for anything else.
static func field_text(fields: Dictionary, key: String) -> String:
	var value: Variant = fields.get(key)
	return (value as String).strip_edges() if value is String else ""
