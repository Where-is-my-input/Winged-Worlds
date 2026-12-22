class_name WimiL10nCatalog
extends RefCounted
## gettext files: the template (.pot) of a scan's texts, the .po of each
## language read back, brought in line with the template and checked against it.
##
## A catalog is a Dictionary: message_id(text, context) -> {id, context, plural,
## str, plurals (PackedStringArray), fuzzy, notes (PackedStringArray, for whoever
## translates it)}, with the header under "".

static var _placeholder: RegEx = null
static var _field: RegEx = null


## What a text is filed under: the text, after its context when it has one, with
## gettext's own separator between them.
static func message_id(text: String, context: String = "") -> String:
	return text if context.is_empty() else context + "\u0004" + text


## The template of WimiL10nScan `entries`, for the game called `project`. The
## places a text is in are named without their line, so the file changes only
## when a text does.
static func pot_text(entries: Dictionary, project: String) -> String:
	var lines := PackedStringArray([
		"# %s: the template of its texts. Each language's .po translates this." % project,
		"# Written by addons/wimi_l10n/extract.gd: run it again instead of editing.",
		"msgid \"\"", "msgstr \"\"",
		"\"Project-Id-Version: %s\\n\"" % escape(project),
		"\"MIME-Version: 1.0\\n\"",
		"\"Content-Type: text/plain; charset=UTF-8\\n\"",
		"\"Content-Transfer-Encoding: 8-bit\\n\"", "",
	])
	for key: String in entries:
		var entry: Dictionary = entries[key]
		lines.append_array(_note_lines(entry))
		lines.append("#: " + " ".join(entry["refs"] as PackedStringArray))
		lines.append_array(_entry_lines(entry, "", PackedStringArray(["", ""])))
	return "\n".join(lines)


## The .po of `catalog` brought in line with `template`: the template's texts in
## its order, each with the translation it had, those it lacks left empty (the
## game shows them in English), those gone from the game dropped. The header
## stays as it was.
static func updated_po(template: Dictionary, catalog: Dictionary) -> String:
	var header: Dictionary = catalog.get("", template.get("", {}))
	var said := String(header.get("str", ""))
	var lines := PackedStringArray(["msgid \"\"", "msgstr \"\""])
	for line: String in said.split("\n", false):
		lines.append("\"%s\\n\"" % escape(line))
	lines.append("")
	var forms := maxi(1, said.get_slice("nplurals=", 1).get_slice(";", 0).to_int()) if said.contains("nplurals=") else 2
	for key: String in template:
		if key.is_empty():
			continue
		var had: Dictionary = catalog.get(key, {})
		var plurals: PackedStringArray = (had.get("plurals", PackedStringArray()) as PackedStringArray).duplicate()
		plurals.resize(forms)
		lines.append_array(_note_lines(template[key]))
		if bool(had.get("fuzzy", false)):
			lines.append("#, fuzzy")
		lines.append_array(_entry_lines(template[key], String(had.get("str", "")), plurals))
	return "\n".join(lines)


static func _note_lines(entry: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for note: String in entry.get("notes", PackedStringArray()):
		lines.append("#. " + note)
	return lines


static func _entry_lines(entry: Dictionary, translation: String, plurals: PackedStringArray) -> PackedStringArray:
	var lines := PackedStringArray()
	if not String(entry["context"]).is_empty():
		lines.append("msgctxt \"%s\"" % escape(entry["context"]))
	lines.append("msgid \"%s\"" % escape(entry["id"]))
	if String(entry["plural"]).is_empty():
		lines.append("msgstr \"%s\"" % escape(translation))
	else:
		lines.append("msgid_plural \"%s\"" % escape(entry["plural"]))
		for i in plurals.size():
			lines.append("msgstr[%d] \"%s\"" % [i, escape(plurals[i])])
	lines.append("")
	return lines


## The catalog in a .po or .pot file's `source`.
static func parse(source: String) -> Dictionary:
	var out := {}
	var entry := _blank()
	var field := ""
	for raw: String in source.replace("\r", "").split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("#,") or line.begins_with("#.") or line.begins_with("msgctxt ") or (line.begins_with("msgid ") and field != "context"):
			if not field.is_empty() and field != "comment":
				_file_away(out, entry)
				entry = _blank()
				field = ""
		if line.begins_with("#,"):
			entry["fuzzy"] = line.contains("fuzzy")
			field = "comment"
		elif line.begins_with("#."):
			var notes: PackedStringArray = entry["notes"]
			notes.append(line.substr(2).strip_edges())
			entry["notes"] = notes
			field = "comment"
		elif line.begins_with("#") or line.is_empty():
			continue
		elif line.begins_with("\""):
			if field == "plurals":
				var plurals: PackedStringArray = entry["plurals"]
				plurals[-1] += _unquote(line)
				entry["plurals"] = plurals
			elif entry.has(field):
				entry[field] = String(entry[field]) + _unquote(line)
		elif line.begins_with("msgstr["):
			field = "plurals"
			var plurals: PackedStringArray = entry["plurals"]
			plurals.append(_unquote(line.substr(line.find("]") + 1)))
			entry["plurals"] = plurals
		else:
			field = {"msgctxt": "context", "msgid": "id", "msgid_plural": "plural", "msgstr": "str"}.get(line.get_slice(" ", 0), "")
			if not field.is_empty():
				entry[field] = _unquote(line.substr(line.find(" ")))
	if not field.is_empty() and field != "comment":
		_file_away(out, entry)
	return out


static func _blank() -> Dictionary:
	return {"id": "", "context": "", "plural": "", "str": "", "plurals": PackedStringArray(), "fuzzy": false, "notes": PackedStringArray()}


static func _file_away(out: Dictionary, entry: Dictionary) -> void:
	var key := message_id(entry["id"], entry["context"])
	if not out.has(key):
		out[key] = entry


static func _unquote(quoted: String) -> String:
	var text := quoted.strip_edges()
	return text.substr(1, text.length() - 2).c_unescape() if text.length() > 1 else ""


static func escape(text: String) -> String:
	return text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r")


# --- checks ----------------------------------------------------------------------

## What keeps `template`, a parsed .pot, from being the one of `entries`: the
## texts "added" to the game since it was written, and those "gone" from it.
static func template_changes(template: Dictionary, entries: Dictionary) -> Dictionary:
	var added := PackedStringArray()
	var gone := PackedStringArray()
	for key: String in entries:
		if not template.has(key) or String(template[key]["plural"]) != String(entries[key]["plural"]):
			added.append(key)
	for key: String in template:
		if not key.is_empty() and not entries.has(key):
			gone.append(key)
	return {"added": added, "gone": gone}


## What is wrong with `catalog`'s translations of `template`: the texts "missing"
## (or left empty, or marked fuzzy), and the "bad" ones, whose formats or BBCode
## aren't those of the English, with why.
static func check(template: Dictionary, catalog: Dictionary) -> Dictionary:
	var missing := PackedStringArray()
	var bad := PackedStringArray()
	for key: String in template:
		if key.is_empty():
			continue
		var source: Dictionary = template[key]
		var entry: Dictionary = catalog.get(key, _blank())
		var plural := String(source["plural"])
		var texts: PackedStringArray = PackedStringArray([entry["str"]]) if plural.is_empty() else entry["plurals"]
		if texts.is_empty() or texts.has("") or bool(entry["fuzzy"]):
			missing.append(key)
			continue
		var wanted := [placeholders(source["id"])]
		if not plural.is_empty():
			wanted.append(placeholders(plural))
		for text: String in texts:
			if not wanted.has(placeholders(text)):
				bad.append("%s -> %s has %s, not %s" % [key.c_escape(), text.c_escape(), placeholders(text), wanted[0]])
				break
	return {"missing": missing, "bad": bad}


## What a text's caller fills in: its printf formats, in order (they are filled
## by place), then its {fields} and BBCode tags, sorted (they may move).
static func placeholders(text: String) -> PackedStringArray:
	if _placeholder == null:
		_placeholder = RegEx.create_from_string("%%|%[-+0]*[0-9]*(\\.[0-9]+)?[sdfvxXco]")
		_field = RegEx.create_from_string("\\{[A-Za-z_0-9]+\\}|\\[/?[a-z_]+(=[^\\]]*)?\\]")
	var out := PackedStringArray()
	var signs := PackedStringArray() # a %% may move too
	for found: RegExMatch in _placeholder.search_all(text):
		(signs if found.get_string() == "%%" else out).append(found.get_string())
	var fields := PackedStringArray()
	for found: RegExMatch in _field.search_all(text):
		fields.append(found.get_string())
	fields.sort()
	return out + signs + fields
