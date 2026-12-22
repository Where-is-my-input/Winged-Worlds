extends "res://tests/game_case.gd"
## Two players on one PC: joining, each world on its own device, and a
## controller that is unplugged.

const JOIN := "res://UI/two_players.tscn"
const MENU := "res://UI/main_menu.tscn"

var plugged: Array[Dictionary] = []
var _kept := {}


func before_each() -> void:
	super()
	_kept = WimiInputActions.snapshot(["platformer_up", "topdown_down"])
	plugged = [_pad(0), _pad(1)]
	Global.players.list_pads = func() -> Array: return plugged
	Global.players.find_pads()


func after_each() -> void:
	Global.players.seat_one()
	plugged.clear()
	Global.players.list_pads = WimiInputEvents.connected_pads
	Global.players._pads = WimiPadRegistry.new()
	WimiInputActions.restore(_kept)
	await super()


func test_the_first_to_press_takes_the_light_world() -> void:
	var menu := await open(MENU)
	menu.two_players.grab_focus()
	await pad(JOY_BUTTON_A)
	check(await scene_is(JOIN), "the menu opens it")
	await settle()
	var join := get_tree().current_scene
	check_eq(join.joined.size(), 0, "the press that opened it does not join")
	await press(1, JOY_BUTTON_X)
	await press(1, JOY_BUTTON_X)
	check_eq(join.joined.size(), 1, "one controller joins once")
	await press(0, JOY_BUTTON_A)
	check_eq(join.joined.size(), 2, "the other joins")
	check(not Global.players.are_two(), "nothing is settled yet")
	check_eq(focused(), "Ready", "Ready is next")
	await press(0, JOY_BUTTON_A)
	check(await scene_is(MENU), "back on the menu")
	check(Global.players.are_two(), "for two")
	check_eq(Global.players.seat(Players.Seat.SIDE), Global.players._pads.key_of(1), "the first in the side view")
	await settle()
	menu = get_tree().current_scene
	check_eq(menu.characters._names.size(), 2, "the menu says who is who")
	menu._on_two_players_pressed()
	check(not Global.players.are_two(), "one player again")


func test_joining_can_be_undone_and_swapped() -> void:
	var join := await open(JOIN)
	await key(KEY_SPACE)
	await press(0, JOY_BUTTON_A)
	await press(0, JOY_BUTTON_B)
	check_eq(join.joined, [Players.KEYBOARD] as Array[String], "B undoes the last")
	await key(KEY_ENTER)
	check_eq(join.joined, [Players.KEYBOARD, Players.KEYBOARD] as Array[String], "two on the keyboard")
	await key(KEY_ESCAPE)
	await press(0, JOY_BUTTON_A)
	await press(0, JOY_BUTTON_DPAD_RIGHT)
	check_eq(focused(), "SwapWorlds", "the pad walks the buttons")
	await press(0, JOY_BUTTON_A)
	check_eq(join.joined[1], Players.KEYBOARD, "swapped")
	for i in 3:
		await key(KEY_ESCAPE)
	check(await scene_is(MENU), "Esc leaves with nobody left")
	check(not Global.players.are_two(), "still one player")


func test_each_controller_moves_only_its_own_world() -> void:
	_seat(0, 1)
	await open_stage(3)
	var light := platformer().global_position
	var dark := grid().global_position
	await push(0, JOY_AXIS_LEFT_X, 1.0, 6)
	check(platformer().global_position.x > light.x + 5.0, "the first walks")
	check_eq(grid().global_position, dark, "and does not step")
	await push(0, JOY_AXIS_RIGHT_X, 1.0, 6)
	check_eq(grid().global_position, dark, "nor with the other stick")
	light = platformer().global_position
	await push(1, JOY_AXIS_LEFT_X, 1.0, 12)
	check(grid().global_position != dark or grid().get_node("WimiGridMover").blocker(Vector2(64, 0)) != null, "it steps, or a door is in its way")
	check_eq(platformer().global_position.x, light.x, "the second does not walk")
	await key(KEY_D, 6)
	check_eq(platformer().global_position.x, light.x, "nobody is on the keyboard")


func test_a_jumps_and_the_left_stick_steps() -> void:
	_seat(0, 1)
	await open_stage(2)
	await wait_until(func() -> bool: return platformer().is_on_floor())
	var dark := grid().global_position
	await press(1, JOY_BUTTON_A, 2)
	check(platformer().is_on_floor(), "the second player's A does not jump")
	await press(0, JOY_BUTTON_A, 2)
	check(not platformer().is_on_floor(), "the first's does")
	await physics_frames(5)
	await push(1, JOY_AXIS_LEFT_X, 1.0, 2)
	check_eq(grid().global_position.x, dark.x + 64.0, "the left stick steps, now that the way is open")


func test_a_keyboard_and_a_controller() -> void:
	Global.players.seat_two(Global.players._pads.key_of(0), Players.KEYBOARD)
	for code: Key in [KEY_W, KEY_UP]:
		check(InputMap.event_is_action(WimiInputEvents.key(code), "seat_topdown_up"), "either half of the keyboard steps")
	check(not InputMap.event_is_action(WimiInputEvents.key(KEY_W), "seat_platformer_up"), "and does not jump")
	Global.players.seat_two(Players.KEYBOARD, Players.KEYBOARD)
	check(InputMap.event_is_action(WimiInputEvents.key(KEY_W), "seat_platformer_up"), "shared, each keeps a half")
	check(not InputMap.event_is_action(WimiInputEvents.key(KEY_W), "seat_topdown_up"), "W is the first's")
	check(not InputMap.event_is_action(WimiInputEvents.key(KEY_UP), "seat_platformer_up"), "the arrows are the second's")


func test_an_unplugged_controller_pauses_until_it_is_back() -> void:
	_seat(0, 1)
	var stage := await open_stage(2)
	plugged = [_pad(0)]
	Input.joy_connection_changed.emit(1, false)
	check(stage.pause_menu.is_open, "paused")
	var note: Label = stage.pause_menu.find_child("Missing", true, false)
	check(note.visible and note.text.contains("2"), "says whose: " + note.text)
	plugged = [_pad(0), _pad(2)]
	Input.joy_connection_changed.emit(2, true)
	check(not note.visible, "back, on another number")
	stage.pause_menu.resume()
	await wait_playable()
	await press(0, JOY_BUTTON_A, 8)
	var dark := grid().global_position
	await push(2, JOY_AXIS_LEFT_X, 1.0, 2)
	check(grid().global_position != dark, "and it plays on")


func test_unplugged_while_loading_pauses_once_loaded() -> void:
	_seat(0, 1)
	var stage := await open("res://stages/stage_2.tscn")
	plugged = [_pad(0)]
	Input.joy_connection_changed.emit(1, false)
	check(not stage.pause_menu.is_open, "not over the loading screen")
	check(await wait_until(func() -> bool: return stage.pause_menu.is_open), "then it waits")
	check(get_tree().paused, "paused")


func test_the_hint_speaks_to_each_player() -> void:
	Global.players.seat_two(Players.KEYBOARD, Global.players._pads.key_of(1))
	var stage := await open_stage(2)
	var hint: ControlsHint = stage.find_children("*", "ControlsHint", true, false)[0]
	check(hint._side_view.text.contains("A / D"), hint._side_view.text)
	check(hint._grid.text.contains("D-pad"), hint._grid.text)


func test_one_player_is_as_before() -> void:
	check_eq(Global.players.action(&"platformer_up"), &"platformer_up", "the same actions")
	_seat(0, 1)
	Global.players.seat_one()
	check(not InputMap.has_action("seat_platformer_up"), "nothing is left behind")


func _seat(side: int, dark: int) -> void:
	Global.players.seat_two(Global.players._pads.key_of(side), Global.players._pads.key_of(dark))


static func _pad(device: int) -> Dictionary:
	return {"device": device, "name": "Test pad", "guid": "03000000testpad", "style": WimiInputEvents.PadStyle.XBOX}


func press(device: int, button: JoyButton, held_frames: int = 3) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = button
		event.pressed = down
		await _send(event, held_frames)


func push(device: int, axis: JoyAxis, value: float, held_frames: int = 3) -> void:
	for pushed: float in [value, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.device = device
		event.axis = axis
		event.axis_value = pushed
		await _send(event, held_frames)


func test_two_players_finish_a_stage_together() -> void:
	_seat(1, 0)
	Global.playStage(0)
	await scene_is(Stages.path(0))
	await wait_playable()
	for turn in 3:
		await press(1, JOY_BUTTON_A)
		await physics_frames(10)
		await press(0, JOY_BUTTON_DPAD_RIGHT)
		await physics_frames(60)
	await press(1, JOY_BUTTON_DPAD_RIGHT, 30)
	check(await wait_until(func() -> bool: return Global.currentStage == 1), "both reach their goal")
	check(await scene_is(Stages.path(1)), "the next stage opens")
	check(Global.players.are_two(), "still for two")


func test_the_left_hand_steps_every_way_whatever_is_bound() -> void:
	# Jump on A, and what A did (step down) on what Jump had, as the settings swap them.
	WimiInputActions.add("platformer_up", [WimiInputEvents.key(KEY_W), WimiInputEvents.pad_button(JOY_BUTTON_A)], 0.5, true)
	WimiInputActions.add("topdown_down", [WimiInputEvents.key(KEY_DOWN), WimiInputEvents.pad_button(JOY_BUTTON_DPAD_UP)], 0.5, true)
	_seat(0, 1)
	for i in 4:
		var button := WimiInputEvents.pad_button(Players.D_PAD[i])
		button.pressed = true
		var lean := WimiInputEvents.pad_axis(Players.STICK[i][0] as JoyAxis, Players.STICK[i][1] as float)
		for event: InputEvent in [button, lean]:
			event.device = 1
			var does := Players.GRID_ACTIONS.filter(func(action: StringName) -> bool: return InputMap.event_is_action(event, "seat_" + action, false) and event.is_action_pressed("seat_" + action))
			check_eq(does, [Players.GRID_ACTIONS[i]], WimiInputEvents.label(event))
			event.device = 0
			check(not InputMap.event_is_action(event, "seat_" + Players.GRID_ACTIONS[i]), "not from the other controller")


func test_any_key_or_button_joins() -> void:
	var join := await open(JOIN)
	await press(0, JOY_BUTTON_RIGHT_SHOULDER)
	check_eq(join.joined.size(), 1, "RB joins")
	await key(KEY_X)
	check_eq(join.joined.size(), 2, "X joins, though it goes back in the menus")
	await press(0, JOY_BUTTON_RIGHT_SHOULDER)
	await press(0, JOY_BUTTON_B)
	check_eq(join.joined.size(), 1, "B takes it back")
	await key(KEY_SPACE)
	check_eq(join.joined.size(), 2, "Space still joins after that")


func test_taking_it_back_after_a_swap_removes_the_last_to_join() -> void:
	var join := await open(JOIN)
	await press(0, JOY_BUTTON_A)
	await key(KEY_SPACE)
	join._swap_worlds()
	await press(0, JOY_BUTTON_B)
	check_eq(join.joined, [Global.players._pads.key_of(0)] as Array[String], "the controller joined first")


func test_a_controller_unplugged_on_the_join_screen_leaves() -> void:
	var join := await open(JOIN)
	await press(0, JOY_BUTTON_A)
	await press(1, JOY_BUTTON_A)
	var second := Global.players._pads.key_of(1)
	plugged = [_pad(1)]
	Input.joy_connection_changed.emit(0, false)
	check_eq(join.joined, [second] as Array[String], "the other stays")
	check(join._ready_button.disabled, "and waits for a second player")


func test_every_loss_pauses() -> void:
	_seat(0, 1)
	var stage := await open_stage(2)
	plugged = [_pad(1)]
	Input.joy_connection_changed.emit(0, false)
	stage.pause_menu.resume()
	check(not stage.pause_menu.is_open, "one can go on alone")
	plugged = []
	Input.joy_connection_changed.emit(1, false)
	check(stage.pause_menu.is_open, "the second loss pauses again")


func test_a_loss_while_resuming_keeps_the_menu() -> void:
	_seat(0, 1)
	var stage := await open_stage(2)
	stage.pause_menu.open()
	Input.action_press("seat_platformer_left")
	stage.pause_menu.resume()
	await settle()
	plugged = [_pad(0)]
	Input.joy_connection_changed.emit(1, false)
	Input.action_release("seat_platformer_left")
	await settle()
	check(stage.pause_menu.visible and get_tree().paused, "still paused, with the menu up")


func test_any_controllers_stick_walks_the_menus() -> void:
	for action: String in ["ui_left", "ui_right", "ui_up", "ui_down"]:
		var sticks := InputMap.action_get_events(action).filter(func(event: InputEvent) -> bool: return event is InputEventJoypadMotion)
		check(not sticks.is_empty() and sticks.all(func(event: InputEvent) -> bool: return event.device == -1), action)
