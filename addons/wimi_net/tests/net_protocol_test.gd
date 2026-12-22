extends WimiTestCase
## Pure parts of the session: the door's messages, snapshots (pack, split,
## reassemble, bomb guard), the rate limiter, player keys, payload sizes,
## command lines and config texts. Ported from Babelteca
## tests/test_net_protocol.gd, sTRAINded tests/unit/test_session.gd (keys and
## handshake) and test_payload_sizes.gd.


func test_join_request_round_trip() -> void:
	var data := WimiNetProtocol.encode_join(7, "Ana" + String.chr(0x200b) + " Lúcia", "abc123", {"algorithm": "v2"})
	var d := WimiNetProtocol.decode_join(data)
	check_eq(d.get("protocol"), 7, "protocol")
	check_eq(d.get("name"), "Ana Lúcia", "the name, cleaned of invisible characters")
	check_eq(d.get("key"), "abc123", "the key")
	check_eq((d.get("extra") as Dictionary).get("algorithm"), "v2", "the game's extra")
	check_eq(WimiNetProtocol.join_refusal(d, 7), "", "the same version comes in")
	check_eq(WimiNetProtocol.join_refusal(d, 8), WimiNetConfig.new().text("lobby_wrong_version"), "another version")


func test_join_request_fields_are_checked_one_by_one() -> void:
	var bad_key := WimiNetProtocol.decode_join(WimiNetProtocol.encode_join(4, "Bo", "../evil"))
	check_eq(bad_key.get("key"), "", "a key that isn't one is dropped, the rest kept")
	check_eq(bad_key.get("protocol"), 4, "the protocol kept")
	var text_protocol := WimiNetProtocol.decode_join(var_to_bytes({"kind": "join", "protocol": "4", "name": "x"}))
	check_eq(text_protocol.get("protocol"), -1, "a protocol that isn't a number is none")
	check_ne(WimiNetProtocol.join_refusal(text_protocol, 4), "", "and is refused")
	var odd := WimiNetProtocol.decode_join(var_to_bytes({"kind": "join", "protocol": 4, "name": 5, "key": 6, "extra": [1]}))
	check_eq(odd.get("name"), "", "a name that isn't text")
	check_eq(odd.get("key"), "", "a key that isn't text")
	check_eq(odd.get("extra"), {}, "extra that isn't a dictionary")


func test_malformed_handshake_is_ignored() -> void:
	check(WimiNetProtocol.decode_join(PackedByteArray()).is_empty(), "empty")
	check(WimiNetProtocol.decode_join(PackedByteArray([1, 2, 3, 4, 5, 6, 7])).is_empty(), "too short")
	check(WimiNetProtocol.decode_join(PackedByteArray([9, 9, 9, 9, 9, 9, 9, 9, 9, 9])).is_empty(), "garbage")
	check(WimiNetProtocol.decode_join(var_to_bytes({"protocol": 1})).is_empty(), "not a join")
	check(WimiNetProtocol.decode_join(var_to_bytes("abc123")).is_empty(), "a bare string")
	var big := var_to_bytes({"kind": "join", "protocol": 1, "name": "x".repeat(5000)})
	check(WimiNetProtocol.decode_join(big).is_empty(), "too big")
	check_ne(WimiNetProtocol.join_refusal({}, 1), "", "an unreadable request is refused")
	check(WimiNetProtocol.decode_reply(var_to_bytes([1, 2])).is_empty(), "a reply that isn't a dictionary")
	check(WimiNetProtocol.decode_reply(var_to_bytes({"kind": "other"})).is_empty(), "a reply of no kind")


func test_reply_round_trip() -> void:
	var w := WimiNetProtocol.decode_reply(WimiNetProtocol.encode_welcome("Borges", {"seed": 99, "time": 42.25}))
	check_eq(w.get("kind"), "welcome", "a welcome")
	check_eq(w.get("host"), "Borges", "the host's name")
	check_eq(w.get("extra"), {"seed": 99, "time": 42.25}, "the host's extra")
	var r := WimiNetProtocol.decode_reply(WimiNetProtocol.encode_refusal("The session is full."))
	check_eq(r.get("kind"), "refusal", "a refusal")
	check_eq(r.get("reason"), "The session is full.", "its reason")
	check_eq(WimiNetProtocol.decode_reply(WimiNetProtocol.encode_refusal("   ")).get("reason"),
		WimiNetConfig.new().text("host_refused"), "a blank reason has a fallback")
	check_eq(String(WimiNetProtocol.decode_reply(WimiNetProtocol.encode_refusal("x".repeat(500))).get("reason")).length(),
		200, "a long reason is cut")
	check(WimiNetProtocol.decode_reply(var_to_bytes({"kind": "refusal", "reason": 7})).get("reason") is String,
		"a reason that isn't text")


func test_snapshot_round_trip_and_split() -> void:
	var state := {"pp": 1234.5, "ids": PackedInt32Array([1, 2, 3]), "at": Vector3(1, 2, 3), "names": ["a", "b"],
		"nested": {7: "seven"}}
	var packed := WimiNetProtocol.pack_variant(state)
	check_eq(WimiNetProtocol.unpack_variant(packed), state, "a Variant snapshot round trip")
	var deflated := WimiNetProtocol.pack_variant(state, FileAccess.COMPRESSION_DEFLATE)
	check_eq(WimiNetProtocol.unpack_variant(deflated), state, "deflate too")
	var json := WimiNetProtocol.pack_json({"pp": 1.5, "rooms": [1, 2]})
	check_eq(WimiNetProtocol.unpack_json(json), {"pp": 1.5, "rooms": [1.0, 2.0]}, "a JSON snapshot round trip")
	var parts := WimiNetProtocol.split(packed, 7)
	var joined := PackedByteArray()
	for p in parts:
		check(p.size() <= 7, "a part within the size")
		joined.append_array(p)
	check_eq(joined, packed, "the parts make the snapshot again")
	check_eq(WimiNetProtocol.split(PackedByteArray()).size(), 1, "empty data is one part")


func test_corrupt_snapshot_is_refused() -> void:
	var packed := WimiNetProtocol.pack_variant({"pp": 1.0, "pad": "x".repeat(300)})
	check(WimiNetProtocol.unpack_variant(packed.slice(0, packed.size() - 3)) == null, "truncated")
	var huge := packed.duplicate()
	huge.encode_u32(0, WimiNetProtocol.DEFAULT_MAX_SNAPSHOT_BYTES + 1)
	check(WimiNetProtocol.unpack_variant(huge) == null, "a declared size over the limit")
	check(WimiNetProtocol.unpack_variant(packed, 16) == null, "a declared size over the caller's limit")
	var odd_mode := packed.duplicate()
	odd_mode.encode_u8(4, 77)
	check(WimiNetProtocol.unpack_variant(odd_mode) == null, "an unknown compression")
	check(WimiNetProtocol.unpack_variant(PackedByteArray([0, 0, 0, 0, 2])) == null, "too short")
	check(WimiNetProtocol.unpack_json(PackedByteArray([1, 2])).is_empty(), "JSON: too short")
	var not_json := WimiNetProtocol.pack_variant("not json")
	check(WimiNetProtocol.unpack_json(not_json).is_empty(), "JSON: not a dictionary")


func test_a_decompression_bomb_is_not_unpacked() -> void:
	# A megabyte of zeros packs to a few hundred bytes; with a 64 KB limit the
	# receiver refuses it before decompressing anything.
	var zeros := PackedByteArray()
	zeros.resize(1024 * 1024)
	var bomb := WimiNetProtocol.pack_variant(zeros)
	check(bomb.size() < 4096, "it packs small (%d bytes)" % bomb.size())
	check(WimiNetProtocol.unpack_variant(bomb, 64 * 1024) == null, "and is refused under a small limit")
	check_eq((WimiNetProtocol.unpack_variant(bomb) as PackedByteArray).size(), zeros.size(), "but fine under the default")


func test_assembler_puts_parts_back_in_any_order() -> void:
	var data := PackedByteArray()
	for i in 2500:
		data.append(i % 251)
	var parts := WimiNetProtocol.split(data, WimiNetProtocol.PART_BYTES_UNRELIABLE)
	check_eq(parts.size(), 3, "three parts of 900")
	var assembler := WimiSnapshotAssembler.new(64, WimiNetProtocol.PART_BYTES_UNRELIABLE)
	check(assembler.add(1, 2, 3, parts[2]).is_empty(), "not whole after one")
	check(assembler.add(1, 2, 3, parts[2]).is_empty(), "a part twice is dropped")
	check(assembler.add(1, 0, 4, parts[0]).is_empty(), "a part claiming another total is dropped")
	check(assembler.add(1, 0, 3, parts[0]).is_empty(), "not whole after two")
	var whole := assembler.add(1, 1, 3, parts[1])
	check_eq(whole, data, "whole after the last, in order")
	check_eq(assembler.pending(), 0, "nothing left pending")
	check(assembler.add(1, 0, 1, PackedByteArray([1])).is_empty(), "a completed id is not taken again")
	check(assembler.add(0, 0, 1, PackedByteArray([1])).is_empty(), "nor an older one")
	check(assembler.add(5, 0, 65, PackedByteArray([1])).is_empty(), "too many parts")
	check(assembler.add(5, 3, 3, PackedByteArray([1])).is_empty(), "an index past the total")
	var too_big := PackedByteArray()
	too_big.resize(901)
	check(assembler.add(5, 0, 2, too_big).is_empty(), "a part over the size")
	check(assembler.dropped >= 7, "every refusal counted (%d)" % assembler.dropped)


func test_assembler_drops_stale_snapshots() -> void:
	var assembler := WimiSnapshotAssembler.new(8, 100, 2)
	assembler.add(10, 0, 2, PackedByteArray([1]))
	assembler.add(11, 0, 2, PackedByteArray([2]))
	assembler.add(12, 0, 2, PackedByteArray([3]))
	check_eq(assembler.pending(), 2, "at most `keep` pieced together at once")
	check(assembler.add(10, 1, 2, PackedByteArray([9])).is_empty(), "the oldest was dropped")
	check_eq(assembler.add(12, 1, 2, PackedByteArray([4])), PackedByteArray([3, 4]), "the newest completes")
	check(assembler.add(11, 1, 2, PackedByteArray([5])).is_empty(), "an older one never completes after it")
	check_eq(assembler.pending(), 0, "older ones forgotten")


func test_rate_limiter_allows_a_burst_then_the_rate() -> void:
	var limiter := WimiRateLimiter.new(10.0, 5.0)
	var allowed := 0
	for i in 8:
		if limiter.allow(2, 1.0, 1000):
			allowed += 1
	check_eq(allowed, 5, "the burst")
	check(not limiter.allow(2, 1.0, 1050), "still dry 50 ms on")
	check(limiter.allow(2, 1.0, 1100), "a token back after 100 ms at 10/s")
	check(limiter.allow(3, 1.0, 1100), "another key has its own bucket")
	check(limiter.allow(2, 1.0, 100000) and limiter.tokens(2) <= 4.0, "refilled to the burst, never past it")
	limiter.forget(2)
	check_eq(limiter.tokens(2), 5.0, "forgotten: a full bucket")


func test_a_peer_is_filed_under_the_key_it_presents() -> void:
	var keys := WimiPlayerKeys.new()
	check_eq(keys.register(5, "abc"), "abc", "the key presented")
	check_eq(keys.key_of(5), "abc", "kept")
	check_eq(keys.key_of(6), "", "a peer that presented nothing has no key")
	check_eq(keys.peer_of("abc"), 5, "and back")


func test_two_peers_with_one_key_are_told_apart() -> void:
	# Two copies of the game on one machine share a profile, and so a key.
	var keys := WimiPlayerKeys.new()
	keys.register(5, "abc")
	check_eq(keys.register(6, "abc"), "abc#2", "the second")
	check_eq(keys.register(7, "abc"), "abc#3", "the third")
	check_eq(keys.register(5, "abc"), "abc", "re-presenting your own key is not a clash")
	keys.unregister(5)
	check_eq(keys.register(8, "abc"), "abc", "a key frees up when its peer leaves")


func test_an_unusable_key_gets_one_for_the_connection_only() -> void:
	var keys := WimiPlayerKeys.new()
	check_eq(keys.register(9, ""), "peer-9", "none")
	check_eq(keys.register(10, "../../x"), "peer-10", "a path")
	check_eq(keys.register(11, "abc#2"), "peer-11", "the #n suffix is the host's to hand out")
	check_eq(WimiPlayerKeys.steam_key(76561197960287930), "steam-76561197960287930", "a Steam player's key")
	check(WimiPlayerKeys.is_valid_key(WimiPlayerKeys.steam_key(76561197960287930)), "a key a save can hold")
	check(not WimiPlayerKeys.is_valid_key("x".repeat(65)), "too long")


func test_adopt_moves_an_address_players_entry_to_their_steam_key() -> void:
	var keys := WimiPlayerKeys.new()
	var saved := {"abc": {"x": 1}}
	check(keys.adopt(saved, "abc", "steam-42"), "moved")
	check_eq(saved, {"steam-42": {"x": 1}}, "under the Steam key now")


func test_adopt_never_overwrites_or_takes_what_isnt_its_to_take() -> void:
	var keys := WimiPlayerKeys.new()
	var saved := {"abc": {"x": 1}, "steam-42": {"x": 2}, "steam-7": {"x": 3}}
	check(not keys.adopt(saved, "abc", "steam-42"), "the Steam key already has an entry")
	check(not keys.adopt(saved, "steam-7", "steam-9"), "another Steam account's entry is never handed over")
	check(not keys.adopt(saved, "nobody", "steam-9"), "nothing saved under the old key")
	check(not keys.adopt(saved, "../evil", "steam-9"), "a key that isn't one")
	keys.register(3, "abc")
	check(not keys.adopt(saved, "abc", "steam-9"), "a key a connected player is using stays theirs")
	check_eq(saved.size(), 3, "nothing moved")


func test_payloads_fit_a_steam_message() -> void:
	# Over Steam every RPC is one message of at most 512 KB, where ENet would
	# have fragmented it: a full reliable snapshot part, with its RPC arguments,
	# must fit with room to spare.
	var part := PackedByteArray()
	part.resize(WimiNetProtocol.PART_BYTES_RELIABLE)
	var size := WimiNetProtocol.message_bytes([2147483647, 399, 400, part])
	check(size < WimiSteamService.MAX_MESSAGE_BYTES >> 1, "a full part fits in half a Steam message (%d bytes)" % size)
	var config := WimiNetConfig.new()
	var join := WimiNetProtocol.encode_join(1, "x".repeat(config.max_name_length), "k".repeat(64), {"a": 1})
	check(join.size() < config.max_auth_bytes, "a full join request fits the door (%d bytes)" % join.size())


func test_command_line() -> void:
	var none := WimiNetSession.parse_command_line(PackedStringArray(), 8910)
	check_eq(none["action"], "", "nothing asked")
	check_eq(none["port"], 8910, "the default port")
	var host := WimiNetSession.parse_command_line(PackedStringArray(["--host-lan", "--port=9000", "--name=Ana"]), 8910)
	check_eq([host["action"], host["port"], host["name"]], ["host", 9000, "Ana"], "host on a port, with a name")
	var join := WimiNetSession.parse_command_line(PackedStringArray(["--join-lan=192.168.0.10:9100", "--port=9000"]), 8910)
	check_eq([join["action"], join["address"], join["port"]], ["join", "192.168.0.10", 9100], "a join's own port wins")
	var bare := WimiNetSession.parse_command_line(PackedStringArray(["--join-lan=example.org"]), 8910)
	check_eq([bare["address"], bare["port"]], ["example.org", 8910], "a join without a port")
	var v6 := WimiNetSession.parse_command_line(PackedStringArray(["--join-lan=[::1]:9200"]), 8910)
	check_eq([v6["address"], v6["port"]], ["::1", 9200], "an IPv6 address in brackets")
	var server := WimiNetSession.parse_command_line(PackedStringArray(["--host-lan", "--server", "--port=9300", "--bind=10.0.0.2"]), 8910)
	check_eq([server["action"], server["port"], server["bind"]], ["server", 9300, "10.0.0.2"], "a dedicated server wins")
	var bad := WimiNetSession.parse_command_line(PackedStringArray(["--host-lan", "--port=99999"]), 8910)
	check_eq(bad["port"], 8910, "a port out of range is ignored")


func test_a_test_run_listens_on_this_pc_only() -> void:
	var game := PackedStringArray(["--path", ".", "--windowed"])
	check_eq(WimiNetSession.listen_address("", game, ""), "*", "a game listens on every network")
	check_eq(WimiNetSession.listen_address("", PackedStringArray(["--headless", "--script", "res://x.gd"]), ""), "127.0.0.1", "a script run, here only")
	check_eq(WimiNetSession.listen_address("", PackedStringArray(["-s", "res://x.gd"]), ""), "127.0.0.1", "with -s too")
	check_eq(WimiNetSession.listen_address("", game, "127.0.0.1"), "127.0.0.1", "a game a test runner started, here only")
	check_eq(WimiNetSession.listen_address("", game, "nonsense"), "*", "no address in the variable: as if it weren't set")
	check_eq(WimiNetSession.listen_address("*", PackedStringArray(["--script", "res://x.gd"]), "127.0.0.1"), "*", "what the game asks for wins")
	var asked := WimiNetSession.parse_command_line(PackedStringArray(["--server"]), 8910)
	check_eq(asked["bind"], "", "a server told no address leaves it to listen_address")
	check_eq(WimiNetSession.listen_address(), "127.0.0.1", "and this very run listens here only")


func test_config_texts() -> void:
	var config := WimiNetConfig.new()
	check_eq(config.text("session_full"), "The session is full.", "a default text")
	check_eq(config.text("cant_host_port", [9000, "busy"]), "Could not host on port 9000 (busy).", "formatted")
	config.texts["session_full"] = "Table full."
	check_eq(config.text("session_full"), "Table full.", "overridden")
	check_eq(config.text("no_such_key"), "no_such_key", "an unknown key reads as itself")
	check(WimiNetConfig.or_default(null) == WimiNetConfig.or_default(null), "one shared default")
	check(WimiNetConfig.or_default(config) == config, "a given config is used")


# --- Wire 1 (wimi_net 1.4): the guest's id, public data, older readers --------

func test_the_join_carries_the_wire_and_public_data() -> void:
	var d := WimiNetProtocol.decode_join(WimiNetProtocol.encode_join(7, "Ana", "", {}, {"offer": "pt", "want": "en"}))
	check_eq(d.get("wire"), WimiNetProtocol.WIRE, "what the joiner speaks")
	check_eq(d.get("info"), {"offer": "pt", "want": "en"}, "its public data")
	var old := WimiNetProtocol.decode_join(var_to_bytes({"kind": "join", "protocol": 7, "name": "Bo", "key": "", "extra": {}}))
	check_eq(old.get("wire"), 0, "a joiner from before 1.4 speaks wire 0")
	check_eq(old.get("info"), {}, "and has no public data")
	check_eq(old.get("protocol"), 7, "the rest reads as before")
	var odd := WimiNetProtocol.decode_join(var_to_bytes({"kind": "join", "protocol": 7, "wire": "9", "info": [1]}))
	check_eq([odd.get("wire"), odd.get("info")], [0, {}], "a wire that isn't a number, data that isn't a dictionary")


func test_the_welcome_tells_the_joiner_its_id() -> void:
	var w := WimiNetProtocol.decode_reply(WimiNetProtocol.encode_welcome("Borges", {"seed": 1}, 1234))
	check_eq(w.get("you"), 1234, "the id the host knows the joiner by")
	check_eq(w.get("wire"), WimiNetProtocol.WIRE, "what the host speaks")
	check_eq(w.get("extra"), {"seed": 1}, "the extra as before")
	var old := WimiNetProtocol.decode_reply(var_to_bytes({"kind": "welcome", "host": "Old", "extra": {}}))
	check_eq([old.get("you"), old.get("wire")], [0, 0], "a host from before 1.4 says neither")
	for bad: Variant in [1, 0, -5, "7", 2.5, 0x80000000]:
		var r := WimiNetProtocol.decode_reply(var_to_bytes({"kind": "welcome", "host": "H", "you": bad}))
		check_eq(r.get("you"), 0, "%s can't be a guest's id" % [bad])


func test_public_data_is_cleaned() -> void:
	var config := WimiNetConfig.new()
	var raw := {"offer": " pt" + String.chr(0x202e), "n": 3, "ok": true, "f": 0.5, &"sn": &"x",
		"list": ["a", 2, Vector2.ONE], "deep": {"one": {"two": {"three": 1}}},
		"pos": Vector2(1, 2), 5: "number key", "": "empty key", "k".repeat(40): "long key",
		"inf": INF, "obj": RefCounted.new()}
	var kept: Variant = WimiNetProtocol.clean_info(raw, config)
	check(kept is Dictionary, "kept")
	if kept is Dictionary:
		var d: Dictionary = kept
		check_eq(d.get("offer"), "pt", "text cleaned like a name")
		check_eq([d.get("n"), d.get("ok"), d.get("f"), d.get("sn")], [3, true, 0.5, "x"], "plain values kept")
		check_eq(d.get("list"), ["a", 2], "a list of plain values, the rest left out")
		check_eq(d.get("deep"), {"one": {}}, "nothing deeper than INFO_MAX_DEPTH")
		for gone: Variant in ["pos", 5, "", "k".repeat(40), "inf", "obj"]:
			check(not d.has(gone), "%s left out" % [gone])
	check_eq(WimiNetProtocol.clean_info({"t": "x".repeat(500)}, config), {"t": "x".repeat(config.max_info_text)},
		"long text is cut to max_info_text")
	var big := {}
	for i in 60:
		big["key%d" % i] = "value%d" % i
	check_eq(WimiNetProtocol.clean_info(big, config), null, "over max_info_bytes: refused whole")
	check_eq(WimiNetProtocol.clean_info("pt", config), null, "not a dictionary: refused")
	check_eq(WimiNetProtocol.clean_info({}, config), {}, "none is fine")


## Wimi_net 1.3's _receive_roster loop, word for word but for its signals: what
## a guest from before 1.4 keeps of a roster.
func _roster_as_1_3_reads_it(names: Dictionary) -> Dictionary:
	var fresh := {}
	for raw_id: Variant in names:
		if typeof(raw_id) != TYPE_INT or int(raw_id) <= 0 or fresh.size() >= 256:
			continue
		fresh[int(raw_id)] = {"name": WimiNetProtocol.clean_name(names[raw_id])}
	return fresh


func test_a_guest_from_before_reads_the_new_roster_as_it_always_did() -> void:
	var roster := {1: "Ana", 5: "Bob", "info": {1: {"offer": "pt"}}, "ping": {5: 40}}
	check_eq(_roster_as_1_3_reads_it(roster), {1: {"name": "Ana"}, 5: {"name": "Bob"}},
		"names only: the text keys are skipped")
