class_name WimiJoinCodes
extends RefCounted
## Six-digit join codes: made at random by a host, written "123 456" to be
## read out, typed either way (spaces, dashes, dots, full-width digits). A
## host keeps its code in its Steam lobby's data (WimiSteamLobbies.KEY_CODE);
## joiners search Steam for it (WimiSteamService.request_lobbies with a
## KEY_CODE filter) and match() picks the one session to join.
##
##   var code := WimiJoinCodes.make()
##   label.text = WimiJoinCodes.shown(code)            # "123 456"
##   var typed := WimiJoinCodes.from_text(" 123-456 ") # "123456", "" if not one

## How many digits a code has.
const LENGTH := 6
## The most tries make() takes for a code that is no plain run, nor the one to
## leave behind (it never needs more than two).
const MAX_TRIES := 32
## What may stand between a code's digits as it is typed or pasted: spaces (a
## no-break one too), a dash, a dot.
const SEPARATORS := " -. "


## A new code, at random (Crypto's random bytes): six digits that are no plain
## run (see is_plain), and not `other` (the code it replaces).
static func make(other: String = "") -> String:
	var crypto := Crypto.new()
	var code := ""
	for i in MAX_TRIES:
		var bytes := crypto.generate_random_bytes(4)
		var number := bytes.decode_u32(0) % 1000000
		code = "%06d" % number
		if not is_plain(code) and code != other:
			return code
	return code


## Whether `code` is a run anyone might guess or type by accident: one digit
## six times (000000), or counting up or down (123456, 987654).
static func is_plain(code: String) -> bool:
	if code.length() != LENGTH:
		return false
	var same := true
	var up := true
	var down := true
	for i in range(1, LENGTH):
		var step := code.unicode_at(i) - code.unicode_at(i - 1)
		same = same and step == 0
		up = up and step == 1
		down = down and step == -1
	return same or up or down


## Whether `text` is a code as it is kept: six ASCII digits, nothing else.
static func is_code(text: String) -> bool:
	if text.length() != LENGTH:
		return false
	for i in LENGTH:
		var c := text.unicode_at(i)
		if c < 48 or c > 57:
			return false
	return true


## The code a player typed or pasted ("123456", "123 456", "123-456",
## full-width digits, spaces round it) as it is kept; "" for anything that
## isn't six digits.
static func from_text(text: Variant) -> String:
	if not text is String:
		return ""
	var raw := (text as String).strip_edges()
	if raw.length() > 32:
		return ""
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		if c >= 48 and c <= 57:
			out += raw[i]
		elif c >= 0xFF10 and c <= 0xFF19:
			# A full-width digit, as an East Asian keyboard types one.
			out += char(48 + c - 0xFF10)
		elif not SEPARATORS.contains(raw[i]):
			return ""
	return out if is_code(out) else ""


## `code` as it is shown, to be read out: "123 456".
static func shown(code: String) -> String:
	return "%s %s" % [code.substr(0, 3), code.substr(3)] if is_code(code) else code


## What a lobby search for `code` found, cut down to the one session to join:
## {kind, entry}:
##   "lobby"   - exactly one open session of this game and build has it:
##               `entry` as WimiSteamLobbies.clean_entry
##   "several" - more than one has it: none is picked (a guess could send the
##               player to the wrong host)
##   "version" - none of this build, but one of another
##   "none"    - nothing has it
## `raw` is lobbies_listed's entries ({id, data, ...}); a lobby counts only with
## the code in its own data, whatever Steam filtered.
static func match_lobbies(code: String, raw: Array, config: WimiNetConfig = null) -> Dictionary:
	var c := WimiNetConfig.or_default(config)
	var matches: Array[Dictionary] = []
	var seen := {}
	var other := false
	for item: Variant in raw:
		if not item is Dictionary or not (item as Dictionary).get("data") is Dictionary:
			continue
		var data: Dictionary = (item as Dictionary)["data"]
		if not is_code(code) or WimiSteamLobbies.field_text(data, WimiSteamLobbies.KEY_CODE) != code \
				or WimiSteamLobbies.field_text(data, WimiSteamLobbies.KEY_GAME) != c.game_tag \
				or WimiSteamLobbies.field_text(data, WimiSteamLobbies.KEY_STATE) == WimiSteamLobbies.STATE_CLOSED:
			continue
		var entry := WimiSteamLobbies.clean_entry(item, c)
		if entry.is_empty():
			other = true
			continue
		if seen.has(entry["id"]):
			continue
		seen[entry["id"]] = true
		matches.append(entry)
	if matches.size() > 1:
		return {"kind": "several", "entry": {}}
	if matches.size() == 1:
		return {"kind": "lobby", "entry": matches[0]}
	return {"kind": "version" if other else "none", "entry": {}}
