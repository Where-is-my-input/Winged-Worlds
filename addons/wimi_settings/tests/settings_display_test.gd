extends WimiTestCase
## WimiSettings' render resolution, quality presets and display trial: the
## pieces a game builds its Display tab and its "Keep these display settings?"
## on. Each test makes its own node on a file under temp_dir().

var _path := ""
var _stretch := ""
var _design_width: Variant = null
var _design_height: Variant = null
var _root_scale_size := Vector2i.ZERO
var _msaa: Variant = null

## The size the checks below expect: a game of another size gets this one
## for the length of each test, and its own back afterwards.
const DESIGN := Vector2i(1280, 720)


func before_each() -> void:
	_path = temp_dir().path_join("settings.cfg")
	WimiStorage.delete(_path)
	WimiStorage.delete(_path + ".bak")
	_stretch = str(ProjectSettings.get_setting("display/window/stretch/mode", "disabled"))
	_design_width = ProjectSettings.get_setting("display/window/size/viewport_width", 1152)
	_design_height = ProjectSettings.get_setting("display/window/size/viewport_height", 648)
	_root_scale_size = tree.root.content_scale_size
	# The presets below read "custom" from a project with MSAA off.
	_msaa = ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
	ProjectSettings.set_setting("display/window/size/viewport_width", DESIGN.x)
	ProjectSettings.set_setting("display/window/size/viewport_height", DESIGN.y)
	tree.root.content_scale_size = DESIGN


func after_each() -> void:
	ProjectSettings.set_setting("display/window/stretch/mode", _stretch)
	ProjectSettings.set_setting("display/window/size/viewport_width", _design_width)
	ProjectSettings.set_setting("display/window/size/viewport_height", _design_height)
	tree.root.content_scale_size = _root_scale_size
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", _msaa)


func _make(path: String = "") -> WimiSettings:
	var settings := WimiSettings.new()
	settings.file_path = _path if path.is_empty() else path
	settings.use_profile_arg = false
	settings.save_on_quit = false
	settings.manage_window = false
	settings.audio_buses = PackedStringArray()
	settings.bindable_groups = [{"title": "", "actions": []}]
	settings.window_sizes = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
	settings.render_heights = PackedInt32Array([720, 1080, 900, 540, 1440])
	settings.definitions = {
		"detail": {"default": 2, "min": 0, "max": 2, "section": "display", "display": true},
		"glow": {"default": true, "section": "display", "display": true},
		"subtitles": true,
	}
	settings.quality_presets = [
		{"name": "Low", "values": {"detail": 0, "glow": false, "msaa": 0}},
		{"name": "Medium", "values": {"detail": 1, "glow": true, "msaa": 0}},
		{"name": "High", "values": {"detail": 2, "glow": true, "msaa": 2}},
	]
	add_node(settings)
	return settings


# --- render resolution ---------------------------------------------------------

func test_the_resolution_list_holds_the_heights_a_screen_can_use() -> void:
	var settings := _make()
	check_eq(WimiSettings.design_size(), Vector2i(1280, 720), "the project's own size")
	check_eq(settings.available_render_heights(1440), PackedInt32Array([0, 1080, 900, 720]), "native, then the ones under the screen, tallest first; 540 is under the interface's own size")
	check_eq(settings.available_render_heights(1080), PackedInt32Array([0, 900, 720]), "a height equal to the screen is no saving")
	check_eq(settings.available_render_heights(720), PackedInt32Array([0]), "a screen at the interface's size has native only")
	check_eq(settings.available_render_heights(0), PackedInt32Array([0, 1440, 1080, 900, 720]), "a screen of unknown height offers every one")
	check_eq(settings.render_height_label(0), "Native", "native")
	check_eq(settings.render_height_label(1080), "1920 × 1080", "a size in the project's shape")
	check_eq(WimiSettings.render_size_for(900), Vector2i(1600, 900), "as wide as the project makes it")
	ProjectSettings.set_setting("display/window/stretch/mode", "disabled")
	check_eq(settings.available_render_heights(1440), PackedInt32Array(), "a project that does not stretch has none")
	var without := _make()
	without.render_heights = PackedInt32Array()
	ProjectSettings.set_setting("display/window/stretch/mode", "canvas_items")
	check_eq(without.available_render_heights(1440), PackedInt32Array(), "no heights set, no list")


func test_a_render_height_is_held_to_the_list_and_round_trips() -> void:
	var settings := _make()
	check_eq(settings.render_height, 0, "native by default")
	var seen: Array[String] = []
	settings.setting_changed.connect(func(section: String, key: String, value: Variant) -> void: seen.append("%s/%s=%s" % [section, key, value]))
	settings.set_render_height(1080)
	check_eq(settings.render_height, 1080, "picked")
	settings.set_render_height(777)
	check_eq(settings.render_height, 0, "a height that is not offered is native")
	settings.set_render_height(540)
	check_eq(settings.render_height, 0, "one under the interface's own size too")
	settings.set_render_height(900)
	check_eq(seen, ["display/render_height=1080", "display/render_height=0", "display/render_height=900"] as Array[String], "signalled once per change")
	settings.save()
	check_eq(WimiStorage.read_config(_path).get_value("display", "render_height"), 900, "saved under [display]")
	check_eq(_make().render_height, 900, "read back")
	var config := WimiStorage.read_config(_path)
	config.set_value("display", "render_height", 1234)
	WimiStorage.write_config(_path, config)
	check_eq(_make().render_height, 0, "a height that is not there reads as native")
	config.set_value("display", "render_height", "tall")
	WimiStorage.write_config(_path, config)
	check_eq(_make().render_height, 0, "text reads as native")
	var fresh := _make()
	fresh.set_render_height(720)
	fresh.reset_all()
	check_eq(fresh.render_height, 0, "reset goes back to native")


func test_a_height_the_screen_cannot_show_draws_native() -> void:
	var settings := _make()
	settings.set_render_height(1080)
	check_eq(settings.effective_render_height(1440), 1080, "on a bigger screen it is drawn")
	check_eq(settings.effective_render_height(1080), 0, "on a screen that is not taller it is native")
	check_eq(settings.render_height, 1080, "the choice itself is kept for the next screen")


func test_a_render_height_is_drawn_through_the_viewport_stretch_and_native_puts_it_back() -> void:
	ProjectSettings.set_setting("display/window/stretch/mode", "canvas_items")
	var settings := _make()
	settings.set_render_height(1080)
	var window := Window.new()
	window.size = Vector2i(1920, 1080)
	add_node(window)
	settings.apply_render_resolution(window, 1080)
	check_eq(window.content_scale_mode, Window.CONTENT_SCALE_MODE_VIEWPORT, "the viewport is stretched to the window")
	check_eq(Vector2i(window.get_visible_rect().size), Vector2i(1920, 1080), "the window is drawn 1080 tall")
	check_near(window.global_canvas_transform.x.x, 1.5, 0.0001, "the canvas is scaled from the project's size to fill it")
	settings.apply_render_resolution(window, 720)
	check_eq(Vector2i(window.get_visible_rect().size), Vector2i(1280, 720), "720 is the project's own size")
	settings.apply_render_resolution(window, 0)
	check_eq(window.content_scale_mode, tree.root.content_scale_mode, "native is how the project stretches")
	check_eq(window.global_canvas_transform, Transform2D.IDENTITY, "with the canvas as it was")
	check_near(window.content_scale_factor, 1.0, 0.0001, "and its scale factor")


func test_the_mouse_reaches_a_control_at_every_render_height() -> void:
	ProjectSettings.set_setting("display/window/stretch/mode", "canvas_items")
	var settings := _make()
	var window := tree.root
	var was := window.size
	window.size = Vector2i(1920, 1080)
	var button := Button.new()
	button.position = Vector2(1000, 600)
	button.size = Vector2(100, 50)
	add_node(button)
	var presses: Array[int] = []
	button.pressed.connect(func() -> void: presses.append(1))
	for height in [0, 720, 900, 1080]:
		settings.apply_render_resolution(window, height)
		await frames(2)
		var scale := float(window.size.x) / float(DESIGN.x)
		for spot: Vector2 in [Vector2(1050, 625), Vector2(1002, 602), Vector2(1098, 648), Vector2(990, 625), Vector2(1050, 660)]:
			presses.clear()
			var inside := spot.x >= 1000 and spot.x < 1100 and spot.y >= 600 and spot.y < 650
			Input.parse_input_event(_mouse(spot * scale, false, false))
			await frames(1)
			Input.parse_input_event(_mouse(spot * scale, true, true))
			await frames(1)
			Input.parse_input_event(_mouse(spot * scale, true, false))
			await frames(1)
			check_eq(presses.size(), 1 if inside else 0, "height %d, a click at %s %s the button" % [height, spot, "reaches" if inside else "misses"])
	settings.apply_render_resolution(window, 0)
	window.size = was


func _mouse(at: Vector2, button: bool, pressed: bool) -> InputEvent:
	if not button:
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.global_position = at
		return motion
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event


# --- quality presets -----------------------------------------------------------

func test_a_preset_sets_its_values_and_is_found_again_until_one_is_changed() -> void:
	var settings := _make()
	check_eq(settings.quality_preset_names(), PackedStringArray(["Low", "Medium", "High"]), "the names in order")
	check_eq(settings.quality_preset(), -1, "the defaults match none (msaa 0 with detail 2): custom")
	check_eq(settings.quality_preset_name(), "Custom", "named Custom")
	settings.apply_quality_preset(0)
	check_eq([settings.get_int("detail"), settings.get_bool("glow"), settings.msaa], [0, false, 0], "Low's values are in")
	check_eq(settings.quality_preset(), 0, "and it is found")
	check_eq(settings.quality_preset_name(), "Low", "by name")
	settings.apply_quality_preset(2)
	check_eq([settings.get_int("detail"), settings.get_bool("glow"), settings.msaa], [2, true, Viewport.MSAA_4X], "High's values, a display key among them")
	check_eq(settings.quality_preset_name(), "High", "found")
	settings.set_value("glow", false)
	check_eq(settings.quality_preset(), -1, "one option changed by hand is custom")
	settings.apply_quality_preset(9)
	settings.apply_quality_preset(-1)
	check_eq(settings.quality_preset(), -1, "an index that is not there does nothing")
	settings.apply_quality_preset(1)
	settings.save()
	check_eq(_make().quality_preset(), 1, "the preset is whatever the saved options are; nothing else is stored")
	var unknown := _make()
	unknown.quality_presets = [{"name": "Odd", "values": {"nothing": 1}}, {"name": "Empty", "values": {}}]
	check_eq(unknown.quality_preset(), -1, "a preset of keys that are not options matches nothing")
	unknown.apply_quality_preset(0)
	check_eq(unknown.quality_preset(), -1, "applying it changes nothing")


# --- display trial -------------------------------------------------------------

func test_a_trial_remembers_the_display_and_a_revert_puts_it_back_saved() -> void:
	var settings := _make()
	settings.set_window_size(1)
	settings.set_value("detail", 1)
	settings.set_value("subtitles", false)
	settings.save()
	check(not settings.display_trial_pending(), "none at first")
	check_eq(settings.display_trial_seconds_left(), 0.0, "no countdown without one")
	settings.begin_display_trial()
	check(settings.display_trial_pending(), "begun")
	check_eq(settings.display_trial_seconds_left(), 15.0, "the countdown starts from display_trial_seconds")
	check(not settings.display_trial_changed(), "nothing is different yet")
	settings.set_window_mode(WimiSettings.WindowMode.FULLSCREEN)
	settings.set_render_height(900)
	settings.set_vsync(false)
	settings.set_value("detail", 0)
	settings.set_value("subtitles", true)
	check(settings.display_trial_changed(), "a change is noticed")
	watch_signals(settings)
	settings.revert_display_trial()
	check(not settings.display_trial_pending(), "over")
	check_eq(settings.window_mode, WimiSettings.WindowMode.WINDOWED, "the window mode is back")
	check_eq([settings.render_height, settings.vsync, settings.window_size, settings.get_int("detail")], [0, true, 1, 1], "so are the others, the display values among them")
	check_eq(settings.get_bool("subtitles"), true, "a value that is not a display one stays as the player set it")
	check_signal_args(settings, &"display_trial_ended", [WimiSettings.TrialResult.REVERTED], -1, "ended as reverted")
	var saved := WimiStorage.read_config(_path)
	check_eq(saved.get_value("display", "window_mode"), 0, "the file has the old mode")
	check_eq(saved.get_value("display", "render_height"), 0, "and the old resolution")
	check_eq(saved.get_value("display", "detail"), 1, "and the old display value")
	settings.revert_display_trial()
	check_signal_count(settings, &"display_trial_ended", 1, "nothing to revert the second time")


func test_the_countdown_runs_out_and_reverts() -> void:
	var settings := _make()
	settings.begin_display_trial()
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	watch_signals(settings)
	settings.tick_display_trial(6.0)
	check(settings.display_trial_pending(), "still counting")
	check_near(settings.display_trial_seconds_left(), 9.0, 0.0001, "nine seconds left")
	settings.tick_display_trial(8.9)
	check(settings.display_trial_pending(), "a tenth to go")
	settings.tick_display_trial(0.2)
	check(not settings.display_trial_pending(), "taken back at zero")
	check_eq(settings.window_mode, WimiSettings.WindowMode.WINDOWED, "the old mode")
	check_signal_args(settings, &"display_trial_ended", [WimiSettings.TrialResult.TIMED_OUT], -1, "ended as timed out")
	check_eq(WimiStorage.read_config(_path).get_value("display", "window_mode"), 0, "and the file says so")
	settings.tick_display_trial(5.0)
	check_signal_count(settings, &"display_trial_ended", 1, "ticks without a trial do nothing")


func test_a_kept_trial_saves_the_new_display() -> void:
	var settings := _make()
	settings.save()
	settings.begin_display_trial()
	settings.set_window_mode(WimiSettings.WindowMode.FULLSCREEN)
	settings.set_render_height(720)
	settings.set_value("glow", false)
	check_eq(WimiStorage.read_config(_path).get_value("display", "window_mode"), 0, "nothing new is in the file during the countdown")
	watch_signals(settings)
	settings.keep_display_trial()
	check(not settings.display_trial_pending(), "over")
	check_signal_args(settings, &"display_trial_ended", [WimiSettings.TrialResult.KEPT], -1, "ended as kept")
	var saved := WimiStorage.read_config(_path)
	check_eq([saved.get_value("display", "window_mode"), saved.get_value("display", "render_height"), saved.get_value("display", "glow")], [2, 720, false], "the file has the new display")
	settings.tick_display_trial(100.0)
	check_eq(settings.window_mode, WimiSettings.WindowMode.FULLSCREEN, "nothing counts down afterwards")
	var again := _make()
	check_eq([again.window_mode, again.render_height], [WimiSettings.WindowMode.FULLSCREEN, 720], "a new start reads it")


func test_a_game_killed_during_the_countdown_starts_with_the_old_display() -> void:
	var settings := _make()
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	check(settings.is_dirty(), "an unsaved change is waiting")
	settings.begin_display_trial()
	check(not settings.is_dirty(), "begun after writing what the player had, so the file is up to date")
	settings.set_window_mode(WimiSettings.WindowMode.FULLSCREEN)
	settings.set_render_height(1080)
	settings.set_value("detail", 0)
	settings.set_value("subtitles", false)
	# Other settings are saved meanwhile, as the game does after each change.
	settings.save()
	var saved := WimiStorage.read_config(_path)
	check_eq(saved.get_value("display", "window_mode"), 1, "a save during the countdown writes the old mode")
	check_eq(saved.get_value("display", "render_height"), 0, "the old resolution")
	check_eq(saved.get_value("display", "detail"), 2, "the old display value")
	check_eq(saved.get_value("game", "subtitles"), false, "and everything else as it is now")
	# The process is killed here: a new one reads the file.
	var next := _make()
	check_eq(next.window_mode, WimiSettings.WindowMode.BORDERLESS, "the next start has the old mode")
	check_eq([next.render_height, next.get_int("detail"), next.get_bool("subtitles")], [0, 2, false], "the old resolution, display value and the rest")
	check(not next.display_trial_pending(), "with no trial of its own")


func test_a_second_begin_keeps_the_first_known_good_settings() -> void:
	var settings := _make()
	settings.begin_display_trial()
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	settings.tick_display_trial(10.0)
	settings.begin_display_trial()
	check_eq(settings.display_trial_seconds_left(), 15.0, "the countdown starts over")
	settings.set_window_mode(WimiSettings.WindowMode.FULLSCREEN)
	settings.revert_display_trial()
	check_eq(settings.window_mode, WimiSettings.WindowMode.WINDOWED, "back to what worked before the first change")


func test_a_trial_that_changed_nothing_can_be_told_apart() -> void:
	var settings := _make()
	settings.begin_display_trial()
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	settings.set_window_mode(WimiSettings.WindowMode.WINDOWED)
	check(not settings.display_trial_changed(), "back where it began is no change")


func test_loading_or_resetting_ends_a_trial_without_taking_anything_back() -> void:
	var settings := _make()
	settings.begin_display_trial()
	settings.set_window_mode(WimiSettings.WindowMode.FULLSCREEN)
	settings.reset_all()
	check(not settings.display_trial_pending(), "a reset ends it")
	check_eq(settings.window_mode, WimiSettings.WindowMode.WINDOWED, "with the defaults")
	settings.begin_display_trial()
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	settings.load_settings()
	check(not settings.display_trial_pending(), "a load ends it")


func test_the_countdown_follows_the_clock_even_when_the_game_is_paused() -> void:
	var settings := _make()
	settings.process_mode = Node.PROCESS_MODE_PAUSABLE
	settings.begin_display_trial()
	check_eq(settings.process_mode, Node.PROCESS_MODE_ALWAYS, "it runs while paused")
	settings.set_window_mode(WimiSettings.WindowMode.BORDERLESS)
	tree.paused = true
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 300:
		await frames(1)
	tree.paused = false
	check(settings.display_trial_pending(), "not over after a moment")
	check_lt(settings.display_trial_seconds_left(), 14.9, "the clock ran while the tree was paused")
	settings.keep_display_trial()
	check_eq(settings.process_mode, Node.PROCESS_MODE_PAUSABLE, "its own mode is back afterwards")
