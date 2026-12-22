class_name WimiPseudoTranslation
extends Translation
## A made-up language for tests: every text comes back between ⟦ and ⟧. What a
## screen then shows without them isn't translated, a player's name between them
## went through the translation, and a node that translates by itself what the
## script had translated already shows two pairs.
##
##   var pseudo := WimiPseudoTranslation.turn_on()
##   add_node(menu)
##   check_eq(WimiPseudoTranslation.problems(menu, ["Ana"]), PackedStringArray())
##   pseudo.turn_off()

const OPEN := "⟦"
const CLOSE := "⟧"
const LOCALE := "eo" # any one the game doesn't have

var _locale_before := ""
## See turn_on().
var values_too := false
static var _value: RegEx = null


## `values_too`: what is put in a text's %s or {field} stays outside its marks
## (⟦Winner: ⟧Ana), so a value nothing translated is found as well. Then every name
## that lands in one has to be among problems()'s `names`.
static func turn_on(values_too: bool = false) -> WimiPseudoTranslation:
	var pseudo := WimiPseudoTranslation.new()
	pseudo.locale = LOCALE
	pseudo.values_too = values_too
	pseudo._locale_before = TranslationServer.get_locale()
	TranslationServer.add_translation(pseudo)
	TranslationServer.set_locale(LOCALE)
	return pseudo


func turn_off() -> void:
	TranslationServer.set_locale(_locale_before)
	TranslationServer.remove_translation(self)


func _get_message(text: StringName, _context: StringName) -> StringName:
	if text.is_empty():
		return text
	var marked := OPEN + text + CLOSE
	if values_too:
		if _value == null:
			_value = RegEx.create_from_string("%[-+0]*[0-9]*s|\\{[A-Za-z_0-9]+\\}")
		marked = _value.sub(marked, CLOSE + "$0" + OPEN, true).replace(OPEN + CLOSE, "")
	return StringName(marked)


func _get_plural_message(text: StringName, plural: StringName, n: int, context: StringName) -> StringName:
	return _get_message(text if n == 1 else plural, context)


## What is wrong with the texts under `root`, hidden ones too, while this is on.
## `names` are texts of the players' own: shown as they are, never translated.
## A drop-down's list isn't looked at (Godot's own search field is in it).
static func problems(root: Node, names: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var out := PackedStringArray()
	_look(root, root, names, out)
	return out


static func _look(root: Node, node: Node, names: PackedStringArray, out: PackedStringArray) -> void:
	if node is Popup or node.is_queued_for_deletion():
		return
	for property: String in ["text", "placeholder_text", "tooltip_text"]:
		var value: Variant = node.get(property)
		if not value is String or (value as String).is_empty() or (property == "text" and (node is LineEdit or node is TextEdit)):
			continue
		var text: String = value
		var at := "%s (%s): " % [root.get_path_to(node), property]
		if node.can_auto_translate():
			if text.contains(OPEN):
				out.append(at + "translated twice: " + text)
				continue
			text = node.atr(text)
			if names.has(value):
				out.append(at + "a name is translated: " + text)
				continue
		var problem := problem_in(text, names)
		if not problem.is_empty():
			out.append(at + problem)
	for child in node.get_children():
		_look(root, child, names, out)


## What is wrong with one text as it is shown, "" for nothing.
static func problem_in(text: String, names: PackedStringArray = PackedStringArray()) -> String:
	for name: String in names:
		if text.contains(OPEN + name + CLOSE):
			return "a name is translated: " + text
	var left := outside(text)
	for name: String in names:
		left = left.replace(name, "")
	var letters := RegEx.create_from_string("\\p{L}")
	return "" if letters.search(left) == null else "not translated: " + text


## `text` without what is between the marks.
static func outside(text: String) -> String:
	var out := ""
	var depth := 0
	for c in text:
		if c == OPEN:
			depth += 1
		elif c == CLOSE:
			depth -= 1
		elif depth == 0:
			out += c
	return out
