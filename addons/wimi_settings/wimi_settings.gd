class_name WimiSettings
extends Node
## The player's options, applied the moment they change and kept in one
## ConfigFile written through WimiStorage (atomic, with a .bak fallback):
##
## - audio: a linear 0..1 volume per bus (0 mutes); buses the layout lacks are
##   skipped, and 1 plays a bus at the level its bus layout gives it;
## - display: window mode, window size presets (fitted to the screen), a render
##   resolution (what the game is drawn at, then scaled to the window), vsync,
##   frame cap, 3D render scale, MSAA, FXAA; quality presets that set several
##   options at once; and a display trial: a change that could leave the screen
##   unusable is made, shown, and taken back unless the player keeps it;
## - language: one of the game's languages, or the system's;
## - values: game-defined key/value options with typed defaults, ranges and
##   choices (look sensitivity, subtitles, difficulty, a switch per graphics
##   effect...), each in the file section its definition names;
## - input: rebinding of chosen InputMap actions in a keyboard/mouse column and
##   a pad column, with conflict handling, per-group stick deadzones, and reset
##   to the shipped layout; inputs the game keeps for itself can be reserved.
##
## Bindings go straight into the InputMap, so every is_action_pressed() in the
## game follows them without knowing this node exists.
##
## Add it as an autoload (the README suggests the name "Settings"), or as a
## child of a menu scene. Configure the exports before it enters the tree:
##
##   var settings := WimiSettings.new()
##   settings.audio_buses = ["Master", "Music", "SFX"]
##   settings.definitions = {"look_sensitivity": {"default": 1.0, "min": 0.25, "max": 3.0, "label": "Look sensitivity"}}
##   settings.bindable_groups = [{"title": "Movement", "actions": [["jump", "Jump"], "crouch"]}]
##   add_child(settings)            # registers, captures defaults, loads, applies
##   settings.set_volume("Music", 0.5)
##   var speed := settings.get_float("look_sensitivity")
##   settings.save()                # or let save_on_quit / save_on_change do it
##
## Run with `-- --profile=<name>` and the file becomes <file>_<name>.cfg (two
## instances on one machine, or a test's own copy); tests can also just set
## `file_path`. With `isolate_script_runs`, every `-s` / `--script` run (test
## runners, tools, previews) gets a file of its own and never touches the
## player's.
##
## A file from before a game used this node (no `[meta] version`) is handed to
## _convert_old_file() once, which a game overrides to read its old layout;
## the old file is kept beside the new one.

## A setting changed: section is "audio" (key = bus), "display", "language"
## (key "code"), "input" (key = deadzone group), or a value's section (`values_section` unless its
## definition names another).
signal setting_changed(section: String, key: String, value: Variant)
## Any binding changed (set, cleared, swapped, reset or loaded).
signal bindings_changed
## Many settings changed at once (loaded or reset): menus re-read everything.
signal refreshed
## load_settings() read the file and applied it.
signal loaded
## save() wrote the file.
signal saved
## load_settings() found a file from before this node (see
## _convert_old_file()), read it through the conversion and saved it in this
## node's layout; `old_copy` is where the file as it was is kept ("" if it
## could not be copied).
signal old_file_converted(old_copy: String)
## A display trial (begin_display_trial()) is over: `result` is a TrialResult.
signal display_trial_ended(result: int)

enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }
## What set_binding() does to other actions that already use the new input:
## ALLOW keeps both, SWAP hands them the changed action's previous input,
## UNBIND removes it from them. SWAP_LAST takes it from them like UNBIND, and
## hands over the previous input only to an action left with nothing in that
## column, and only when no other action it clashes with has that input: for
## actions with several inputs (Enter and Space) and overlapping contexts.
enum ConflictPolicy { ALLOW, SWAP, UNBIND, SWAP_LAST }
## How a display trial ended: the player kept the change, took it back, or the
## countdown ran out and it was taken back.
enum TrialResult { KEPT, REVERTED, TIMED_OUT }

const AUDIO := "audio"
const DISPLAY := "display"
const LANGUAGE := "language"
const INPUT := "input"
const META := "meta"
const FILE_VERSION := 1
const WINDOW_MODE_LABELS: PackedStringArray = ["Windowed", "Borderless fullscreen", "Exclusive fullscreen"]
const MSAA_LEVELS: Array[int] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
const MSAA_LABELS: PackedStringArray = ["Off", "2x", "4x", "8x"]
## The display settings WimiSettings keeps itself, which a display trial puts back
## and a quality preset may set (a game value joins them with "display": true in
## its definition).
const DISPLAY_KEYS: PackedStringArray = ["window_mode", "window_size", "vsync", "max_fps", "render_scale", "msaa", "fxaa", "render_height"]
## The most actions, characters in a name and inputs in a column kept in
## `_unknown_bindings`: a file is anyone's to edit.
const MAX_UNKNOWN_ACTIONS := 64
const MAX_UNKNOWN_NAME := 64
const MAX_UNKNOWN_INPUTS := 8
## The file's name for each binding column.
const SLOT_KEYS := {WimiInputEvents.Slot.KEYBOARD: "keyboard", WimiInputEvents.Slot.PAD: "pad"}

@export_group("File")
## Where the settings live.
@export var file_path := "user://settings.cfg"
## Honour `--profile=<name>` among the command line's user arguments.
@export var use_profile_arg := true
## Read the file when entering the tree.
@export var load_on_ready := true
## Write the file after every change (otherwise call save(), e.g. when a menu
## closes).
@export var save_on_change := false
## Write unsaved changes when the window is closed or the node leaves the tree.
@export var save_on_quit := true
## Where a file from before this node is kept when it is converted:
## `<file_path><old_file_suffix>` (".2", ".3"... after it when an older copy
## with other contents is already there). Empty: no copy.
@export var old_file_suffix := ".old"
## Where a file that nothing can be read from (and no backup stands in for) is
## kept before the next save writes over it: `<file_path><broken_file_suffix>`,
## numbered like the old copies. Empty: no copy.
@export var broken_file_suffix := ".broken"
## A run started with a main script (`-s` / `--script`: test runners, tools,
## previews; see is_script_run()) is not the player's game: with this on it
## never reads or writes `file_path` but a file of its own beside it,
## `<file>_script_run_<pid>.cfg`, which starts from the shipped defaults (it
## does not exist yet) and is deleted, unsaved, when the node leaves the tree.
## Applied in _ready, so a test that adds its own node to the tree and wants
## its own `file_path` kept turns it off.
@export var isolate_script_runs := false

@export_group("Audio")
## Buses with a volume, in menu order. Buses missing from the layout are skipped.
@export var audio_buses: PackedStringArray = ["Master", "Music", "SFX"]
## bus -> what a menu calls it (English; menus tr() it). Default: the bus name.
@export var audio_bus_labels: Dictionary = {}
## 100% plays a bus at the level it had the first time a WimiSettings looked
## at it (its bus layout level, normally), so a second instance never stacks
## on the first one's changes. Off: 100% is 0 dB.
@export var keep_layout_volume := true

@export_group("Display")
## Apply display settings to the window. Off for dedicated servers; always
## skipped when headless.
@export var manage_window := true
## Alt+Enter, anywhere in the game and paused or not, switches between a window
## and fullscreen, and saves (see toggle_fullscreen()).
@export var alt_enter_fullscreen := false
## Frame caps offered by menus; 0 means unlimited.
@export var fps_choices: PackedInt32Array = [0, 30, 60, 120, 144, 240]
## The lowest 3D render scale allowed.
@export_range(0.25, 1.0) var min_render_scale := 0.5
## Window size presets, in menu order, for the windowed mode: the player picks
## an index (`window_size`). Each is fitted to the screen it is on (see
## fit_window_size()), so a 1920 x 1080 preset on a 1366 x 768 laptop opens
## smaller instead of off the edges. Empty: no presets; the window is left
## as the project or the player made it, and nothing about them is saved.
@export var window_sizes: Array[Vector2i] = []
## The preset a player who never picked one has (an index into `window_sizes`):
## the one the project opens its window with, so nothing changes for them.
@export var default_window_size := 0
## Room kept free of the usable screen area by a preset: width, height (a
## title bar and the taskbar edge, say).
@export var window_fit_margin := Vector2i(32, 64)
## Render resolutions offered, as heights in pixels (1080, 900, 720), tallest
## first or in any order. The game is drawn that many pixels tall (as wide as the
## project's own shape makes it) and scaled to the window, which costs less to
## draw on a weak GPU; "native" (0) draws at the window's own size. Godot does not
## switch the monitor's display mode, so this is what a resolution list means
## here. Heights under the project's own height are ignored (the interface is
## laid out for it), and so are those at or over the screen's height. The project's
## own height is a render of exactly its size, scaled up: it works for every
## project. A taller one scales the canvas after any Camera2D, which then
## centres on the bigger render and shows the world off-centre, so a project
## with a centred Camera2D lists only its own height. Empty: no render
## resolution, and nothing about it is saved.
@export var render_heights: PackedInt32Array = []
## Seconds a display trial counts down before it takes the change back.
@export_range(3.0, 120.0) var display_trial_seconds := 15.0

@export_group("Quality")
## Named presets of options, in menu order: [{"name": "Low", "values": {"msaa": 0,
## "clouds": false}}, ...]. A value key is one of DISPLAY_KEYS or a defined value.
## The preset a player is on is not stored: it is the first one whose every value
## the options have now, or "custom" (quality_preset() is -1).
@export var quality_presets: Array[Dictionary] = []

@export_group("Language")
## The languages the game offers, as the locale codes its translations use
## ("en", "pt_BR"...), in menu order. Empty: no language setting; nothing here
## touches the locale. The player may also choose "" (follow the system).
@export var language_codes: PackedStringArray = []
## What a menu calls each code, in that language ("English", "Português
## (Brasil)"): same order as `language_codes`. Missing names show the code.
@export var language_names: PackedStringArray = []

@export_group("Values")
## Game-defined options: key -> default, or key -> {"default": v, "min", "max",
## "step", "choices": Array, "choice_labels": Array, "label": String,
## "tooltip": String, "tab": String, "group": String, "percent": bool,
## "section": String}. Keys with a "label" are shown by WimiSettingsMenu, on its
## General tab unless "tab" names "Display", "Audio" or "Controls" (there under
## the heading of the bindable group "group" names), with the "tooltip" line over
## their row; "percent" shows 1.0 as 100%. "section"
## files the value under its own ConfigFile section (a game's graphics
## switches under [graphics], say) instead of `values_section`.
@export var definitions: Dictionary = {}
## ConfigFile section of those values, unless a definition names its own.
@export var values_section := "game"

@export_group("Input")
## Actions registered (WimiInputActions.register) before defaults are
## captured: action -> events. Actions the project defines win.
@export var default_actions: Dictionary = {}
## Rebindable actions in menu order: [{"title": "Movement", "actions":
## ["jump", ["move_left", "Move left"], ...]}]. A plain name is labelled
## name.capitalize(). Empty: every InputMap action not starting with "ui_".
@export var bindable_groups: Array[Dictionary] = []
## What happens to other actions using an input that is bound anew.
@export var conflict_policy := ConflictPolicy.SWAP
## Only actions in the same group clash (driving and walking can share keys).
@export var conflicts_within_group := false
## Actions the player can't rebind whose inputs no rebindable action may take:
## the camera's stick, the key and pad button that open the menu. set_binding()
## refuses them (reserved_by()). What a file already has is left as it is.
@export var reserved_actions: PackedStringArray = []
## Bindable actions with one column that stays the game's: action -> its Slot, e.g.
## {"look_left": WimiInputEvents.Slot.PAD} for a camera whose keys can change and
## whose stick can't. That column takes no other input, can't be cleared and isn't
## read from a file, and no other action may take its inputs (reserved_by()).
@export var reserved_slots: Dictionary = {}
## Stick deadzone groups: name -> actions sharing one deadzone setting, e.g.
## {"move": ["move_left", ...], "look": ["look_left", ...]}.
@export var deadzone_groups: Dictionary = {}
@export_range(0.0, 1.0) var min_deadzone := 0.05
@export_range(0.0, 1.0) var max_deadzone := 0.9

## bus -> linear volume 0..1.
var volumes: Dictionary = {}
var window_mode: WindowMode = WindowMode.WINDOWED
## Index into `window_sizes`; only used while that has presets.
var window_size := 0
## The chosen language code, "" for the system's. Always "" or one of
## `language_codes`.
var language := ""
var vsync := true
## 0 is unlimited.
var max_fps := 0
var render_scale := 1.0
## One of MSAA_LEVELS (a Viewport.MSAA value).
var msaa: int = Viewport.MSAA_DISABLED
## FXAA, the cheap screen-space smoothing, on or off.
var fxaa := false
## The height the game is drawn at, 0 for the window's own size (see
## `render_heights`). Always 0 or one of them.
var render_height := 0
## deadzone group -> deadzone.
var deadzones: Dictionary = {}

var _defs: Dictionary = {}
var _values: Dictionary = {}
## action -> {Slot -> Array[InputEvent]} as the project shipped them.
var _default_events: Dictionary = {}
## What the file binds for actions this build doesn't have (renamed, removed, or
## a newer build's): action -> {column: inputs}, written back by to_config().
var _unknown_bindings: Dictionary = {}
var _default_deadzones: Dictionary = {}
var _display_defaults: Dictionary = {}
## bus -> its level in dB when first seen, shared by every instance.
static var _layout_db: Dictionary = {}
var _dirty := false
## The player just picked a window size: bring back a maximized window too.
var _refit_window := false
## The fullscreen mode Alt+Enter goes to: the one used last.
var _fullscreen_mode: WindowMode = WindowMode.BORDERLESS
var _set_up := false
## The display settings as they were when a trial began, {} while none is on.
var _trial: Dictionary = {}
var _trial_left := 0.0
var _trial_last_msec := 0
var _trial_process_mode: ProcessMode = Node.PROCESS_MODE_INHERIT
## What the root window's stretching was when the settings were set up.
var _stretch_defaults: Dictionary = {}
## The file of this script run's own (see `isolate_script_runs`), or "".
var _script_run_file := ""


func _ready() -> void:
	if use_profile_arg:
		file_path = profile_path(file_path, OS.get_cmdline_user_args())
	if isolate_script_runs and is_script_run():
		file_path = script_run_path(file_path)
		_script_run_file = file_path
	if alt_enter_fullscreen:
		process_mode = Node.PROCESS_MODE_ALWAYS
	setup()


## _input, so that a focused button doesn't take the Enter for itself. A menu
## waiting for a key to bind comes first: it is deeper in the tree.
func _input(event: InputEvent) -> void:
	if alt_enter_fullscreen and is_fullscreen_key(event):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _dirty and save_on_quit and _script_run_file.is_empty():
		save()


func _exit_tree() -> void:
	if not _script_run_file.is_empty():
		# Only the run's own file: never whatever `file_path` was pointed at.
		WimiStorage.delete(_script_run_file)
		return
	if _dirty and save_on_quit:
		save()


## Registers `default_actions`, defines `definitions`, captures the defaults,
## then loads the file (when `load_on_ready`) and applies everything. _ready
## calls it; call it yourself on a node kept out of the tree. Runs once.
func setup() -> void:
	if _set_up:
		return
	_set_up = true
	if not default_actions.is_empty():
		WimiInputActions.register(default_actions)
	define_many(definitions)
	capture_defaults()
	if not (load_on_ready and load_settings()):
		apply_all()


## `base` with `_<name>` before its extension when `args` holds
## `--profile=<name>`; `base` otherwise.
static func profile_path(base: String, args: PackedStringArray) -> String:
	for arg in args:
		if not arg.begins_with("--profile="):
			continue
		var profile := arg.trim_prefix("--profile=").validate_filename()
		if profile.is_empty():
			continue
		var extension := base.get_extension()
		if extension.is_empty():
			return "%s_%s" % [base, profile]
		return "%s_%s.%s" % [base.get_basename(), profile, extension]
	return base


## Whether this process was started with a main script (`-s` / `--script`):
## a test runner, a tool or a preview rather than the player's game.
static func is_script_run(args: PackedStringArray = OS.get_cmdline_args()) -> bool:
	return args.has("-s") or args.has("--script")


## The file a script run keeps instead of `base` (see `isolate_script_runs`):
## `<base>_script_run_<pid>.cfg`, one per process, so runs side by side (a
## test and the client it starts) never share one.
static func script_run_path(base: String, pid: int = OS.get_process_id()) -> String:
	return profile_path(base, PackedStringArray(["--profile=script_run_%d" % pid]))


## Whether something changed since the last save() or load_settings().
func is_dirty() -> bool:
	return _dirty


## Remembers what reset_all() and reset_bindings() go back to: the InputMap
## of the bindable actions, deadzones, the project's display settings and the
## bus layout's volumes. setup() runs it before loading anything.
func capture_defaults() -> void:
	_default_events.clear()
	for action in bindable_actions():
		if not InputMap.has_action(action):
			continue
		var slots := {}
		for slot: int in SLOT_KEYS:
			var events: Array[InputEvent] = []
			for event in get_bindings(action, slot):
				events.append(event.duplicate() as InputEvent)
			slots[slot] = events
		_default_events[action] = slots
	_default_deadzones.clear()
	for group: Variant in deadzone_groups:
		var value := WimiInputActions.DEFAULT_DEADZONE
		for action in _deadzone_actions(str(group)):
			if InputMap.has_action(action):
				value = InputMap.action_get_deadzone(action)
				break
		_default_deadzones[str(group)] = value
	deadzones = _default_deadzones.duplicate()
	for bus in audio_buses:
		_bus_base(bus)
		volumes[bus] = 1.0
	_display_defaults = {
		"window_mode": _project_window_mode(),
		"vsync": int(ProjectSettings.get_setting("display/window/vsync/vsync_mode", 1)) != 0,
		"max_fps": maxi(int(ProjectSettings.get_setting("application/run/max_fps", 0)), 0),
		"render_scale": clampf(float(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0)), min_render_scale, 1.0),
		"msaa": _valid_msaa(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0))),
		"fxaa": _project_screen_space_aa() == Viewport.SCREEN_SPACE_AA_FXAA,
		"render_height": 0,
	}
	_capture_stretch()
	_reset_display_fields()


# --- audio -------------------------------------------------------------------

## Linear volume of `bus`, 1 when never set.
func get_volume(bus: String) -> float:
	return float(volumes.get(bus, 1.0))


## Sets `bus` to `linear` (0..1; 0 mutes) and applies it.
func set_volume(bus: String, linear: float) -> void:
	var value := clampf(linear, 0.0, 1.0) if is_finite(linear) else 1.0
	if volumes.has(bus) and is_equal_approx(get_volume(bus), value):
		return
	volumes[bus] = value
	_apply_volume(bus)
	_changed(AUDIO, bus, value)


## `audio_buses` that exist in the current bus layout.
func available_buses() -> PackedStringArray:
	var out := PackedStringArray()
	for bus in audio_buses:
		if AudioServer.get_bus_index(bus) >= 0:
			out.append(bus)
	return out


## What a menu calls `bus` (English).
func bus_label(bus: String) -> String:
	return str(audio_bus_labels.get(bus, bus))


func _apply_volume(bus: String) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	var linear := get_volume(bus)
	# linear_to_db(0) is -inf; muting says the same without the maths.
	AudioServer.set_bus_mute(index, linear <= 0.0)
	AudioServer.set_bus_volume_db(index, _bus_base(bus) + linear_to_db(maxf(linear, 0.0001)))


## The level 100% of `bus` stands for (see `keep_layout_volume`).
func _bus_base(bus: String) -> float:
	if not keep_layout_volume:
		return 0.0
	if not _layout_db.has(bus):
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			return 0.0
		_layout_db[bus] = AudioServer.get_bus_volume_db(index)
	return float(_layout_db[bus])


# --- display -----------------------------------------------------------------

func set_window_mode(mode: int) -> void:
	var value := clampi(mode, 0, WINDOW_MODE_LABELS.size() - 1) as WindowMode
	if value == window_mode:
		return
	if window_mode != WindowMode.WINDOWED:
		_fullscreen_mode = window_mode
	window_mode = value
	apply_display()
	_changed(DISPLAY, "window_mode", value)


## From a window to the fullscreen mode used last (borderless until the player
## has used the exclusive one), and back; saved at once, since no menu is about
## to close and save it.
func toggle_fullscreen() -> void:
	set_window_mode(_fullscreen_mode if window_mode == WindowMode.WINDOWED else WindowMode.WINDOWED)
	save()


## Whether `event` is Alt+Enter (either Enter) going down.
static func is_fullscreen_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and key.alt_pressed \
			and (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER)


## Picks window size preset `index` of `window_sizes` (ignored without
## presets). It takes effect in the windowed mode, also bringing a maximized
## window back to the preset's size.
func set_window_size(index: int) -> void:
	if window_sizes.is_empty():
		return
	var value := clampi(index, 0, window_sizes.size() - 1)
	if value == window_size:
		return
	window_size = value
	_refit_window = true
	apply_display()
	_changed(DISPLAY, "window_size", value)


## What a menu calls window size preset `index`: "1280 × 720".
func window_size_label(index: int) -> String:
	if index < 0 or index >= window_sizes.size():
		return ""
	return "%d × %d" % [window_sizes[index].x, window_sizes[index].y]


## `desired` made smaller, keeping its shape, until it fits `usable` (the
## screen's usable area) with `margin` to spare; never larger than `desired`.
static func fit_window_size(desired: Vector2i, usable: Rect2i, margin: Vector2i) -> Vector2i:
	var wanted := Vector2(maxi(desired.x, 1), maxi(desired.y, 1))
	var factor := minf(1.0, minf(float(usable.size.x - margin.x) / wanted.x, float(usable.size.y - margin.y) / wanted.y))
	return Vector2i(wanted * maxf(factor, 0.25))


func set_vsync(enabled: bool) -> void:
	if enabled == vsync:
		return
	vsync = enabled
	apply_display()
	_changed(DISPLAY, "vsync", enabled)


## Frame cap; 0 is unlimited.
func set_max_fps(fps: int) -> void:
	var value := maxi(fps, 0)
	if value == max_fps:
		return
	max_fps = value
	apply_display()
	_changed(DISPLAY, "max_fps", value)


## 3D resolution scale, `min_render_scale`..1.
func set_render_scale(scale: float) -> void:
	var value := clampf(scale, min_render_scale, 1.0) if is_finite(scale) else 1.0
	if is_equal_approx(value, render_scale):
		return
	render_scale = value
	apply_display()
	_changed(DISPLAY, "render_scale", value)


## One of MSAA_LEVELS; anything else turns MSAA off.
func set_msaa(level: int) -> void:
	var value := _valid_msaa(level)
	if value == msaa:
		return
	msaa = value
	apply_display()
	_changed(DISPLAY, "msaa", value)


## FXAA on or off. Off leaves the project's own screen-space AA (SMAA, say)
## when it set one other than FXAA.
func set_fxaa(enabled: bool) -> void:
	if enabled == fxaa:
		return
	fxaa = enabled
	apply_display()
	_changed(DISPLAY, "fxaa", enabled)


## The project's own size, the one its interface is laid out for.
static func design_size() -> Vector2i:
	return Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648)))


## What the render resolutions can do here: the project stretches its window
## (canvas_items or viewport) and has a size to stretch from.
func render_resolution_supported() -> bool:
	var design := design_size()
	var stretch := str(ProjectSettings.get_setting("display/window/stretch/mode", "disabled"))
	return design.x > 0 and design.y > 0 and (stretch == "canvas_items" or stretch == "viewport")


## The size the game is drawn at for render height `height`: that tall, as wide as
## the project's own shape makes it (a 1280 x 720 project at 1080 is 1920 x 1080).
static func render_size_for(height: int) -> Vector2i:
	var design := design_size()
	return Vector2i(roundi(float(design.x) * float(height) / float(maxi(design.y, 1))), height)


## The heights a player can pick now: 0 (native), then each of `render_heights`
## that is at least the project's own height and under `screen_height` (the
## screen the window is on; a size that is not smaller than the screen is not a
## saving), tallest first. All of them when the screen's height is not known
## (0 or less, as headless). Empty without render_resolution_supported().
func available_render_heights(screen_height: int = -1) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not render_resolution_supported() or render_heights.is_empty():
		return out
	if screen_height < 0:
		screen_height = _screen_height()
	var floor_height := design_size().y
	var picked: Array[int] = []
	for height in render_heights:
		if height >= floor_height and (screen_height <= 0 or height < screen_height) and not picked.has(height):
			picked.append(height)
	picked.sort()
	picked.reverse()
	out.append(0)
	out.append_array(PackedInt32Array(picked))
	return out


## What a menu calls render height `height`: "Native", or "1920 × 1080".
func render_height_label(height: int) -> String:
	if height <= 0:
		return "Native"
	var size := render_size_for(height)
	return "%d × %d" % [size.x, size.y]


## The height the game is drawn at now: `render_height` when this screen offers
## it, else 0. A file made on a bigger screen, or a window moved to a smaller
## one, falls back to native instead of drawing more than it shows.
func effective_render_height(screen_height: int = -1) -> int:
	return render_height if available_render_heights(screen_height).has(render_height) else 0


## The height the game is drawn at; 0 draws at the window's own size. Anything
## that is not 0 or one of `render_heights` (and at least the project's own
## height) is 0.
func set_render_height(height: int) -> void:
	var value := _valid_render_height(height)
	if value == render_height:
		return
	render_height = value
	apply_display()
	_changed(DISPLAY, "render_height", value)


func _valid_render_height(height: int) -> int:
	if height <= 0 or not render_resolution_supported():
		return 0
	return height if render_heights.has(height) and height >= design_size().y else 0


func _screen_height() -> int:
	if DisplayServer.get_name() == "headless":
		return 0
	return DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()).y


func _capture_stretch() -> void:
	var window := get_tree().root if is_inside_tree() else null
	if window == null:
		return
	_stretch_defaults = {
		"mode": window.content_scale_mode,
		"size": window.content_scale_size,
		"factor": window.content_scale_factor,
		"transform": window.global_canvas_transform,
	}


## Draws `window` at `height` pixels tall (0: as the project stretches it), by
## the viewport stretch mode: the window renders at the project's size times
## height / its height and the canvas is scaled to fill it, so the interface,
## the mouse and the layout are the ones the project was made for. Only heights
## of the project's own height or more work (the mouse is not followed under
## it), which is why render_heights are held to that.
func apply_render_resolution(window: Window, height: int) -> void:
	if _stretch_defaults.is_empty() or not render_resolution_supported():
		return
	if height <= 0:
		window.content_scale_mode = _stretch_defaults["mode"]
		window.content_scale_size = _stretch_defaults["size"]
		window.content_scale_factor = _stretch_defaults["factor"]
		window.global_canvas_transform = _stretch_defaults["transform"]
		return
	var design := design_size()
	var ratio := float(height) / float(design.y)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_size = design
	window.content_scale_factor = 1.0 / ratio
	window.global_canvas_transform = Transform2D.IDENTITY.scaled(Vector2(ratio, ratio))


## Puts the display settings on the root window, which outlives every scene.
## Skipped when headless, out of the tree, or with `manage_window` off. A game
## embedded in the editor's window keeps the editor's size and mode: the
## editor refuses the change, and the game would be drawn at a size it is not.
func apply_display() -> void:
	if not manage_window or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var window := get_tree().root
	if not Engine.is_embedded_in_editor():
		_apply_window(window)
	_refit_window = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = max_fps
	apply_render_resolution(window, effective_render_height())
	window.scaling_3d_scale = render_scale
	# FSR holds up far better than bilinear below 100%, but only the RenderingDevice
	# renderers have it.
	var fsr := render_scale < 1.0 and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	window.msaa_3d = msaa as Viewport.MSAA
	window.screen_space_aa = screen_space_aa()


## The window's mode, and in the windowed one its size.
func _apply_window(window: Window) -> void:
	match window_mode:
		WindowMode.BORDERLESS:
			window.mode = Window.MODE_FULLSCREEN
		WindowMode.FULLSCREEN:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			if window.mode != Window.MODE_WINDOWED and (_refit_window or window.mode != Window.MODE_MAXIMIZED):
				window.mode = Window.MODE_WINDOWED
			if window.mode == Window.MODE_WINDOWED:
				_fit_window(window)


## Gives the windowed window the chosen preset's size, fitted to its screen,
## and centres it there when that changes it.
func _fit_window(window: Window) -> void:
	if window_sizes.is_empty():
		return
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	var desired := fit_window_size(window_sizes[clampi(window_size, 0, window_sizes.size() - 1)], usable, window_fit_margin)
	if window.size == desired:
		return
	window.size = desired
	window.position = usable.position + (usable.size - desired) / 2


## What `fxaa` puts on the window: FXAA, or with it off the project's own
## screen-space AA unless that is FXAA.
func screen_space_aa() -> Viewport.ScreenSpaceAA:
	if fxaa:
		return Viewport.SCREEN_SPACE_AA_FXAA
	var own := _project_screen_space_aa()
	return Viewport.SCREEN_SPACE_AA_DISABLED if own == Viewport.SCREEN_SPACE_AA_FXAA else own as Viewport.ScreenSpaceAA


static func _project_screen_space_aa() -> int:
	return int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa", 0))


func _project_window_mode() -> WindowMode:
	var mode := int(ProjectSettings.get_setting("display/window/size/mode", 0))
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		return WindowMode.BORDERLESS
	if mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		return WindowMode.FULLSCREEN
	return WindowMode.WINDOWED


static func _valid_msaa(level: int) -> int:
	return level if MSAA_LEVELS.has(level) else Viewport.MSAA_DISABLED


# --- quality presets ---------------------------------------------------------

## The presets' names, in order (English; menus tr() them).
func quality_preset_names() -> PackedStringArray:
	var out := PackedStringArray()
	for preset in quality_presets:
		out.append(str(preset.get("name", "")))
	return out


## The index of the first preset every one of whose values the options have
## now, or -1 for custom (and without presets).
func quality_preset() -> int:
	for index in quality_presets.size():
		var values: Variant = quality_presets[index].get("values", {})
		if typeof(values) != TYPE_DICTIONARY or (values as Dictionary).is_empty():
			continue
		var all := true
		var known := 0
		for key: Variant in values:
			if not _is_option(str(key)):
				continue
			known += 1
			if not _same(get_option(str(key)), _held(str(key), (values as Dictionary)[key])):
				all = false
				break
		if all and known > 0:
			return index
	return -1


## What a menu calls the preset the options are on: its name, or "Custom".
func quality_preset_name() -> String:
	var index := quality_preset()
	return str(quality_presets[index].get("name", "")) if index >= 0 else "Custom"


## Sets every value of preset `index`, as a player changing each option would
## (an out-of-range index does nothing). A key that is neither one of
## DISPLAY_KEYS nor a defined value is ignored.
func apply_quality_preset(index: int) -> void:
	if index < 0 or index >= quality_presets.size():
		return
	var values: Variant = quality_presets[index].get("values", {})
	if typeof(values) != TYPE_DICTIONARY:
		return
	for key: Variant in values:
		set_option(str(key), (values as Dictionary)[key])


## A display setting (DISPLAY_KEYS) or a defined value, by its key; null when
## it is neither.
func get_option(key: String) -> Variant:
	match key:
		"window_mode": return int(window_mode)
		"window_size": return window_size
		"vsync": return vsync
		"max_fps": return max_fps
		"render_scale": return render_scale
		"msaa": return msaa
		"fxaa": return fxaa
		"render_height": return render_height
	return get_value(key) if _defs.has(key) else null


## Sets a display setting or defined value by its key, as its own setter does.
func set_option(key: String, value: Variant) -> void:
	match key:
		"window_mode": set_window_mode(int(value))
		"window_size": set_window_size(int(value))
		"vsync": set_vsync(bool(value))
		"max_fps": set_max_fps(int(value))
		"render_scale": set_render_scale(float(value))
		"msaa": set_msaa(int(value))
		"fxaa": set_fxaa(bool(value))
		"render_height": set_render_height(int(value))
		_:
			if _defs.has(key):
				set_value(key, value)


func _is_option(key: String) -> bool:
	return DISPLAY_KEYS.has(key) or _defs.has(key)


## `value` as setting `key` would hold it.
func _held(key: String, value: Variant) -> Variant:
	match key:
		"window_mode": return clampi(int(value), 0, WINDOW_MODE_LABELS.size() - 1)
		"window_size": return clampi(int(value), 0, maxi(window_sizes.size() - 1, 0))
		"vsync", "fxaa": return bool(value)
		"max_fps": return maxi(int(value), 0)
		"render_scale": return clampf(float(value), min_render_scale, 1.0)
		"msaa": return _valid_msaa(int(value))
		"render_height": return _valid_render_height(int(value))
	if _defs.has(key):
		var def: Dictionary = _defs[key]
		return coerce(value, def["default"], def)
	return value


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT or typeof(b) == TYPE_FLOAT:
		return is_equal_approx(float(a), float(b))
	return typeof(a) == typeof(b) and a == b


# --- display trial -----------------------------------------------------------

## The display settings now: DISPLAY_KEYS (without "window_size" when there are
## no presets, and "render_height" when there are no render resolutions) and
## each defined value whose definition has "display": true.
func display_snapshot() -> Dictionary:
	var out := {}
	for key in DISPLAY_KEYS:
		if key == "window_size" and window_sizes.is_empty():
			continue
		if key == "render_height" and render_heights.is_empty():
			continue
		out[key] = get_option(key)
	for key: Variant in _defs:
		if bool((_defs[key] as Dictionary).get("display", false)):
			out[key] = get_value(str(key))
	return out


## Puts the settings of display_snapshot() `snapshot` back, applied, in one go
## (`refreshed` once, and setting_changed for each that differs). Not the
## file: nothing is written.
func apply_display_snapshot(snapshot: Dictionary) -> void:
	var before := display_snapshot()
	window_mode = clampi(int(snapshot.get("window_mode", window_mode)), 0, WINDOW_MODE_LABELS.size() - 1) as WindowMode
	if not window_sizes.is_empty():
		window_size = clampi(int(snapshot.get("window_size", window_size)), 0, window_sizes.size() - 1)
	vsync = bool(snapshot.get("vsync", vsync))
	max_fps = maxi(int(snapshot.get("max_fps", max_fps)), 0)
	render_scale = clampf(float(snapshot.get("render_scale", render_scale)), min_render_scale, 1.0)
	msaa = _valid_msaa(int(snapshot.get("msaa", msaa)))
	fxaa = bool(snapshot.get("fxaa", fxaa))
	render_height = _valid_render_height(int(snapshot.get("render_height", render_height)))
	for key: Variant in _defs:
		if snapshot.has(key) and bool((_defs[key] as Dictionary).get("display", false)):
			var def: Dictionary = _defs[key]
			_values[key] = coerce(snapshot[key], def["default"], def)
	_refit_window = true
	apply_display()
	var now := display_snapshot()
	for key: Variant in now:
		if not before.has(key) or not _same(before[key], now[key]):
			setting_changed.emit(DISPLAY if DISPLAY_KEYS.has(key) else section_of(str(key)), str(key), now[key])
	_dirty = true
	refreshed.emit()


## Starts a display trial: remembers the display settings as they are, the
## last ones known to work. Call it before changing a setting that could leave
## the screen unusable (window mode, render resolution), make the change, and
## show the player a "Keep these display settings?" with display_trial_seconds_left()
## counting down. The countdown runs on its own and takes the change back at
## zero; keep_display_trial() ends it with the change saved,
## revert_display_trial() with it taken back.
##
## Until it is kept, the file holds the remembered settings, not the new ones:
## whatever saves meanwhile (a later change, closing the game) writes them, so a
## game killed during the countdown starts next time with the settings that
## worked. A trial already on keeps its first remembered settings and starts
## its countdown over. Unsaved changes are written first, so the file is as the
## player left it. 
func begin_display_trial() -> void:
	if _trial.is_empty():
		if _dirty:
			save()
		_trial = display_snapshot()
		_trial_process_mode = process_mode
		# The countdown must run behind a paused game too.
		process_mode = Node.PROCESS_MODE_ALWAYS
	_trial_left = display_trial_seconds
	_trial_last_msec = Time.get_ticks_msec()
	set_process(true)


## Whether a display trial is on.
func display_trial_pending() -> bool:
	return not _trial.is_empty()


## Whether the display settings differ now from those the trial began with
## (false without a trial).
func display_trial_changed() -> bool:
	if _trial.is_empty():
		return false
	var now := display_snapshot()
	for key: Variant in _trial:
		if not now.has(key) or not _same(now[key], _trial[key]):
			return true
	return false


## Seconds before the trial takes the change back; 0 without one.
func display_trial_seconds_left() -> float:
	return maxf(_trial_left, 0.0) if not _trial.is_empty() else 0.0


## Lets `seconds` of the countdown pass (the node does this itself every frame
## from the clock; a test calls it). At zero the trial is reverted.
func tick_display_trial(seconds: float) -> void:
	if _trial.is_empty():
		return
	_trial_left -= maxf(seconds, 0.0)
	if _trial_left <= 0.0:
		revert_display_trial(true)


## Keeps the changed display settings and saves them. Does nothing without a trial.
func keep_display_trial() -> void:
	if _trial.is_empty():
		return
	_end_trial()
	_dirty = true
	save()
	display_trial_ended.emit(TrialResult.KEPT)


## Takes the change back: the settings the trial began with are applied again
## and saved. `timed_out` says the countdown ran out rather than the player
## going back. Does nothing without a trial.
func revert_display_trial(timed_out: bool = false) -> void:
	if _trial.is_empty():
		return
	var known_good := _trial
	_end_trial()
	apply_display_snapshot(known_good)
	save()
	display_trial_ended.emit(TrialResult.TIMED_OUT if timed_out else TrialResult.REVERTED)


## Forgets a trial in progress without taking anything back: what is being
## loaded or reset replaces the settings anyway.
func _drop_trial() -> void:
	if not _trial.is_empty():
		_end_trial()


func _end_trial() -> void:
	_trial = {}
	_trial_left = 0.0
	process_mode = _trial_process_mode
	set_process(false)


func _process(_delta: float) -> void:
	if _trial.is_empty():
		set_process(false)
		return
	# The clock, not the frame's delta: a paused or slowed game must not stretch it.
	var now := Time.get_ticks_msec()
	var passed := float(now - _trial_last_msec) / 1000.0
	_trial_last_msec = now
	tick_display_trial(passed)


# --- language ----------------------------------------------------------------

## Chooses `code` (one of `language_codes`, or "" to follow the system) and
## applies it. Anything else is read as "" (the system's). Ignored without
## `language_codes`.
func set_language(code: String) -> void:
	if language_codes.is_empty():
		return
	var value := code if language_codes.has(code) else ""
	if value == language:
		return
	language = value
	_apply_language()
	_changed(LANGUAGE, "code", value)


## What a menu calls the language `code` ("" is the system's, which a menu
## words itself), in that language: its `language_names` entry, else the code.
func language_name(code: String) -> String:
	var index := language_codes.find(code)
	if index >= 0 and index < language_names.size():
		return language_names[index]
	return code


## Puts `language` on the game. Nothing without `language_codes`.
func _apply_language() -> void:
	if not language_codes.is_empty():
		_set_locale(language)


## What applying a language does; override it to go through the game's own
## language handling (fonts, caches). The default sets the TranslationServer's
## locale to `code`, or with "" to the project's test locale or the system's.
func _set_locale(code: String) -> void:
	if code.is_empty():
		code = str(ProjectSettings.get_setting("internationalization/locale/test", ""))
	if code.is_empty():
		code = OS.get_locale()
	TranslationServer.set_locale(code)


func _reset_display_fields() -> void:
	window_size = _default_size()
	window_mode = int(_display_defaults.get("window_mode", WindowMode.WINDOWED)) as WindowMode
	vsync = bool(_display_defaults.get("vsync", true))
	max_fps = int(_display_defaults.get("max_fps", 0))
	render_scale = float(_display_defaults.get("render_scale", 1.0))
	msaa = int(_display_defaults.get("msaa", Viewport.MSAA_DISABLED))
	fxaa = bool(_display_defaults.get("fxaa", false))
	render_height = 0


func _default_size() -> int:
	return clampi(default_window_size, 0, maxi(window_sizes.size() - 1, 0))


# --- values ------------------------------------------------------------------

## Declares option `key` with `default_value`, whose type every later value is
## converted to. `options`: "min", "max", "step" (numbers), "choices" (allowed
## values), "choice_labels", "label" (shown by a menu when present),
## "tooltip" (a line a menu shows with it), "tab" (the menu's tab for it),
## "group" (the heading it goes under on the Controls tab), "percent" (a menu
## shows 1.0 as 100%), "section" (its ConfigFile section, `values_section` by
## default).
func define(key: String, default_value: Variant, options: Dictionary = {}) -> void:
	var definition := options.duplicate()
	definition["default"] = default_value
	_defs[key] = definition
	_values[key] = coerce(_values[key], default_value, definition) if _values.has(key) else default_value


## define() for each entry of `table` (key -> default, or key -> {"default": v, ...}).
func define_many(table: Dictionary) -> void:
	for key: Variant in table:
		var spec: Variant = table[key]
		if typeof(spec) == TYPE_DICTIONARY and (spec as Dictionary).has("default"):
			define(str(key), (spec as Dictionary)["default"], spec)
		else:
			define(str(key), spec)


## The definition of `key` (see define()), or {}.
func definition(key: String) -> Dictionary:
	return (_defs.get(key, {}) as Dictionary).duplicate()


## Every defined key, in definition order; with `section`, only those filed
## under it (see section_of()).
func value_keys(section: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	for key: Variant in _defs:
		if section.is_empty() or section_of(str(key)) == section:
			out.append(str(key))
	return out


## The ConfigFile section `key` is saved under: its definition's "section",
## else `values_section`.
func section_of(key: String) -> String:
	var def: Dictionary = _defs.get(key, {})
	var section := str(def.get("section", ""))
	return values_section if section.is_empty() else section


## The value of `key`: its own, its default, or `fallback` when undefined.
func get_value(key: String, fallback: Variant = null) -> Variant:
	if _values.has(key):
		return _values[key]
	if _defs.has(key):
		return (_defs[key] as Dictionary)["default"]
	return fallback


func get_bool(key: String, fallback: bool = false) -> bool:
	return coerce(get_value(key, fallback), fallback)


func get_int(key: String, fallback: int = 0) -> int:
	return coerce(get_value(key, fallback), fallback)


func get_float(key: String, fallback: float = 0.0) -> float:
	return coerce(get_value(key, fallback), fallback)


func get_string(key: String, fallback: String = "") -> String:
	return coerce(get_value(key, fallback), fallback)


## Sets `key`, converted to its default's type and held to its range and
## choices when defined (stored as given when not). Returns whether it changed.
func set_value(key: String, value: Variant) -> bool:
	var new_value: Variant = value
	if _defs.has(key):
		var def: Dictionary = _defs[key]
		new_value = coerce(value, def["default"], def)
	if _values.has(key) and typeof(_values[key]) == typeof(new_value) and _values[key] == new_value:
		return false
	_values[key] = new_value
	_changed(section_of(key), key, new_value)
	return true


## Puts `key` back to its default.
func reset_value(key: String) -> void:
	if _defs.has(key):
		set_value(key, (_defs[key] as Dictionary)["default"])


## `value` as the type of `default_value` (bool, int, float, String,
## StringName; numbers and "true"/"false" text convert), clamped to
## options "min"/"max" and limited to options "choices". `default_value` when
## it cannot be converted or is not a choice; NaN and infinities never pass.
static func coerce(value: Variant, default_value: Variant, options: Dictionary = {}) -> Variant:
	var out: Variant = _convert(value, default_value)
	if typeof(out) == TYPE_INT:
		if options.has("min"):
			out = maxi(out, int(options["min"]))
		if options.has("max"):
			out = mini(out, int(options["max"]))
	elif typeof(out) == TYPE_FLOAT:
		if options.has("min"):
			out = maxf(out, float(options["min"]))
		if options.has("max"):
			out = minf(out, float(options["max"]))
	var choices: Variant = options.get("choices")
	if typeof(choices) == TYPE_ARRAY and not (choices as Array).is_empty() and not (choices as Array).has(out):
		return default_value
	return out


static func _convert(value: Variant, default_value: Variant) -> Variant:
	var want := typeof(default_value)
	var have := typeof(value)
	if want == TYPE_NIL:
		return value
	if have == want:
		if have == TYPE_FLOAT and not is_finite(value):
			return default_value
		return value
	var text := String(value).strip_edges() if have == TYPE_STRING or have == TYPE_STRING_NAME else ""
	match want:
		TYPE_BOOL:
			if have == TYPE_INT or have == TYPE_FLOAT:
				return float(value) != 0.0
			if text.to_lower() in ["true", "yes", "on", "1"]:
				return true
			if text.to_lower() in ["false", "no", "off", "0"]:
				return false
		TYPE_INT:
			if have == TYPE_FLOAT and is_finite(value):
				return roundi(value)
			if have == TYPE_BOOL:
				return 1 if value else 0
			if text.is_valid_float() and is_finite(text.to_float()):
				return roundi(text.to_float())
		TYPE_FLOAT:
			if have == TYPE_INT:
				return float(value)
			if have == TYPE_BOOL:
				return 1.0 if value else 0.0
			if text.is_valid_float() and is_finite(text.to_float()):
				return text.to_float()
		TYPE_STRING:
			if have in [TYPE_STRING_NAME, TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
				return str(value)
		TYPE_STRING_NAME:
			if have == TYPE_STRING:
				return StringName(value)
	return default_value


# --- input -------------------------------------------------------------------

## The rebindable actions grouped for a menu: [{"title": String, "actions":
## PackedStringArray}]. See `bindable_groups`.
func action_groups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if bindable_groups.is_empty():
		var names := PackedStringArray()
		for action in InputMap.get_actions():
			var text := String(action)
			if not text.begins_with("ui_") and not text.contains("/"):
				names.append(text)
		out.append({"title": "", "actions": names})
		return out
	for group in bindable_groups:
		var names := PackedStringArray()
		var list: Variant = group.get("actions", [])
		if typeof(list) == TYPE_ARRAY:
			for entry: Variant in list:
				var action := _entry_action(entry)
				if not action.is_empty():
					names.append(action)
		out.append({"title": str(group.get("title", "")), "actions": names})
	return out


## Every rebindable action, in menu order.
func bindable_actions() -> PackedStringArray:
	var out := PackedStringArray()
	for group in action_groups():
		for action: String in group["actions"]:
			if not out.has(action):
				out.append(action)
	return out


## What a menu calls `action` (English): its label in `bindable_groups`, else
## the name capitalized.
func action_label(action: String) -> String:
	for group in bindable_groups:
		var list: Variant = group.get("actions", [])
		if typeof(list) != TYPE_ARRAY:
			continue
		for entry: Variant in list:
			if typeof(entry) == TYPE_ARRAY and (entry as Array).size() >= 2 and str(entry[0]) == action:
				return str(entry[1])
	return action.capitalize()


## The inputs `action` has in `slot` (WimiInputEvents.Slot). Most have one;
## moving often has a stick and a d-pad both.
func get_bindings(action: String, slot: int) -> Array[InputEvent]:
	var out: Array[InputEvent] = []
	if not InputMap.has_action(action):
		return out
	for event in InputMap.action_get_events(action):
		if WimiInputEvents.slot_of(event) == slot and not WimiInputEvents.to_dict(event).is_empty():
			out.append(event)
	return out


## The first input of `action` in `slot`, or null.
func get_binding(action: String, slot: int) -> InputEvent:
	var events := get_bindings(action, slot)
	return null if events.is_empty() else events[0]


## What a binding button shows: every input in the slot ("Left stick up /
## D-pad up"), or WimiInputEvents.NONE_LABEL.
func binding_label(action: String, slot: int, style: WimiInputEvents.PadStyle = WimiInputEvents.PadStyle.BOTH) -> String:
	var names := PackedStringArray()
	# Once each, though a pad input may be bound for several devices.
	for data: Dictionary in _slot_dicts(action, slot):
		names.append(WimiInputEvents.label(WimiInputEvents.from_dict(data), style))
	return WimiInputEvents.NONE_LABEL if names.is_empty() else " / ".join(names)


## Other actions (names) already using `event` in `slot`, within the group
## of `action` when `conflicts_within_group`.
func conflicts_for(action: String, slot: int, event: InputEvent) -> PackedStringArray:
	var out := PackedStringArray()
	var wanted := WimiInputEvents.to_dict(event)
	if wanted.is_empty():
		return out
	for other in _conflict_pool(action):
		if other != action and _slot_dicts(other, slot).has(wanted):
			out.append(other)
	return out


## Whether `slot` of `action` is the game's own (`reserved_slots`).
func is_reserved_slot(action: String, slot: int) -> bool:
	return reserved_slots.has(action) and int(reserved_slots[action]) == slot


## The action that has `event` for good (`reserved_actions`, or `reserved_slots` in its
## reserved column), "" when none has: an input that can't be bound.
func reserved_by(event: InputEvent) -> String:
	var wanted := WimiInputEvents.to_dict(event)
	if wanted.is_empty():
		return ""
	var slot := WimiInputEvents.slot_of(event)
	var keepers := reserved_actions.duplicate()
	for action: Variant in reserved_slots:
		if is_reserved_slot(str(action), slot):
			keepers.append(str(action))
	for action in keepers:
		if not InputMap.has_action(action):
			continue
		for theirs in InputMap.action_get_events(action):
			if WimiInputEvents.to_dict(theirs) == wanted or _same_key(theirs, event):
				return action
	return ""


## Whether two keys are one, when one is given by its place on the keyboard, as
## bindings are, and the other by what is printed on it, as Godot's ui_ actions are.
static func _same_key(a: InputEvent, b: InputEvent) -> bool:
	if not (a is InputEventKey and b is InputEventKey):
		return false
	var printed := _printed_key(a as InputEventKey)
	return printed != KEY_NONE and printed == _printed_key(b as InputEventKey)


static func _printed_key(event: InputEventKey) -> Key:
	if event.physical_keycode == KEY_NONE:
		return event.keycode
	if DisplayServer.get_name() == "headless":
		return event.physical_keycode
	return DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode)


## Makes `event` the only input of `action` in `slot`; null clears the slot.
## An input of the wrong kind for the slot, a reserved one (reserved_by()), or any
## for a reserved column (`reserved_slots`), is refused. Other actions that
## used `event` are handled per `conflict_policy`; their names are returned.
func set_binding(action: String, slot: int, event: InputEvent) -> PackedStringArray:
	var clashes := PackedStringArray()
	if not InputMap.has_action(action) or is_reserved_slot(action, slot):
		return clashes
	if event == null:
		clear_binding(action, slot)
		return clashes
	var data := WimiInputEvents.to_dict(event)
	if data.is_empty() or WimiInputEvents.slot_of(event) != slot or not reserved_by(event).is_empty():
		return clashes
	var previous := _slot_dicts(action, slot)
	clashes = conflicts_for(action, slot, event)
	if conflict_policy != ConflictPolicy.ALLOW:
		var handed: Variant = null
		if conflict_policy != ConflictPolicy.UNBIND and not previous.is_empty() and previous[0] != data:
			handed = previous[0]
		for other in clashes:
			var theirs := _slot_dicts(other, slot)
			var at := theirs.find(data)
			theirs.remove_at(at)
			if handed != null and not theirs.has(handed) and (conflict_policy == ConflictPolicy.SWAP
					or (theirs.is_empty() and _free_for(other, slot, handed, action))):
				theirs.insert(at, handed)
			_set_slot(other, slot, theirs)
	_set_slot(action, slot, [data])
	_bindings_touched()
	return clashes


## Leaves `action` with no input in `slot` (a reserved column stays as it is).
func clear_binding(action: String, slot: int) -> void:
	if not InputMap.has_action(action) or is_reserved_slot(action, slot) or _slot_dicts(action, slot).is_empty():
		return
	_set_slot(action, slot, [])
	_bindings_touched()


## Every bindable action back to its shipped inputs, and the deadzones too. What
## the file held for actions this build doesn't have goes too.
func reset_bindings() -> void:
	_unknown_bindings.clear()
	for action: Variant in _default_events:
		_restore_default_events(str(action))
	deadzones = _default_deadzones.duplicate()
	_apply_deadzones()
	_bindings_touched()


## One action back to its shipped inputs.
func reset_action(action: String) -> void:
	if _default_events.has(action):
		_restore_default_events(action)
		_bindings_touched()


## The inputs `action` shipped with in `slot` (copies), as captured by
## capture_defaults(); empty for an action that is not bindable.
func default_bindings(action: String, slot: int) -> Array[InputEvent]:
	var out: Array[InputEvent] = []
	if _default_events.has(action):
		for event: InputEvent in (_default_events[action] as Dictionary).get(slot, []):
			out.append(event.duplicate() as InputEvent)
	return out


## Whether `action`'s inputs in `slot` differ from the shipped ones.
func is_rebound(action: String, slot: int) -> bool:
	if not _default_events.has(action):
		return false
	return _slot_dicts(action, slot) != _dicts_of((_default_events[action] as Dictionary).get(slot, []))


## Deadzone of a `deadzone_groups` group.
func get_deadzone(group: String) -> float:
	return float(deadzones.get(group, WimiInputActions.DEFAULT_DEADZONE))


## Sets every action of `group` to `value` (`min_deadzone`..`max_deadzone`).
func set_deadzone(group: String, value: float) -> void:
	if not deadzone_groups.has(group):
		return
	var clamped := clampf(value, min_deadzone, max_deadzone) if is_finite(value) else get_deadzone(group)
	if deadzones.has(group) and is_equal_approx(get_deadzone(group), clamped):
		return
	deadzones[group] = clamped
	_apply_deadzones()
	_changed(INPUT, group, clamped)


func _apply_deadzones() -> void:
	for group: Variant in deadzones:
		for action in _deadzone_actions(str(group)):
			if InputMap.has_action(action):
				InputMap.action_set_deadzone(action, float(deadzones[group]))


func _deadzone_actions(group: String) -> PackedStringArray:
	var out := PackedStringArray()
	var list: Variant = deadzone_groups.get(group, [])
	if typeof(list) == TYPE_ARRAY or typeof(list) == TYPE_PACKED_STRING_ARRAY:
		for action: Variant in list:
			out.append(str(action))
	return out


## Whether no action `action` clashes with has `data` in `slot`, but for `leaving`.
func _free_for(action: String, slot: int, data: Dictionary, leaving: String) -> bool:
	for other in conflicts_for(action, slot, WimiInputEvents.from_dict(data)):
		if other != leaving:
			return false
	return true


## The actions `action` can't share an input with. A game whose actions never
## act together (one round's key to hold, another's to confirm) overrides it
## to leave those out: they may then share a key.
func _conflict_pool(action: String) -> PackedStringArray:
	if conflicts_within_group:
		for group in action_groups():
			var names: PackedStringArray = group["actions"]
			if names.has(action):
				return names
	return bindable_actions()


static func _entry_action(entry: Variant) -> String:
	if typeof(entry) == TYPE_ARRAY:
		return str((entry as Array)[0]) if not (entry as Array).is_empty() else ""
	if typeof(entry) == TYPE_STRING or typeof(entry) == TYPE_STRING_NAME:
		return str(entry)
	return ""


## The plain-data forms of `action`'s inputs in `slot`, without repeats.
func _slot_dicts(action: String, slot: int) -> Array:
	return _dicts_of(get_bindings(action, slot))


static func _dicts_of(events: Array) -> Array:
	var out: Array = []
	for event: InputEvent in events:
		var data := WimiInputEvents.to_dict(event)
		if not data.is_empty() and not out.has(data):
			out.append(data)
	return out


func _set_slot(action: String, slot: int, dicts: Array) -> void:
	for existing in InputMap.action_get_events(action):
		if WimiInputEvents.slot_of(existing) == slot:
			InputMap.action_erase_event(action, existing)
	for data: Variant in dicts:
		var event := WimiInputEvents.from_dict(data)
		if event != null and WimiInputEvents.slot_of(event) == slot:
			InputMap.action_add_event(action, event)


func _restore_default_events(action: String) -> void:
	if not InputMap.has_action(action):
		return
	var slots: Dictionary = _default_events[action]
	for slot: int in SLOT_KEYS:
		for existing in InputMap.action_get_events(action):
			if WimiInputEvents.slot_of(existing) == slot:
				InputMap.action_erase_event(action, existing)
		for event: InputEvent in slots.get(slot, []):
			InputMap.action_add_event(action, event.duplicate() as InputEvent)


func _bindings_touched() -> void:
	_dirty = true
	bindings_changed.emit()
	if save_on_change:
		save()


# --- everything --------------------------------------------------------------

## Applies volumes, display settings and deadzones (bindings are always live).
func apply_all() -> void:
	for bus in audio_buses:
		_apply_volume(bus)
	apply_display()
	_apply_language()
	_apply_deadzones()


## Everything back to its default, applied. The file is left alone until the
## next save().
func reset_all() -> void:
	_unknown_bindings.clear()
	_drop_trial()
	for bus in audio_buses:
		volumes[bus] = 1.0
	_reset_display_fields()
	language = ""
	for key: Variant in _defs:
		_values[key] = (_defs[key] as Dictionary)["default"]
	for action: Variant in _default_events:
		_restore_default_events(str(action))
	deadzones = _default_deadzones.duplicate()
	apply_all()
	_dirty = true
	refreshed.emit()
	bindings_changed.emit()
	if save_on_change:
		save()


## Reads `file_path` (or its backup) over the defaults and applies it. Keys
## and actions the file does not mention keep their defaults, so a control
## added in a later build still arrives bound. One whose default the player
## already gave to another action takes that one's shipped input instead, or
## none (see _read_bindings()). Returns false, changing nothing, when there is no
## usable file; one that is there but can't be read is copied first
## (`broken_file_suffix`), since the next save writes over it.
##
## A file from before this node (is_old_file()) goes through
## _convert_old_file() first; when that converts it, the file as it was is
## kept beside it (`old_file_suffix`), the converted settings are applied and
## saved in this node's layout, and `old_file_converted` is emitted.
func load_settings() -> bool:
	var config := WimiStorage.read_config_or_null(file_path, true, 1024 * 1024, true, _is_complete)
	if config == null:
		if FileAccess.file_exists(file_path):
			_keep_copy(file_path, broken_file_suffix)
		return false
	if is_old_file(config):
		var converted := _convert_old_file(config)
		if converted != null:
			var source := file_path if WimiStorage.read_config_or_null(file_path, false) != null else file_path + ".bak"
			var copy := _keep_copy(source, old_file_suffix)
			from_config(converted)
			save()
			old_file_converted.emit(copy)
			return true
	from_config(config)
	return true


## Whether `config` holds all that save() always writes. A file that was cut short still parses, so it is
## taken for the last key every file has: `[input] bindings`, written last. A file from before this node
## (no `[meta] version`) is taken as it is. load_settings() and save() pass over a file that is not complete
## and read the backup instead; a game that writes more may override this.
func _is_complete(config: ConfigFile) -> bool:
	return is_old_file(config) or config.has_section_key(INPUT, "bindings")


## Whether `config` was written before this node wrote it: it has no
## `[meta] version`, which to_config() always writes.
static func is_old_file(config: ConfigFile) -> bool:
	return not config.has_section_key(META, "version")


## Override to read a settings file from before the game used WimiSettings
## (is_old_file()): return its settings as a ConfigFile in this node's layout
## (to_config()'s sections and keys; a bindings column may list every input,
## not only changed ones), or null to read it as it is. Called by
## load_settings() after capture_defaults(), so default_bindings() and the
## definitions are there to compare with. Changing nothing else: the caller
## applies, saves and keeps the old file.
func _convert_old_file(_config: ConfigFile) -> ConfigFile:
	return null


## Copies `source` (`file_path` or its backup) to `<file_path><suffix>`, or the
## first of `.2`, `.3`... after it that is free or already holds the same bytes.
## Returns the copy's path, "" when there is none.
func _keep_copy(source: String, suffix: String) -> String:
	if suffix.is_empty():
		return ""
	var bytes := FileAccess.get_file_as_bytes(source)
	if bytes.is_empty():
		return ""
	var base := file_path + suffix
	var copy := base
	var number := 1
	while FileAccess.file_exists(copy):
		if FileAccess.get_file_as_bytes(copy) == bytes:
			return copy
		number += 1
		copy = "%s.%d" % [base, number]
	if WimiStorage.write_bytes(copy, bytes, false) != OK:
		push_warning("WimiSettings: could not keep %s as %s" % [source, copy])
		return ""
	return copy


## Writes `file_path` atomically. A file from a newer build (its `[meta] version` above FILE_VERSION) is never
## overwritten: nothing is written and ERR_FILE_UNRECOGNIZED comes back, as for any save that failed.
func save() -> Error:
	var error := WimiStorage.write_config(file_path, to_config(), true, "", FILE_VERSION, _is_complete)
	if error != OK:
		push_warning("WimiSettings: could not save %s: %s" % [file_path, error_string(error)])
		return error
	_dirty = false
	saved.emit()
	return OK


## Everything as a ConfigFile. Bindings are written only where they differ
## from the shipped layout, or keep an input the player also gave to another
## action (an action reset on its own), so loading leaves both; and as they
## were read for actions this build doesn't have.
func to_config() -> ConfigFile:
	var config := ConfigFile.new()
	config.set_value(META, "version", FILE_VERSION)
	for bus in audio_buses:
		config.set_value(AUDIO, bus, get_volume(bus))
	# While a display trial is on, the file keeps the settings it began with.
	var shown := _trial if not _trial.is_empty() else display_snapshot()
	config.set_value(DISPLAY, "window_mode", int(shown.get("window_mode", window_mode)))
	if not window_sizes.is_empty():
		config.set_value(DISPLAY, "window_size", int(shown.get("window_size", window_size)))
	config.set_value(DISPLAY, "vsync", bool(shown.get("vsync", vsync)))
	config.set_value(DISPLAY, "max_fps", int(shown.get("max_fps", max_fps)))
	config.set_value(DISPLAY, "render_scale", float(shown.get("render_scale", render_scale)))
	config.set_value(DISPLAY, "msaa", int(shown.get("msaa", msaa)))
	config.set_value(DISPLAY, "fxaa", bool(shown.get("fxaa", fxaa)))
	if not render_heights.is_empty():
		config.set_value(DISPLAY, "render_height", int(shown.get("render_height", render_height)))
	if not language_codes.is_empty():
		config.set_value(LANGUAGE, "code", language)
	for key: Variant in _values:
		config.set_value(section_of(str(key)), str(key), shown.get(key, _values[key]) if not _trial.is_empty() else _values[key])
	if not deadzones.is_empty():
		config.set_value(INPUT, "deadzones", deadzones.duplicate())
	var bindings := {}
	var shared := _shared_with_a_claim()
	for action: Variant in _default_events:
		var changed := {}
		for slot: int in SLOT_KEYS:
			if is_rebound(str(action), slot) or shared.has([str(action), slot]):
				changed[SLOT_KEYS[slot]] = _slot_dicts(str(action), slot)
		if not changed.is_empty():
			bindings[str(action)] = changed
	for action: String in _unknown_bindings:
		if not bindings.has(action):
			bindings[action] = (_unknown_bindings[action] as Dictionary).duplicate(true)
	config.set_value(INPUT, "bindings", bindings)
	return config


## Replaces every setting by the defaults overlaid with `config`, applies
## them, and emits `refreshed`, `loaded` and `bindings_changed`. Malformed entries are
## ignored.
func from_config(config: ConfigFile) -> void:
	_drop_trial()
	for bus in audio_buses:
		var stored: Variant = config.get_value(AUDIO, bus, 1.0)
		var linear: float = coerce(stored, 1.0, {"min": 0.0, "max": 1.0})
		volumes[bus] = linear
	_reset_display_fields()
	window_mode = clampi(coerce(config.get_value(DISPLAY, "window_mode", int(window_mode)), 0), 0, WINDOW_MODE_LABELS.size() - 1) as WindowMode
	if not window_sizes.is_empty():
		var stored_size: int = coerce(config.get_value(DISPLAY, "window_size", _default_size()), _default_size())
		# A preset that is not there (a hand-edited file) is the default, like any unknown choice.
		window_size = stored_size if stored_size >= 0 and stored_size < window_sizes.size() else _default_size()
	var stored_language: Variant = config.get_value(LANGUAGE, "code", "")
	language = coerce(stored_language, "")
	if not language_codes.has(language):
		language = ""
	vsync = coerce(config.get_value(DISPLAY, "vsync", vsync), vsync)
	max_fps = maxi(coerce(config.get_value(DISPLAY, "max_fps", max_fps), max_fps), 0)
	render_scale = coerce(config.get_value(DISPLAY, "render_scale", render_scale), render_scale, {"min": min_render_scale, "max": 1.0})
	msaa = _valid_msaa(coerce(config.get_value(DISPLAY, "msaa", msaa), msaa))
	fxaa = coerce(config.get_value(DISPLAY, "fxaa", fxaa), fxaa)
	render_height = _valid_render_height(coerce(config.get_value(DISPLAY, "render_height", 0), 0))
	for key: Variant in _defs:
		var def: Dictionary = _defs[key]
		_values[key] = coerce(config.get_value(section_of(str(key)), str(key), def["default"]), def["default"], def)
	if config.has_section(values_section):
		for key in config.get_section_keys(values_section):
			if not _defs.has(key):
				_values[key] = config.get_value(values_section, key)
	deadzones = _default_deadzones.duplicate()
	var saved_deadzones: Variant = config.get_value(INPUT, "deadzones", {})
	if typeof(saved_deadzones) == TYPE_DICTIONARY:
		for group: Variant in deadzones:
			var stored: Variant = (saved_deadzones as Dictionary).get(group, deadzones[group])
			deadzones[group] = coerce(stored, float(deadzones[group]), {"min": min_deadzone, "max": max_deadzone})
	for action: Variant in _default_events:
		_restore_default_events(str(action))
	_read_bindings(config.get_value(INPUT, "bindings", {}))
	apply_all()
	_dirty = false
	refreshed.emit()
	loaded.emit()
	bindings_changed.emit()


## Puts the file's bindings over the defaults. The player's own win: a default
## the file doesn't mention (an action new in this build, or one that ships on
## another input now) gives way to a rebound action that has its input, as it
## would have when that was bound (see _settle_defaults).
func _read_bindings(data: Variant) -> void:
	_unknown_bindings.clear()
	if typeof(data) != TYPE_DICTIONARY:
		return
	var all: Dictionary = data
	_keep_unknown(all)
	var read: Array = []
	for action in bindable_actions():
		if not InputMap.has_action(action) or typeof(all.get(action)) != TYPE_DICTIONARY:
			continue
		var saved: Dictionary = all[action]
		for slot: int in SLOT_KEYS:
			if not saved.has(SLOT_KEYS[slot]) or is_reserved_slot(action, slot):
				continue
			var entries: Variant = saved[SLOT_KEYS[slot]]
			# A hand-edited file may give one input as a lone dictionary.
			if typeof(entries) == TYPE_DICTIONARY:
				entries = [entries]
			if typeof(entries) != TYPE_ARRAY:
				continue
			var valid: Array = []
			for entry: Variant in entries:
				var event := WimiInputEvents.from_dict(entry)
				if event != null and WimiInputEvents.slot_of(event) == slot:
					valid.append(WimiInputEvents.to_dict(event))
			# Garbage where inputs should be keeps the default; an empty
			# list is a slot the player cleared on purpose.
			if valid.is_empty() and not (entries as Array).is_empty():
				continue
			_set_slot(action, slot, valid)
			read.append([action, slot])
	_settle_defaults(read)


## Remembers the well-formed bindings of `all` for actions this build doesn't
## have, within the MAX_UNKNOWN_ limits.
func _keep_unknown(all: Dictionary) -> void:
	var known := bindable_actions()
	for name: Variant in all:
		if _unknown_bindings.size() >= MAX_UNKNOWN_ACTIONS:
			return
		var action := str(name)
		var saved: Variant = all[name]
		if known.has(action) and InputMap.has_action(action) or action.length() > MAX_UNKNOWN_NAME or typeof(saved) != TYPE_DICTIONARY:
			continue
		var kept := {}
		for slot: int in SLOT_KEYS:
			var entries: Variant = (saved as Dictionary).get(SLOT_KEYS[slot])
			if typeof(entries) != TYPE_ARRAY:
				continue
			var valid: Array = []
			for entry: Variant in (entries as Array).slice(0, MAX_UNKNOWN_INPUTS):
				var event := WimiInputEvents.from_dict(entry)
				if event != null and WimiInputEvents.slot_of(event) == slot:
					valid.append(WimiInputEvents.to_dict(event))
			if not valid.is_empty() or (entries as Array).is_empty():
				kept[SLOT_KEYS[slot]] = valid
		if not kept.is_empty():
			_unknown_bindings[action] = kept


## The inputs the player gave to actions that don't ship on them, as [action,
## slot, input] each: none under ALLOW, where any two actions may share one.
func _claims() -> Array:
	var out: Array = []
	if conflict_policy == ConflictPolicy.ALLOW:
		return out
	for name: Variant in _default_events:
		var action := str(name)
		for slot: int in SLOT_KEYS:
			if not is_rebound(action, slot):
				continue
			var shipped := _dicts_of((_default_events[action] as Dictionary).get(slot, []))
			for data: Dictionary in _slot_dicts(action, slot):
				if not shipped.has(data):
					out.append([action, slot, data])
	return out


## The [action, slot] pairs that share an input with one of the _claims().
func _shared_with_a_claim() -> Array:
	var out: Array = []
	for claim: Array in _claims():
		for other in conflicts_for(claim[0], claim[1], WimiInputEvents.from_dict(claim[2])):
			if not is_reserved_slot(other, claim[1]):
				out.append([other, claim[1]])
	return out


## Takes the inputs in _claims() from the defaults of every other action the
## file says nothing about (`read`: the [action, slot] pairs it does), as
## set_binding() would have. Left with nothing, and unless the policy is
## UNBIND, such an action gets the input the rebound one shipped with, when no
## action it clashes with has that. An input the game keeps for itself
## (`reserved_actions`, `reserved_slots`) is never taken: both have it then.
func _settle_defaults(read: Array) -> void:
	for claim: Array in _claims():
		var action: String = claim[0]
		var slot: int = claim[1]
		for other in conflicts_for(action, slot, WimiInputEvents.from_dict(claim[2])):
			if read.has([other, slot]) or reserved_actions.has(other) or is_reserved_slot(other, slot):
				continue
			var theirs := _slot_dicts(other, slot)
			theirs.erase(claim[2])
			var shipped := _dicts_of((_default_events[action] as Dictionary).get(slot, []))
			if theirs.is_empty() and conflict_policy != ConflictPolicy.UNBIND and not shipped.is_empty() \
					and _free_for(other, slot, shipped[0], "") \
					and reserved_by(WimiInputEvents.from_dict(shipped[0])).is_empty():
				theirs.append(shipped[0])
			_set_slot(other, slot, theirs)


func _changed(section: String, key: String, value: Variant) -> void:
	_dirty = true
	setting_changed.emit(section, key, value)
	if save_on_change:
		save()
