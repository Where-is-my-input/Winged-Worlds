extends WimiTestCase
## WimiSteamService without Steam (tests never start it), and the WimiFakeSteam
## test double's own shared "Steam". From Babelteca tests/test_net_protocol.gd
## (test_steam_stays_off_in_tests) and sTRAINded's FakeSteam.


## Stands in for GodotSteam's singleton behind a real WimiSteamService: it only
## notes what was asked, and the test gives Steam's answers itself.
class SilentSingleton extends RefCounted:
	const ME := 1001
	var joined: Array[int] = []
	var left: Array[int] = []

	func loggedOn() -> bool:
		return true

	func getSteamID() -> int:
		return ME

	func getLobbyOwner(_lobby_id: int) -> int:
		return 2002

	func joinLobby(lobby_id: int) -> void:
		joined.append(lobby_id)

	func leaveLobby(lobby_id: int) -> void:
		left.append(lobby_id)

	func run_callbacks() -> void:
		pass

	func clearRichPresence() -> void:
		pass

	func steamShutdown() -> void:
		pass


func after_each() -> void:
	WimiFakeSteam.reset_world()


func test_steam_stays_off_in_tests() -> void:
	check_ne(WimiSteamService.refusal_here(), "", "Steam never starts in a test run")
	check_eq(WimiSteamService.blocked_reason(false, false, false, false), "", "in a player's game it may")
	var config := WimiNetConfig.new()
	check_eq(WimiSteamService.blocked_reason(true, false, false, false, config), config.text("steam_off_opted_out"),
		"--no-steam turns it off")
	check_eq(WimiSteamService.blocked_reason(false, true, false, false, config), config.text("steam_off_server"),
		"a dedicated server")
	check_eq(WimiSteamService.blocked_reason(false, false, true, false, config), config.text("steam_off_headless"),
		"headless")
	check_eq(WimiSteamService.blocked_reason(false, false, true, true, config), config.text("steam_off_tests"),
		"a test run says so first")
	check_eq(WimiSteamService.init_steam(480), -1, "never initialized here")


func test_a_service_without_steam_says_no_to_everything() -> void:
	var service := WimiSteamService.new()
	add_node(service)
	service.start()
	check(not service.available(), "unavailable")
	check_ne(service.reason(), "", "and says why")
	check(not service.logged_on(), "not logged on")
	check_eq(service.persona_name(), "", "no name")
	check_eq(service.local_id(), 0, "no id")
	check_eq(service.persona_of(76561197960287930), "", "no one else's name")
	check(not service.is_friend(76561197960287930), "no friends")
	check_eq(service.game_language(), "", "no language")
	check_eq(service.lobby_data(5, "game"), "", "no lobby data")
	check_eq(service.lobby_owner(5), 0, "no owner")
	check(not service.is_lobby_member(5, 6), "no members")
	check(not service.open_invite_dialog(5), "no overlay")
	check(service.create_host_peer() == null, "no host peer")
	check(service.create_client_peer(5) == null, "no client peer")
	check_eq(service.peer_steam_id(null, 2), 0, "no Steam ID behind a peer")
	check_eq(service.peer_handle(null, 2), 0, "no handle")
	check(not service.init_text_filter(), "no text filter")
	check_eq(service.filter_text(2, 0, "hello"), "hello", "text passes unfiltered")
	service.set_presence({"status": "x"})
	service.clear_presence()
	service.set_lobby_data(5, "k", "v")
	service.leave_lobby(5)
	var failed := record_once(service.lobby_create_failed)
	var tag := service.create_lobby(true, 4)
	check_eq(tag, 1, "a tag is still handed out")
	check(await wait_until(func() -> bool: return not failed.is_empty()), "lobby_create_failed comes a frame later")
	if not failed.is_empty():
		check_eq(failed[0], [service.reason(), 1], "with the reason and the tag")
	var refused := record_once(service.lobby_enter_failed)
	service.join_lobby(77)
	check(await wait_until(func() -> bool: return not refused.is_empty()), "lobby_enter_failed comes")
	var listed := record_once(service.lobbies_listed)
	service.request_lobbies(true)
	check(await wait_until(func() -> bool: return not listed.is_empty()), "an empty list comes")
	if not listed.is_empty():
		check_eq(listed[0], [[]], "empty")


func test_a_lobby_joined_again_after_giving_up_is_news() -> void:
	var steam := SilentSingleton.new()
	var service := WimiSteamService.new()
	service._steam = steam
	add_node(service)
	var entered: Array = []
	service.lobby_entered.connect(func(lobby_id: int) -> void: entered.append([lobby_id]))
	service.join_lobby(77)
	service.leave_lobby(0)
	service.join_lobby(77)
	check_eq(steam.joined, [77, 77] as Array[int], "asked for twice")
	service._on_lobby_joined(77, 0, false, WimiSteamService.ENTER_SUCCESS)
	check_eq(entered, [[77]], "Steam's answer reaches who asked again")
	check_eq(steam.left, [] as Array[int], "and the lobby is kept")
	# The first request's own answer, should Steam give one to each.
	service._on_lobby_joined(77, 0, false, WimiSteamService.ENTER_SUCCESS)
	check_eq(entered, [[77]], "said once")
	check_eq(steam.left, [] as Array[int], "still in it")


func test_a_lobby_given_up_on_is_left_as_steam_answers() -> void:
	var steam := SilentSingleton.new()
	var service := WimiSteamService.new()
	service._steam = steam
	add_node(service)
	var entered: Array = []
	service.lobby_entered.connect(func(lobby_id: int) -> void: entered.append([lobby_id]))
	service.join_lobby(77)
	service.leave_lobby(0)
	service.join_lobby(78)
	service._on_lobby_joined(77, 0, false, WimiSteamService.ENTER_SUCCESS)
	check_eq([entered, steam.left], [[], [77] as Array[int]], "the one let go of is left, unsaid")
	service._on_lobby_joined(78, 0, false, WimiSteamService.ENTER_SUCCESS)
	check_eq(entered, [[78]], "the other is entered")


func test_launch_lobby_is_read_once() -> void:
	var service := WimiSteamService.new()
	add_node(service)
	check_eq(service.launch_lobby(), 0, "no +connect_lobby on a test's command line")
	check_eq(service.launch_lobby(), 0, "and never again")


func test_steam_ids_of_connection_identities() -> void:
	check_eq(WimiSteamService.steam_id_of_identity(76561197960287930), 76561197960287930, "a number")
	check_eq(WimiSteamService.steam_id_of_identity("steamid:76561197960287930"), 76561197960287930, "steamid:")
	check_eq(WimiSteamService.steam_id_of_identity("76561197960287930"), 76561197960287930, "digits")
	check_eq(WimiSteamService.steam_id_of_identity("ip:127.0.0.1:27015"), 0, "an address")
	check_eq(WimiSteamService.steam_id_of_identity(-5), 0, "negative")
	check_eq(WimiSteamService.steam_id_of_identity(null), 0, "nothing")
	check_eq(WimiSteamService.steam_id_of_identity("1".repeat(25)), 0, "too long")


func test_old_editor_dll_diagnosis_reads() -> void:
	# Whatever the machine, asking must not fail; the text names the fix.
	var old := WimiSteamService.old_editor_api()
	check(old or not old, "old_editor_api answers")
	check_has(WimiSteamService.plugin_diagnosis(), "steam_api64.dll", "the diagnosis names the DLL")
	var config := WimiNetConfig.new()
	config.texts = WimiNetTexts.PT_BR.duplicate()
	check_has(WimiSteamService.plugin_diagnosis(config), "O plugin não carregou", "in the game's words")
	var catalog := Translation.new()
	catalog.locale = TranslationServer.get_locale()
	catalog.add_message(String(WimiNetConfig.DEFAULT_TEXTS["steam_old_editor_dll"]), "translated %s")
	TranslationServer.add_translation(catalog)
	check_has(WimiSteamService.plugin_diagnosis(), "translated ", "or a translation's")
	TranslationServer.remove_translation(catalog)
	# The library ships no GodotSteam; a game that installs it may load it.
	if not FileAccess.file_exists("res://addons/godotsteam/godotsteam.gdextension"):
		check(not WimiSteamService.plugin_loaded(), "GodotSteam is not part of this project")


func test_fake_steam_shares_lobbies_between_fakes() -> void:
	var ana := WimiFakeSteam.new(1001, "Ana")
	var bob := WimiFakeSteam.new(2002, "Bob")
	add_node(ana)
	add_node(bob)
	check(ana.available() and ana.reason() == "", "a fake is up")
	var created := record_once(ana.lobby_created)
	var tag := ana.create_lobby(false, 2)
	check(await wait_until(func() -> bool: return not created.is_empty()), "the lobby is made a frame later")
	var lobby: int = created[0][0] if not created.is_empty() else 0
	check_eq(created[0][1] if not created.is_empty() else -1, tag, "under its tag")
	check_eq(ana.lobby_owner(lobby), 1001, "Ana owns it")
	ana.set_lobby_data(lobby, "game", "X")
	check_eq(bob.lobby_data(lobby, "game"), "X", "Bob reads its data")
	check_eq(bob.persona_of(1001), "Ana", "and Ana's name")
	var entered := record_once(bob.lobby_entered)
	bob.join_lobby(lobby)
	check(await wait_until(func() -> bool: return not entered.is_empty()), "Bob is let in")
	check(ana.is_lobby_member(lobby, 2002), "and is a member")
	var carl := WimiFakeSteam.new(3003, "Carl")
	add_node(carl)
	var full := record_once(carl.lobby_enter_failed)
	carl.join_lobby(lobby)
	check(await wait_until(func() -> bool: return not full.is_empty()), "Carl is turned away")
	if not full.is_empty():
		check_eq(full[0][1], WimiNetConfig.new().text("enter_full"), "a full lobby")
	var listed := record_once(carl.lobbies_listed)
	carl.request_lobbies(false)
	check(await wait_until(func() -> bool: return not listed.is_empty()), "a friends' search answers")
	if not listed.is_empty():
		var found: Array = listed[0][0]
		check(found.size() == 1 and bool((found[0] as Dictionary)["friend"]), "Ana's friends-only lobby, as a friend's")
	ana.leave_lobby(lobby)
	check_eq(bob.lobby_owner(lobby), 2002, "the owner leaving hands the lobby on")
	bob.leave_lobby(lobby)
	check_eq(bob.lobby_owner(lobby), 0, "the last one out ends it")


func test_fake_steam_filters_a_search() -> void:
	var finder := WimiFakeSteam.new(4004, "Finder")
	add_node(finder)
	WimiFakeSteam.add_lobby(1, {"code": "111222", "game": "A"})
	WimiFakeSteam.add_lobby(2, {"code": "333444", "game": "A"})
	WimiFakeSteam.add_lobby(3, {"code": "111222", "game": "A"}, true, false)
	var listed := record_once(finder.lobbies_listed)
	finder.request_lobbies(true, {"code": "111222"})
	check(await wait_until(func() -> bool: return not listed.is_empty()), "answered")
	if not listed.is_empty():
		check_eq((listed[0][0] as Array).size(), 1, "one joinable lobby has that code")
	check_eq(finder.searches, [[true, {"code": "111222"}]], "the search recorded")


## Records the first emission of `sig` (its arguments as an Array).
func record_once(sig: Signal) -> Array:
	var count := 0
	for s: Dictionary in sig.get_object().get_signal_list():
		if s["name"] == sig.get_name():
			count = (s["args"] as Array).size()
	var seen: Array = []
	sig.connect(func(a: Variant = null, b: Variant = null) -> void:
		if seen.is_empty():
			seen.append([a, b].slice(0, count)))
	return seen


## GodotSteam's side of the on-screen keyboard, with the names and arguments of
## GodotSteam 4.23.2 (ClassDB.class_get_method_list("Steam")).
class KeyboardSteam extends Object:
	signal gamepad_text_input_dismissed(submitted: bool, entered_text: String, app_id: int)

	var big_picture := false
	var shows := true
	var shown: Array = []

	func isSteamInBigPictureMode() -> bool:
		return big_picture

	func showGamepadTextInput(input_mode: int, line_input_mode: int, description: String, max_text: int, preset_text: String) -> bool:
		shown.append([input_mode, line_input_mode, description, max_text, preset_text])
		return shows


func test_the_on_screen_keyboard() -> void:
	var service := WimiSteamService.new()
	free_after(service) # kept out of the tree: this Steam has no callbacks to run
	var answers: Array = []
	var done := func(accepted: bool, text: String) -> void: answers.append([accepted, text])
	check(not service.has_gamepad_keyboard(), "no keyboard without Steam")
	check(not service.ask_text("Ana", "Name", 16, done), "so none is shown")
	var steam := free_after(KeyboardSteam.new()) as KeyboardSteam
	service.set("_steam", steam)
	if OS.get_environment("SteamDeck") != "1":
		check(not service.has_gamepad_keyboard(), "none over a desktop's window either")
	steam.big_picture = true
	check(service.in_big_picture() and service.has_gamepad_keyboard(), "Big Picture has one")
	check(service.ask_text("Ana", "Name", 5, done), "it is shown")
	check_eq(steam.shown, [[0, 0, "Name", 5, "Ana"]], "plain text, one line, titled, starting from what was there")
	check(not service.ask_text("x", "Other", 5, done), "one at a time")
	steam.gamepad_text_input_dismissed.emit(true, "someone else's", 12345)
	check_eq(answers.size(), 0, "another game's keyboard is not this one's answer")
	steam.gamepad_text_input_dismissed.emit(true, "Beatriz", 480)
	check_eq(answers, [[true, "Beatr"]], "what was typed comes back, no longer than asked")
	steam.gamepad_text_input_dismissed.emit(true, "again", 480)
	check_eq(answers.size(), 1, "once")
	answers.clear()
	check(service.ask_text("Ana", "Name", 0, done), "asked again")
	steam.gamepad_text_input_dismissed.emit(false, "", 480)
	check_eq(answers, [[false, ""]], "put away: a cancel, with nothing typed")
	steam.shows = false
	check(not service.ask_text("Ana", "Name", 16, done), "a Steam that won't show it says so")
	steam.shows = true
	check(service.ask_text("Ana", "Name", 16, done), "and it can be asked again")
	service.set("_steam", null)


func test_the_fake_keyboard() -> void:
	var fake := WimiFakeSteam.new()
	free_after(fake)
	var answers: Array = []
	var done := func(accepted: bool, text: String) -> void: answers.append([accepted, text])
	check(not fake.ask_text("", "Name", 16, done), "none unless the test gives it one")
	fake.big_picture = true
	check(fake.has_gamepad_keyboard() and fake.ask_text("Ana", "Name", 3, done), "Big Picture has one")
	check_eq(fake.asked_texts, [["Ana", "Name", 3]], "what was asked is recorded")
	fake.type_text("Beatriz")
	fake.big_picture = false
	fake.deck = true
	check(fake.ask_text("Ana", "Name", 0, done), "so does a Steam Deck")
	fake.type_text("", false)
	check_eq(answers, [[true, "Bea"], [false, ""]], "the answers are Steam's")
	fake.up = false
	check(not fake.has_gamepad_keyboard(), "none with Steam down")
