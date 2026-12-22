class_name WimiSettingsMenu
extends Control
## A ready-made settings screen for a WimiSettings node, built from plain
## controls: General (the values that have a "label"; "tab": "Display", "Audio" or
## "Controls" in a definition puts its row on that tab), Audio, Display and
## Controls tabs. Every widget calls straight into the settings, so a change
## is live at once; closing saves the file.
##
##   var menu: WimiSettingsMenu = preload("res://addons/wimi_settings/wimi_settings_menu.tscn").instantiate()
##   menu.settings = $Settings      # or leave it to find `settings_path` (/root/Settings)
##   add_child(menu)
##   menu.open()
##   await menu.closed
##
## Mouse, keyboard and gamepad all work: focus starts on the tab bar,
## ui_left/ui_right switch tabs there, LB/RB switch them anywhere, ui_cancel
## (Esc, pad B) closes. To rebind, activate a binding button (click, Enter,
## pad A) and press the new input. Esc cancels, and so does a pad button while
## a keyboard binding waits or a mouse click while a pad one does (the wait is a
## WimiBindingCapture, which a game's own controls screen can use too). Right-click,
## Delete/Backspace or `clear_pad_button` on a binding clears it. An input of the
## settings' `reserved_actions` is turned down, and the binding goes on waiting.
##
## All text is English through tr(); action, bus and value labels come from
## the settings node and are tr()'d here too.

## The menu closed (and saved, with `save_on_close`).
signal closed
## A binding started waiting for its new input (true), or stopped (false): a game
## whose own nodes read the pad while the menu is up (WimiFocus, say) quiets them.
signal capture_changed(waiting: bool)

## Tabs a value's definition may name with "tab"; anything else is General.
const VALUE_TABS: PackedStringArray = ["General", "Audio", "Display", "Controls"]

## Where to find the settings when `settings` is not set before _ready.
@export var settings_path: NodePath = ^"/root/Settings"
## Visible from the start (otherwise call open()).
@export var start_open := false
## Write the settings file on close().
@export var save_on_close := true
@export var title := "Settings"
@export_group("Tabs")
@export var show_general := true
@export var show_audio := true
@export var show_display := true
## A row that picks one of the settings' `quality_presets` (when there are any).
@export var show_quality := true
@export var show_render_scale := true
@export var show_msaa := true
@export var show_fxaa := true
@export var show_controls := true
@export_group("Controls")
## How pad inputs are named; with `detect_pad_style`, a connected pad's own
## naming wins.
@export var pad_style: WimiInputEvents.PadStyle = WimiInputEvents.PadStyle.BOTH
@export var detect_pad_style := true
## How far a stick or trigger must travel to count as the new binding, so a
## pad resting slightly off-centre does not bind itself.
@export_range(0.1, 1.0) var axis_capture_threshold := 0.6
## Pad button that clears the focused binding; JOY_BUTTON_INVALID for none.
@export var clear_pad_button: JoyButton = JOY_BUTTON_X
## Pad buttons that give up a binding that waits, in either column (and so can
## never be bound here): B, so that a player with only a pad can back out.
@export var cancel_pad_buttons: Array[int] = []
## LB/RB switch tabs.
@export var pad_switches_tabs := true
@export_group("Look")
@export var panel_size := Vector2(820, 560)
## Drawn over whatever is behind the menu; transparent for none.
@export var dim_color := Color(0, 0, 0, 0.6)
@export var warn_color := Color(0.95, 0.75, 0.35)

## The settings shown. Setting it rebuilds the menu.
var settings: WimiSettings:
	set = set_settings

var _tabs: TabContainer
var _hint: Label
var _status: Label
## action -> [keyboard Button, pad Button]
var _binding_buttons: Dictionary = {}
var _volume_sliders: Dictionary = {}
var _value_widgets: Dictionary = {}
var _value_labels: Dictionary = {}
var _deadzone_sliders: Dictionary = {}
var _percent_labels: Dictionary = {}
var _window_mode: OptionButton
var _window_size: OptionButton
var _language: OptionButton
var _vsync: CheckButton
var _fps: OptionButton
var _quality: OptionButton
var _render_scale: HSlider
var _msaa: OptionButton
var _fxaa: CheckButton
## The binding waiting for its new input, if any.
var _capture := WimiBindingCapture.new()
## The game's own buttons (add_game_button()), kept as the menu is built again.
var _game_buttons: Array[Dictionary] = []
var _button_row: HBoxContainer
var _built := false


func _init() -> void:
	# A settings screen usually opens over a paused game.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	# Texts are tr()'d as they are set; keep Godot from translating them twice.
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if settings == null and not settings_path.is_empty():
		settings = get_node_or_null(settings_path) as WimiSettings
	if not _built:
		_rebuild()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	visible = false
	if start_open:
		open()


func set_settings(value: WimiSettings) -> void:
	if value == settings:
		return
	_connect_settings(false)
	settings = value
	_connect_settings(true)
	if is_inside_tree():
		_rebuild()


## Shows the menu with every widget at the current value, focus on the tabs.
func open() -> void:
	_sync_from_settings()
	_refresh_status()
	for entry in _game_buttons:
		_refresh_game_button(entry)
	_show_tab_hint()
	_show_menu()


## Hides the menu (saving with `save_on_close`) and emits `closed`.
func close() -> void:
	if not visible:
		return
	_cancel_capture()
	if save_on_close and settings != null:
		settings.save()
	_hide_menu()
	closed.emit()


## How open() puts the menu on the screen and gives it the focus. Override this
## and _hide_menu() for a game whose panels are shown by something of its own (one
## that focuses the first row and gives the focus back afterwards, say).
func _show_menu() -> void:
	visible = true
	if _tabs != null:
		_tabs.get_tab_bar().grab_focus()


## How close() takes the menu off the screen; see _show_menu().
func _hide_menu() -> void:
	visible = false


## A button of the game's own beside Back, on every tab: End Round for the host of
## a match, Leave... `text` is English, tr()'d here. `shown` (a func() -> bool)
## says at each open() whether it is there; without one it always is. Pressed, it
## closes the menu first (`closes`), then calls `pressed`. Returns the button,
## which is made anew if the menu is built again (new settings): find it by its
## name then (null before the menu is in the tree).
func add_game_button(button_name: String, text: String, pressed: Callable, shown: Callable = Callable(), closes: bool = true) -> Button:
	var entry := {"name": button_name, "text": text, "pressed": pressed, "shown": shown, "closes": closes}
	_game_buttons.append(entry)
	return _build_game_button(entry) if _built else null


## The tabs, for a game's own focus wiring.
func tab_container() -> TabContainer:
	return _tabs


## The button that closes the menu.
func back_button() -> Button:
	return _button_row.get_node(^"Back") as Button if _button_row != null else null


func is_open() -> bool:
	return visible


## Whether a binding is waiting for its new input.
func is_capturing() -> bool:
	return _capture.is_capturing()


## The binding button of `action` in `slot` (WimiInputEvents.Slot), or null.
func binding_button(action: String, slot: int) -> Button:
	var buttons: Array = _binding_buttons.get(action, [])
	return buttons[slot] as Button if slot < buttons.size() else null


## The naming used for pad inputs now.
func current_pad_style() -> WimiInputEvents.PadStyle:
	if detect_pad_style:
		var connected := WimiInputEvents.connected_pad_style()
		if connected != WimiInputEvents.PadStyle.BOTH:
			return connected
	return pad_style


# --- building ----------------------------------------------------------------

func _rebuild() -> void:
	_capture.cancel()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_binding_buttons.clear()
	_volume_sliders.clear()
	_value_widgets.clear()
	_value_labels.clear()
	_deadzone_sliders.clear()
	_percent_labels.clear()
	_window_mode = null
	_window_size = null
	_language = null
	_vsync = null
	_fps = null
	_quality = null
	_render_scale = null
	_msaa = null
	_fxaa = null
	_status = null

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = dim_color
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = panel_size
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var heading := Label.new()
	heading.name = "Title"
	heading.text = tr(title)
	heading.add_theme_font_size_override("font_size", 24)
	column.add_child(heading)

	_tabs = TabContainer.new()
	_tabs.name = "Tabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(_on_tab_changed)
	column.add_child(_tabs)
	if settings == null:
		var missing := Label.new()
		missing.name = "Missing"
		missing.text = tr("No settings node found at %s.") % String(settings_path)
		var page := MarginContainer.new()
		page.add_child(missing)
		_add_tab(page, "Settings")
	else:
		if show_general and not (_value_keys("General").is_empty() and settings.language_codes.is_empty()):
			_build_general()
		if show_audio and not (settings.available_buses().is_empty() and _value_keys("Audio").is_empty()):
			_build_audio()
		if show_display:
			_build_display()
		if show_controls and not (settings.bindable_actions().is_empty() and _value_keys("Controls").is_empty()):
			_build_controls()

	_hint = Label.new()
	_hint.name = "Hint"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(0, 40)
	column.add_child(_hint)
	_button_row = HBoxContainer.new()
	column.add_child(_button_row)
	# The game's buttons go before it, on the left; Back is on the right.
	var gap := Control.new()
	gap.name = "Gap"
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button_row.add_child(gap)
	var back := Button.new()
	back.name = "Back"
	back.text = tr("Back")
	back.custom_minimum_size = Vector2(120, 0)
	back.pressed.connect(close)
	_button_row.add_child(back)
	for entry in _game_buttons:
		_build_game_button(entry)
	_built = true
	_sync_from_settings()


func _build_game_button(entry: Dictionary) -> Button:
	var button := Button.new()
	button.name = str(entry["name"])
	button.text = tr(str(entry["text"]))
	button.pressed.connect(func() -> void:
		if bool(entry["closes"]):
			close()
		(entry["pressed"] as Callable).call())
	_button_row.add_child(button)
	_button_row.move_child(button, _button_row.get_node(^"Gap").get_index())
	entry["button"] = button
	_refresh_game_button(entry)
	return button


func _refresh_game_button(entry: Dictionary) -> void:
	var shown: Callable = entry["shown"]
	var button := entry.get("button") as Button
	if button != null:
		button.visible = not shown.is_valid() or bool(shown.call())


func _add_tab(content: Control, tab_title: String) -> void:
	content.name = tab_title
	_tabs.add_child(content)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, tr(tab_title))


## A scrolling page with a three-column grid: label, control, value.
func _page(tab_title: String) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.resized.connect(_keep_focus_in_sight.bind(scroll), CONNECT_DEFERRED)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_add_tab(scroll, tab_title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	return grid


## One row: `text`, the widget and its value; `tooltip` (English, tr()'d)
## over the label and the widget both.
func _row(grid: GridContainer, text: String, control: Control, value: Label = null, tooltip: String = "") -> void:
	var label := Label.new()
	label.text = tr(text)
	label.custom_minimum_size = Vector2(220, 0)
	if not tooltip.is_empty():
		label.tooltip_text = tr(tooltip)
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		control.tooltip_text = label.tooltip_text
	grid.add_child(label)
	control.focus_entered.connect(_show_row.bind(label), CONNECT_DEFERRED)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, 260.0)
	grid.add_child(control)
	if value == null:
		value = Label.new()
	value.custom_minimum_size = Vector2(70, 0)
	grid.add_child(value)


func _slider(node_name: String, low: float, high: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return slider


## The values with a "label" shown on `tab`: a definition's "tab" picks one of
## VALUE_TABS (a graphics option next to the display settings, say); any
## other, or none, is General.
func _value_keys(tab: String) -> PackedStringArray:
	var out := PackedStringArray()
	if settings == null:
		return out
	for key in settings.value_keys():
		var def := settings.definition(key)
		if not def.has("label"):
			continue
		var wanted := str(def.get("tab", "General"))
		if not VALUE_TABS.has(wanted):
			wanted = "General"
		if wanted == tab:
			out.append(key)
	return out


func _build_general() -> void:
	var grid := _page("General")
	if not settings.language_codes.is_empty():
		# Names are in their own language, so they are not tr()'d.
		_language = OptionButton.new()
		_language.name = "Language"
		_language.add_item(tr("System language"))
		for code in settings.language_codes:
			_language.add_item(settings.language_name(code))
		_language.item_selected.connect(func(index: int) -> void:
			settings.set_language("" if index == 0 else settings.language_codes[index - 1]))
		_row(grid, "Language", _language)
	_value_rows(grid, _value_keys("General"))


func _value_rows(grid: GridContainer, keys: PackedStringArray) -> void:
	for key in keys:
		var def := settings.definition(key)
		var default_value: Variant = def["default"]
		var choices: Array = def.get("choices", []) if typeof(def.get("choices")) == TYPE_ARRAY else []
		var widget: Control
		var value_label := Label.new()
		if typeof(default_value) == TYPE_BOOL:
			var check := CheckButton.new()
			check.toggled.connect(func(on: bool) -> void: settings.set_value(key, on))
			widget = check
		elif not choices.is_empty():
			var option := OptionButton.new()
			var names: Array = def.get("choice_labels", []) if typeof(def.get("choice_labels")) == TYPE_ARRAY else []
			for i in choices.size():
				option.add_item(tr(str(names[i])) if i < names.size() else str(choices[i]))
			option.item_selected.connect(func(index: int) -> void: settings.set_value(key, choices[index]))
			widget = option
		elif (typeof(default_value) == TYPE_INT or typeof(default_value) == TYPE_FLOAT) and def.has("min") and def.has("max"):
			var whole := typeof(default_value) == TYPE_INT
			var low := float(def["min"])
			var high := float(def["max"])
			var step := float(def.get("step", 1.0 if whole else 0.01))
			var slider := _slider("Value_%s" % key, low, high, step)
			# Snapped, so the file says 1.5 rather than 1.4999999999999998.
			slider.value_changed.connect(func(v: float) -> void: settings.set_value(key, snappedf(v, step)))
			widget = slider
			_value_labels[key] = value_label
		elif typeof(default_value) == TYPE_INT or typeof(default_value) == TYPE_FLOAT:
			var spin := SpinBox.new()
			spin.allow_greater = true
			spin.allow_lesser = true
			spin.step = float(def.get("step", 1.0 if typeof(default_value) == TYPE_INT else 0.01))
			spin.value_changed.connect(func(v: float) -> void: settings.set_value(key, v))
			widget = spin
		else:
			var edit := LineEdit.new()
			edit.text_changed.connect(func(text: String) -> void: settings.set_value(key, text))
			widget = edit
		widget.name = "Value_%s" % key
		_value_widgets[key] = widget
		_row(grid, str(def["label"]), widget, value_label, str(def.get("tooltip", "")))


func _build_audio() -> void:
	var grid := _page("Audio")
	for bus in settings.available_buses():
		var slider := _slider("Volume_%s" % bus, 0.0, 100.0, 1.0)
		var value := Label.new()
		slider.value_changed.connect(func(v: float) -> void:
			settings.set_volume(bus, v / 100.0)
			value.text = "%d%%" % roundi(v))
		_volume_sliders[bus] = slider
		_percent_labels[slider] = value
		_row(grid, settings.bus_label(bus), slider, value)
	_value_rows(grid, _value_keys("Audio"))


func _build_display() -> void:
	var grid := _page("Display")
	_window_mode = OptionButton.new()
	_window_mode.name = "WindowMode"
	for text in WimiSettings.WINDOW_MODE_LABELS:
		_window_mode.add_item(tr(text))
	_window_mode.item_selected.connect(func(index: int) -> void: settings.set_window_mode(index))
	_row(grid, "Window mode", _window_mode)
	if not settings.window_sizes.is_empty():
		_window_size = OptionButton.new()
		_window_size.name = "WindowSize"
		for i in settings.window_sizes.size():
			_window_size.add_item(settings.window_size_label(i))
		_window_size.item_selected.connect(func(index: int) -> void: settings.set_window_size(index))
		_row(grid, "Window size", _window_size)
	_vsync = CheckButton.new()
	_vsync.name = "Vsync"
	_vsync.toggled.connect(func(on: bool) -> void: settings.set_vsync(on))
	_row(grid, "Vertical sync", _vsync)
	_fps = OptionButton.new()
	_fps.name = "MaxFps"
	_fill_fps()
	_fps.item_selected.connect(func(index: int) -> void: settings.set_max_fps(_fps.get_item_id(index)))
	_row(grid, "Frame rate limit", _fps)
	if show_quality and not settings.quality_presets.is_empty():
		# Right over the options it sets. "Custom" says none of them fits what the
		# options are on; it is nothing to pick.
		_quality = OptionButton.new()
		_quality.name = "Quality"
		for text in settings.quality_preset_names():
			_quality.add_item(tr(text))
		_quality.add_item(tr("Custom"))
		_quality.set_item_disabled(_quality.item_count - 1, true)
		_quality.item_selected.connect(func(index: int) -> void: settings.apply_quality_preset(index))
		_row(grid, "Quality", _quality)
	if show_render_scale:
		_render_scale = _slider("RenderScale", settings.min_render_scale * 100.0, 100.0, 5.0)
		var value := Label.new()
		_render_scale.value_changed.connect(func(v: float) -> void:
			settings.set_render_scale(v / 100.0)
			value.text = "%d%%" % roundi(v))
		_percent_labels[_render_scale] = value
		_row(grid, "3D render scale", _render_scale, value)
	if show_msaa:
		_msaa = OptionButton.new()
		_msaa.name = "Msaa"
		for text in WimiSettings.MSAA_LABELS:
			_msaa.add_item(tr(text))
		_msaa.item_selected.connect(func(index: int) -> void: settings.set_msaa(WimiSettings.MSAA_LEVELS[index]))
		_row(grid, "Anti-aliasing (MSAA)", _msaa)
	if show_fxaa:
		_fxaa = CheckButton.new()
		_fxaa.name = "Fxaa"
		_fxaa.toggled.connect(func(on: bool) -> void: settings.set_fxaa(on))
		_row(grid, "Anti-aliasing (FXAA)", _fxaa, null, "Smooths jagged edges cheaply; a little softer.")
	_value_rows(grid, _value_keys("Display"))


## The frame caps on offer, plus the current one if it is not among them.
## Each item's id is its cap.
func _fill_fps() -> void:
	_fps.clear()
	var caps: Array[int] = []
	for cap in settings.fps_choices:
		caps.append(cap)
	if not caps.has(settings.max_fps):
		caps.append(settings.max_fps)
	for cap in caps:
		_fps.add_item(tr("Unlimited") if cap == 0 else str(cap), cap)


func _build_controls() -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.resized.connect(_keep_focus_in_sight.bind(scroll), CONNECT_DEFERRED)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_add_tab(scroll, "Controls")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)

	_status = Label.new()
	_status.name = "ControllerStatus"
	page.add_child(_status)
	var values := _value_keys("Controls")
	if not settings.bindable_actions().is_empty():
		page.add_child(_binding_row(tr("Action"), [tr("Keyboard / mouse"), tr("Controller")]))
	for group in settings.action_groups():
		var group_title := str(group["title"])
		if not group_title.is_empty():
			var header := Label.new()
			header.text = tr(group_title)
			header.add_theme_font_size_override("font_size", 18)
			page.add_child(header)
			var own := PackedStringArray()
			for key in values:
				if not _value_widgets.has(key) and str(settings.definition(key).get("group", "")) == group_title:
					own.append(key)
			if not own.is_empty():
				_value_rows(_controls_grid(page), own)
		for action: String in group["actions"]:
			if not InputMap.has_action(action):
				continue
			var buttons: Array[Button] = []
			for slot: int in [WimiInputEvents.Slot.KEYBOARD, WimiInputEvents.Slot.PAD]:
				var button := Button.new()
				button.name = "%s_%d" % [action, slot]
				button.clip_text = true
				if settings.is_reserved_slot(action, slot):
					# Shown, and out of reach: the game keeps this column.
					button.disabled = true
					button.focus_mode = Control.FOCUS_NONE
					button.tooltip_text = tr("This one can't be changed")
				else:
					button.tooltip_text = tr("Select to rebind; right-click or Delete to clear")
					button.pressed.connect(_begin_capture.bind(action, slot))
					button.gui_input.connect(_on_binding_gui_input.bind(action, slot))
				buttons.append(button)
			page.add_child(_binding_row(tr(settings.action_label(action)), buttons))
			_binding_buttons[action] = buttons

	var rest := PackedStringArray()
	for key in values:
		if not _value_widgets.has(key): # no group of its own, or one that isn't there
			rest.append(key)
	if not rest.is_empty():
		_value_rows(_controls_grid(page), rest)

	if not settings.deadzone_groups.is_empty():
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 16)
		page.add_child(grid)
		for group: Variant in settings.deadzone_groups:
			var group_name := str(group)
			var slider := _slider("Deadzone_%s" % group_name, settings.min_deadzone * 100.0, settings.max_deadzone * 100.0, 1.0)
			var value := Label.new()
			slider.value_changed.connect(func(v: float) -> void:
				settings.set_deadzone(group_name, v / 100.0)
				value.text = "%d%%" % roundi(v))
			_deadzone_sliders[group_name] = slider
			_percent_labels[slider] = value
			var label := Label.new()
			label.text = tr("%s deadzone") % tr(group_name.capitalize())
			label.custom_minimum_size = Vector2(220, 0)
			grid.add_child(label)
			slider.focus_entered.connect(_show_row.bind(label), CONNECT_DEFERRED)
			slider.custom_minimum_size = Vector2(260, 0)
			grid.add_child(slider)
			grid.add_child(value)

	var reset := Button.new()
	reset.name = "ResetControls"
	reset.text = tr("Reset controls to defaults")
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(_on_reset_controls)
	page.add_child(reset)


## A grid for values among the bindings, as wide as they are.
func _controls_grid(page: VBoxContainer) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	page.add_child(grid)
	return grid


func _binding_row(text: String, cells: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(200, 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	for i in cells.size():
		var cell: Control
		if cells[i] is Control:
			cell = cells[i]
		else:
			var heading := Label.new()
			heading.text = str(cells[i])
			cell = heading
		# The pad column is the wider: moving often has a stick and a d-pad.
		cell.custom_minimum_size = Vector2(190 if i == 0 else 270, 32)
		if i == 1:
			# It also gets most of a wider panel.
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.size_flags_stretch_ratio = 3.0
		row.add_child(cell)
	return row


# --- syncing -----------------------------------------------------------------

func _connect_settings(on: bool) -> void:
	if settings == null:
		return
	var pairs := [
		[settings.setting_changed, _on_setting_changed],
		[settings.refreshed, _sync_from_settings],
		[settings.bindings_changed, _refresh_binding_buttons],
	]
	for pair: Array in pairs:
		var sig: Signal = pair[0]
		var callable: Callable = pair[1]
		if on and not sig.is_connected(callable):
			sig.connect(callable)
		elif not on and sig.is_connected(callable):
			sig.disconnect(callable)


func _on_setting_changed(_section: String, _key: String, _value: Variant) -> void:
	_sync_from_settings()


## Puts every widget at the value the settings hold, without the change
## signals writing those values straight back.
func _sync_from_settings() -> void:
	if settings == null or not _built:
		return
	for bus: Variant in _volume_sliders:
		_set_range(_volume_sliders[bus], roundf(settings.get_volume(str(bus)) * 100.0))
	for key: Variant in _value_widgets:
		_sync_value(str(key))
	if _window_mode != null:
		_window_mode.select(int(settings.window_mode))
	if _window_size != null:
		_window_size.select(clampi(settings.window_size, 0, _window_size.item_count - 1))
		# A preset sizes the window, which only the windowed mode has.
		_window_size.disabled = settings.window_mode != WimiSettings.WindowMode.WINDOWED
	if _language != null:
		_language.select(settings.language_codes.find(settings.language) + 1)
	if _vsync != null:
		_vsync.set_pressed_no_signal(settings.vsync)
	if _fps != null:
		if _fps.get_item_index(settings.max_fps) < 0:
			_fill_fps()
		_fps.select(_fps.get_item_index(settings.max_fps))
	if _quality != null:
		var preset := settings.quality_preset()
		_quality.select(preset if preset >= 0 else _quality.item_count - 1)
	if _render_scale != null:
		_set_range(_render_scale, roundf(settings.render_scale * 100.0))
	if _msaa != null:
		_msaa.select(maxi(WimiSettings.MSAA_LEVELS.find(settings.msaa), 0))
	if _fxaa != null:
		_fxaa.set_pressed_no_signal(settings.fxaa)
	for group: Variant in _deadzone_sliders:
		_set_range(_deadzone_sliders[group], roundf(settings.get_deadzone(str(group)) * 100.0))
	_refresh_binding_buttons()


func _sync_value(key: String) -> void:
	var widget: Control = _value_widgets[key]
	var value: Variant = settings.get_value(key)
	var def := settings.definition(key)
	if widget is CheckButton:
		(widget as CheckButton).set_pressed_no_signal(bool(value))
	elif widget is OptionButton:
		var choices: Array = def.get("choices", [])
		(widget as OptionButton).select(choices.find(value))
	elif widget is Range:
		(widget as Range).set_value_no_signal(float(value))
		if _value_labels.has(key):
			var label: Label = _value_labels[key]
			if bool(def.get("percent", false)):
				label.text = "%d%%" % roundi(float(value) * 100.0)
			else:
				label.text = str(value) if typeof(value) == TYPE_INT else "%.2f" % float(value)
	elif widget is LineEdit:
		var edit := widget as LineEdit
		if edit.text != str(value):
			edit.text = str(value)


func _set_range(slider: Range, value: float) -> void:
	slider.set_value_no_signal(value)
	if _percent_labels.has(slider):
		var label: Label = _percent_labels[slider]
		label.text = "%d%%" % roundi(slider.value)


func _refresh_binding_buttons() -> void:
	if settings == null:
		return
	var style := current_pad_style()
	for action: Variant in _binding_buttons:
		var buttons: Array = _binding_buttons[action]
		for slot in buttons.size():
			var button: Button = buttons[slot]
			if _capture.is_waiting_for(str(action), slot):
				button.text = "..."
			else:
				button.text = settings.binding_label(str(action), slot, style)


func _refresh_status() -> void:
	if _status == null:
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		_status.text = tr("No controller detected.")
	elif pads.size() == 1:
		_status.text = tr("Controller: %s") % Input.get_joy_name(pads[0])
	else:
		_status.text = tr("Controllers: %d connected") % pads.size()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_status()
	_refresh_binding_buttons()


func _set_hint(text: String, warn: bool = false) -> void:
	if _hint == null:
		return
	_hint.text = text
	if warn:
		_hint.add_theme_color_override("font_color", warn_color)
	else:
		_hint.remove_theme_color_override("font_color")


## A hint on more lines leaves the list less room: what has the focus stays in sight.
func _keep_focus_in_sight(scroll: ScrollContainer) -> void:
	if not scroll.is_visible_in_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and scroll.is_ancestor_of(focused):
		scroll.ensure_control_visible(focused)


## A slider is lower than its row: what follows the focus would leave the row's text cut at the edge.
func _show_row(label: Label) -> void:
	var page := label.get_parent()
	while page != null and not page is ScrollContainer:
		page = page.get_parent()
	if page != null and label.is_visible_in_tree():
		(page as ScrollContainer).ensure_control_visible(label)


func _on_tab_changed(_index: int) -> void:
	_cancel_capture()
	_show_tab_hint()


func _show_tab_hint() -> void:
	var page := _tabs.get_current_tab_control() if _tabs != null else null
	if page != null and page.name == &"Controls":
		_set_hint(tr("Select a binding, then press the new input."))
	elif page != null and page.name == &"Display" and settings != null and settings.alt_enter_fullscreen:
		_set_hint(tr("Alt+Enter switches between a window and fullscreen at any time."))
	else:
		_set_hint("")


# --- rebinding ---------------------------------------------------------------

## Everything on the Controls tab: the bindings, the deadzones and the values put there.
func _on_reset_controls() -> void:
	_cancel_capture()
	settings.reset_bindings()
	for key in _value_keys("Controls"):
		settings.reset_value(key)
	_sync_from_settings()
	_set_hint(tr("Controls reset to defaults."))


func _on_binding_gui_input(event: InputEvent, action: String, slot: int) -> void:
	if is_capturing() or settings == null:
		return
	var clear := false
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		clear = mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT
	elif event is InputEventKey:
		var key := event as InputEventKey
		clear = key.pressed and not key.echo and (key.keycode == KEY_DELETE or key.keycode == KEY_BACKSPACE)
	elif event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		clear = pad.pressed and clear_pad_button != JOY_BUTTON_INVALID and pad.button_index == clear_pad_button
	if clear:
		settings.clear_binding(action, slot)
		_set_hint(tr("%s cleared.") % tr(settings.action_label(action)))
		accept_event()


func _begin_capture(action: String, slot: int) -> void:
	if settings == null:
		return
	_capture.axis_threshold = axis_capture_threshold
	_capture.cancel_buttons = cancel_pad_buttons
	_capture.begin(action, slot)
	var label := tr(settings.action_label(action))
	if cancel_pad_buttons.is_empty():
		if slot == WimiInputEvents.Slot.KEYBOARD:
			_set_hint(tr("Press a key or mouse button for %s. Esc or a controller button cancels.") % label)
		else:
			_set_hint(tr("Press a controller button, trigger or stick for %s. Esc or a mouse click cancels.") % label)
	else:
		var names := PackedStringArray()
		for button in cancel_pad_buttons:
			names.append(WimiInputEvents.label(WimiInputEvents.pad_button(button as JoyButton), current_pad_style()))
		if slot == WimiInputEvents.Slot.KEYBOARD:
			_set_hint(tr("Press a key or mouse button for %s. Esc or %s cancels.") % [label, ", ".join(names)])
		else:
			_set_hint(tr("Press a controller button, trigger or stick for %s. Esc or %s cancels.") % [label, ", ".join(names)])
	_refresh_binding_buttons()
	capture_changed.emit(true)


func _cancel_capture() -> void:
	if not _capture.cancel():
		return
	_show_tab_hint()
	_refresh_binding_buttons()
	capture_changed.emit(false)


func _finish_capture(event: InputEvent) -> void:
	var action := _capture.action
	var slot := _capture.slot
	var clashes := settings.set_binding(action, slot, event)
	var input_name := WimiInputEvents.label(event, current_pad_style())
	var action_name := tr(settings.action_label(action))
	if clashes.is_empty():
		_set_hint("%s: %s" % [action_name, input_name])
	else:
		var others := PackedStringArray()
		for other in clashes:
			others.append(tr(settings.action_label(other)))
		var joined := ", ".join(others)
		match settings.conflict_policy:
			WimiSettings.ConflictPolicy.SWAP:
				_set_hint(tr("%s: %s, swapped with %s.") % [action_name, input_name, joined])
			WimiSettings.ConflictPolicy.UNBIND:
				_set_hint(tr("%s: %s, removed from %s.") % [action_name, input_name, joined], true)
			_:
				_set_hint(tr("%s is also bound to %s.") % [input_name, joined], true)
	_refresh_binding_buttons()
	var button := binding_button(action, slot)
	if button != null and button.is_inside_tree():
		button.grab_focus()


## _input rather than _gui_input: while capturing, the next press belongs to
## the binding, not to whichever control has focus. The click or accept that
## started the capture is already over by then (a Button fires on release).
## WimiBindingCapture says what each input does.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	match _capture.feed(event):
		WimiBindingCapture.Result.IGNORED:
			return
		WimiBindingCapture.Result.BOUND:
			if settings.reserved_by(_capture.event).is_empty():
				_finish_capture(_capture.event)
				capture_changed.emit(false)
			else:
				# Still waiting, for one the game doesn't keep for itself.
				_set_hint(tr("%s is the game's own and can't be changed. Press another.") % WimiInputEvents.label(_capture.event, current_pad_style()), true)
				_capture.begin(_capture.action, _capture.slot)
		WimiBindingCapture.Result.CANCELLED:
			_show_tab_hint()
			_refresh_binding_buttons()
			capture_changed.emit(false)
	_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or is_capturing():
		return
	if pad_switches_tabs and _tabs != null and event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var button := (event as InputEventJoypadButton).button_index
		if button == JOY_BUTTON_LEFT_SHOULDER or button == JOY_BUTTON_RIGHT_SHOULDER:
			if button == JOY_BUTTON_LEFT_SHOULDER:
				_tabs.select_previous_available()
			else:
				_tabs.select_next_available()
			_tabs.get_tab_bar().grab_focus()
			_handled()
			return
	if event.is_action_pressed("ui_cancel"):
		close()
		_handled()


func _handled() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()
