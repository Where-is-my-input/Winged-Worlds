extends WimiTestCase
## The template a scan gives, the .po files beside it, and the tool that writes both.

const PO := """msgid ""
msgstr ""
"Language: pt_BR\\n"
"Plural-Forms: nplurals=2; plural=(n > 1);\\n"

#: old.gd
msgid "Join"
msgstr "Entrar"

msgid "Gone"
msgstr "Sumiu"

#, fuzzy
msgid "%d lobby"
msgid_plural "%d lobbies"
msgstr[0] "%d sala"
msgstr[1] "%d salas"

msgctxt "a door"
msgid "Open"
msgstr "Abrir"
"""


func _entries(source: String) -> Dictionary:
	var scan := WimiL10nScan.new()
	scan.scan_script(source, "a.gd")
	return scan.entries


func _template() -> Dictionary:
	return _entries("tr(\"Join\")\ntr(\"Say \\\"hi\\\"\\nto all\")\ntr_n(\"%d lobby\", \"%d lobbies\", n)\ntr(\"Open\", \"a door\")\ntr(\"%s beat %s\")\n")


func test_a_template_reads_back() -> void:
	var entries := _template()
	var text := WimiL10nCatalog.pot_text(entries, "My \"Game\"")
	var back := WimiL10nCatalog.parse(text)
	check_eq(WimiL10nCatalog.template_changes(back, entries), {"added": PackedStringArray(), "gone": PackedStringArray()}, "the same texts")
	check_eq(back.keys().slice(1), entries.keys(), "in the same order, after the header")
	check(text.contains("#: a.gd\nmsgid \"Join\""), "with the file each is in, and no line number")


func test_an_old_template_shows() -> void:
	var template := WimiL10nCatalog.parse(WimiL10nCatalog.pot_text(_template(), "Game"))
	var now := _entries("tr(\"Join\")\ntr(\"New one\")\ntr(\"%d lobby\")\ntr(\"Open\", \"a door\")\ntr(\"%s beat %s\")\n")
	var changes := WimiL10nCatalog.template_changes(template, now)
	check_eq(changes["added"], PackedStringArray(["New one", "%d lobby"]), "added, or with another plural")
	check_eq(changes["gone"], PackedStringArray(["Say \"hi\"\nto all"]), "gone")


func test_a_po_is_read() -> void:
	var catalog := WimiL10nCatalog.parse(PO)
	check_eq(catalog["Join"]["str"], "Entrar", "a text")
	check_eq(catalog["%d lobby"]["plurals"], PackedStringArray(["%d sala", "%d salas"]), "plurals")
	check(catalog["%d lobby"]["fuzzy"], "marked fuzzy")
	check(not catalog[WimiL10nCatalog.message_id("Open", "a door")]["fuzzy"], "only that one")


func test_a_po_is_brought_in_line() -> void:
	var template := WimiL10nCatalog.parse(WimiL10nCatalog.pot_text(_template(), "Game"))
	var updated := WimiL10nCatalog.parse(WimiL10nCatalog.updated_po(template, WimiL10nCatalog.parse(PO)))
	check_eq(updated.keys(), template.keys(), "the template's texts, in its order")
	check_eq(updated["Join"]["str"], "Entrar", "keeping what was translated")
	check_eq(updated["%s beat %s"]["str"], "", "the new ones empty")
	check_eq(updated["%d lobby"]["plurals"], PackedStringArray(["%d sala", "%d salas"]), "the plurals")
	check(updated["%d lobby"]["fuzzy"], "still fuzzy")
	check(String(updated[""]["str"]).contains("plural=(n > 1)"), "and the header")


func test_notes_go_to_the_translators() -> void:
	var entries := _entries("tr(\"Open\") # l10n: a door\ntr(\"Join\") # l10n: a button\ntr(\"Gone\")\n")
	var text := WimiL10nCatalog.pot_text(entries, "Game")
	check(text.contains("#. a door\n#: a.gd\nmsgid \"Open\""), "above the text in the template")
	var template := WimiL10nCatalog.parse(text)
	var updated := WimiL10nCatalog.parse(WimiL10nCatalog.updated_po(template, WimiL10nCatalog.parse(PO)))
	for catalog: Dictionary in [template, updated]:
		var notes := ["Open", "Join", "Gone"].map(func(key: String) -> Array: return Array(catalog[key]["notes"] as PackedStringArray))
		check_eq(notes, [["a door"], ["a button"], []], "and read back, from a .po too")
	check_eq(updated["Join"]["str"], "Entrar", "beside its translation")


func test_wrong_translations() -> void:
	var template := WimiL10nCatalog.parse(WimiL10nCatalog.pot_text(_template(), "Game"))
	var catalog := WimiL10nCatalog.parse(WimiL10nCatalog.updated_po(template, WimiL10nCatalog.parse(PO)))
	var found := WimiL10nCatalog.check(template, catalog)
	check_eq(found["missing"], PackedStringArray(["Say \"hi\"\nto all", "%d lobby", "%s beat %s"]), "empty or fuzzy ones are missing")
	check_eq(found["bad"], PackedStringArray(), "none is wrong")
	catalog["%s beat %s"]["str"] = "%s venceu"
	check_eq((WimiL10nCatalog.check(template, catalog)["bad"] as PackedStringArray).size(), 1, "one without a format of the English is")


func test_placeholders() -> void:
	check_eq(WimiL10nCatalog.placeholders("%s has %02d of 100%% [b]{thing}[/b]"), PackedStringArray(["%s", "%02d", "%%", "[/b]", "[b]", "{thing}"]), "each kind")
	check_eq(WimiL10nCatalog.placeholders("+50% faster"), PackedStringArray(), "a plain % is none")


# --- the tool -------------------------------------------------------------------------

func test_the_tool_writes_then_checks() -> void:
	var dir := temp_dir()
	_write(dir.path_join("src/hud.gd"), "label.text = tr(\"Join\")\n")
	_write(dir.path_join("config.gd"), "extends WimiL10nConfig\n\n\nfunc _init() -> void:\n\ttemplate_path = \"%s\"\n\tcatalog_dir = \"%s\"\n\tscript_dirs = PackedStringArray([\"%s\"])\n\tscene_dirs = script_dirs\n"
		% [dir.path_join("locale/game.pot"), dir.path_join("locale"), dir.path_join("src")])
	_write(dir.path_join("locale/pt_BR.po"), PO)
	var tool := load("res://addons/wimi_l10n/extract.gd") as GDScript
	var config := "--config=" + dir.path_join("config.gd")
	check_eq(tool.call("run", PackedStringArray([config, "--check"])), 1, "no template yet")
	check_eq(tool.call("run", PackedStringArray([config, "--update"])), 0, "written")
	check_eq(tool.call("run", PackedStringArray([config, "--check"])), 0, "in order")
	check_eq(WimiL10nCatalog.parse(FileAccess.get_file_as_string(dir.path_join("locale/pt_BR.po"))).keys(), ["", "Join"], "the .po has the game's texts")
	_write(dir.path_join("src/hud.gd"), "label.text = tr(\"Join\")\nlabel.text = \"Leave\"\n")
	check_eq(tool.call("run", PackedStringArray([config, "--check"])), 1, "a string that skips tr() is an error")


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
