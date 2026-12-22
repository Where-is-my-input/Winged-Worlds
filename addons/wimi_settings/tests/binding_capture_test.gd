extends WimiTestCase
## WimiBindingCapture: what each input does while a binding waits for its new
## one. (The rules came from sTRAINded's settings screen, P10.2.)

const KB := WimiInputEvents.Slot.KEYBOARD
const PAD := WimiInputEvents.Slot.PAD


func _key(physical: Key, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = physical
	event.keycode = physical
	event.pressed = pressed
	event.device = 3
	return event


func _click(button: MouseButton, pressed: bool = true) -> InputEventMouseButton:
	var event := WimiInputEvents.mouse_button(button)
	event.pressed = pressed
	return event


func _pad(button: JoyButton, pressed: bool = true) -> InputEventJoypadButton:
	var event := WimiInputEvents.pad_button(button)
	event.pressed = pressed
	event.device = 2
	return event


func _stick(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	event.device = 2
	return event


func test_not_waiting_lets_everything_through() -> void:
	var capture := WimiBindingCapture.new()
	check(not capture.is_capturing(), "idle at first")
	check_eq(capture.feed(_key(KEY_J)), WimiBindingCapture.Result.IGNORED, "a key")
	check_eq(capture.feed(_pad(JOY_BUTTON_A)), WimiBindingCapture.Result.IGNORED, "a pad button")
	check(capture.event == null, "nothing bound")


func test_a_key_or_a_click_binds_the_keyboard_column() -> void:
	var capture := WimiBindingCapture.new()
	capture.begin("jump", KB)
	check(capture.is_capturing() and capture.is_waiting_for("jump", KB), "waiting for jump's key")
	check(not capture.is_waiting_for("jump", PAD), "not its pad button")
	check_eq(capture.feed(_key(KEY_J)), WimiBindingCapture.Result.BOUND, "a key binds")
	check(not capture.is_capturing(), "and the wait is over")
	check_eq(capture.action, "jump", "the action is still known")
	check_eq(WimiInputEvents.to_dict(capture.event), {"type": "key", "physical": KEY_J}, "by its physical key")
	check_eq(capture.event.device, -1, "for any keyboard")
	capture.begin("attack", KB)
	check_eq(capture.feed(_click(MOUSE_BUTTON_MIDDLE)), WimiBindingCapture.Result.BOUND, "a mouse button binds there too")
	check_eq(WimiInputEvents.to_dict(capture.event), {"type": "mouse_button", "button": MOUSE_BUTTON_MIDDLE}, "the middle button")


func test_a_pad_button_trigger_or_stick_binds_the_pad_column() -> void:
	var capture := WimiBindingCapture.new()
	capture.begin("jump", PAD)
	check_eq(capture.feed(_pad(JOY_BUTTON_B)), WimiBindingCapture.Result.BOUND, "a button binds")
	check_eq(WimiInputEvents.to_dict(capture.event), {"type": "joy_button", "button": JOY_BUTTON_B}, "button B")
	check_eq(capture.event.device, -1, "for any pad")
	capture.begin("step", PAD)
	check_eq(capture.feed(_stick(JOY_AXIS_TRIGGER_RIGHT, 0.3)), WimiBindingCapture.Result.HANDLED, "a trigger barely pressed is swallowed")
	check(capture.is_capturing(), "and it still waits")
	check_eq(capture.feed(_stick(JOY_AXIS_TRIGGER_RIGHT, 0.8)), WimiBindingCapture.Result.BOUND, "pressed past the threshold it binds")
	check_eq(WimiInputEvents.to_dict(capture.event), {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "dir": 1}, "the trigger")
	capture.begin("look_up", PAD)
	capture.axis_threshold = 0.9
	check_eq(capture.feed(_stick(JOY_AXIS_RIGHT_Y, -0.8)), WimiBindingCapture.Result.HANDLED, "the threshold is the capture's own")
	check_eq(capture.feed(_stick(JOY_AXIS_RIGHT_Y, -0.95)), WimiBindingCapture.Result.BOUND, "a stick pushed up")
	check_eq((capture.event as InputEventJoypadMotion).axis_value, -1.0, "stored as a full push that way")


func test_esc_and_the_other_device_cancel() -> void:
	var capture := WimiBindingCapture.new()
	capture.begin("jump", KB)
	check_eq(capture.feed(_key(KEY_ESCAPE)), WimiBindingCapture.Result.CANCELLED, "Esc cancels a key wait")
	check(not capture.is_capturing() and capture.event == null, "with nothing bound")
	capture.begin("jump", KB)
	check_eq(capture.feed(_pad(JOY_BUTTON_A)), WimiBindingCapture.Result.CANCELLED, "a pad button cancels a key wait")
	capture.begin("jump", PAD)
	check_eq(capture.feed(_click(MOUSE_BUTTON_LEFT)), WimiBindingCapture.Result.CANCELLED, "a click cancels a pad wait")
	capture.begin("jump", PAD)
	check_eq(capture.feed(_key(KEY_ESCAPE)), WimiBindingCapture.Result.CANCELLED, "and so does Esc")
	capture.begin("jump", PAD)
	check(capture.cancel(), "cancel() says it was waiting")
	check(not capture.cancel(), "and then that it was not")


func test_releases_and_echoes_are_swallowed_and_mouse_motion_passes() -> void:
	var capture := WimiBindingCapture.new()
	capture.begin("jump", KB)
	check_eq(capture.feed(_key(KEY_J, false)), WimiBindingCapture.Result.HANDLED, "a key's release")
	var echo := _key(KEY_K)
	echo.echo = true
	check_eq(capture.feed(echo), WimiBindingCapture.Result.HANDLED, "a held key's echo")
	check_eq(capture.feed(_click(MOUSE_BUTTON_LEFT, false)), WimiBindingCapture.Result.HANDLED, "a click's release")
	check_eq(capture.feed(_pad(JOY_BUTTON_A, false)), WimiBindingCapture.Result.HANDLED, "a pad button's release")
	check_eq(capture.feed(_stick(JOY_AXIS_LEFT_X, 1.0)), WimiBindingCapture.Result.HANDLED, "a stick, in the keyboard column")
	check_eq(capture.feed(InputEventMouseMotion.new()), WimiBindingCapture.Result.IGNORED, "mouse motion is left alone")
	check(capture.is_capturing(), "none of them ends the wait")
	capture.begin("jump", PAD)
	check_eq(capture.feed(_key(KEY_J)), WimiBindingCapture.Result.HANDLED, "a key in the pad column is swallowed, not bound")
	check(capture.is_capturing(), "still waiting for the pad")


func test_a_profile_screen_narrows_the_capture() -> void:
	var capture := WimiBindingCapture.new()
	capture.device = 2
	capture.axes = [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
	capture.mouse_buttons = false
	capture.cancel_buttons = [JOY_BUTTON_START]
	capture.other_device_cancels = false
	capture.begin("jump", PAD)
	var other_pad := _pad(JOY_BUTTON_B)
	other_pad.device = 5
	check_eq(capture.feed(other_pad), WimiBindingCapture.Result.HANDLED, "another pad's button is swallowed")
	var other_trigger := _stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	other_trigger.device = 5
	check_eq(capture.feed(other_trigger), WimiBindingCapture.Result.HANDLED, "and its trigger")
	check_eq(capture.feed(_stick(JOY_AXIS_LEFT_X, -1.0)), WimiBindingCapture.Result.HANDLED, "a stick that is not in axes is swallowed")
	check_eq(capture.feed(_click(MOUSE_BUTTON_LEFT)), WimiBindingCapture.Result.HANDLED, "a click is swallowed, not a cancel")
	check(capture.is_capturing(), "still waiting")
	check_eq(capture.feed(_stick(JOY_AXIS_TRIGGER_LEFT, 0.9)), WimiBindingCapture.Result.BOUND, "the pad's own trigger binds")
	check_eq(WimiInputEvents.to_dict(capture.event), {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "dir": 1}, "as the left trigger")
	capture.begin("jump", PAD)
	check_eq(capture.feed(_pad(JOY_BUTTON_Y)), WimiBindingCapture.Result.BOUND, "the pad's own button binds")
	capture.begin("jump", PAD)
	check_eq(capture.feed(other_pad.duplicate() as InputEvent), WimiBindingCapture.Result.HANDLED, "still not another pad's")
	var start := _pad(JOY_BUTTON_START)
	start.device = 5
	check_eq(capture.feed(start), WimiBindingCapture.Result.CANCELLED, "Start from any pad cancels")
	capture.begin("jump", KB)
	check_eq(capture.feed(_click(MOUSE_BUTTON_LEFT)), WimiBindingCapture.Result.HANDLED, "no clicks in the keyboard column")
	check_eq(capture.feed(_pad(JOY_BUTTON_A)), WimiBindingCapture.Result.HANDLED, "a pad button there is swallowed, not a cancel")
	check(capture.is_capturing(), "still waiting for a key")
	check_eq(capture.feed(_pad(JOY_BUTTON_START)), WimiBindingCapture.Result.CANCELLED, "Start cancels a key wait too")
	capture.begin("jump", KB)
	check_eq(capture.feed(_key(KEY_ESCAPE)), WimiBindingCapture.Result.CANCELLED, "and Esc still does")
