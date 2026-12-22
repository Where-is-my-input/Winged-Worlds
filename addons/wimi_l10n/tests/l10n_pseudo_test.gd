extends WimiTestCase
## The made-up language finds what isn't translated, what is twice, and names that are.

var _pseudo: WimiPseudoTranslation
var _locale := ""


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	_pseudo = WimiPseudoTranslation.turn_on()


func after_each() -> void:
	_pseudo.turn_off()


func _label(text: String, translates: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS if translates else Node.AUTO_TRANSLATE_MODE_DISABLED
	add_node(label)
	return label


func _problems(text: String, translates: bool) -> int:
	return WimiPseudoTranslation.problems(_label(text, translates), PackedStringArray(["Ana"])).size()


func test_every_text_is_marked() -> void:
	check_eq(tr("Join"), "⟦Join⟧", "a text")
	check_eq(tr("%s wins") % "Ana", "⟦Ana wins⟧", "a name inside one")
	check_eq([tr_n("%d lobby", "%d lobbies", 1), tr_n("%d lobby", "%d lobbies", 2)], ["⟦%d lobby⟧", "⟦%d lobbies⟧"], "plurals")
	_pseudo.turn_off()
	check_eq([tr("Join"), TranslationServer.get_locale()], ["Join", _locale], "until it is turned off")


func test_what_is_right() -> void:
	check_eq(_problems("Join", true), 0, "a node that translates its text")
	check_eq(_problems(tr("Join"), false), 0, "a text the script translated")
	check_eq(_problems("Ana", false), 0, "a name as it is")
	check_eq(_problems("%s  ·  %s" % ["Ana", tr("ready")], false), 0, "a name beside a text")
	check_eq(_problems("12 / 30", true), 0, "numbers")


func test_what_is_wrong() -> void:
	check_eq(_problems("Join", false), 1, "a text nothing translates")
	check_eq(_problems("Join  ·  " + tr("ready"), false), 1, "half of one")
	check_eq(_problems(tr("Join"), true), 1, "one translated twice")
	check_eq(_problems("Ana", true), 1, "a name that is translated")
	check_eq(_problems(tr("Ana"), false), 1, "by the script too")


func test_everything_under_a_node_is_looked_at() -> void:
	var box := VBoxContainer.new()
	add_node(box)
	var button := Button.new()
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.tooltip_text = "Needs Steam"
	button.visible = false
	box.add_child(button)
	var edit := LineEdit.new()
	edit.text = "typed by the player"
	edit.placeholder_text = "Nickname"
	box.add_child(edit)
	check_eq(WimiPseudoTranslation.problems(box).size(), 1, "the hidden button's tooltip, not what is typed in the field")


func test_a_value_nothing_translated() -> void:
	check_eq(_problems(tr("Winner: %s") % "Nobody", false), 0, "hidden by the marks of the text around it")
	_pseudo.turn_off()
	_pseudo = WimiPseudoTranslation.turn_on(true)
	check_eq(tr("Winner: %s") % "Ana", "⟦Winner: ⟧Ana", "or outside them")
	check_eq(tr("{who} has {n} points").format({"who": "Ana", "n": 3}), "Ana⟦ has ⟧3⟦ points⟧", "a field's too")
	check_eq(tr("%d left") % 3, "⟦3 left⟧", "a number has nothing to translate")
	check_eq(_problems(tr("Winner: %s") % "Nobody", false), 1, "and found")
	check_eq(_problems(tr("Winner: %s") % tr("Nobody"), false), 0, "translated")
	check_eq(_problems(tr("Winner: %s") % "Ana", false), 0, "or a name")
	check_eq(_problems(tr("Winner: %s") % "Ana", true), 1, "a text translated twice still is")
