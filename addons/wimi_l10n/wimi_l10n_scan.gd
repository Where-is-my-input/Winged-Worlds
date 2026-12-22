class_name WimiL10nScan
extends RefCounted
## Finds a game's texts, keyed by their English, in its scripts and scenes, and
## the ones that would stay English in a translated game.
##
##   var scan := WimiL10nScan.new(config)      # a WimiL10nConfig
##   scan.scan_all()
##   scan.entries     # the template's texts (see WimiL10nCatalog.pot_text)
##   scan.untranslated   # ["hud.gd:12: \"Loading\"", ...]: what a test wants empty
##
## In a script, a text is a string inside tr(), tr_n() or another of the
## config's key_functions, or on a line marked for it. Comments steer it, at the
## end of the line or on lines of their own around several:
##   # l10n                     this line's strings are texts, translated where
##                              they are shown (a const table's labels, a key
##                              another machine words)
##   # l10n: <note>             the same, with a note for whoever translates them
##   # l10n-skip: <why>         none of this line's strings is a text to translate
##   # l10n-begin, # l10n-end   the same for the lines between, and so
##   # l10n-skip-begin: <why>, # l10n-skip-end
## A line with a tr() may have a note too, and # l10n-begin: <note> gives one to each text up
## to its end. The template shows it above the text ("#. ...").
## The config's key_fields and key_variables mark theirs without a comment.
##
## Any other string is untranslated when it goes to a text property or a
## text function and has a letter in it, or reads as words ("Loading map", not
## "loading_map") and isn't plainly something else: a dictionary's key, a
## comparison, a path, an argument of a call that never shows any.
##
## In a scene, a text is what a node translates by itself: its text, tooltip,
## placeholder, tabs and items, unless its Auto Translate is off.

const DISABLED := "2" # Node.AUTO_TRANSLATE_MODE_DISABLED, as a scene writes it
const ALWAYS := "1"

var config: WimiL10nConfig
## WimiL10nCatalog.message_id(text, context) -> {id, context, plural, notes, refs (the
## files it is in)}, in the order found.
var entries: Dictionary = {}
## "file:line: "text"" of each string that isn't translated.
var untranslated: PackedStringArray = PackedStringArray()
## "file:line: why" of each string left out by a comment ("" without a reason).
var skipped: PackedStringArray = PackedStringArray()
## line -> the note for translators on it, of the script being read.
var _notes: Dictionary = {}


func _init(with: WimiL10nConfig = null) -> void:
	config = with if with != null else WimiL10nConfig.new()


func scan_all() -> void:
	for dir_path: String in config.scene_dirs:
		for path: String in files_under(dir_path, ".tscn"):
			scan_scene(FileAccess.get_file_as_string(path), path.trim_prefix("res://"))
	for dir_path: String in config.script_dirs:
		for path: String in files_under(dir_path, ".gd"):
			scan_script(FileAccess.get_file_as_string(path), path.trim_prefix("res://"))


## Files under `path` with `extension`, sorted, without the config's
## skip_dirs and skip_files.
func files_under(path: String, extension: String) -> PackedStringArray:
	var out := PackedStringArray()
	if config.skip_dirs.has(path) or FileAccess.file_exists(path.path_join(".gdignore")):
		return out
	var dir := DirAccess.open(path)
	if dir == null:
		return out
	var names := dir.get_files()
	names.sort()
	for file: String in names:
		if file.ends_with(extension) and not config.skip_files.has(path.path_join(file)):
			out.append(path.path_join(file))
	var dirs := dir.get_directories()
	dirs.sort()
	for sub: String in dirs:
		if not sub.begins_with("."):
			out.append_array(files_under(path.path_join(sub), extension))
	return out


func add(text: String, plural: String, file: String, context: String = "", note: String = "") -> void:
	if text.is_empty():
		return
	var key := WimiL10nCatalog.message_id(text, context)
	if not entries.has(key):
		entries[key] = {"id": text, "context": context, "plural": plural, "refs": PackedStringArray(), "notes": PackedStringArray()}
	var entry: Dictionary = entries[key]
	if String(entry["plural"]).is_empty():
		entry["plural"] = plural
	var refs: PackedStringArray = entry["refs"]
	if not refs.has(file):
		refs.append(file)
		entry["refs"] = refs
	var notes: PackedStringArray = entry["notes"]
	if not note.is_empty() and not notes.has(note):
		notes.append(note)
		entry["notes"] = notes


# --- scenes --------------------------------------------------------------------

## The texts of a .tscn's `source`; `file` is its name in the template.
func scan_scene(source: String, file: String) -> void:
	var off: Dictionary = {} # node path in the scene -> whether its Auto Translate is off
	var tabs: Dictionary = {} # paths of the TabContainers
	for block: String in _blocks(source):
		var head := block.get_slice("\n", 0)
		if not head.begins_with("[node "):
			continue
		var name := _attribute(head, "name")
		var type := _attribute(head, "type")
		var parent := _attribute(head, "parent")
		var path := "." if parent.is_empty() else (name if parent == "." else parent.path_join(name))
		var values := _values(block)
		var mode := String(values.get("auto_translate_mode", ""))
		var is_off: bool = mode == DISABLED or (mode != ALWAYS and bool(off.get(parent, false)))
		off[path] = is_off
		if type == "TabContainer":
			tabs[path] = true
		if is_off:
			continue
		if tabs.has(parent) and _has_letters(name):
			add(name, "", file)
		for property: String in values:
			# What a field starts with is its content, not a caption.
			if property == "text" and type in ["LineEdit", "TextEdit", "CodeEdit"]:
				continue
			if config.scene_properties.has(property) or (property.ends_with("/text") and property.begins_with("popup/item_")) \
					or (property.ends_with("/title") and property.begins_with("tab_")):
				var raw := String(values[property])
				if raw.begins_with("\"") and _has_letters(_unquote(raw)):
					add(_unquote(raw), "", file)


## The scene cut at each "[" that starts a line outside a string.
static func _blocks(source: String) -> PackedStringArray:
	var out := PackedStringArray()
	var block := ""
	var quoted := false
	for line: String in source.replace("\r", "").split("\n"):
		if not quoted and line.begins_with("["):
			out.append(block)
			block = line
		else:
			block += "\n" + line
		quoted = _still_quoted(line, quoted)
	out.append(block)
	return out


## property -> its value as written, over as many lines as its string takes.
static func _values(block: String) -> Dictionary:
	var out := {}
	var property := ""
	var quoted := false
	for line: String in block.split("\n").slice(1):
		if quoted:
			out[property] = String(out[property]) + "\n" + line
		else:
			var eq := line.find(" = ")
			if eq <= 0:
				continue
			property = line.substr(0, eq)
			out[property] = line.substr(eq + 3)
		quoted = _still_quoted(line, quoted)
	return out


## Whether a string is open at the end of `line`.
static func _still_quoted(line: String, quoted: bool) -> bool:
	var i := 0
	while i < line.length():
		if line[i] == "\\" and quoted:
			i += 1
		elif line[i] == "\"":
			quoted = not quoted
		i += 1
	return quoted


static func _attribute(head: String, attribute: String) -> String:
	var at := head.find(" %s=\"" % attribute)
	if at < 0:
		return ""
	at += attribute.length() + 3
	return head.substr(at, head.find("\"", at) - at)


static func _unquote(raw: String) -> String:
	return raw.substr(1, raw.length() - 2).c_unescape()


# --- scripts -------------------------------------------------------------------

## A token of a script: what it is, its text (a string's decoded), its line.
class Token:
	enum Kind { STRING, NAME, SIGN, LINE_END, COMMENT }
	var kind: Kind
	var text: String
	var line: int
	## A string's &, ^, $ or r.
	var prefix: String

	func _init(a_kind: Kind, a_text: String, a_line: int, a_prefix: String = "") -> void:
		kind = a_kind
		text = a_text
		line = a_line
		prefix = a_prefix


## An open bracket: which, the call it belongs to, and the argument reached.
class Frame:
	var opener: String
	var callee: String
	var owner: String
	var argument: int = 0
	## x[...] rather than a list of its own.
	var subscript: bool

	func _init(an_opener: String, a_callee: String, an_owner: String, is_subscript: bool) -> void:
		opener = an_opener
		callee = a_callee
		owner = an_owner
		subscript = is_subscript


## The texts of a script's `source`; `file` is its name in the template.
func scan_script(source: String, file: String) -> void:
	var tokens := tokenize(source)
	var marks := _marks(tokens, file)
	var code: Array[Token] = []
	for token in tokens:
		if token.kind != Token.Kind.COMMENT:
			code.append(token)
	var stack: Array[Frame] = []
	var shown_from := -1 # the depth of the brackets where a text property is being set, or -1
	var named_from := -1 # the same for a property or variable that never holds a text
	var field_from := -1 # the same for a dictionary's field, and a constant or variable, of texts translated
	var variable_from := -1 # where they are shown (the config's key_fields and key_variables)
	var calls: Dictionary = {} # a key call's Frame -> {argument -> its literals}
	var i := 0
	while i < code.size():
		var token := code[i]
		if token.kind == Token.Kind.LINE_END:
			if shown_from >= stack.size():
				shown_from = -1
			if variable_from >= stack.size():
				variable_from = -1
			if named_from >= stack.size():
				named_from = -1
		elif token.kind == Token.Kind.SIGN:
			if token.text in ["(", "[", "{"]:
				stack.append(_frame(code, i))
			elif token.text in [")", "]", "}"]:
				if not stack.is_empty():
					var closed: Frame = stack.pop_back()
					if calls.has(closed):
						_add_call(closed, calls[closed], file)
				shown_from = -1 if shown_from > stack.size() else shown_from
				named_from = -1 if named_from > stack.size() else named_from
				field_from = -1 if field_from > stack.size() else field_from
				variable_from = -1 if variable_from > stack.size() else variable_from
			elif token.text == ",":
				if not stack.is_empty():
					stack[-1].argument += 1
				shown_from = -1 if shown_from == stack.size() else shown_from
				named_from = -1 if named_from == stack.size() else named_from
				field_from = -1 if field_from == stack.size() else field_from
				variable_from = -1 if variable_from == stack.size() else variable_from
			elif token.text == ":":
				if not stack.is_empty() and stack[-1].opener == "{" and code[i - 1].kind == Token.Kind.STRING and config.key_fields.has(code[i - 1].text):
					field_from = stack.size()
			elif token.text in ["=", ":=", "+="]:
				var target := _target(code, i)
				if config.text_properties.has(target):
					shown_from = stack.size()
				elif config.key_variables.has(target):
					variable_from = stack.size()
				elif _is_hidden_name(target):
					named_from = stack.size()
		elif token.kind == Token.Kind.STRING:
			var last := _joined(code, i, not stack.is_empty())
			var text := ""
			for k in range(i, last + 1):
				if code[k].kind == Token.Kind.STRING:
					text += code[k].text
			if named_from < 0 or _in_key_call(stack):
				var keyed := (field_from >= 0 and not _in_call(stack, field_from)) or (variable_from >= 0 and not _in_call(stack, variable_from))
				_string(code, i, last, text, stack, shown_from >= 0, keyed, marks, calls, file)
			i = last
		i += 1


## What the string `text`, the tokens `first` to `last`, is.
func _string(code: Array[Token], first: int, last: int, text: String, stack: Array[Frame], shown: bool, keyed: bool, marks: Dictionary,
		calls: Dictionary, file: String) -> void:
	var line := code[first].line
	var mark := String(marks.get(line, ""))
	if mark == "skip":
		return
	if _is_hidden(code, first, last, stack):
		return
	var frame: Frame = null if stack.is_empty() else stack[-1]
	# Brackets around a part of the argument: tr(("a" if x else "b")).
	for k in range(stack.size() - 1, -1, -1):
		frame = stack[k]
		if frame.opener != "(" or not frame.callee.is_empty():
			break
	if frame != null and frame.opener == "(" and not frame.callee.is_empty():
		if _places(config.key_functions, frame).has(frame.argument):
			var arguments: Dictionary = calls.get(frame, {})
			var literals: PackedStringArray = arguments.get(frame.argument, PackedStringArray())
			literals.append(text)
			arguments[frame.argument] = literals
			if _notes.has(line):
				arguments["note"] = _notes[line]
			calls[frame] = arguments
			_refuse_filled_in(code, last, text, line, file)
			return
		if _is_context(frame):
			(calls[frame] as Dictionary)["context"] = text
			return
	if mark == "text" or keyed:
		if _has_letters(text):
			add(text, "", file, "", String(_notes.get(line, "")))
			_refuse_filled_in(code, last, text, line, file)
		return
	for outer: Frame in stack:
		shown = shown or _places(config.text_functions, outer).has(outer.argument)
	if _has_letters(text) if shown else (_reads_as_words(text) and (config.lone_words or _lone_word.search(text) == null)):
		untranslated.append("%s:%d: \"%s\"" % [file, line, text.c_escape().replace("\\'", "'")])


## tr("%d left" % n) looks "3 left" up, which no translation has: the key is what
## has to go in, and the values after.
func _refuse_filled_in(code: Array[Token], last: int, text: String, line: int, file: String) -> void:
	var after := _next(code, last)
	if after > 0 and code[after].kind == Token.Kind.SIGN and code[after].text == "%":
		untranslated.append("%s:%d: \"%s\" is filled in before it is translated" % [file, line, text.c_escape().replace("\\'", "'")])


## tr("Open", "a door"): the second argument of a call that takes one key.
func _is_context(frame: Frame) -> bool:
	return frame.argument == 1 and frame.callee in ["tr", "atr", "translate"]


func _add_call(frame: Frame, arguments: Dictionary, file: String) -> void:
	var places := _places(config.key_functions, frame)
	var context := String(arguments.get("context", ""))
	var note := String(arguments.get("note", ""))
	if places.size() == 2 and arguments.has(places[0]) and arguments.has(places[1]) \
			and (arguments[places[0]] as PackedStringArray).size() == 1:
		add(arguments[places[0]][0], arguments[places[1]][0], file, context, note)
		return
	for place: int in places:
		for text: String in arguments.get(place, PackedStringArray()):
			add(text, "", file, context, note)


## Whether a call opened at or after the depth `from` is still open: what it is
## given is the call's business.
static func _in_call(stack: Array[Frame], from: int) -> bool:
	for k in range(from, stack.size()):
		if stack[k].opener == "(" and not stack[k].callee.is_empty():
			return true
	return false


static func _places(functions: Dictionary, frame: Frame) -> Array:
	return functions.get(frame.callee, functions.get("%s.%s" % [frame.owner, frame.callee], []))


static func _frame(code: Array[Token], i: int) -> Frame:
	var before: Token = code[i - 1] if i > 0 else null
	var callee := ""
	var owner := ""
	if code[i].text == "(" and before != null and before.kind == Token.Kind.NAME and not before.text in ["if", "elif", "while", "return",
			"and", "or", "not", "in", "else", "await", "for", "match"]:
		callee = before.text
		if i > 2 and code[i - 2].text == "." and code[i - 3].kind == Token.Kind.NAME:
			owner = code[i - 3].text
	var subscript := code[i].text == "[" and before != null \
		and ((before.kind == Token.Kind.NAME and not before.text in ["in", "return", "and", "or", "not", "else", "if"]) or before.text in [")", "]"])
	return Frame.new(code[i].text, callee, owner, subscript)


## The last token of the strings joined with + from `i`; inside brackets they
## may go on over the end of a line.
static func _joined(code: Array[Token], i: int, bracketed: bool) -> int:
	var last := i
	while true:
		var plus := _next(code, last, bracketed)
		var more := _next(code, plus, true) if plus > 0 and code[plus].text == "+" and code[plus].kind == Token.Kind.SIGN else -1
		if more < 0 or code[more].kind != Token.Kind.STRING:
			return last
		last = more
	return last


## The token after `i`, past line ends when `over_lines`; -1 for none.
static func _next(code: Array[Token], i: int, over_lines: bool = true) -> int:
	var k := i + 1
	while over_lines and k < code.size() and code[k].kind == Token.Kind.LINE_END:
		k += 1
	return k if k < code.size() else -1


static func _previous(code: Array[Token], i: int) -> int:
	var k := i - 1
	while k >= 0 and code[k].kind == Token.Kind.LINE_END:
		k -= 1
	return k


## What the = at `i` sets: label.text = , var text: String = , const LINES: Array[String] = .
static func _target(code: Array[Token], i: int) -> String:
	var end := i - 1
	if end > 0 and code[end].text == "]":
		while end > 0 and code[end].text != "[":
			end -= 1
		end -= 1
		if end < 2 or code[end - 1].text != ":":
			return "" # lines[0] =
	var target := end - 2 if end > 1 and code[end - 1].text == ":" else end
	return code[target].text if target >= 0 else ""


func _in_key_call(stack: Array[Frame]) -> bool:
	return stack.any(func(frame: Frame) -> bool: return not _places(config.key_functions, frame).is_empty())


## Whether a string can't be one that is shown, by where it stands.
func _is_hidden(code: Array[Token], first: int, last: int, stack: Array[Frame]) -> bool:
	if not code[first].prefix in ["", "r"]:
		return true
	var before := _previous(code, first)
	var after := _next(code, last)
	var b := "" if before < 0 or code[before].kind == Token.Kind.STRING else code[before].text
	var a := "" if after < 0 or code[after].kind == Token.Kind.STRING else code[after].text
	if a == ":" or b in ["==", "!=", "in", "$", "extends"] or a in ["==", "!=", "in"]:
		return true
	for k in range(stack.size() - 1, -1, -1):
		var frame := stack[k]
		if frame.subscript:
			return true
		if frame.opener == "(" and not frame.callee.is_empty():
			if config.hidden_functions.has(frame.callee) or config.hidden_functions.has("%s.%s" % [frame.owner, frame.callee]) \
					or _places(config.hidden_arguments, frame).has(frame.argument):
				return true
			break
	# {"id": "..."}, but {"name": "..."} may be shown.
	if b == ":" and before > 0 and code[before - 1].kind == Token.Kind.STRING and code[before - 1].text != "name":
		return _is_hidden_name(code[before - 1].text)
	return false


func _is_hidden_name(name: String) -> bool:
	if config.hidden_properties.has(name):
		return true
	var lower := name.to_lower()
	for ending: String in ["_path", "_dir", "_file", "_scene", "_group", "_action", "_key", "_id"]:
		if lower.ends_with(ending):
			return true
	return false


## line -> "text" or "skip", from the comments. The notes for translators go to _notes.
func _marks(tokens: Array[Token], file: String) -> Dictionary:
	var out := {}
	var from := 0
	var mode := ""
	var note := ""
	_notes = {}
	for token in tokens:
		if token.kind != Token.Kind.COMMENT:
			continue
		var at := token.text.rfind("# l10n")
		if at < 0:
			continue
		var said := token.text.substr(at + 2)
		var word := said.get_slice(" ", 0).trim_suffix(":")
		var why := said.substr(word.length()).trim_prefix(":").strip_edges()
		match word:
			"l10n":
				out[token.line] = "text"
				if not why.is_empty():
					_notes[token.line] = why
			"l10n-skip":
				out[token.line] = "skip"
				skipped.append("%s:%d: %s" % [file, token.line, why])
			"l10n-begin", "l10n-skip-begin":
				mode = "text" if word == "l10n-begin" else "skip"
				note = why if mode == "text" else ""
				from = token.line
				if mode == "skip":
					skipped.append("%s:%d: %s" % [file, token.line, why])
			"l10n-end", "l10n-skip-end":
				for line in range(from, token.line + 1):
					out[line] = mode
					if not note.is_empty() and not _notes.has(line):
						_notes[line] = note
				mode = ""
				note = ""
	return out


## A literal's text. c_unescape() leaves \uXXXX and \UXXXXXX as they are.
static func _decoded(raw: String) -> String:
	if not raw.containsn("\\u"):
		return raw.c_unescape()
	var out := ""
	var i := 0
	while i < raw.length():
		var digits := 0
		if raw[i] == "\\" and i + 1 < raw.length():
			digits = {"u": 4, "U": 6}.get(raw[i + 1], 0)
			out += char(raw.substr(i + 2, digits).hex_to_int()) if digits > 0 else raw.substr(i, 2).c_unescape()
			i += 2 + digits
		else:
			out += raw[i]
			i += 1
	return out


## A script's tokens. Numbers count as names; so do keywords.
static func tokenize(source: String) -> Array[Token]:
	var out: Array[Token] = []
	var n := source.length()
	var i := 0
	var line := 1
	while i < n:
		var c := source[i]
		if c == "\n":
			out.append(Token.new(Token.Kind.LINE_END, "", line))
			line += 1
			i += 1
		elif c == " " or c == "\t" or c == "\r":
			i += 1
		elif c == "\\":
			# A line that goes on: no line end.
			i = source.find("\n", i)
			if i < 0:
				break
			line += 1
			i += 1
		elif c == "#":
			var end := source.find("\n", i)
			end = n if end < 0 else end
			out.append(Token.new(Token.Kind.COMMENT, source.substr(i, end - i).strip_edges(), line))
			i = end
		elif c == "\"" or c == "'" or (c in ["&", "^", "$", "r"] and i + 1 < n and source[i + 1] in ["\"", "'"]):
			var prefix := "" if c == "\"" or c == "'" else c
			i += prefix.length()
			var quote := source.substr(i, 3) if source.substr(i, 3) == source[i].repeat(3) else source[i]
			var from := i + quote.length()
			i = from
			while i < n and source.substr(i, quote.length()) != quote:
				i += 2 if source[i] == "\\" else 1
			var raw := source.substr(from, i - from)
			out.append(Token.new(Token.Kind.STRING, raw if prefix == "r" else _decoded(raw.replace("\\\n", "")), line, prefix))
			line += raw.count("\n")
			i += quote.length()
		elif _is_name(c):
			var from := i
			while i < n and _is_name(source[i]):
				i += 1
			out.append(Token.new(Token.Kind.NAME, source.substr(from, i - from), line))
		else:
			var pair := source.substr(i, 2)
			var symbol := pair if pair in ["==", "!=", "<=", ">=", ":=", "->", "+=", "-=", "*=", "/=", "%="] else c
			out.append(Token.new(Token.Kind.SIGN, symbol, line))
			i += symbol.length()
	return out


static func _is_name(c: String) -> bool:
	return c == "_" or c.unicode_at(0) > 127 or c.is_valid_identifier() or c.is_valid_int()


# --- what reads as a text ------------------------------------------------------

static var _formats: RegEx = null
static var _tags: RegEx = null
static var _letter: RegEx = null
static var _not_words: RegEx = null
static var _lone_word: RegEx = null


static func _prepare() -> void:
	if _formats != null:
		return
	_formats = RegEx.create_from_string("%[-+0]*[0-9]*(\\.[0-9]+)?[sdfvxXco%]|\\{[A-Za-z_0-9]*\\}")
	_tags = RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]")
	_letter = RegEx.create_from_string("\\p{L}")
	_lone_word = RegEx.create_from_string("^[A-Z][A-Za-z]*$")
	# An id or a lower-case word, a path or a piece of one, a file, a CamelCase or snake_Case name, a colour.
	_not_words = RegEx.create_from_string("^[a-z0-9_.\\-]*$|^[A-Za-z0-9_./\\\\*-]+\\.[a-z0-9]{1,5}$|^[a-z]+://"
		+ "|^/?[A-Za-z0-9_%@.]+([/:][A-Za-z0-9_%@.]+)+/?$|^/?[A-Za-z0-9_%@.]+/$|^[A-Za-z0-9]*[a-z][A-Z][A-Za-z0-9_]*$|^\\w*_\\w*$|^#[0-9A-Fa-f]{3,8}$")


## Whether `text` has a letter once its formats (%s, {name}) and BBCode are out.
static func _has_letters(text: String) -> bool:
	_prepare()
	return _letter.search(_tags.sub(_formats.sub(text, " ", true), " ", true)) != null


## Whether `text` reads as words rather than an id, a path or a format.
static func _reads_as_words(text: String) -> bool:
	if not _has_letters(text) or text.strip_edges().begins_with("shader_type"):
		return false
	# With its spaces: "%s overtakes %s" is a text, "late_%d" an id.
	var bare := _formats.sub(text, "", true)
	return bare.length() > 1 and _not_words.search(bare) == null
