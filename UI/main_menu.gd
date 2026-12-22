extends Control
## Play or continue, pick a stage already reached, and, once the game was finished,
## choose the two colours.

@onready var buttons: Container = $Container
@onready var continue_button: Button = $Container/BoxContainer/Continue
@onready var play: Button = $Container/BoxContainer/Play
@onready var two_players: Button = $Container/BoxContainer/TwoPlayers
@onready var online: Button = $Container/BoxContainer/Online
@onready var stage_select: Button = $Container/BoxContainer/StageSelect
@onready var settings_button: Button = $Container/BoxContainer/Settings
@onready var credits_button: Button = $Container/BoxContainer/Credits
@onready var color_0: ColorPickerButton = $Container/BoxContainer/Colors/color0
@onready var color_1: ColorPickerButton = $Container/BoxContainer/Colors/color1
@onready var quit: Button = $Container/BoxContainer/Quit
@onready var credits: Control = $credits
@onready var timer: Timer = $Timer

var settings_menu := GameSettings.menu()
var characters := MenuCharacters.new()


func _ready() -> void:
	theme = GameTheme.build()
	WorldsBackdrop.behind(self)
	add_child(characters)
	move_child(characters, 1)
	credits.visible = false
	credits.hidden.connect(credits_button.grab_focus)
	add_child(settings_menu)
	settings_menu.closed.connect(_settings_closed)
	color_0.color = Global.color0
	color_1.color = Global.color1
	color_0.popup_closed.connect(_keep_colors)
	color_1.popup_closed.connect(_keep_colors)
	_show_players()
	online.visible = Online.is_possible()
	stage_select.visible = Global.progress.has_choice()
	$Container/BoxContainer/Colors.visible = Global.gameCleared
	for choice: ColorPickerButton in [color_0, color_1]:
		_plain(choice.get_picker())
	quit.visible = not OS.has_feature("web")
	continue_button.visible = not Global.progress.run().is_empty()
	if continue_button.visible:
		play.text = "New game" # l10n
		continue_button.grab_focus()
	else:
		play.grab_focus()


func _on_continue_pressed() -> void:
	Global.continueRun()


func _on_play_pressed() -> void:
	Global.playStage(0)


## The join screen, or back to one player.
func _on_two_players_pressed() -> void:
	if not Global.players.are_two():
		get_tree().change_scene_to_file("res://UI/two_players.tscn")
		return
	Global.players.seat_one()
	_show_players()


func _show_players() -> void:
	var players := Global.players
	two_players.text = "One player" if players.are_two() else "Two players" # l10n
	characters.name_players([players.device_name(players.seat(Players.Seat.SIDE)), players.device_name(players.seat(Players.Seat.GRID))] if players.are_two() else [])


func _on_online_pressed() -> void:
	if Global.players.are_two():
		Global.players.seat_one()
	Global.online.notice = ""
	get_tree().change_scene_to_file(Online.SCREEN)


func _on_stage_select_pressed() -> void:
	get_tree().change_scene_to_file("res://UI/stage_select.tscn")


func _on_settings_pressed() -> void:
	buttons.visible = false
	settings_menu.open()


func _settings_closed() -> void:
	buttons.visible = true
	settings_button.grab_focus()


func _on_credits_pressed() -> void:
	credits.visible = true
	credits_button.release_focus()


func _on_quit_pressed() -> void:
	# quit() alone tells nobody, and closing is when the run and settings are kept.
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()


## Only what has no words: the picker's own are in English whatever the language.
func _plain(picker: ColorPicker) -> void:
	picker.edit_alpha = false
	picker.can_add_swatches = false
	picker.presets_visible = false
	picker.sampler_visible = false
	picker.color_modes_visible = false
	picker.hex_visible = false


func _on_color_0_color_changed(color: Color) -> void:
	Global.color0 = color


func _on_color_1_color_changed(color: Color) -> void:
	Global.color1 = color


func _keep_colors() -> void:
	Global.progress.keep_color("color0", Global.color0)
	Global.progress.keep_color("color1", Global.color1)


func _input(event: InputEvent) -> void:
	if not timer.is_stopped() or settings_menu.is_open() or not event.is_pressed():
		return
	characters.swap()
	timer.start(0.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_show_players()
