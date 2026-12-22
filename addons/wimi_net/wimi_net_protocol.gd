class_name WimiNetProtocol
extends RefCounted
## Wire formats of a WimiNetSession, kept pure so they can be tested headless:
## the two-message handshake at the host's door, and compressed, chunked
## snapshots (a joiner's copy of the host's state, or a stream of them).
##
## Everything decoded here may come from an untrusted peer: bytes_to_var never
## decodes objects, sizes are capped before anything is unpacked, every field
## is type-checked before use, and a snapshot's declared size is checked
## against a limit before it is decompressed (decompression-bomb guard).
##
## Handshake:
##   joiner -> host  encode_join(protocol, name, key, extra, info)
##   host -> joiner  encode_welcome(host_name, extra, you) or encode_refusal(reason, key, values)
## `extra` is the game's own (a Dictionary of plain values), checked by its
## hooks (see WimiNetSession.join_validator / welcome_validator). `info` is the
## joiner's public data for the roster (clean_info). Since wire 1 (wimi_net
## 1.4) both messages also carry "wire" (WIRE: what the session speaks beyond
## the handshake), and the welcome "you", the peer id the host knows the joiner
## by. A reader from before ignores fields it doesn't know, so older builds
## still read both messages.
##
## Snapshots:
##   var bytes := WimiNetProtocol.pack_variant(state)        # or pack_json(dict)
##   for part in WimiNetProtocol.split(bytes, 900): send(part)
##   ... WimiSnapshotAssembler reassembles ...
##   var state: Variant = WimiNetProtocol.unpack_variant(bytes)  # null if unsound

## Parts for a reliable channel (Steam carries messages up to 512 KB).
const PART_BYTES_RELIABLE := 192 * 1024
## Parts for an unreliable channel: under a typical MTU, so a part never
## fragments (KadrenNandre's match snapshots).
const PART_BYTES_UNRELIABLE := 900
## A snapshot's header: u32 unpacked size, u8 compression mode.
const HEADER_BYTES := 5
const DEFAULT_MAX_SNAPSHOT_BYTES := 64 * 1024 * 1024
## Smallest var_to_bytes() of anything a handshake carries.
const MIN_MESSAGE_BYTES := 8
## What a WimiNetSession speaks beyond the handshake, sent both ways at the
## door: 0 (a build from before 1.4, which sends none), 1 (the host tells each
## guest its id; players' public data on the roster; the ping), 2 (1.9: a
## goodbye before leaving, with config.rejoin_wait). A session sends a peer
## only what that peer's wire reads.
const WIRE := 2
## Public data: at most this deep (a Dictionary in a Dictionary is 2), keys at
## most this long.
const INFO_MAX_DEPTH := 3
const INFO_MAX_KEY := 32
## A refusal's text key: at most this long; its values: at most this many,
## text ones at most this long (see clean_key, clean_values).
const MAX_KEY := 64
const MAX_VALUES := 8
const MAX_VALUE_TEXT := 64


# --- Handshake ---------------------------------------------------------------

## What a joiner says first: the protocol it speaks, the name it wants shown,
## the key its saved state is filed under (see WimiPlayerKeys), the game's own
## `extra`, and its public data for the roster (`info`, see clean_info).
static func encode_join(protocol: int, player_name: String, key: String = "", extra: Dictionary = {},
		info: Dictionary = {}) -> PackedByteArray:
	return var_to_bytes({"kind": "join", "protocol": protocol, "name": player_name, "key": key, "extra": extra,
		"wire": WIRE, "info": info})


## {protocol, name, key, extra, wire, info} from encode_join, or {} if `data`
## isn't one. A protocol that isn't a number reads -1 (refused as another
## version); a name is cleaned (see clean_name); a key that isn't a valid one
## reads ""; a wire that isn't a number, 0 (a build from before 1.4); info that
## clean_info refuses, {}.
static func decode_join(data: PackedByteArray, config: WimiNetConfig = null) -> Dictionary:
	var c := WimiNetConfig.or_default(config)
	var v: Variant = _decode(data, c.max_auth_bytes)
	if not v is Dictionary:
		return {}
	var d: Dictionary = v
	if d.get("kind") != "join":
		return {}
	var protocol: Variant = d.get("protocol")
	var key: Variant = d.get("key")
	var extra: Variant = d.get("extra")
	var info: Variant = clean_info(d.get("info", {}), c)
	return {
		"protocol": int(protocol) if typeof(protocol) == TYPE_INT else -1,
		"name": clean_name(d.get("name", ""), c),
		"key": String(key) if key is String and WimiPlayerKeys.is_valid_key(String(key)) else "",
		"extra": (extra as Dictionary) if extra is Dictionary else {},
		"wire": _wire_of(d),
		"info": (info as Dictionary) if info is Dictionary else {},
	}


## Why the host turns a join request (decode_join) away as far as the protocol
## goes, "" when it can come in.
static func join_refusal(request: Dictionary, protocol: int, config: WimiNetConfig = null) -> String:
	var c := WimiNetConfig.or_default(config)
	var message := join_refusal_message(request, protocol)
	if message.is_empty():
		return ""
	return c.text(String(message[0]), message.slice(1))


## join_refusal as a message: [] when the request can come in, else the text
## key and its values ([key, value...]): "request_unreadable", or
## "wrong_protocol" with the host's protocol and the joiner's.
static func join_refusal_message(request: Dictionary, protocol: int) -> Array:
	if request.is_empty():
		return ["request_unreadable"]
	var theirs := int(request.get("protocol", -1))
	if theirs != protocol:
		return ["wrong_protocol", protocol, theirs]
	return []


## The host's welcome: its name, the game's `extra`, and `you`, the peer id the
## host knows this joiner by (0 for none).
static func encode_welcome(host_name: String, extra: Dictionary = {}, you: int = 0) -> PackedByteArray:
	var d := {"kind": "welcome", "host": host_name, "extra": extra, "wire": WIRE}
	if you > 1:
		d["you"] = you
	return var_to_bytes(d)


## The host's refusal: `reason` in its own words, and (since wimi_net 1.5) the
## text key it came from and that text's values, so the joiner can word it in
## its own language (see WimiNetSession.refusal_key). A reader from before
## ignores the key.
static func encode_refusal(reason: String, key: String = "", values: Array = []) -> PackedByteArray:
	var d := {"kind": "refusal", "reason": reason}
	var k := clean_key(key)
	if not k.is_empty():
		d["key"] = k
		d["values"] = clean_values(values)
	return var_to_bytes(d)


## The host's answer: {kind: "welcome", host, extra, wire, you} or {kind:
## "refusal", reason, key, values}, or {} when it is neither. Strings are
## cleaned; a refusal's reason is cut to 200 characters, its key is "" unless
## it is a plain key (clean_key) and its values are clean_values'. `you` is 0
## when the host didn't say (a build from before 1.4) or said something that
## can't be a guest's id; `wire` is 0 from a build from before 1.4.
static func decode_reply(data: PackedByteArray, config: WimiNetConfig = null) -> Dictionary:
	var c := WimiNetConfig.or_default(config)
	var v: Variant = _decode(data, c.max_auth_bytes)
	if not v is Dictionary:
		return {}
	var d: Dictionary = v
	match d.get("kind"):
		"welcome":
			var extra: Variant = d.get("extra")
			var you: Variant = d.get("you", 0)
			return {"kind": "welcome", "host": clean_name(d.get("host", ""), c),
				"extra": (extra as Dictionary) if extra is Dictionary else {},
				"wire": _wire_of(d),
				"you": int(you) if typeof(you) == TYPE_INT and int(you) > 1 and int(you) <= 0x7fffffff else 0}
		"refusal":
			var reason := WimiSteamLobbies.clean_text(d.get("reason", ""), 200)
			var key := clean_key(d.get("key", ""))
			return {"kind": "refusal", "reason": reason if not reason.is_empty() else c.text("host_refused"),
				"key": key, "values": clean_values(d.get("values", [])) if not key.is_empty() else []}
	return {}


## A refusal's text key as safe to look up: letters, digits, "_", "." and "-",
## at most MAX_KEY characters; "" for anything else.
static func clean_key(raw: Variant) -> String:
	if not (raw is String or raw is StringName):
		return ""
	var key := String(raw)
	if key.is_empty() or key.length() > MAX_KEY:
		return ""
	for i in key.length():
		var ch := key.unicode_at(i)
		var ok := (ch >= 48 and ch <= 57) or (ch >= 65 and ch <= 90) or (ch >= 97 and ch <= 122) \
			or ch == 95 or ch == 46 or ch == 45
		if not ok:
			return ""
	return key


## A refusal's values as safe to put in a text: at most MAX_VALUES of them,
## each an int, a finite float or text (cleaned, at most MAX_VALUE_TEXT
## characters); anything else reads "" (so the others keep their places).
static func clean_values(raw: Variant) -> Array:
	var out: Array = []
	if not raw is Array:
		return out
	for item: Variant in (raw as Array):
		if out.size() >= MAX_VALUES:
			break
		match typeof(item):
			TYPE_INT:
				out.append(item)
			TYPE_FLOAT:
				out.append(item if is_finite(float(item)) else "")
			TYPE_STRING, TYPE_STRING_NAME:
				out.append(WimiSteamLobbies.clean_text(String(item), MAX_VALUE_TEXT))
			_:
				out.append("")
	return out


## A name safe to show (see WimiSteamLobbies.clean_text), "" for none.
static func clean_name(raw: Variant, config: WimiNetConfig = null) -> String:
	return WimiSteamLobbies.clean_text(raw, WimiNetConfig.or_default(config).max_name_length)


## The size of `value` as Godot encodes it for an RPC argument or a
## synchronized property (give or take a few bytes of header).
static func message_bytes(value: Variant) -> int:
	return var_to_bytes(value).size()


static func _decode(data: PackedByteArray, max_bytes: int) -> Variant:
	if data.size() < MIN_MESSAGE_BYTES or data.size() > max_bytes:
		return null
	return bytes_to_var(data)


static func _wire_of(d: Dictionary) -> int:
	var wire: Variant = d.get("wire", 0)
	return clampi(int(wire), 0, 0xffff) if typeof(wire) == TYPE_INT else 0


# --- Public data -------------------------------------------------------------

## A player's public data (WimiNetSession.set_my_info: the languages they
## offer, a colour, a ready flag) made safe to keep and show, or null when it
## can't be: not a Dictionary, or over config.max_info_bytes once cleaned.
## Keys are text (at most INFO_MAX_KEY characters); values are bools, numbers,
## text (cleaned like a name, at most config.max_info_text characters), or
## Arrays and Dictionaries of those (at most INFO_MAX_DEPTH deep). Anything else
## (an Object, a Vector2, a key that isn't text) is left out.
static func clean_info(raw: Variant, config: WimiNetConfig = null) -> Variant:
	var c := WimiNetConfig.or_default(config)
	if not raw is Dictionary:
		return null
	var out: Variant = _clean_value(raw, c, 1)
	if not out is Dictionary or message_bytes(out) > c.max_info_bytes:
		return null
	return out


static func _clean_value(v: Variant, c: WimiNetConfig, depth: int) -> Variant:
	match typeof(v):
		TYPE_BOOL, TYPE_INT:
			return v
		TYPE_FLOAT:
			return v if is_finite(float(v)) else null
		TYPE_STRING, TYPE_STRING_NAME:
			return WimiSteamLobbies.clean_text(String(v), c.max_info_text)
		TYPE_ARRAY:
			if depth > INFO_MAX_DEPTH:
				return null
			var arr: Array = []
			for item: Variant in (v as Array):
				var kept: Variant = _clean_value(item, c, depth + 1)
				if kept != null:
					arr.append(kept)
			return arr
		TYPE_DICTIONARY:
			if depth > INFO_MAX_DEPTH:
				return null
			var dict := {}
			var src: Dictionary = v
			for k: Variant in src:
				if not (k is String or k is StringName):
					continue
				var key := String(k)
				if key.is_empty() or key.length() > INFO_MAX_KEY:
					continue
				var kept: Variant = _clean_value(src[k], c, depth + 1)
				if kept != null:
					dict[key] = kept
			return dict
	return null


# --- Snapshots -------------------------------------------------------------------

## `value` (anything var_to_bytes encodes; no Objects) compressed, after a
## header of its unpacked size and the compression mode.
static func pack_variant(value: Variant, compression: int = FileAccess.COMPRESSION_ZSTD) -> PackedByteArray:
	return _pack(var_to_bytes(value), compression)


## What pack_variant packed, or null when `data` isn't a sound snapshot: too
## short, an unknown mode, a declared size over `max_bytes`, or bytes that don't
## unpack to exactly the declared size.
static func unpack_variant(data: PackedByteArray, max_bytes: int = DEFAULT_MAX_SNAPSHOT_BYTES) -> Variant:
	var raw := _unpack(data, max_bytes)
	if raw.is_empty():
		return null
	return bytes_to_var(raw)


## `d` as compact JSON, compressed (Babelteca's format: a guest loads it through
## the same path as a save). Only what JSON keeps survives (numbers become
## floats, keys strings).
static func pack_json(d: Dictionary, compression: int = FileAccess.COMPRESSION_ZSTD) -> PackedByteArray:
	return _pack(JSON.stringify(d, "", false).to_utf8_buffer(), compression)


## The Dictionary pack_json packed, or {} when `data` isn't a sound snapshot.
static func unpack_json(data: PackedByteArray, max_bytes: int = DEFAULT_MAX_SNAPSHOT_BYTES) -> Dictionary:
	var raw := _unpack(data, max_bytes)
	if raw.is_empty():
		return {}
	# An instance parse: a bad snapshot is refused without an engine error.
	var json := JSON.new()
	if json.parse(raw.get_string_from_utf8()) != OK:
		return {}
	var parsed: Variant = json.data
	return parsed if parsed is Dictionary else {}


## `data` cut into parts of at most `part` bytes (one empty part for empty
## data).
static func split(data: PackedByteArray, part: int = PART_BYTES_RELIABLE) -> Array[PackedByteArray]:
	var size := maxi(1, part)
	var out: Array[PackedByteArray] = []
	var at := 0
	while at < data.size():
		out.append(data.slice(at, at + size))
		at += size
	if out.is_empty():
		out.append(PackedByteArray())
	return out


static func _pack(raw: PackedByteArray, compression: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(HEADER_BYTES)
	out.encode_u32(0, raw.size())
	out.encode_u8(4, compression)
	if not raw.is_empty():
		out.append_array(raw.compress(compression))
	return out


static func _unpack(data: PackedByteArray, max_bytes: int) -> PackedByteArray:
	if data.size() <= HEADER_BYTES:
		return PackedByteArray()
	var size := data.decode_u32(0)
	var mode := data.decode_u8(4)
	if size == 0 or size > max_bytes or not mode in [FileAccess.COMPRESSION_FASTLZ, FileAccess.COMPRESSION_DEFLATE,
			FileAccess.COMPRESSION_ZSTD, FileAccess.COMPRESSION_GZIP]:
		return PackedByteArray()
	var raw := data.slice(HEADER_BYTES).decompress(size, mode)
	return raw if raw.size() == size else PackedByteArray()
