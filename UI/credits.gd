extends Control
## Who made the game. The long list is translated line by line, so its headings are and
## the works' and people's names stay as they are.

## The headings and sentences of credits.tscn: a new one goes here too.
const TEXTS: Array[String] = [ # l10n-begin
	"Credits", "Code", "Art", "Esc or B: back", "Music", "Sounds", "Pictures",
	"Found on OpenGameArt.org", "Made with Godot Engine (MIT)", "Online play with GodotSteam (MIT)",
] # l10n-end

## Label -> its lines in English.
var _lines := {}


func _ready() -> void:
	for label: Label in find_children("*", "Label"):
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_lines[label] = label.text.split("\n")
	_write()


func _write() -> void:
	for label: Label in _lines:
		var shown := PackedStringArray()
		for line: String in _lines[label]:
			shown.append(tr(line) if line in TEXTS else line)
		label.text = "\n".join(shown)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_write()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		visible = false
