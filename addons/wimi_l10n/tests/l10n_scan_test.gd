extends WimiTestCase
## Which strings of a script and a scene WimiL10nScan takes for texts.

var _config: WimiL10nConfig


func before_each() -> void:
	_config = WimiL10nConfig.new()


func _script(source: String) -> WimiL10nScan:
	var scan := WimiL10nScan.new(_config)
	scan.scan_script(source, "a.gd")
	return scan


func _scene(source: String) -> Array:
	var scan := WimiL10nScan.new(_config)
	scan.scan_scene(source, "a.tscn")
	return scan.entries.keys()


## What the test wants left out of `untranslated`: its strings, without the places.
func _missed(source: String) -> Array:
	return Array(_script(source).untranslated).map(func(line: String) -> String: return line.get_slice(": ", 1))


# --- texts --------------------------------------------------------------------------

func test_the_key_of_every_translating_call_is_a_text() -> void:
	var scan := _script("""
label.text = tr("Loading map")
label.text = tr("%s wins with %d points") % [who, 3]
label.text = TranslationServer.translate("Back")
var long := tr("One half, "
	+ "and the other")
var either := tr("Yes" if sure else "No")
var piece := tr(("Up" if y > 0 else "Down"))
""")
	check_eq(scan.entries.keys(), ["Loading map", "%s wins with %d points", "Back", "One half, and the other", "Yes", "No", "Up", "Down"], "the texts")
	check_eq(scan.untranslated, PackedStringArray(), "and nothing left")


func test_plurals_and_contexts() -> void:
	var scan := _script("""
a.text = tr_n("%d lobby", "%d lobbies", count) % count
a.text = tr("Open", "a door")
a.text = tr("Open")
""")
	check_eq(scan.entries.keys(), ["%d lobby", WimiL10nCatalog.message_id("Open", "a door"), "Open"], "three texts")
	check_eq(scan.entries["%d lobby"]["plural"], "%d lobbies", "one has a plural")


func test_a_games_own_functions() -> void:
	_config.key_functions["Net.message"] = [0]
	_config.text_functions["_label"] = [0]
	_config.hidden_functions.append("watch")
	var scan := _script("""
Net.message("%s joined", [who])
other.message("not_a_text_%d", 1)
_label("A", 12)
_label(tr("B"), 12)
watch("Frame time of this")
""")
	check_eq(scan.entries.keys(), ["%s joined", "B"], "the keys")
	check_eq(scan.untranslated, PackedStringArray(["a.gd:4: \"A\""]), "one letter is enough in a function that shows it")


func test_marked_lines() -> void:
	var scan := _script("""
const TITLES := { # l10n-begin
	"fast": {"key": "best_time", "title": "Fast One"},
	"slow": {"title": "Slow One"},
} # l10n-end
var state := "In the lobby" # l10n
const NAMES := ["Ana Maria"] # l10n-skip: people
const MORE := [ # l10n-skip-begin: people too
	"Bia Souza",
] # l10n-skip-end
var after := "Not marked"
""")
	check_eq(scan.entries.keys(), ["Fast One", "Slow One", "In the lobby"], "marked as texts, without the ids between them")
	check_eq(scan.skipped, PackedStringArray(["a.gd:7: people", "a.gd:8: people too"]), "left out, with why")
	check_eq(scan.untranslated, PackedStringArray(["a.gd:11: \"Not marked\""]), "a mark ends where it says")


func test_notes_for_translators() -> void:
	var scan := _script("""
const NOUNS := [ # l10n-begin: a codename's second word
	"Falcon",
	"Terminal", # l10n: where buses stop
] # l10n-end
var state := "In the lobby" # l10n
a.text = tr("Open") # l10n: a door
b.text = tr("Open") # l10n: a shop
c.text = tr("Close")
""")
	var notes := scan.entries.values().map(func(entry: Dictionary) -> Array: return Array(entry["notes"] as PackedStringArray))
	check_eq(notes, [["a codename's second word"], ["where buses stop"], [], ["a door", "a shop"], []], "a line's own, or that of the lines it is in")
	check_eq(scan.untranslated, PackedStringArray(), "and all are texts")


func test_fields_and_constants_of_texts() -> void:
	_config.key_fields = PackedStringArray(["title", "lines"])
	_config.key_variables = PackedStringArray(["LINES", "nickname"])
	var scan := _script("""
const ROOMS := [{"id": "the hall", "title": "The Hall", "scene": "A Hall", "lines": ["One line.", "Two."], "why": "No reason"}]
const LINES: Dictionary[String, Array] = {
	"a b": ["First words.",
		"Then"],
}
var after := "Not a line"
func _init(nickname: String = "Somebody", other := "Some body") -> void:
	add({"title": tr("Translated here"), "lines": pick("Which One")})
	LINES[0] = "By a subscript"
""")
	check_eq(scan.entries.keys(), ["The Hall", "One line.", "Two.", "First words.", "Then", "Somebody", "Translated here"], "theirs, a list's too")
	check_eq(scan.untranslated, PackedStringArray(["a.gd:2: \"No reason\"", "a.gd:7: \"Not a line\"", "a.gd:8: \"Some body\"",
		"a.gd:9: \"Which One\"", "a.gd:10: \"By a subscript\""]), "no other field's or constant's, and not what a call in one is given")


func test_a_text_filled_in_before_it_is_translated() -> void:
	_config.key_fields = PackedStringArray(["title"])
	for line: String in ["a.text = tr(\"%d left\" % n)", "a.text = tr(\"%d \" + \"left\" % n)", "var d := {\"title\": \"Room %d\" % n}"]:
		var scan := _script(line + "\n")
		check_eq(scan.untranslated.size(), 1, line)
		check(" ".join(scan.untranslated).ends_with("is filled in before it is translated"), "with why: " + line)
	check_eq(_script("a.text = tr(\"%d left\") % n\n").untranslated, PackedStringArray(), "after is right")


# --- strings that skip tr() ---------------------------------------------------------

func test_a_planted_literal_is_caught() -> void:
	for line: String in ["label.text = \"Loading\"", "button.tooltip_text = \"Needs Steam\"", "edit.placeholder_text = \"Lobby ID\"",
			"menu.add_item(\"Quit\")", "label.set_text(\"Hi\")", "label.text = \"%d km/h\" % speed", "label.text = \"On\" if on else tr(\"Off\")",
			"label.text = names.get(id, \"Nobody\")", "var text: String = \"x\"", "return \"No order yet\"", "const TITLES := [\"Rush hour\"]",
			"show(\"%s leads by %d\" % [who, by])", "var row := {\"title\": \"Fast One\"}", "label.text = \"[b]Hello[/b]\"",
			"label.text += \"  s\"", "tr(\"Hi %s\") % \"World Cup\""]:
		check_eq(_script(line + "\n").untranslated.size(), 1, line)


func test_what_no_player_sees_is_left_alone() -> void:
	for line: String in ["print(\"Loading map\")", "push_error(\"No such \" + \"thing here\")", "var node := get_node(\"Big Panel\")",
			"if state == \"Being Chased\":", "node.name = \"Big Panel\"", "emit_signal(\"round_over\")", "load(\"res://a b.tscn\")",
			"data[\"Some Key\"] = 1", "var d := {\"Some Key\": 1}", "var id := &\"Some Name\"", "var path := ^\"Some/Path\"",
			"label.text = \"%d / %d\" % [a, b]", "label.text = \"\"", "var mode := \"best_streak\"", "var color := \"#ff8800\"",
			"const SAVE_PATH := \"user://My Save.cfg\"", "label.text = \"★ %s\" % who", "config.get_value(\"Audio Bus\", \"Main One\", 1)",
			"load_part(\"characters/\" + model)", "load_part(\"sets/house/\" + part)",
			"# a comment with \"Some Words\"", "class_name Foo", "match x:\n\t\"Some Words\":\n\t\tpass"]:
		check_eq(_missed(line + "\n"), [], line)


func test_a_word_on_its_own() -> void:
	var source := "pose(\"Sit\")\nlabel.text = \"Rain\"\nvar said := \"Rain, again\"\n"
	check_eq(_script(source).untranslated.size(), 3, "reads as a text")
	_config.lone_words = false
	check_eq(_script(source).untranslated, PackedStringArray(["a.gd:2: \"Rain\"", "a.gd:3: \"Rain, again\""]), "or, for a game that says so, only where it is shown")


func test_where_it_is() -> void:
	check_eq(_script("var a := 1\n\nvar b := \"\"\"two\nlines\"\"\"\nlabel.text = \"Here\"\n").untranslated,
		PackedStringArray(["a.gd:3: \"two\\nlines\"", "a.gd:5: \"Here\""]), "file and line, past a string of two lines")


func test_escapes_and_quotes() -> void:
	check_eq(_script("""
a.text = tr('Say "hi"')
a.text = tr("Two\\nlines and a \\"quote\\"")
a.text = tr("Star \\u2605")
""").entries.keys(), ["Say \"hi\"", "Two\nlines and a \"quote\"", "Star ★"], "as the game reads them")


# --- scenes -------------------------------------------------------------------------

const SCENE := """[gd_scene format=3]

[node name="Menu" type="Control"]

[node name="Title" type="Label" parent="."]
text = "Match Settings"

[node name="Go" type="Button" parent="."]
tooltip_text = "Starts the
match"
text = "Say \\"go\\""

[node name="Name" type="LineEdit" parent="."]
text = "Player One"
placeholder_text = "Nickname"

[node name="Off" type="VBoxContainer" parent="."]
auto_translate_mode = 2

[node name="Under" type="Label" parent="Off"]
text = "Set by a script"

[node name="Again" type="Label" parent="Off"]
auto_translate_mode = 1
text = "On again"

[node name="Tabs" type="TabContainer" parent="."]

[node name="Audio" type="VBoxContainer" parent="Tabs"]

[node name="Volume" type="Label" parent="Tabs/Audio"]
text = "100%"

[node name="Size" type="OptionButton" parent="."]
popup/item_0/text = "Small"
popup/item_0/id = 0
"""


func test_the_texts_of_a_scene() -> void:
	check_eq(_scene(SCENE), ["Match Settings", "Starts the\nmatch", "Say \"go\"", "Nickname", "On again", "Audio", "Small"],
		"what its nodes translate: not a field's content, a number, or what is under a node with Auto Translate off")


# --- files --------------------------------------------------------------------------

func test_the_files_read() -> void:
	var dir := temp_dir()
	for path: String in ["a.gd", "sub/b.gd", "sub/deeper/c.gd", "skipped/d.gd", "ignored/e.gd", "names.gd", ".hidden/f.gd"]:
		DirAccess.make_dir_recursive_absolute(dir.path_join(path).get_base_dir())
		_write(dir.path_join(path), "label.text = \"%s\"\n" % path)
	_write(dir.path_join("ignored/.gdignore"), "")
	_config.script_dirs = PackedStringArray([dir])
	_config.scene_dirs = PackedStringArray([dir])
	_config.skip_dirs = PackedStringArray([dir.path_join("skipped")])
	_config.skip_files = {dir.path_join("names.gd"): "names"}
	var scan := WimiL10nScan.new(_config)
	scan.scan_all()
	check_eq(Array(scan.untranslated).map(func(line: String) -> String: return line.get_slice("\"", 1)), ["a.gd", "sub/b.gd", "sub/deeper/c.gd"], "the scripts read")


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
