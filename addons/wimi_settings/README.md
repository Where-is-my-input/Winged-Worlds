# wimi_settings

The player's options in one node. Each change applies at once and is saved
to one ConfigFile through `WimiStorage`, which writes atomically and keeps a
`.bak`. A ready-made menu sits on top of it.

A file that was cut short (a prefix of a saved file still parses) is told from a whole one by its last key, `[input] bindings`, and by its final newline: it is passed over for the `.bak`, and never becomes the backup. The same holds for `WimiInputProfiles` (`[deadzones] trigger`); override `_is_complete(config)` to check what a game writes after them.

A file written by a newer build (its `[meta] version` above the one this build
writes) is read as far as it can be, but never overwritten: `save()` returns
`ERR_FILE_UNRECOGNIZED`, so a downgrade cannot destroy it. The same holds for
`WimiInputProfiles.save_file()`.

- **Audio**: a linear 0..1 volume per bus, where 0 mutes. 100% is the level
  the bus layout gives the bus. Buses missing from the layout are skipped.
- **Display**: window mode (windowed, borderless, exclusive), window size
  presets fitted to the screen, vsync, frame
  cap, a render resolution (what the game is drawn at, scaled to the window),
  3D render scale (FSR below 100% except on Compatibility), MSAA and FXAA,
  quality presets, and a keep-or-revert trial for a change that could leave
  the screen unusable. Defaults come from the project settings. Nothing changes when
  headless.
- **Language**: one of the game's languages or the system's, applied to the
  TranslationServer (or through the game's own hook, `_set_locale`).
- **Values**: game-defined options with a typed default, range and choices.
  Anything set is converted to the default's type and clamped. NaN, wrong
  types and unknown choices fall back to the default. A definition can carry
  a menu label and tooltip, and name its own file section: a game's graphics
  switches (ambient occlusion, clouds...) are bool definitions saved under
  `[graphics]`.
- **Input**: rebinding of chosen actions in a keyboard/mouse column and a pad
  column, for one player (local multiplayer has WimiInputProfiles, below).
  It finds conflicts and handles them with `ALLOW`, `SWAP`, `UNBIND` or
  `SWAP_LAST` (the old input goes only to an action left with none, and only
  where it is free: for actions with several inputs, Enter and Space),
  optionally only within a group; override `_conflict_pool(action)` to let
  actions that never act together share a key. It also has per-group stick deadzones and
  reset to the shipped layout (device-specific events are kept).
  Inputs a game keeps for itself (its camera, the button that opens the menu)
  can be reserved. Bindings go straight into the InputMap.

Depends on `wimi_storage` and `wimi_input`.

## Setup

Register it as an **autoload named `Settings`**. Any name works except
`WimiSettings`, which is the class name. Configure it with exports: make a
scene whose root is a `WimiSettings` node and autoload the scene, or set the
fields in code before `add_child`:

```gdscript
var settings := WimiSettings.new()
settings.audio_buses = ["Master", "Music", "SFX"]          # bus layout names
settings.audio_bus_labels = {"SFX": "Sound effects"}
settings.default_actions = {"jump": [KEY_SPACE, WimiInputEvents.pad_button(JOY_BUTTON_A)]}
settings.bindable_groups = [
    {"title": "Movement", "actions": [["move_left", "Move left"], ["jump", "Jump"]]},
    {"title": "Combat", "actions": ["attack", "block"]},     # plain names: name.capitalize()
]
settings.deadzone_groups = {"move": ["move_left", "move_right"], "look": ["look_left", "look_right"]}
settings.definitions = {
    "look_speed": {"default": 1.0, "min": 0.25, "max": 3.0, "step": 0.05, "percent": true,
        "label": "Look speed", "tab": "Controls", "group": "Movement"},   # 100%, under that heading
    "difficulty": {"default": 1, "choices": [0, 1, 2], "choice_labels": ["Easy", "Normal", "Hard"], "label": "Difficulty"},
    "clouds": {"default": true, "label": "Clouds", "tooltip": "Clouds over worlds with air.",
        "section": "graphics", "tab": "Display"},             # saved under [graphics]
    "seen_intro": false,                                      # no label: not in the menu
}
settings.window_sizes = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]   # presets, fitted to the screen
settings.language_codes = PackedStringArray(["en", "pt_BR"])                              # the languages offered
settings.language_names = PackedStringArray(["English", "Português (Brasil)"])           # their own names, for menus
settings.isolate_script_runs = true   # tests and tools never touch the player's file
add_child(settings)   # registers actions, captures defaults, loads, applies
```

Other code finds it with `get_node_or_null("/root/Settings") as WimiSettings`,
never by its autoload name. A game can also subclass it as its autoload
script (`extends WimiSettings`) and configure the exports in `_init()`, which
is the place for game-only helpers and for reading its own older file (below).

### Window size presets

`window_sizes` lists sizes the player can pick (`set_window_size(index)`,
`window_size` is the index, `window_size_label(index)` says "1280 × 720");
a file naming a preset that is not there reads as the default one,
`default_window_size` (the first, unless the game says otherwise: give the
size the project opens with, so nothing changes for who never picked one).
A game embedded in the editor's window keeps the editor's size and mode.
In the windowed mode the window gets the chosen size, made smaller when the
screen it is on cannot hold it with `window_fit_margin` (32 x 64 by default)
to spare, keeping its shape (`fit_window_size()` is the static maths), and is
centred in the screen's usable area when that changes its size. This runs
whenever the display settings are applied (a start-up, a vsync change...);
a window the player maximized is left alone, except by picking a preset.
Nothing happens with no presets, in the other window modes, or headless.

### Alt+Enter

With `alt_enter_fullscreen` on, Alt+Enter switches between a window and the
fullscreen mode used last (borderless at first), wherever the game is, and saves.
It is read in `_input`, so a focused button doesn't take the Enter; a binding that
waits for a key does. The menu says so on its Display tab. `toggle_fullscreen()` is the same for a button of the game's.

### Render resolution

Godot 4 does not switch the monitor's display mode, so a resolution list here
means **what the game is drawn at**: `render_heights` ([1080, 900, 720]) are
pixel heights, `set_render_height(h)` picks one (0 is native: the window's own
size, as the project stretches it) and `render_height_label(h)` says "Native"
or "1920 × 1080" (as wide as the project's own shape makes it). The window
renders that many pixels and Godot scales it to the window or the screen, so
a weak GPU draws fewer pixels in any window mode, exclusive fullscreen
included. `available_render_heights()` is the list for a menu: native, then
the heights from the project's own height up to (not including) the screen's
height. `effective_render_height()` is what is drawn: a saved choice the
screen cannot offer (a file from a bigger monitor) draws native, without
losing the choice.

It is done with the viewport stretch mode (`apply_render_resolution(window,
height)`): `content_scale_size` is the project's size, `content_scale_factor`
its height over `height`, and the canvas is scaled by the opposite so that the
interface, layout and mouse are the project's own. The project must stretch
(`display/window/stretch/mode` canvas_items or viewport). Heights under the
project's own height are ignored: Godot's GUI does not follow the mouse under
it (see `tests/settings_display_test.gd`).

The project's own height (720 for a 1280 x 720 project) is a render of exactly
its size, scaled up to the window: nothing else changes, so it suits every
project, a `Camera2D` included. A taller height scales the canvas after the
camera, which centres on the bigger render and shows the world off-centre
(the interface is right), so a project with a centred `Camera2D` lists only its
own height; one without a camera can list more. Anything that reads
`get_viewport_rect()` as the project's size (a shader's screen size) sees the
render size when it is taller.

### Quality presets

`quality_presets` is a list of `{"name": "Low", "values": {key: value}}`, a key
being one of `DISPLAY_KEYS` (`msaa`, `render_height`, `vsync`...) or a defined
value. `apply_quality_preset(i)` sets each as the setter would. Nothing is
stored: `quality_preset()` is the first preset whose values the options all
have now, -1 for custom, and `quality_preset_name()` is its name or "Custom".
The menu's Display tab has a Quality row for them (`show_quality`).

### Display trial: keep it or it goes back

A change of window mode or render resolution can leave a screen the player
cannot read or reach. `begin_display_trial()` remembers the display settings
(`display_snapshot()`: `DISPLAY_KEYS` and every value defined with
`"display": true`) as the last known good, starts a countdown of
`display_trial_seconds` (15) and returns; then make the change and show a
dialog with `display_trial_seconds_left()`.

- `keep_display_trial()` keeps the change and saves it (`display_trial_ended(KEPT)`).
- `revert_display_trial()` puts the remembered settings back, applied and saved
  (`REVERTED`). The node does the same itself when the countdown reaches zero
  (`TIMED_OUT`). The countdown follows the clock, also while the game is
  paused; `tick_display_trial(seconds)` is for tests.
- While a trial is on, `to_config()` writes the remembered display settings,
  so any save (the game's own, closing the window) leaves the file as it was.
  A game killed or crashed during the countdown starts next time on the
  settings that worked, and nothing is saved until Keep.
- `display_trial_changed()` is false when the player changed it back by hand
  (no dialog is needed). `reset_all()` and a load end a trial without taking
  anything back; the dialog is the game's own.

### Language

`language_codes` lists the locales the game's translations use; the player's
choice is `language` ("" follows the system) and is always one of them or "".
`set_language(code)` applies it with `_set_locale(code)`, which sets the
TranslationServer's locale (the project's test locale or the OS's for ""), and
which a game overrides to go through its own language handling:

```gdscript
extends WimiSettings

func _set_locale(code: String) -> void:
	Localization.set_language(code)   # fonts, caches...
```

With no `language_codes` the locale is never touched.

### A game that keeps its own rebinding

`bindable_groups = [{"title": "", "actions": []}]` (one group with no actions)
makes no action bindable: no action is captured, restored, rebound or
written, and the InputMap stays whatever the game made it. Leave
`default_actions` and `deadzone_groups` empty too. (Empty `bindable_groups`
means "every action not starting with ui_".)

### A game's older settings file

A file this node did not write has no `[meta] version`. `load_settings()`
hands such a file to `_convert_old_file(config)`, which a subclass overrides
to return the same settings in this node's layout (null: read it as it is).
When it converts:

- the old file is copied, byte for byte, to `<file_path><old_file_suffix>`
  (`.old` by default; `.2`, `.3`... after it when a copy with other contents
  is already there, never written over);
- the converted settings are applied and saved in the new layout, so it
  happens once;
- `old_file_converted(old_copy)` is emitted.

`default_bindings(action, slot)` and the definitions are already there when
it runs, for comparing an old column with what ships now. A bindings column
in the converted config may list every input, not only changed ones: save()
writes only what differs from the shipped layout.

A file nothing can be read from, with no `.bak` to stand in for it, is copied to
`<file_path><broken_file_suffix>` (`.broken`) before the shipped settings take over,
since the next save writes over it.

### Reserved inputs

`reserved_actions` names actions the player can't rebind and whose inputs no
rebindable action may take: the camera's stick, the key and pad button that open the
menu, a debug key. They are read from the InputMap at each binding. `set_binding()`
refuses such an input, `reserved_by(event)` says whose it is, and the menu says so
and goes on waiting for another. A file that already has one keeps it.

`reserved_slots` keeps one column of an action the player can otherwise rebind:
`{"look_left": WimiInputEvents.Slot.PAD}` for a camera whose keys can change and whose
stick can't. The menu shows that column greyed out, `set_binding()`, `clear_binding()`
and a file leave it alone, and no other action may take its inputs.
`is_reserved_slot(action, slot)` asks.

### Tests and tools

With `isolate_script_runs` on, a run started with `-s` / `--script` (GUT,
wimi_test, integration tests and the clients they start, preview tools;
`is_script_run()`) uses `<file>_script_run_<pid>.cfg` instead of the
player's file: it starts from the shipped settings, saves there if anything
saves, and deletes that file (and only that one) when the node leaves the
tree. A test that adds its own WimiSettings to the tree with a `file_path`
of its own leaves it off.

## API

| Member | Purpose |
|---|---|
| `file_path` (`user://settings.cfg`), `use_profile_arg` | Where it saves. `--profile=<name>` after `--` turns it into `settings_<name>.cfg`, for two instances on one PC or a test's own copy. `profile_path(base, args)` is static. |
| `isolate_script_runs`, static `is_script_run(args)`, `script_run_path(base, pid)` | Script runs (tests, tools) on a file of their own; see above |
| `load_on_ready`, `save_on_change`, `save_on_quit` | When it reads and writes. By default it saves on window close or when leaving the tree if dirty, and when the menu closes. |
| `load_settings() -> bool`, `save() -> Error`, `is_dirty()` | File IO. A file entry that's missing or malformed keeps its default. |
| `_convert_old_file(cfg)` (override), `old_file_suffix`, static `is_old_file(cfg)`, signal `old_file_converted` | A game's older file, converted once; see above |
| `broken_file_suffix` | Where a file that can't be read is kept |
| `to_config()` / `from_config(cfg)` | The same as a ConfigFile |
| `apply_all()`, `reset_all()` | Apply everything / reset everything to defaults |
| `set_volume(bus, linear)`, `get_volume(bus)`, `available_buses()`, `bus_label(bus)` | Audio |
| `set_window_mode`, `set_vsync`, `set_max_fps`, `set_render_scale`, `set_msaa`, `set_fxaa`, `apply_display()`, `screen_space_aa()` | Display (`manage_window` off for servers). FXAA off keeps the project's own screen-space AA when that is not FXAA. |
| `alt_enter_fullscreen`, `toggle_fullscreen()`, static `is_fullscreen_key(event)` | Alt+Enter; see above |
| `window_sizes`, `window_fit_margin`, `window_size`, `set_window_size(i)`, `window_size_label(i)`, static `fit_window_size(size, usable, margin)` | Window size presets, fitted to the screen |
| `render_heights`, `render_height`, `set_render_height(h)`, `available_render_heights()`, `effective_render_height()`, `render_height_label(h)`, `apply_render_resolution(window, h)`, static `render_size_for(h)`, `design_size()` | What the game is drawn at (see Render resolution) |
| `quality_presets`, `apply_quality_preset(i)`, `quality_preset()`, `quality_preset_name()`, `quality_preset_names()`, `get_option(key)`, `set_option(key, v)` | Presets of options (see Quality presets) |
| `begin_display_trial()`, `keep_display_trial()`, `revert_display_trial()`, `display_trial_pending()`, `display_trial_changed()`, `display_trial_seconds_left()`, `tick_display_trial(s)`, `display_snapshot()`, `apply_display_snapshot(d)`, `display_trial_seconds`, signal `display_trial_ended(result)` | Keep-or-revert for a display change (see Display trial) |
| `language_codes`, `language_names`, `language`, `set_language(code)`, `language_name(code)`, `_set_locale(code)` (override) | The language choice |
| `define(key, default, options)`, `define_many(table)`, `definition(key)`, `value_keys(section)`, `section_of(key)` | Declare values. Options: `min`, `max`, `step`, `choices`, `choice_labels`, `label`, `tooltip`, `tab`, `group`, `percent`, `section`, `display` (part of the display trial's snapshot). |
| `get_value(key, fallback)`, `get_bool/get_int/get_float/get_string(key, fallback)`, `set_value(key, v) -> bool`, `reset_value(key)`, static `coerce(v, default, options)` | Use values. Undefined keys are stored as given. |
| `action_groups()`, `bindable_actions()`, `action_label(action)` | What can be rebound |
| `get_bindings(action, slot)`, `get_binding`, `binding_label(action, slot, style)` | Read bindings (`WimiInputEvents.Slot.KEYBOARD` / `PAD`) |
| `set_binding(action, slot, event) -> PackedStringArray`, `clear_binding`, `conflicts_for` | Rebind. Returns the clashing actions, which `conflict_policy` has already handled. |
| `reserved_actions`, `reserved_slots`, `is_reserved_slot(action, slot)`, `reserved_by(event) -> String` | Inputs no action can take, and columns no one can change; see above |
| `reset_bindings()`, `reset_action(action)`, `is_rebound(action, slot)`, `default_bindings(action, slot)` | Back to the shipped layout, and what it is |
| `set_deadzone(group, v)`, `get_deadzone(group)` | Stick deadzones (`min_deadzone`..`max_deadzone`) |
| signals `setting_changed(section, key, value)`, `bindings_changed`, `refreshed`, `loaded`, `saved` | Changes. `refreshed` means many changed at once. |

File sections: `[meta]` version, `[audio]` bus=linear, `[display]` (with `window_size` when there are presets), `[language]` `code` (when the game offers languages),
`[<values_section>]` (default `game`) and any section a definition names,
`[input]` `deadzones` and `bindings`. Only rebound actions and columns are
written, so a default changed in a later build still reaches players who
never touched it. The player's own keys win: when an update ships an action on a
key the player gave to another, that action takes the key the other one ships
with instead (under `SWAP` and `SWAP_LAST`, where it is free), or none; under
`ALLOW` both keep it. Bindings of actions the build doesn't have (renamed, or an
older build run for once) are kept and written back, at most 64 of them, until the
player resets the controls. A renamed action still starts on its default: a game
that wants to carry the binding over reads it from the file.

## WimiSettingsMenu (`wimi_settings_menu.tscn`)

```gdscript
var menu: WimiSettingsMenu = preload("res://addons/wimi_settings/wimi_settings_menu.tscn").instantiate()
menu.settings = settings        # or leave null: it looks up settings_path (/root/Settings)
add_child(menu)
menu.open()
await menu.closed               # saved already (save_on_close)
```

It has four tabs, built from plain controls:

- **General**: a language drop-down (the system's, then each of
  `language_codes` by its own name) when the game offers languages, then
  values with a `"label"`. A bool gets a switch, choices a
  drop-down, a min/max number a slider, any other number a spin box, and text
  a line edit; a `"tooltip"` goes over the row. A value whose definition says
  `"tab": "Display"` (or `"Audio"`) gets its row at the end of that tab
  instead, e.g. a graphics quality next to the render scale and MSAA. With
  `"tab": "Controls"` it goes over the bindings of the group whose title is its
  `"group"` (a camera's look speed and invert switch over its keys), or after all
  of them. `"percent": true` shows a number slider's 1.0 as 100%.
- **Audio**: one slider per bus.
- **Display**: the display options above, with a window size drop-down (off
  outside the windowed mode) when there are presets, and a Quality drop-down
  when there are `quality_presets`, on "Custom" while the options are none of
  them (`show_quality`, `show_render_scale`, `show_msaa` and `show_fxaa` hide their rows).
- **Controls**: a keyboard/mouse button and a pad button per action, then
  deadzone sliders and a reset button (for all of it, the values on this tab too).

Controls:

- Focus starts on the tab bar. LB/RB switch tabs, and `ui_cancel` closes.
- To rebind, activate a binding and press the new input. Esc cancels, and so
  does the other device (a pad button while a keyboard binding waits, a click
  while a pad one does).
- `cancel_pad_buttons` (none by default; `[JOY_BUTTON_B]`, say) give up a waiting binding in
  either column, so a player with only a pad can back out; the hint names them.
- An input of the settings' `reserved_actions` is turned down and the binding waits on.
- Right-click, Delete/Backspace or `clear_pad_button` (X) clears a binding.
- Sticks bind past `axis_capture_threshold`.
- Pad names follow the connected pad (`detect_pad_style`).

`add_game_button(name, text, pressed, shown, closes)` puts a button of the game's own
beside Back, on every tab. `shown` is asked at each `open()`, so End Round can be there
only for the host of a match; pressed, it closes the menu first unless `closes` is off:

```gdscript
menu.add_game_button("EndRound", "End round", _end_round, func() -> bool: return multiplayer.is_server())
```

In a game whose panels are wired and focused by nodes of its own (`WimiFocus`), extend
the menu: `_show_menu()` and `_hide_menu()` put it on and off the screen,
`tab_container()` and `back_button()` are what the wiring needs, `pad_switches_tabs`
off leaves LB/RB to it, and `capture_changed(waiting)` says when a binding waits, so
those nodes leave the pad alone meanwhile (give the menu the game's `theme` under a
CanvasLayer, which the window's theme doesn't reach through).

All text goes through `tr()`. The menu runs while the game is paused. Toggle
tabs with the `show_*` exports.

## WimiBindingCapture

The wait for a new input after a binding is picked, on its own so a game's
own controls screen can share it with this menu: `begin(action, slot)`, then
`feed(event)` in `_input` says what each input did (`IGNORED`, `HANDLED`,
`CANCELLED`, or `BOUND` with the new input in `event`, cleaned to any
device). The column's own kind of input binds, Esc and the other device
cancel, sticks and triggers count past `axis_threshold`. A local-multiplayer
screen narrows it: `device` (one pad only), `axes` (e.g. the triggers),
`mouse_buttons`, `cancel_buttons` (Start cancelling like Esc) and
`other_device_cancels` (off: the other device is swallowed, not a cancel).
See the class notes.

## WimiInputProfiles

Bindings for local multiplayer, where each player reads the game's actions
through a profile of their own instead of the one shared InputMap: two
players on one keyboard, a profile per pad. It is a plain RefCounted (no
autoload) with a file of its own, and it never touches the InputMap, so it
can sit beside a WimiSettings node that keeps the menus' bindings.

```gdscript
var profiles := WimiInputProfiles.new()
profiles.actions = PackedStringArray(["left", "right", "up", "down", "jump", "shoot"])
profiles.reserve(WimiInputEvents.Slot.KEYBOARD, [KEY_ESCAPE, KEY_F10])   # never bindable
profiles.reserve(WimiInputEvents.Slot.PAD, [JOY_BUTTON_START])
profiles.mouse_buttons = false                                           # keys only for keyboards
profiles.blocked_while = {JOY_BUTTON_BACK: JOY_BUTTON_START}             # Back is quiet under Start
profiles.default_stick_deadzone = 0.22                                   # also sets stick_deadzone
var lt := {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "dir": 1}
profiles.add_profile("keyboard_1", WimiInputEvents.Slot.KEYBOARD, [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_F], "keyboard")
profiles.add_profile("keyboard_2", WimiInputEvents.Slot.KEYBOARD, [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_K, KEY_J], "keyboard")
profiles.add_profile("pad_1", WimiInputEvents.Slot.PAD, [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, lt])
profiles.file_path = "user://controls.cfg"
profiles.load_file()
# per player, per frame:
if profiles.held("pad_1", "jump", device): ...
var move := profiles.movement("pad_1", device, "left", "right", "up", "down")
# a controls screen:
match profiles.bind("keyboard_1", "jump", WimiInputEvents.key(KEY_Z)):
    WimiInputProfiles.Bind.OK: profiles.save_file()
    WimiInputProfiles.Bind.TAKEN: show("That key is the other player's")
    WimiInputProfiles.Bind.REFUSED: show("Reserved")
```

The rules:

- Each action has exactly one input in a profile, and a profile never gives
  one input to two actions: binding an input another action of the profile
  has swaps the two.
- Reserved inputs can't be bound. Keyboard profiles bind keys (by physical
  position) and, with `mouse_buttons`, mouse buttons; pad profiles bind
  buttons and the axes in `bindable_axes` (the triggers, pushed positive),
  which count as held past `trigger_deadzone`.
- Profiles added with the same `shares` (two players on one keyboard) never
  hold the same input: `bind()` says `TAKEN`. `reset(id)` resets every
  profile sharing the device with `id`.
- A file entry that breaks a rule (malformed, reserved, the wrong kind, one
  input saved for two actions) makes its profile read as its defaults; profiles
  sharing a device whose inputs overlap all read as theirs, an update's new
  default on a key the other player uses included.
- Within a profile the player's inputs win over a default: an action the file
  doesn't mention (new in an update) whose default a saved action has takes the
  default that action left, as if the two had been swapped.
- `movement()`: keys give each axis -1, 0 or 1; a pad follows its left stick
  once it leans past `stick_deadzone`, else the four actions (its d-pad), and
  is held to length 1.

Profiles are named by the game and can come and go: a file keeps the
bindings of a profile the game has not added (a pad not plugged in this
session), writes them back on save, and applies them when `add_profile()`
adds it; `remove_profile()` keeps a rebound profile's bindings the same way.
So a game can key a pad's profile by the pad itself (`"pad:" + guid`, as
`WimiPadRegistry` in wimi_input names it) rather than by connection order.
A game that used to name them by order (`pad_1`, `pad_2`) moves the bindings a
file kept under an older name to a pad when it first sees it, with
`rename_saved("pad_1", key)` before `add_profile(key, ...)`; `has_saved(id)`
says whether the file kept anything for a profile not added. Nothing is moved
over bindings already kept for the new name, so no pad takes another's.

The file: `[meta] version`, `[profiles] <id> = {action: input}` with only
the inputs that differ from the defaults (so a default changed in a later
build still reaches players who never touched it; bindings of
actions the build doesn't have are kept, up to 64 a profile, until a reset), and `[deadzones] stick`, `trigger`, held to
`stick_deadzone_range` and `trigger_deadzone_range`. It is written through
WimiStorage (atomic, `.bak`).
A file from a newer build is never overwritten (`save_file()` returns `ERR_FILE_UNRECOGNIZED`).

| Member | Purpose |
|---|---|
| `actions`, `add_profile(id, slot, defaults, shares)`, `remove_profile(id)`, `has_profile`, `profile_ids()`, `profile_slot(id)`, `shared_with(id)`, `has_saved(id)`, `rename_saved(from, to)` | The profiles. A default is a Key (keyboard) or JoyButton (pad) constant, an InputEvent or plain data (`spec_data(slot, spec)`) |
| `reserve(slot, inputs)`, `is_reserved(slot, event)`, `bindable_axes`, `mouse_buttons`, `bindable(id, event)` | What can be bound |
| `binding(id, action)`, `binding_data`, `default_binding`, `action_for(id, event)`, `is_rebound(id)` | Read bindings; label them with `WimiInputEvents.label()` |
| `held(id, action, device)`, `movement(id, device, left, right, up, down)`, `blocked_while` | Read the player's input |
| `bind(id, action, event) -> Bind`, `reset(id)`, `reset_all()` | Rebind |
| `stick_deadzone`, `trigger_deadzone`, `default_*_deadzone`, `set_stick_deadzone`, `set_trigger_deadzone`, `*_deadzone_range` | Deadzones |
| `file_path`, `load_file(path)`, `save_file(path)`, `to_config()`, `from_config(cfg)`, signal `changed` | The file |

A controls screen waits for the new input with WimiBindingCapture set up for
the profile: its `device` (the pad the profile is for), `axes` (the
triggers), `mouse_buttons = false`, `cancel_buttons = [JOY_BUTTON_START]` and
`other_device_cancels = false`.

## Demo and tests

`demo/settings_demo.tscn` builds its own settings node, writing
`user://wimi_settings_demo.cfg`, with demo actions, and opens the menu. It
needs no autoloads.
`tests/settings_display_test.gd` covers the render resolution (with the mouse), quality presets and the display trial. The ready-made menu offers the presets (`show_quality`), not yet the other two. `tests/settings_test.gd` and `tests/settings_menu_test.gd` were ported from
sTRAINded's GUT suites and extended; `tests/binding_capture_test.gd` covers
the capture, `tests/input_profiles_test.gd` the profiles (and moving older profile names onto pads). They use files
under `temp_dir()` only. They restore the InputMap and audio buses after each
test.
