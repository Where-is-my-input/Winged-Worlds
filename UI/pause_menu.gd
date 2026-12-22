class_name PauseMenu
extends CanvasLayer
## The menu over a paused stage: resume, restart, stage select, main menu.
## The stage opens it; it only pauses the tree and says what was chosen.

signal restart_chosen
signal opened
signal closed

const MAIN_MENU := "res://UI/main_menu.tscn"
const STAGE_SELECT := "res://UI/stage_select.tscn"
## What moves the characters. The keys and buttons that choose in a menu move
## them too (pad A steps down, Space jumps), so the game goes on only once
## these are let go.
const MOVES: Array[StringName] = [
	&"topdown_up", &"topdown_down", &"topdown_left", &"topdown_right",
	&"platformer_up", &"platformer_down", &"platformer_left", &"platformer_right",
]

## True from opening until the game goes on.
var is_open := false
## The other player, over the network, has the game paused too.
var held := false

var _panel: Control
var _missing: Label
var _resume: Button
var _stage_select: Button
var _settings_button: Button
var _settings_menu: WimiSettingsMenu


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func open() -> void:
	if is_open:
		return
	is_open = true
	get_tree().paused = true
	_stage_select.visible = Global.progress.has_choice() and not Global.online.is_guest()
	_show_missing()
	visible = true
	_resume.grab_focus()
	opened.emit()


## Out of the way at once: the stage restarts.
func close() -> void:
	if not is_open:
		return
	visible = false
	is_open = false
	if _settings_menu.is_open():
		_settings_menu.close()
	_panel.visible = true
	closed.emit()


## Says which player's controller is unplugged.
func _show_missing() -> void:
	var who := Global.players.missing()
	_missing.visible = not who.is_empty()
	_missing.text = tr("%s is unplugged") % who


func resume() -> void:
	if not visible:
		return
	visible = false
	var losses := Global.players.losses
	while MOVES.any(func(action: StringName) -> bool: return Input.is_action_pressed(Global.players.action(action))):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if not is_open:
		return
	if Global.players.losses != losses:
		# A controller went while waiting.
		visible = true
		_resume.grab_focus()
		return
	is_open = false
	closed.emit()
	get_tree().paused = held


func _input(event: InputEvent) -> void:
	if _settings_menu.is_open():
		return
	if visible and (Settings.goes_down(event, &"pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		resume()


func _open_settings() -> void:
	_panel.visible = false
	_settings_menu.open()


func _settings_closed() -> void:
	_panel.visible = true
	_settings_button.grab_focus()


func _on_restart() -> void:
	close()
	restart_chosen.emit()
	is_open = false
	closed.emit()


func _leave_to(scene: String) -> void:
	Global.leaveRun()
	if Global.online.together():
		if scene == MAIN_MENU:
			Global.online.leave()
		else:
			Global.online.call_back()
	get_tree().paused = false
	get_tree().change_scene_to_file(scene)


func _build() -> void:
	_panel = Control.new()
	_panel.theme = GameTheme.build()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	WimiUiFactory.background(_panel, Color(0, 0, 0, 0.6))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(center)
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	card.custom_minimum_size.x = 320
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)
	column.add_child(WimiUiFactory.label("Paused", &"TitleLabel", false, HORIZONTAL_ALIGNMENT_CENTER))
	_missing = WimiUiFactory.label("", &"", false, HORIZONTAL_ALIGNMENT_CENTER)
	_missing.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_missing.name = "Missing"
	column.add_child(_missing)
	Global.players.changed.connect(_show_missing)
	_resume = _add(column, "Resume", resume)
	_add(column, "Restart", _on_restart)
	_stage_select = _add(column, "Stage select", _leave_to.bind(STAGE_SELECT))
	_settings_button = _add(column, "Settings", _open_settings)
	_add(column, "Main menu", _leave_to.bind(MAIN_MENU))
	var focus := WimiFocus.new()
	focus.grab_focus = false
	focus.root = _panel
	add_child(focus)
	_settings_menu = GameSettings.menu()
	_settings_menu.closed.connect(_settings_closed)
	add_child(_settings_menu)


func _add(column: Control, text: String, chosen: Callable) -> Button:
	var button := WimiUiFactory.button(text, chosen)
	button.name = text.to_pascal_case()
	column.add_child(button)
	return button


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_missing()
