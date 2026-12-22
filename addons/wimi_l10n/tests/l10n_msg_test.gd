extends WimiTestCase
## WimiMsg: one message reads in each machine's language, names and numbers in it as they
## are, and what isn't a message never shows nor raises an error.

var _languages: Array[Translation] = []
var _locale := ""


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	_add("pt", {"%s restarted the room": "%s reiniciou a sala", "Only %s can pick up: %s": "Só %s pode pegar: %s", "Carrot": "Cenoura",
		"{0} gives {1} a hand": "{1} recebe ajuda de {0}", "Press {interact}": "Aperte {interact}", "%d%% of %s": "%d%% de %s"})
	TranslationServer.set_locale("pt")


func after_each() -> void:
	for language in _languages:
		TranslationServer.remove_translation(language)
	_languages.clear()
	TranslationServer.set_locale(_locale)


func _add(locale: String, texts: Dictionary) -> void:
	var language := Translation.new()
	language.locale = locale
	for key: String in texts:
		language.add_message(key, texts[key])
	TranslationServer.add_translation(language)
	_languages.append(language)


func test_each_machine_reads_it_in_its_own_language() -> void:
	var sent := WimiMsg.make("Only %s can pick up: %s", ["A", WimiMsg.make("Carrot")])
	check(WimiMsg.is_valid(sent), "it may travel")
	# As an RPC hands it over.
	var arrived: Variant = bytes_to_var(var_to_bytes(sent))
	check_eq(WimiMsg.text(arrived), "Só A pode pegar: Cenoura", "with the message in it translated too")
	TranslationServer.set_locale("en")
	check_eq(WimiMsg.text(arrived), "Only A can pick up: Carrot", "and in English")


func test_names_go_in_as_they_are() -> void:
	check_eq(WimiMsg.text(["%s restarted the room", "Carrot"]), "Carrot reiniciou a sala", "a player called Carrot isn't translated")
	check_eq(WimiMsg.text(["Only %s can pick up: %s", "%s", "100%"]), "Só %s pode pegar: 100%", "nor read as a format")
	check_eq(WimiMsg.text(["{0} gives {1} a hand", "{1}", "Bob"]), "Bob recebe ajuda de {1}", "nor as a slot, in whatever order")


func test_the_values_of_a_text() -> void:
	check_eq(WimiMsg.text(["%d%% of %s", 40, ["Carrot"]]), "40% de Cenoura", "numbers and a percent sign")
	check_eq(WimiMsg.fill("%.1f s, %03d, %5s|", [2.25, 7, "ab"]), "%.1f s, 007,    ab|" % 2.25, "formatted")
	check_eq(WimiMsg.fill("%d wins", ["many"]), "many wins", "a value of another kind is no error")
	check_eq(WimiMsg.fill("%s and %s", ["one"]), "one and %s", "a value missing")
	check_eq(WimiMsg.fill("{0}, {5}", ["one"]), "one, {5}", "a slot missing")
	check_eq(WimiMsg.fill("{0} is 50% done", ["Ana"]), "Ana is 50% done", "a text with slots keeps its percent signs")
	check_eq(WimiMsg.fill("50% off", []), "50% off", "so does one without values")


func test_a_key_alone_and_an_unknown_one() -> void:
	check_eq(WimiMsg.text("Carrot"), "Cenoura", "a key by itself")
	check_eq(WimiMsg.text(["Potato"]), "Potato", "one nobody translated")


func test_names_of_the_game() -> void:
	var buttons := func(action: String) -> String: return "[E]" if action == "interact" else ""
	check_eq(WimiMsg.text("Press {interact}", buttons), "Aperte [E]", "a name the game knows")
	check_eq(WimiMsg.fill("{jump} {0}", ["{interact}"], buttons), "{jump} {interact}", "one it doesn't, and one a player typed")
	check_eq(WimiMsg.text("Press {interact}"), "Aperte {interact}", "nobody asked")


func test_what_is_no_message() -> void:
	for nothing: Variant in [null, 3, [], [3], [""], "", {"a": 1}]:
		check_eq(WimiMsg.text(nothing), "", "%s shows nothing" % [nothing])
		check(not WimiMsg.is_valid(nothing), "%s is refused" % [nothing])
	check(not WimiMsg.is_valid("Carrot"), "a String alone, from another machine")
	check(not WimiMsg.is_valid(["Carrot", Vector3.ZERO]) and not WimiMsg.is_valid(["Carrot", {"a": 1}]) and not WimiMsg.is_valid(["Carrot", null]), "values of other kinds")
	var long: Array = ["Carrot"]
	for i in WimiMsg.MAX_VALUES:
		long.append(i)
	check(WimiMsg.is_valid(long), "as many values as there may be")
	long.append("one more")
	check(not WimiMsg.is_valid(long), "too many")
	check(not WimiMsg.is_valid(["Carrot", "x".repeat(WimiMsg.MAX_LENGTH + 1)]), "too long")
	var deep: Array = ["Carrot"]
	for i in WimiMsg.MAX_DEPTH + 1:
		deep = ["%s", deep]
	check(not WimiMsg.is_valid(deep), "too deep")
	check_eq(WimiMsg.text(deep), "", "and it shows nothing")


func test_the_scan_knows_its_keys() -> void:
	var scan := WimiL10nScan.new(WimiL10nConfig.new())
	scan.scan_script("func f() -> void:\n\tsend(WimiMsg.make(\"The room starts again\", [who]))\n", "made.gd")
	check(scan.entries.has("The room starts again"), "the text of make() goes to the template: %s" % [scan.entries.keys()])
	check_eq(scan.untranslated, PackedStringArray(), "and isn't listed as untranslated")
