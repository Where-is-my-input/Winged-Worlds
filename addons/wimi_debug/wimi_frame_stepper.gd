class_name WimiFrameStepper
extends Node
## Debug pause and frame advance: one key pauses/resumes the tree, another
## runs exactly one frame and pauses again. Handy for checking hitboxes,
## animation frames and physics one step at a time.
##
## Add it anywhere (it keeps running while paused). The two actions are
## registered with default keys (F9 pause, F10 step) unless the project
## already defines them. Active only in debug builds unless `release_too`.

signal paused_changed(paused: bool)
signal stepped

@export var pause_action := &"wimi_debug_pause"
@export var step_action := &"wimi_debug_step"
@export var pause_key := KEY_F9
@export var step_key := KEY_F10
@export var release_too := false

var _step_pending := false
var _step_physics_running := false
var _step_physics_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Re-pause after the game's process callbacks, so they get the step too.
	process_priority = 2147483647
	process_physics_priority = 2147483647
	if not OS.is_debug_build() and not release_too:
		set_process(false)
		set_physics_process(false)
		set_process_unhandled_input(false)
		return
	_ensure_action(pause_action, pause_key)
	_ensure_action(step_action, step_key)
	get_tree().physics_frame.connect(_begin_physics_frame)
	get_tree().process_frame.connect(_begin_process_frame)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(pause_action):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(step_action):
		step()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _step_pending and _step_physics_done:
		_step_pending = false
		_set_paused(true)
		stepped.emit()


func _begin_physics_frame() -> void:
	if _step_pending and not _step_physics_done:
		_set_paused(false)
		_step_physics_running = not get_tree().paused
		if not _step_physics_running:
			_step_pending = false
			_set_paused(true)


func _physics_process(_delta: float) -> void:
	if _step_pending and _step_physics_running:
		_step_physics_running = false
		_step_physics_done = true
		_set_paused(true)


func _begin_process_frame() -> void:
	if _step_pending and _step_physics_done:
		_set_paused(false)
		if get_tree().paused:
			_step_pending = false
			_set_paused(true)


## Pauses or resumes the tree.
func toggle_pause() -> void:
	_step_pending = false
	_set_paused(not _is_paused())
	paused_changed.emit(_is_paused())


## Runs one frame and pauses again (pausing first when running).
func step() -> void:
	_step_pending = false
	if not _is_paused():
		_set_paused(true)
		paused_changed.emit(true)
		return
	# Probe the release, then wait paused for the next physics boundary. This
	# avoids zero physics ticks at high FPS, or multiple catch-up ticks at low
	# FPS. The process pass gets its own window after that one physics tick.
	_set_paused(false)
	_step_pending = not get_tree().paused
	_step_physics_running = false
	_step_physics_done = false
	_set_paused(true)


## Override both hooks to use a game's pause holders. This reports whether
## THIS stepper holds a pause, independently of other owners.
func _is_paused() -> bool:
	return get_tree().paused


## An override must release only its own pause when on is false; never
## unpause a tree another owner still holds.
func _set_paused(on: bool) -> void:
	get_tree().paused = on


func _ensure_action(action: StringName, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)
