extends WimiNodeTestCase
## What the game's suites share: opening scenes the way the game does, sending
## keys and pad buttons, and finding the two characters.

const PLATFORMER := "platformerContainer/platformerSubviewport"
const TOPDOWN := "topdownContainer/topdownSubviewport"


func before_each() -> void:
	Global.newGame()
	Global.progress = Progress.new("")
	Global.useColors()


func after_each() -> void:
	get_tree().paused = false
	if get_tree().current_scene:
		get_tree().unload_current_scene()
	await settle()


func open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await wait_until(func() -> bool:
		var now := get_tree().current_scene
		return now != null and now.scene_file_path == path)
	await settle()
	return get_tree().current_scene


## Opens stages/stage_<number>.tscn and waits until it can be played.
func open_stage(number: int) -> Node:
	var stage := await open("res://stages/stage_%d.tscn" % number)
	await wait_playable()
	return stage


func wait_playable() -> bool:
	var ready := await wait_until(func() -> bool:
		return not get_tree().paused and platformer() != null and grid() != null)
	await physics_frames(3)
	return ready


func platformer() -> CharacterBody2D:
	return _character("cb2Platformer")


func grid() -> CharacterBody2D:
	return _character("CharacterBody2D")


func _character(node_name: String) -> CharacterBody2D:
	for node in get_tree().get_nodes_in_group("player"):
		if node.name == node_name and not node.is_queued_for_deletion():
			return node as CharacterBody2D
	return null


func key(code: Key, held_frames: int = 3) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		await _send(event, held_frames)


func pad(button: JoyButton, held_frames: int = 3) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		await _send(event, held_frames)


func _send(event: InputEvent, held_frames: int) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await physics_frames(held_frames)


func stick(axis: JoyAxis, value: float, held_frames: int = 3) -> void:
	for pushed: float in [value, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis
		event.axis_value = pushed
		await _send(event, held_frames)


func scene_is(path: String) -> bool:
	return await wait_until(func() -> bool:
		var now := get_tree().current_scene
		return now != null and now.scene_file_path == path)


func focused() -> String:
	var control := get_tree().root.gui_get_focus_owner()
	return str(control.name) if control else ""
