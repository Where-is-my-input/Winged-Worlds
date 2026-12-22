class_name GameSettings
extends WimiSettings
## The player's options, on the autoload `Settings`: volumes, the window and
## the controls. Kept in user://settings.cfg.


## The languages of the game, each by its own name. English is in the texts themselves,
## the others in locale/<code>.po.
const LANGUAGES := { # l10n-skip-begin: each language is called by its own name
	"en": "English",
	"zh_CN": "简体中文",
	"zh_TW": "繁體中文",
	"ru": "Русский",
	"es": "Español",
	"pt_BR": "Português (Brasil)",
	"de": "Deutsch",
	"ja": "日本語",
	"fr": "Français",
	"pl": "Polski",
	"tr": "Türkçe",
	"ko": "한국어",
} # l10n-skip-end
## Seconds from the last change to the file: a slider being dragged is one change.
const SAVE_AFTER := 0.5
const ACTION_NAMES := { # l10n-begin
	"platformer_left": "Move left",
	"platformer_right": "Move right",
	"platformer_up": "Jump",
	"topdown_up": "Step up",
	"topdown_down": "Step down",
	"topdown_left": "Step left",
	"topdown_right": "Step right",
	"restart": "Restart",
	"pause": "Pause",
} # l10n-end

## What the PC speaks. A test or tool speaks English on any PC, unless it says otherwise.
var system_locale := "en" if is_script_run() else OS.get_locale()
## The device used last: what the controls on screen are written for.
var device := WimiInputDevice.new()
var _saving := Timer.new()
## Actions a trigger or stick is holding down.
var _pulled := {}


func _init() -> void:
	ThemeDB.get_default_theme().default_font = GameFont.current()
	ThemeDB.get_default_theme().default_font_size = GameFont.TEXT
	isolate_script_runs = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	audio_buses = ["Master", "BGM", "SFX"]
	audio_bus_labels = {"Master": "Everything", "BGM": "Music", "SFX": "Sound effects"} # l10n
	bindable_groups = [
		_group("Side view", ["platformer_left", "platformer_right", "platformer_up"]),
		_group("Grid", ["topdown_up", "topdown_down", "topdown_left", "topdown_right"]),
		_group("Game", ["restart", "pause"]),
	]
	for code: String in LANGUAGES:
		if can_show(LANGUAGES[code]):
			language_codes.append(code)
			language_names.append(LANGUAGES[code])


func _ready() -> void:
	super()
	_saving.one_shot = true
	_saving.wait_time = SAVE_AFTER
	_saving.timeout.connect(_save_changes)
	add_child(_saving)
	setting_changed.connect(func(_section: String, _key: String, _value: Variant) -> void: _saving.start())
	bindings_changed.connect(_saving.start)


## A browser tab closes without a word, so a change doesn't wait for the menu to close.
func _save_changes() -> void:
	if is_dirty():
		save()


func toggle_full_screen() -> void:
	set_window_mode(WindowMode.WINDOWED if window_mode != WindowMode.WINDOWED else WindowMode.BORDERLESS)


## Whether the game's font can draw `text`. A browser has no other font to turn to;
## elsewhere the system lends what is missing.
static func can_show(text: String, in_browser := OS.has_feature("web")) -> bool:
	if in_browser:
		for i in text.length():
			if text[i] != " " and not GameFont.current().has_char(text.unicode_at(i)):
				return false
	return true


## The language of the game closest to the system's `locale`, English when it has none:
## a Portuguese system gets Brazilian Portuguese, Hong Kong traditional Chinese.
func closest_language(locale: String) -> String:
	var best := "en"
	var likeness := 0
	for code in language_codes:
		var alike := TranslationServer.compare_locales(locale, code)
		if alike > likeness:
			best = code
			likeness = alike
	return best


func _set_locale(code: String) -> void:
	var chosen := code if not code.is_empty() else closest_language(system_locale)
	GameFont.use(chosen)
	TranslationServer.set_locale(chosen)


static func _group(title: String, actions: Array[String]) -> Dictionary:
	return {"title": title, "actions": actions.map(func(action: String) -> Array: return [action, ACTION_NAMES[action]])}


## The settings menu, closed and in the game's look.
static func menu() -> GameSettingsMenu:
	return GameSettingsMenu.new()


## Whether `event` is what puts `action` down. A trigger or stick tells every small change, so
## holding or letting go of one would count again.
func goes_down(event: InputEvent, action: StringName) -> bool:
	if not event.is_action_pressed(action):
		return false
	if not event is InputEventJoypadMotion:
		return true
	var held: bool = _pulled.get(action, false)
	_pulled[action] = true
	return not held


func _input(event: InputEvent) -> void:
	device.note(event)
	if event is InputEventJoypadMotion:
		for action: StringName in [&"restart", &"pause"]:
			if event.is_action(action):
				_pulled[action] = event.is_action_pressed(action)


## The first input of each action, on the device in use unless told: "A / D".
func shown_input(actions: Array[String], on_pad := device.pad) -> String:
	var slot := WimiInputEvents.Slot.PAD if on_pad else WimiInputEvents.Slot.KEYBOARD
	var style := WimiInputEvents.connected_pad_style()
	if style == WimiInputEvents.PadStyle.BOTH:
		style = WimiInputEvents.PadStyle.XBOX
	var names := PackedStringArray()
	for action in actions:
		names.append(input_name(get_binding(action, slot), style))
	return " / ".join(names)


func binding_label(action: String, slot: int, style := WimiInputEvents.PadStyle.BOTH) -> String:
	var names := PackedStringArray()
	for event in get_bindings(action, slot):
		names.append(input_name(event, style))
	return " / ".join(names) if not names.is_empty() else WimiInputEvents.NONE_LABEL


## What the player sees for `event`. The module's own names, but it leaves keys in
## English and would call the pad's Back button what the menus call going back.
static func input_name(event: InputEvent, style := WimiInputEvents.PadStyle.BOTH) -> String:
	var button := event as InputEventJoypadButton
	if button and button.button_index == JOY_BUTTON_BACK:
		return ["Back / Share", "Back", "Share"][style] # l10n-skip: printed on the controller
	var called := WimiInputEvents.label(event, style)
	return _key_name(called) if event is InputEventKey else called


## The keys with a word on them; a letter or a sign is the same everywhere.
static func _key_name(key: String) -> String:
	match key:
		"Space": return TranslationServer.translate("Space", "key")
		"Enter": return TranslationServer.translate("Enter", "key")
		"Escape": return TranslationServer.translate("Escape", "key")
		"Up": return TranslationServer.translate("Up", "key")
		"Down": return TranslationServer.translate("Down", "key")
		"Left": return TranslationServer.translate("Left", "key")
		"Right": return TranslationServer.translate("Right", "key")
		"Shift": return TranslationServer.translate("Shift", "key")
		"Ctrl": return TranslationServer.translate("Ctrl", "key")
		"Backspace": return TranslationServer.translate("Backspace", "key")
		"Delete": return TranslationServer.translate("Delete", "key")
		"Insert": return TranslationServer.translate("Insert", "key")
		"Home": return TranslationServer.translate("Home", "key")
		"End": return TranslationServer.translate("End", "key")
		"PageUp": return TranslationServer.translate("PageUp", "key")
		"PageDown": return TranslationServer.translate("PageDown", "key")
	return key
