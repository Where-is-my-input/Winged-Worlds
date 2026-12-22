class_name WimiPlayerKeys
extends RefCounted
## The host's record of which saved player each connected peer is. A joiner
## presents a persistent key (a profile id it keeps); over Steam the host files
## them under their Steam ID instead (steam_key), which Steam vouches for, and
## never hands a Steam player's state to a key typed over ENet.
##
##   var keys := WimiPlayerKeys.new()
##   keys.register(5, "abc")        # "abc"
##   keys.register(6, "abc")        # "abc#2": two copies on one PC, one profile
##   keys.register(9, "")           # "peer-9": no usable key
##   keys.adopt(save.players, "abc", "steam-42")  # first time "abc" joins over Steam
##
## WimiNetSession keeps one (session.keys) and fills it at its door.

## Keys starting with this belong to a Steam account (see steam_key).
const STEAM_PREFIX := "steam-"
## Keys starting with this were handed out for one connection only.
const PEER_PREFIX := "peer-"
const MAX_KEY_LENGTH := 64

## peer id -> key.
var _keys: Dictionary = {}


## The key a Steam player's state is filed under.
static func steam_key(steam_id: int) -> String:
	return "%s%d" % [STEAM_PREFIX, steam_id]


## Whether `key` may name a saved player: 1-64 characters of letters, digits,
## "_", "-" and "#".
static func is_valid_key(key: String) -> bool:
	if key.is_empty() or key.length() > MAX_KEY_LENGTH:
		return false
	for i in key.length():
		var c := key.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) \
			or c == 95 or c == 45 or c == 35
		if not ok:
			return false
	return true


## Records which player `peer_id` is, and returns the key its state is saved
## under: `key`, or `key#2`, `key#3`... when another connected peer has it (two
## copies of the game on one PC share a profile), or "peer-<id>" for a key that
## isn't one (or carries a "#", which is the host's to hand out).
func register(peer_id: int, key: String) -> String:
	if not is_valid_key(key) or key.contains("#"):
		key = "%s%d" % [PEER_PREFIX, peer_id]
	var unique := key
	var suffix := 2
	while in_use(unique, peer_id):
		unique = "%s#%d" % [key, suffix]
		suffix += 1
	_keys[peer_id] = unique
	return unique


func unregister(peer_id: int) -> void:
	_keys.erase(peer_id)


func clear() -> void:
	_keys.clear()


## The key `peer_id` is filed under, "" for a peer never registered.
func key_of(peer_id: int) -> String:
	return String(_keys.get(peer_id, ""))


## The peer filed under `key`, 0 for none.
func peer_of(key: String) -> int:
	for peer_id: int in _keys:
		if _keys[peer_id] == key:
			return peer_id
	return 0


## Whether a connected peer other than `except_peer` is filed under `key`.
func in_use(key: String, except_peer: int = 0) -> bool:
	for peer_id: int in _keys:
		if peer_id != except_peer and _keys[peer_id] == key:
			return true
	return false


## Moves the saved player filed under `old_key` in `saved` (key -> state; the
## game's save) to `new_key`: the first time a player who used to join by
## address joins over Steam, so they come back as themselves. Never over an
## entry `new_key` already has, never from another Steam account's entry or a
## "#n" key, and never from a key a connected player is using. True if it moved.
func adopt(saved: Dictionary, old_key: String, new_key: String) -> bool:
	if old_key == new_key or not is_valid_key(old_key) or not is_valid_key(new_key):
		return false
	if old_key.contains("#") or old_key.begins_with(STEAM_PREFIX):
		return false
	if saved.has(new_key) or not saved.has(old_key) or in_use(old_key):
		return false
	saved[new_key] = saved[old_key]
	saved.erase(old_key)
	return true
