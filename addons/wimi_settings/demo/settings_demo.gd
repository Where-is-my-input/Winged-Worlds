extends Control
## WimiSettings + WimiSettingsMenu without autoloads: a settings node of its
## own (writing user://wimi_settings_demo.cfg), a few demo actions to rebind,
## and the menu over it. The demo actions are removed again on exit.

const DEMO_ACTIONS := {
	"demo_move_left": [KEY_A, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "dir": -1}, {"type": "joy_button", "button": JOY_BUTTON_DPAD_LEFT}],
	"demo_move_right": [KEY_D, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "dir": 1}, {"type": "joy_button", "button": JOY_BUTTON_DPAD_RIGHT}],
	"demo_jump": [KEY_SPACE, {"type": "joy_button", "button": JOY_BUTTON_A}],
	"demo_attack": [{"type": "mouse_button", "button": MOUSE_BUTTON_LEFT}, {"type": "joy_button", "button": JOY_BUTTON_X}],
	"demo_interact": [KEY_E, {"type": "joy_button", "button": JOY_BUTTON_Y}],
}

var _settings: WimiSettings
var _menu: WimiSettingsMenu
var _readout: Label
var _open_button: Button
var _before: Dictionary


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_before = WimiInputActions.snapshot(DEMO_ACTIONS.keys())
	_settings = WimiSettings.new()
	_settings.file_path = "user://wimi_settings_demo.cfg"
	_settings.audio_buses = ["Master"]
	_settings.default_actions = DEMO_ACTIONS
	_settings.bindable_groups = [
		{"title": "Movement", "actions": [["demo_move_left", "Move left"], ["demo_move_right", "Move right"], ["demo_jump", "Jump"]]},
		{"title": "Hands", "actions": [["demo_attack", "Attack"], ["demo_interact", "Interact"]]},
	]
	_settings.deadzone_groups = {"move": ["demo_move_left", "demo_move_right"]}
	_settings.definitions = {
		"look_sensitivity": {"default": 1.0, "min": 0.25, "max": 3.0, "label": "Look sensitivity"},
		"subtitles": {"default": true, "label": "Subtitles"},
		"difficulty": {"default": 1, "choices": [0, 1, 2], "choice_labels": ["Easy", "Normal", "Hard"], "label": "Difficulty"},
		"player_name": {"default": "Player", "label": "Name"},
	}
	add_child(_settings)

	var column := VBoxContainer.new()
	column.position = Vector2(24, 56)
	add_child(column)
	_open_button = Button.new()
	_open_button.text = "Open settings"
	_open_button.pressed.connect(_open_menu)
	column.add_child(_open_button)
	_readout = Label.new()
	column.add_child(_readout)

	_menu = (load("res://addons/wimi_settings/wimi_settings_menu.tscn") as PackedScene).instantiate()
	_menu.settings = _settings
	_menu.closed.connect(func() -> void: _open_button.grab_focus())
	add_child(_menu)
	_open_menu()


func _exit_tree() -> void:
	WimiInputActions.restore(_before)


func _process(_delta: float) -> void:
	var held := PackedStringArray()
	for action: String in DEMO_ACTIONS:
		if Input.is_action_pressed(action):
			held.append(_settings.action_label(action))
	_readout.text = "Held: %s\nLook sensitivity %.2f, difficulty %d, subtitles %s\nFile: %s%s" % [
		", ".join(held) if not held.is_empty() else "-",
		_settings.get_float("look_sensitivity"), _settings.get_int("difficulty"),
		"on" if _settings.get_bool("subtitles") else "off",
		_settings.file_path, " (unsaved changes)" if _settings.is_dirty() else ""]


func _open_menu() -> void:
	_menu.open()
