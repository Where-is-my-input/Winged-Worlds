extends "net_case.gd"
## wimi_net 1.5: a refusal travels with its text key and values, so the guest
## words it in its own texts or translations (its own language), and with
## config.prefer_typed_name the name a player typed is the one shown, over
## Steam too. From Understand's N13, whose refusals were already messages
## translated on the guest's screen and whose players are shown by the name
## they typed.


## A session on a fake Steam that answers, its "Steam" peers ENet on `port`.
func _steam_side(label: String, steam_id: int, persona: String, port: int = 0,
		config: WimiNetConfig = null, typed: String = "") -> WimiNetSession:
	var fake := WimiFakeSteam.new(steam_id, persona)
	fake.peer_port = port
	var prepare := func(net: WimiNetSession) -> void:
		net.fallback_name = typed
		net.use_steam_service(fake)
	return make_side(label, config, prepare)


# --- Texts ---------------------------------------------------------------------

func test_fill_puts_values_in_either_style_and_never_fails() -> void:
	var errors := WimiErrorLog.new()
	errors.include_engine_errors = true
	OS.add_logger(errors)
	check_eq(WimiNetConfig.fill("Port %d (%s).", [9, "busy"]), "Port 9 (busy).", "printf style")
	check_eq(WimiNetConfig.fill("Versões (host {0}, você {1}).", [5, 4]), "Versões (host 5, você 4).",
		"{0} style, as a game's translation table may have it")
	check_eq(WimiNetConfig.fill("{1} before {0}", ["a", "b"]), "b before a", "in any order")
	check_eq(WimiNetConfig.fill("No placeholders.", [5, 4]), "No placeholders.", "values with nowhere to go")
	check_eq(WimiNetConfig.fill("Port %d.", ["abc"]), "Port %d.", "a value of the wrong kind: left as it is")
	check_eq(WimiNetConfig.fill("%d and %d", [1]), "%d and %d", "too few values: left as it is")
	check_eq(WimiNetConfig.fill("100%% sure, %s", ["yes"]), "100% sure, yes", "%% is not a placeholder")
	check_eq(WimiNetConfig.fill("%.1f m", [2.5]), "2.5 m", "precision")
	check_eq(WimiNetConfig.fill("%*d", [3, 4]), "%*d", "a * width is not formatted")
	check_eq(WimiNetConfig.fill("Plain %s", []), "Plain %s", "no values: the template")
	OS.remove_logger(errors)
	check_eq(errors.take(), PackedStringArray(), "no formatting error, whatever the values")
	var config := WimiNetConfig.new()
	config.texts["mine"] = "Mine is {0}."
	check_eq(config.text("mine", [7]), "Mine is 7.", "text() fills a game's {0} too")
	check_eq(config.text("cant_host_port", [9000, "busy"]), "Could not host on port 9000 (busy).",
		"and the module's own as before")


func test_has_text_knows_texts_defaults_and_translations() -> void:
	var config := WimiNetConfig.new()
	config.texts["only_mine"] = "Mine."
	check(config.has_text("session_full"), "a default text")
	check(config.has_text("only_mine"), "a game's text")
	check(not config.has_text("nobody.knows.this"), "an unknown key")
	check(not config.has_text(""), "no key")
	var catalog := Translation.new()
	catalog.locale = TranslationServer.get_locale()
	catalog.add_message("game.refusal_known", "A known refusal.")
	TranslationServer.add_translation(catalog)
	check(config.has_text("game.refusal_known"), "a key of a translation loaded here")
	check_eq(config.text("game.refusal_known"), "A known refusal.", "read through it")
	TranslationServer.remove_translation(catalog)
	check(not config.has_text("game.refusal_known"), "gone with the translation")


func test_wrong_protocol_reads_a_games_older_key() -> void:
	var config := WimiNetConfig.new()
	check_eq(config.text("wrong_protocol", [2, 1]), config.text("lobby_wrong_version"), "the same default words")
	config.texts["lobby_wrong_version"] = "Outra versão."
	check_eq(config.text("wrong_protocol", [2, 1]), "Outra versão.", "a game that only words the older key")
	config.texts["wrong_protocol"] = "Outra versão (host %d, você %d)."
	check_eq(config.text("wrong_protocol", [2, 1]), "Outra versão (host 2, você 1).", "its own key first")


# --- The refusal on the wire ---------------------------------------------------------

func test_a_refusal_carries_its_key_and_values() -> void:
	var bytes := WimiNetProtocol.encode_refusal("Full.", "session_full", [2, "Ana", 1.5, Vector2(1, 2),
		"x".repeat(100), INF])
	var r := WimiNetProtocol.decode_reply(bytes)
	check_eq(r.get("kind"), "refusal", "a refusal")
	check_eq(r.get("reason"), "Full.", "the host's words")
	check_eq(r.get("key"), "session_full", "its key")
	var values: Array = r.get("values", [])
	check_eq(values.size(), 6, "every value keeps its place")
	if values.size() == 6:
		check_eq(values.slice(0, 4), [2, "Ana", 1.5, ""], "numbers and text; anything else reads empty")
		check_eq(String(values[4]).length(), WimiNetProtocol.MAX_VALUE_TEXT, "long text is cut")
		check_eq(values[5], "", "a number that isn't finite reads empty")
	var many: Array = []
	for i in 20:
		many.append(i)
	var capped: Array = WimiNetProtocol.decode_reply(WimiNetProtocol.encode_refusal("x", "k", many)).get("values", [])
	check_eq(capped.size(), WimiNetProtocol.MAX_VALUES, "at most MAX_VALUES")


func test_a_refusal_key_must_be_plain() -> void:
	for bad: Variant in ["has space", "a/b", "", "k".repeat(WimiNetProtocol.MAX_KEY + 1), 7, "ação"]:
		var raw := var_to_bytes({"kind": "refusal", "reason": "No.", "key": bad, "values": [1]})
		var r := WimiNetProtocol.decode_reply(raw)
		check_eq(r.get("key"), "", "%s is no key" % [bad])
		check_eq(r.get("values"), [], "and brings no values")
		check_eq(r.get("reason"), "No.", "the host's words stay")
	check_eq(WimiNetProtocol.clean_key("net.game_started-2_b"), "net.game_started-2_b", "letters, digits, . _ -")
	var old := WimiNetProtocol.decode_reply(WimiNetProtocol.encode_refusal("Old words."))
	check_eq([old.get("key"), old.get("values")], ["", []], "a refusal with no key (as before 1.5)")
	var odd := WimiNetProtocol.decode_reply(var_to_bytes({"kind": "refusal", "reason": "x", "key": "k", "values": "no"}))
	check_eq(odd.get("values"), [], "values that aren't a list read as none")


func test_join_refusal_message() -> void:
	var request := WimiNetProtocol.decode_join(WimiNetProtocol.encode_join(4, "Ana"))
	check_eq(WimiNetProtocol.join_refusal_message(request, 4), [], "the same version comes in")
	check_eq(WimiNetProtocol.join_refusal_message(request, 5), ["wrong_protocol", 5, 4], "the host's, then the joiner's")
	check_eq(WimiNetProtocol.join_refusal_message({}, 5), ["request_unreadable"], "an unreadable request")


# --- Refusals between two sessions --------------------------------------------------

func _refused_by(host_texts: Dictionary, guest_texts: Dictionary, validator: Callable,
		host_protocol: int = 7, guest_protocol: int = 7) -> Array:
	var host_config := make_config(host_protocol)
	host_config.texts = host_texts
	var guest_config := make_config(guest_protocol)
	guest_config.texts = guest_texts
	var port := free_port()
	var host := make_side("RefHost", host_config)
	host.join_validator = validator
	host.host_lan(port, "127.0.0.1")
	var guest := make_side("RefGuest", guest_config)
	var failed := record(guest.connection_failed)
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the guest was told")
	check_eq(host.players.size(), 1, "and is not in")
	return [failed[0][0] if not failed.is_empty() else "", guest.refusal_key, guest.refusal_values]


func test_a_games_refusal_reads_in_the_guests_own_words() -> void:
	var no_room := func(_peer_id: int, request: Dictionary) -> Variant:
		return ["no_room", String(request["name"])]
	var got := await _refused_by({"no_room": "No room for %s."}, {"no_room": "Sem lugar para %s."}, no_room)
	check_eq(got[0], "Sem lugar para RefGuest.", "in the guest's words, with the host's values")
	check_eq(got[1], "no_room", "its key")
	check_eq(got[2], ["RefGuest"], "its values")


func test_a_refusal_the_guest_has_no_words_for_reads_in_the_hosts() -> void:
	var no_room := func(_peer_id: int, _request: Dictionary) -> Variant:
		return ["no_room", 3]
	var got := await _refused_by({"no_room": "No room (%d)."}, {}, no_room)
	check_eq(got[0], "No room (3).", "the host's words")
	check_eq(got[1], "no_room", "the key is still there for the game")


func test_a_plain_text_refusal_has_no_key() -> void:
	var plain := func(_peer_id: int, _request: Dictionary) -> Variant:
		return "Go away."
	var got := await _refused_by({}, {}, plain)
	check_eq(got[0], "Go away.", "the host's text, as before 1.5")
	check_eq([got[1], got[2]], ["", []], "no key, no values")


func test_another_version_reads_in_the_guests_words_with_both_versions() -> void:
	var got := await _refused_by({}, {"wrong_protocol": "Outra versão (host {0}, você {1})."}, Callable(), 7, 8)
	check_eq(got[0], "Outra versão (host 7, você 8).", "the guest's words, the host's version first")
	check_eq(got[1], "wrong_protocol", "its key")
	check_eq(got[2], [7, 8], "both versions")


func test_a_full_session_reads_in_the_guests_words() -> void:
	var host_config := make_config()
	host_config.max_players = 1
	var port := free_port()
	var host := make_side("FullHost", host_config)
	host.host_lan(port, "127.0.0.1")
	var guest_config := make_config()
	guest_config.texts = WimiNetTexts.PT_BR.duplicate()
	var guest := make_side("FullGuest", guest_config)
	var failed := record(guest.connection_failed)
	guest.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the guest was told")
	if not failed.is_empty():
		check_eq(failed[0][0], WimiNetTexts.PT_BR["session_full"], "in Portuguese, though the host is English")
	check_eq(guest.refusal_key, "session_full", "its key")
	guest.join_lan("127.0.0.1", free_port())
	check_eq(guest.refusal_key, "", "cleared by the next join")
	guest.leave_session()


# --- The typed name -----------------------------------------------------------------

func test_typed_names_are_kept_over_steam() -> void:
	var config := make_config()
	config.prefer_typed_name = true
	var port := free_port()
	var host := _steam_side("TypedHost", 1001, "Ana Steam", port, config, "Ana Typed")
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "the host is in its lobby")
	check_eq(host.name_of(1), "Ana Typed", "the host is shown by the name it typed")
	check_eq(host.steam.lobby_data(host.steam_lobby, WimiSteamLobbies.KEY_HOST), "Ana Typed", "on its lobby too")
	var guest := _steam_side("TypedGuest", 2002, "Bob Steam", 0, config, "  Bob Typed  ")
	guest.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return guest.is_guest() and guest.players.size() == 2), "the guest is in")
	var guest_id := guest.my_id()
	check_eq(host.name_of(guest_id), "Bob Typed", "the guest by the name it typed, cleaned")
	check_eq(guest.name_of(guest_id), "Bob Typed", "on its own screen too")
	check_eq(guest.name_of(1), "Ana Typed", "and the host's")
	check_eq(host.player_key_of(guest_id), "steam-2002", "still filed under its Steam ID")


func test_with_no_typed_name_the_steam_name_is_shown() -> void:
	var config := make_config()
	config.prefer_typed_name = true
	var port := free_port()
	var host := _steam_side("BlankHost", 1001, "Ana Steam", port, config, "")
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "the host is in its lobby")
	check_eq(host.name_of(1), "Ana Steam", "a made-up name doesn't count as typed")
	var guest := _steam_side("BlankGuest", 2002, "Bob Steam", 0, config, "")
	guest.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return host.players.size() == 2), "the guest is in")
	check_eq(host.name_of(guest.my_id()), "Bob Steam", "the guest's Steam name")
	var off := make_config()
	var plain := _steam_side("OffSide", 3003, "Cy Steam", 0, off, "Cy Typed")
	check_eq(plain.local_name(), "Cy Steam", "off (the default): Steam's name as before")
	(plain.steam as WimiFakeSteam).up = false
	check_eq(plain.local_name(), "Cy Typed", "and the typed one without Steam")


func test_two_typed_names_alike_are_told_apart() -> void:
	var config := make_config()
	config.prefer_typed_name = true
	var port := free_port()
	var host := _steam_side("TwinHost", 1001, "Host Steam", port, config, "Twin")
	host.host_steam(false)
	check(await wait_until(func() -> bool: return host.is_steam_session()), "the host is in its lobby")
	var guest := _steam_side("TwinGuest", 2002, "Guest Steam", 0, config, "Twin")
	guest.join_steam(host.steam_lobby)
	check(await wait_until(func() -> bool: return host.players.size() == 2), "the guest is in")
	check_eq(host.name_of(guest.my_id()), "Twin (2)", "made unique, as any name")
