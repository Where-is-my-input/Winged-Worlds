class_name WimiBindingCapture
extends RefCounted
## The wait for a new input once a binding has been picked on a controls
## screen: which action and column it is for, and what each next input does
## to it. WimiSettingsMenu uses it, and so can a game's own controls screen:
##
##   var capture := WimiBindingCapture.new()
##   capture.begin("jump", WimiInputEvents.Slot.KEYBOARD)   # the button was pressed
##
##   func _input(event: InputEvent) -> void:                 # _input: the next press is the binding's
##       match capture.feed(event):
##           WimiBindingCapture.Result.IGNORED:
##               return
##           WimiBindingCapture.Result.BOUND:
##               settings.set_binding(capture.action, capture.slot, capture.event)
##           WimiBindingCapture.Result.CANCELLED:
##               show_hint("")
##       get_viewport().set_input_as_handled()
##
## The column's own kind of input binds: a key or mouse button for the
## keyboard column, a pad button, trigger or stick push for the pad one.
## Esc cancels, and so does the other device (a pad button while a keyboard
## binding waits, a mouse click while a pad one does), so a capture can be
## backed out of from the device that started it. A stick or trigger counts
## only past `axis_threshold`, so a pad resting slightly off-centre does not
## bind itself. Releases, echoes and smaller stick moves are swallowed while it
## waits; mouse motion is left alone.
##
## A local-multiplayer controls screen (WimiInputProfiles) narrows it down:
## `device` listens to one pad only, `axes` to the triggers only,
## `mouse_buttons` off leaves clicks out of a keyboard column,
## `cancel_buttons` lets Start back out from either column, and
## `other_device_cancels` off swallows the other device instead of cancelling.

## What feed() did with an input.
enum Result {
	## Not waiting, or not an input a capture cares about: let it through.
	IGNORED,
	## Swallowed while waiting (a release, a small stick move); still waiting.
	HANDLED,
	## Esc or the other device: no longer waiting, nothing bound.
	CANCELLED,
	## `event` is the new input for `action` in `slot`; no longer waiting.
	BOUND,
}

## How far a stick or trigger must travel to count as the new binding.
var axis_threshold := 0.6
## The pad a pad column listens to; another pad's inputs are swallowed. -1: any.
var device := -1
## The axes a pad column binds; other sticks and triggers are swallowed.
## Empty: every axis.
var axes: Array[int] = []
## Whether a mouse button binds the keyboard column (off: swallowed).
var mouse_buttons := true
## Pad buttons that cancel like Esc, from any pad and in either column
## (e.g. Start, when it is reserved).
var cancel_buttons: Array[int] = []
## Whether the other device's input (a pad button while a keyboard binding
## waits, a mouse click while a pad one does) cancels; off, it is swallowed.
var other_device_cancels := true
## The action the capture is (or was last) for.
var action := ""
## Its column, a WimiInputEvents.Slot.
var slot: int = WimiInputEvents.Slot.KEYBOARD
## The input the last BOUND took, as plain-data clean as a settings file
## keeps it (any device, no modifiers); null before.
var event: InputEvent = null

var _waiting := false


## Starts waiting for `for_action`'s next input in `for_slot`.
func begin(for_action: String, for_slot: int) -> void:
	action = for_action
	slot = for_slot
	event = null
	_waiting = true


## Stops waiting without binding anything. Returns whether it was waiting.
func cancel() -> bool:
	var was := _waiting
	_waiting = false
	return was


func is_capturing() -> bool:
	return _waiting


## Whether `for_action`'s `for_slot` is the binding being waited for.
func is_waiting_for(for_action: String, for_slot: int) -> bool:
	return _waiting and action == for_action and slot == for_slot


## What `input` does to the capture; see Result. After BOUND, `event` holds
## the new input.
func feed(input: InputEvent) -> Result:
	if not _waiting:
		return Result.IGNORED
	if input is InputEventKey:
		var key := input as InputEventKey
		if not key.pressed or key.echo:
			return Result.HANDLED
		if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
			return _cancelled()
		return _bound(input) if slot == WimiInputEvents.Slot.KEYBOARD else Result.HANDLED
	if input is InputEventMouseButton:
		if not (input as InputEventMouseButton).pressed:
			return Result.HANDLED
		if slot != WimiInputEvents.Slot.KEYBOARD:
			return _other_device()
		return _bound(input) if mouse_buttons else Result.HANDLED
	if input is InputEventJoypadButton:
		var button := input as InputEventJoypadButton
		if not button.pressed:
			return Result.HANDLED
		if cancel_buttons.has(int(button.button_index)):
			return _cancelled()
		if slot != WimiInputEvents.Slot.PAD:
			return _other_device()
		return _bound(input) if _from_device(input) else Result.HANDLED
	if input is InputEventJoypadMotion:
		var motion := input as InputEventJoypadMotion
		if slot == WimiInputEvents.Slot.PAD and absf(motion.axis_value) >= axis_threshold and _from_device(input) and (axes.is_empty() or axes.has(int(motion.axis))):
			return _bound(input)
		return Result.HANDLED
	return Result.IGNORED


func _bound(input: InputEvent) -> Result:
	var clean := WimiInputEvents.from_dict(WimiInputEvents.to_dict(input))
	if clean == null:
		return Result.HANDLED
	event = clean
	_waiting = false
	return Result.BOUND


func _cancelled() -> Result:
	_waiting = false
	return Result.CANCELLED


func _other_device() -> Result:
	return _cancelled() if other_device_cancels else Result.HANDLED


func _from_device(input: InputEvent) -> bool:
	return device < 0 or input.device == device
