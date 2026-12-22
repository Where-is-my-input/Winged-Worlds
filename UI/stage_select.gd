extends Control
## Every stage as a button, numbered from 1 in the order they are played.
## Those not reached yet are greyed out.

const COLUMNS := 5


func _ready() -> void:
	theme = GameTheme.build()
	WorldsBackdrop.behind(self)
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	center.add_child(card)
	card.add_child(column)
	column.add_child(WimiUiFactory.label("Stage select", &"TitleLabel", false, HORIZONTAL_ALIGNMENT_CENTER))
	var stages := GridContainer.new()
	stages.name = "Stages"
	stages.columns = COLUMNS
	stages.add_theme_constant_override("h_separation", 12)
	stages.add_theme_constant_override("v_separation", 12)
	column.add_child(stages)
	for index in Stages.ORDER.size():
		var button := WimiUiFactory.button(str(index + 1), Global.playStage.bind(index))
		button.name = "Stage%d" % (index + 1)
		button.custom_minimum_size = Vector2(88, 56)
		button.disabled = not Global.progress.is_open(index)
		if button.disabled:
			button.focus_mode = Control.FOCUS_NONE
		stages.add_child(button)
	column.add_child(WimiUiFactory.button("Back", _back))
	var focus := WimiFocus.new()
	focus.root = self
	add_child(focus)


func _back() -> void:
	get_tree().change_scene_to_file("res://UI/main_menu.tscn")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
