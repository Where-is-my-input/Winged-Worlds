class_name GameSettings
extends WimiSettings
## The player's options, on the autoload `Settings`: volumes, the window and
## the controls. Kept in user://settings.cfg.


## The device used last: what the controls on screen are written for.
var device := WimiInputDevice.new()


func _init() -> void:
	isolate_script_runs = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	audio_buses = ["Master", "BGM", "SFX"]
	audio_bus_labels = {"Master": "Everything", "BGM": "Music", "SFX": "Sound effects"}
	bindable_groups = [
		{"title": "Side view", "actions": [
			["platformer_left", "Move left"], ["platformer_right", "Move right"], ["platformer_up", "Jump"]]},
		{"title": "Grid", "actions": [
			["topdown_up", "Step up"], ["topdown_down", "Step down"],
			["topdown_left", "Step left"], ["topdown_right", "Step right"]]},
		{"title": "Game", "actions": [["restart", "Restart"], ["pause", "Pause"]]},
	]


func toggle_full_screen() -> void:
	set_window_mode(WindowMode.WINDOWED if window_mode != WindowMode.WINDOWED else WindowMode.BORDERLESS)


## The settings menu, closed and in the game's look.
static func menu() -> WimiSettingsMenu:
	var made: WimiSettingsMenu = preload("res://addons/wimi_settings/wimi_settings_menu.tscn").instantiate()
	made.theme = GameTheme.build()
	made.panel_size = Vector2(1060, 600)
	made.show_general = false
	made.show_render_scale = false
	made.show_msaa = false
	made.show_fxaa = false
	return made


func _input(event: InputEvent) -> void:
	device.note(event)


## The first input of each action, on the device in use unless told: "A / D".
func shown_input(actions: Array[String], on_pad := device.pad) -> String:
	var slot := WimiInputEvents.Slot.PAD if on_pad else WimiInputEvents.Slot.KEYBOARD
	var style := WimiInputEvents.connected_pad_style()
	if style == WimiInputEvents.PadStyle.BOTH:
		style = WimiInputEvents.PadStyle.XBOX
	var names := PackedStringArray()
	for action in actions:
		names.append(WimiInputEvents.label(get_binding(action, slot), style))
	return " / ".join(names)
