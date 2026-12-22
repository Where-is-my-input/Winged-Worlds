extends WimiTestCase
## WimiNetTexts: every table has a text for each of WimiNetConfig's keys and
## nothing else, with the same placeholders in the same order (so text()'s
## formatting never breaks), and reads through WimiNetConfig.text() as a game
## would use it.

## A placeholder as text() formats them: %s, %d, %5.2f, %%...
const PLACEHOLDER := "%[-+ 0#]*[0-9]*(?:\\.[0-9]+)?[a-zA-Z%]"


func test_pt_br_has_every_key_and_nothing_else() -> void:
	_check_table(WimiNetTexts.PT_BR, "PT_BR")


func test_pt_br_keeps_every_placeholder_in_order() -> void:
	var pattern := RegEx.create_from_string(PLACEHOLDER)
	var with_args := 0
	for key: String in WimiNetConfig.DEFAULT_TEXTS:
		var english := _placeholders(pattern, String(WimiNetConfig.DEFAULT_TEXTS[key]))
		check_eq(_placeholders(pattern, String(WimiNetTexts.PT_BR.get(key, ""))), english, "PT_BR %s has the English placeholders" % key)
		with_args += 1 if not english.is_empty() else 0
	check(with_args >= 8, "the check sees the texts with placeholders (%d)" % with_args)


func test_a_game_reads_a_table_through_its_config() -> void:
	var config := WimiNetConfig.new()
	config.texts = WimiNetTexts.PT_BR.duplicate()
	check_eq(config.text("session_full"), "A sessão está cheia.", "a text in Portuguese")
	check_eq(config.text("cant_host_port", [9000, "ocupada"]), "Não foi possível hospedar na porta 9000 (ocupada).", "formatted")
	check_eq(config.text("describe_hosting", ["rede local", 2, 4]), "Hospedando · rede local · 2/4 jogadores", "three placeholders")
	config.texts = WimiNetTexts.PT_BR.merged({"session_full": "O bar está cheio."}, true)
	check_eq(config.text("session_full"), "O bar está cheio.", "a game's own words over one key")
	check_eq(config.text("host_ended"), "O host encerrou a sessão.", "the rest from the table")
	check(WimiNetTexts.PT_BR.is_read_only(), "the table itself stays as shipped")


func _check_table(table: Dictionary, label: String) -> void:
	for key: String in WimiNetConfig.DEFAULT_TEXTS:
		var text: Variant = table.get(key)
		check(text is String and not (text as String).strip_edges().is_empty(), "%s has a text for %s" % [label, key])
	for key: Variant in table:
		check(WimiNetConfig.DEFAULT_TEXTS.has(key), "%s's %s is one of WimiNetConfig's keys" % [label, key])
	check_eq(table.size(), WimiNetConfig.DEFAULT_TEXTS.size(), "%s has as many texts as the defaults" % label)


func _placeholders(pattern: RegEx, text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for m in pattern.search_all(text):
		out.append(m.get_string())
	return out
