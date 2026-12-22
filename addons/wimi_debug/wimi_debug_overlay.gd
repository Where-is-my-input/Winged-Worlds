class_name WimiDebugOverlay
extends CanvasLayer
## Corner overlay with FPS, frame time, draw calls, object/node counts and
## memory, plus any values you watch. Toggle with F3 (action
## `wimi_debug_overlay`, registered unless it exists). Debug builds only
## unless `release_too`. Hidden it does no work: no _process, no text written.
##
##   overlay.watch("speed", "%.1f m/s" % speed)   # each frame, or when it changes
##   overlay.unwatch("speed")
##
## As a player's FPS counter (an option in the settings): `compact` (one line,
## frames per second and the frame time), `release_too`, an empty
## `toggle_action` (the setting shows and hides it, no key does) and a
## `corner` clear of the HUD.

enum Corner { TOP_LEFT, TOP_RIGHT, BOTTOM_LEFT, BOTTOM_RIGHT }

## The action that shows and hides it; empty: no key does.
@export var toggle_action := &"wimi_debug_overlay"
@export var toggle_key := KEY_F3
@export var start_visible := true
@export var release_too := false
@export var font_size := 14
@export var refresh_seconds := 0.25
## Only the first line: frames per second and the mean frame time since the
## last refresh ("60 FPS  16.7 ms"), and watched values.
@export var compact := false
@export var corner := Corner.TOP_LEFT
## Distance from the corner's two edges, pixels.
@export var margin := Vector2(8, 8)

var _panel: PanelContainer
var _label: Label
var _watches: Dictionary = {}
var _since := 0.0
var _frames := 0


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if not _is_active():
		visible = false
		set_process_unhandled_input(false)
		return
	if not toggle_action.is_empty() and not InputMap.has_action(toggle_action):
		InputMap.add_action(toggle_action)
		var event := InputEventKey.new()
		event.physical_keycode = toggle_key
		InputMap.action_add_event(toggle_action, event)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_content_margin_all(6)
	_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_panel)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", font_size)
	_panel.add_child(_label)
	_place()
	visible = start_visible
	visibility_changed.connect(_follow_visibility)
	_follow_visibility()


## Whether it runs in this build. Override it to tie it to a game's own switch, or in
## a test to see what a release build has: nothing drawn, no key taken.
func _is_active() -> bool:
	return OS.is_debug_build() or release_too


func _unhandled_input(event: InputEvent) -> void:
	if not toggle_action.is_empty() and InputMap.has_action(toggle_action) and event.is_action_pressed(toggle_action):
		visible = not visible
		get_viewport().set_input_as_handled()


## Processes only while shown. Shown again, it is up to date at once and counts
## afresh, not averaged over the hidden time.
func _follow_visibility() -> void:
	set_process(visible)
	_since = 0.0
	_frames = 0
	if visible:
		_refresh()


func _process(delta: float) -> void:
	_since += delta
	_frames += 1
	if _since >= refresh_seconds:
		_refresh()


## Shows `key: value` until unwatch(key).
func watch(key: String, value: Variant) -> void:
	_watches[key] = value


func unwatch(key: String) -> void:
	_watches.erase(key)


## The overlay's current text (also what tests read).
func text() -> String:
	return _label.text if _label != null else ""


## Pins the panel to `corner`, `margin` in from its edges (its size follows
## the text).
func _place() -> void:
	var right := corner == Corner.TOP_RIGHT or corner == Corner.BOTTOM_RIGHT
	var bottom := corner == Corner.BOTTOM_LEFT or corner == Corner.BOTTOM_RIGHT
	_panel.anchor_left = 1.0 if right else 0.0
	_panel.anchor_right = _panel.anchor_left
	_panel.anchor_top = 1.0 if bottom else 0.0
	_panel.anchor_bottom = _panel.anchor_top
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN if bottom else Control.GROW_DIRECTION_END
	_panel.offset_left = -margin.x if right else margin.x
	_panel.offset_right = _panel.offset_left
	_panel.offset_top = -margin.y if bottom else margin.y
	_panel.offset_bottom = _panel.offset_top


func _refresh() -> void:
	if _label == null:
		return
	var fps := _frames / _since if _since > 0.0 and _frames > 0 else Engine.get_frames_per_second()
	var lines := PackedStringArray(["%d FPS  %.1f ms" % [roundi(fps), 1000.0 / maxf(fps, 0.001)]])
	if not compact:
		lines.append_array([
			"process %.2f ms  physics %.2f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0],
			"draw calls %d  objects %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)],
			"nodes %d  orphans %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)],
			"memory %.1f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		])
	for key: String in _watches:
		lines.append("%s: %s" % [key, str(_watches[key])])
	_label.text = "\n".join(lines)
	_since = 0.0
	_frames = 0
