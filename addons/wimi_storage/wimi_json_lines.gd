@tool
class_name WimiJsonLines
extends RefCounted
## An append-only log of JSON values, one per line (JSON Lines): a history of
## attempts, matches or events that only ever grows, written a line at a time
## instead of rewriting a whole save.
##
##   WimiJsonLines.append("user://attempts.jsonl", {"word": "ねこ", "ok": true})
##   var last_50 := WimiJsonLines.read("user://attempts.jsonl", 50)
##
## A game killed mid-append leaves at most a torn last line: read() skips
## lines that don't parse, and the next append() starts on a fresh line so the
## torn one never swallows it.


## Appends `entry` (anything JSON can hold) as one line
## (WimiStorage.append_line), creating the file and its folder when needed. An
## append that fails leaves the log as it was.
static func append(path: String, entry: Variant) -> Error:
	return WimiStorage.append_line(path, JSON.stringify(entry))


## The entries in the log, oldest first; with `last` > 0, only the newest
## `last` of them. Lines that don't parse (a torn line from a crash) are
## skipped. A missing file reads [].
static func read(path: String, last: int = 0) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path):
		return out
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return out
	var json := JSON.new()
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line.is_empty() or json.parse(line) != OK:
			continue
		out.append(json.data)
		if last > 0 and out.size() > last:
			out.pop_front()
	file.close()
	return out
