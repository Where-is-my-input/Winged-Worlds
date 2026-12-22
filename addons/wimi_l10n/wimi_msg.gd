class_name WimiMsg
extends RefCounted
## A message for a player's screen that travels before it is translated: a key and its
## values, as an Array. A host sends it, and every machine shows it in its own language:
##
##   show_toast.rpc(WimiMsg.make("%s restarted the room", ["Ana"]))      # the host
##   if WimiMsg.is_valid(msg):                                           # everybody, in show_toast()
##       toast.text = WimiMsg.text(msg)
##
## A value that is an Array is a message of its own, translated too: make("Only %s can
## pick up: %s", ["A", make("Carrot")]). Any other value (a player's name, a number) goes in
## as it is, never translated, and never read as a format: a player called "%s" or "{1}"
## is shown so.
##
## The translated text says where the values go: "{0}", "{1}"… in whatever order that
## language wants them, or "%s", "%d", "%.1f"… one after the other. A text with a "{0}" in
## it takes no "%".

## What is_valid() lets in from another machine.
const MAX_DEPTH := 4
const MAX_VALUES := 8
const MAX_LENGTH := 2000

static var _slot: RegEx = RegEx.create_from_string("\\{([^{}]+)\\}")
static var _format: RegEx = RegEx.create_from_string("%(%|[-+0]*[0-9]*(?:\\.[0-9]+)?[sdfxXoc])")


static func make(key: String, values: Array = []) -> Array:
	var out: Array = [key]
	out.append_array(values)
	return out


## `msg` in this machine's language. A String alone is a key without values; "" for
## anything that is no message. `names`: func(name: String) -> String, what a "{name}" that
## is no number stands for in every text (the button of an action: "[{interact}] Pick up
## {0}"), or "" to leave it as it is.
static func text(msg: Variant, names: Callable = Callable()) -> String:
	return _text(msg, names, 0)


## `template`, already translated, with its values in. All in one pass: what a value
## says is never filled in again. A slot with no value stays as it is.
static func fill(template: String, values: Array, names: Callable = Callable()) -> String:
	var numbered := false
	for found in _slot.search_all(template):
		numbered = numbered or found.get_string(1).is_valid_int()
	var out := ""
	var at := 0
	var next := 0
	while at < template.length():
		var here := template[at]
		if here == "{":
			var slot := _slot.search(template, at)
			if slot != null and slot.get_start() == at:
				var known := _slot_value(slot.get_string(1), values, names)
				if not known.is_empty():
					out += known[0]
					at = slot.get_end()
					continue
		elif here == "%" and not numbered and not values.is_empty():
			var format := _format.search(template, at)
			if format != null and format.get_start() == at:
				if format.get_string() == "%%":
					out += "%"
					at = format.get_end()
					continue
				if next < values.size():
					out += _formatted(format.get_string(), values[next])
					next += 1
					at = format.get_end()
					continue
		out += here
		at += 1
	return out


## Whether `msg`, from another machine, is a message: a key, then up to MAX_VALUES texts,
## numbers or messages, MAX_DEPTH deep, no text longer than MAX_LENGTH.
static func is_valid(msg: Variant) -> bool:
	return _is_valid(msg, 0)


static func _text(msg: Variant, names: Callable, depth: int) -> String:
	if msg is String or msg is StringName:
		return "" if str(msg).is_empty() else fill(String(TranslationServer.translate(str(msg))), [], names)
	if not msg is Array or depth > MAX_DEPTH:
		return ""
	var parts: Array = msg
	if parts.is_empty() or not (parts[0] is String or parts[0] is StringName) or str(parts[0]).is_empty():
		return ""
	var values: Array = []
	for i in range(1, parts.size()):
		var value: Variant = parts[i]
		values.append(_text(value, names, depth + 1) if value is Array else value)
	return fill(String(TranslationServer.translate(str(parts[0]))), values, names)


## [what goes in the slot], or [] when nothing does.
static func _slot_value(slot: String, values: Array, names: Callable) -> Array[String]:
	if slot.is_valid_int():
		var index := slot.to_int()
		if index >= 0 and index < values.size():
			return [str(values[index])]
		return []
	if names.is_valid():
		var said := str(names.call(slot))
		if not said.is_empty():
			return [said]
	return []


## `value` written as `format` says, or just as it is when it isn't of that kind (a
## message from an older or a dishonest host never raises an error).
static func _formatted(format: String, value: Variant) -> String:
	var kind := format[format.length() - 1]
	if kind == "s":
		return format % str(value)
	if (value is int or value is float) and kind != "c":
		return format % value
	return str(value)


static func _is_valid(msg: Variant, depth: int) -> bool:
	if depth > MAX_DEPTH or not msg is Array:
		return false
	var parts: Array = msg
	if parts.is_empty() or parts.size() > MAX_VALUES + 1 or not parts[0] is String or str(parts[0]).is_empty():
		return false
	for value: Variant in parts:
		if value is Array:
			if not _is_valid(value, depth + 1):
				return false
		elif value is String:
			if (value as String).length() > MAX_LENGTH:
				return false
		elif not (value is int or value is float):
			return false
	return true
