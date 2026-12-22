class_name GameSettingsMenu
extends WimiSettingsMenu
## The settings menu in the game's look. The module writes its texts once, as it is
## built; this one is built again when the language changes, where the player was.


func _init() -> void:
	super()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = GameTheme.build()
	panel_size = Vector2(1120, 620)
	show_render_scale = false
	show_msaa = false
	show_fxaa = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _built:
		# Not at once: the drop-down that chose the language is still telling.
		_build_in_this_language.call_deferred()


## The module sets a few sizes of its own, between the ones the pixel font is even at,
## and a keyboard column too narrow for its heading.
func _rebuild() -> void:
	super()
	for label: Label in find_children("*", "Label", true, false):
		if label.name == &"Title":
			label.add_theme_font_size_override("font_size", GameFont.TITLE)
		elif label.has_theme_font_size_override("font_size"):
			label.add_theme_font_size_override("font_size", GameFont.TEXT)
			label.add_theme_color_override("font_color", GameTheme.ACCENT)
	for cell: Control in find_children("*", "Control", true, false):
		if cell.custom_minimum_size.x == 190.0:
			cell.custom_minimum_size.x = 215.0


func _build_in_this_language() -> void:
	if not is_inside_tree():
		return
	var tab := _tabs.current_tab
	var choosing := _language != null and _language.has_focus()
	_rebuild()
	_tabs.current_tab = tab
	_refresh_status()
	_show_tab_hint()
	if not is_open():
		return
	if choosing:
		_language.grab_focus()
	else:
		_tabs.get_tab_bar().grab_focus()


## The module's line names the input its own way: here as everywhere else in the game.
func _finish_capture(event: InputEvent) -> void:
	super(event)
	var style := current_pad_style()
	_hint.text = _hint.text.replace(WimiInputEvents.label(event, style), GameSettings.input_name(event, style))
