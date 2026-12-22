extends WimiTestCase


class OwnedStepper extends WimiFrameStepper:
	var held: bool = false
	var other_held: bool = false

	func _is_paused() -> bool:
		return held

	func _set_paused(on: bool) -> void:
		held = on
		get_tree().paused = held or other_held


class ReleaseOverlay extends WimiDebugOverlay:
	func _is_active() -> bool:
		return release_too


class Counter extends Node:
	var processes: int = 0
	var physics: int = 0

	func _process(_delta: float) -> void:
		processes += 1

	func _physics_process(_delta: float) -> void:
		physics += 1


func after_each() -> void:
	tree.paused = false


func test_format_time() -> void:
	check_eq(WimiGameTimer.format_time(0.0), "00:00.000", "zero")
	check_eq(WimiGameTimer.format_time(61.5), "01:01.500", "a minute and a half second")
	check_eq(WimiGameTimer.format_time(3723.042), "01:02:03.042", "hours appear when non-zero")
	check_eq(WimiGameTimer.format_time(5.0, true), "00:00:05.000", "always_hours")
	check_eq(WimiGameTimer.format_time(-3.0), "00:00.000", "negative clamps to zero")


func test_game_timer_counts_and_splits() -> void:
	var timer: WimiGameTimer = add_node(WimiGameTimer.new())
	await frames(3)
	check_eq(timer.time, 0.0, "does not count before start()")
	timer.start()
	await tree.create_timer(0.1).timeout
	check(timer.time > 0.05, "counts once started")
	var first := timer.split("A")
	check_near(first, timer.time, 0.0001, "the first segment is the whole time")
	await frames(2)
	var second := timer.split()
	check(second > 0.0, "the next segment counts from the last split")
	check_eq(timer.splits[1]["name"], "Split 2", "unnamed splits are numbered")
	timer.stop()
	var stopped_at := timer.time
	await frames(3)
	check_eq(timer.time, stopped_at, "stop() freezes the time")
	timer.reset()
	check(timer.time == 0.0 and timer.splits.is_empty(), "reset() clears everything")


func test_timer_label_shows_time() -> void:
	var timer: WimiGameTimer = add_node(WimiGameTimer.new())
	timer.time = 61.5
	var label := WimiTimerLabel.new()
	label.timer = timer
	add_node(label)
	await frames(2)
	check_eq(label.text, "01:01.500", "the label formats the timer")


func test_frame_stepper_pauses_and_steps() -> void:
	var stepper: WimiFrameStepper = add_node(WimiFrameStepper.new())
	check(InputMap.has_action(stepper.pause_action), "the pause action is registered")
	stepper.toggle_pause()
	check(tree.paused, "toggle_pause pauses")
	var stepped := {"n": 0}
	stepper.stepped.connect(func() -> void: stepped["n"] += 1)
	stepper.step()
	check(tree.paused, "a step waits paused for the next physics boundary")
	await physics_frames(2)
	await frames(3)
	check(tree.paused, "and pauses again")
	check_eq(stepped["n"], 1, "stepped fires once")
	stepper.toggle_pause()
	check(not tree.paused, "toggle_pause resumes")


func test_debug_overlay_watches() -> void:
	var overlay: WimiDebugOverlay = add_node(WimiDebugOverlay.new())
	overlay.refresh_seconds = 0.0
	overlay.watch("speed", 12)
	await frames(2)
	check_has(overlay.text(), "FPS", "shows FPS")
	check_has(overlay.text(), "speed: 12", "shows watched values")
	overlay.unwatch("speed")
	await frames(2)
	check(not overlay.text().contains("speed"), "unwatch removes it")


func test_stepper_uses_pause_hooks_and_runs_one_frame() -> void:
	var stepper: OwnedStepper = add_node(OwnedStepper.new())
	var counter: Counter = add_node(Counter.new())
	stepper.step()
	check(stepper.held and tree.paused, "N while running acquires its pause")
	var before := counter.processes
	var physics_before := counter.physics
	stepper.step()
	check(stepper.held and tree.paused, "N keeps its holder until the physics boundary")
	# Make several physics ticks due at once; only one may reach the game.
	OS.delay_msec(60)
	await physics_frames(2)
	await frames(3)
	check_eq(counter.processes - before, 1, "the game's process runs exactly once")
	check_eq(counter.physics - physics_before, 1, "physics runs once even during catch-up")
	check(stepper.held and tree.paused, "the process re-pause uses the hook")
	stepper.toggle_pause()
	check(not stepper.held and not tree.paused, "toggle releases its holder")


func test_stepper_respects_another_pause_owner() -> void:
	var stepper: OwnedStepper = add_node(OwnedStepper.new())
	stepper.other_held = true
	tree.paused = true
	stepper.toggle_pause()
	check(stepper.held, "P acquires its own holder under another pause")
	stepper.toggle_pause()
	check(not stepper.held and tree.paused, "P releases only its own holder")
	stepper.step()
	watch_signals(stepper)
	stepper.step()
	check(stepper.held and tree.paused, "a blocked step immediately restores its pause")
	stepper.other_held = false
	tree.paused = stepper.held
	await frames(3)
	check(stepper.held and tree.paused, "the other owner ending cannot resume the game")
	check_no_signal(stepper, &"stepped", "no step ran or was queued")


func test_stepper_cancels_when_another_owner_arrives_before_the_tick() -> void:
	var stepper: OwnedStepper = add_node(OwnedStepper.new())
	var counter: Counter = add_node(Counter.new())
	stepper.toggle_pause()
	stepper.step()
	stepper.other_held = true
	watch_signals(stepper)
	await physics_frames(2)
	await frames(3)
	check(stepper.held and tree.paused, "the stepper keeps its pause when a later owner blocks it")
	check_eq(counter.physics, 0, "no physics tick escaped")
	check_eq(counter.processes, 0, "no process pass escaped")
	check_no_signal(stepper, &"stepped", "the blocked step was cancelled")


func test_debug_overlay_as_a_players_fps_counter() -> void:
	var overlay := WimiDebugOverlay.new()
	overlay.compact = true
	overlay.toggle_action = &""
	overlay.corner = WimiDebugOverlay.Corner.BOTTOM_RIGHT
	overlay.margin = Vector2(20, 30)
	overlay.refresh_seconds = 0.0
	var actions_before := InputMap.get_actions().size()
	add_node(overlay)
	await frames(3)
	var lines := overlay.text().split("\n")
	check_eq(lines.size(), 1, "one line: %s" % overlay.text())
	check(lines[0].contains("FPS") and lines[0].contains("ms"), "frames per second and the frame time")
	check(not overlay.text().contains("draw calls"), "nothing else")
	check_eq(InputMap.get_actions().size(), actions_before, "no toggle action registered")
	var press := InputEventKey.new()
	press.physical_keycode = KEY_F3
	press.pressed = true
	overlay._unhandled_input(press)
	check(overlay.visible, "and F3 doesn't hide it")
	var panel := overlay.find_children("*", "PanelContainer", true, false)[0] as PanelContainer
	var screen := overlay.get_viewport().get_visible_rect().size
	await frames(1)
	var rect := panel.get_global_rect()
	check_near(rect.end.x, screen.x - 20.0, 1.0, "pinned to the right edge, the margin in")
	check_near(rect.end.y, screen.y - 30.0, 1.0, "and to the bottom")
	overlay.visible = false
	await frames(2)
	overlay.visible = true
	overlay.watch("level", "Low")
	await frames(2)
	check_has(overlay.text(), "level: Low", "watched values still follow")


func test_debug_overlay_in_a_release_build() -> void:
	var press := InputEventKey.new()
	press.physical_keycode = KEY_F4
	press.pressed = true
	var overlay := ReleaseOverlay.new()
	overlay.toggle_action = &"wimi_debug_test_overlay"
	overlay.toggle_key = KEY_F4
	add_node(overlay)
	overlay.watch("speed", 12)
	tree.root.push_input(press)
	await frames(2)
	check(not overlay.visible, "hidden, and its key doesn't show it")
	check_eq(overlay.get_child_count(), 0, "nothing is built")
	check_eq(overlay.text(), "", "nor written")
	check(not InputMap.has_action(overlay.toggle_action), "no key is taken")

	var kept := ReleaseOverlay.new()
	kept.toggle_action = &""
	kept.release_too = true
	add_node(kept)
	check(kept.visible and kept.text().contains("FPS"), "release_too keeps it")


## Counts the times its text is written.
class WrittenOverlay extends WimiDebugOverlay:
	var written: int = 0

	func _refresh() -> void:
		written += 1
		super()


func test_debug_overlay_hidden_does_no_work() -> void:
	var overlay := WrittenOverlay.new()
	overlay.start_visible = false
	overlay.refresh_seconds = 0.0
	add_node(overlay)
	await frames(3)
	check(not overlay.visible, "starts hidden")
	check(not overlay.is_processing(), "with no _process")
	check_eq(overlay.written, 0, "and nothing written")
	var press := InputEventKey.new()
	press.physical_keycode = KEY_F3
	press.pressed = true
	overlay._unhandled_input(press)
	check(overlay.visible and overlay.is_processing(), "its key shows it, and it processes")
	check_has(overlay.text(), "FPS", "written at once, not a refresh later")
	await frames(3)
	check(overlay.written > 1, "and kept up to date")
	overlay._unhandled_input(press)
	var before := overlay.written
	await frames(3)
	check(not overlay.visible and not overlay.is_processing(), "its key hides it, and it stops")
	check_eq(overlay.written, before, "nothing written while hidden")
	overlay.visible = true
	check(overlay.is_processing(), "shown from code it processes too")
