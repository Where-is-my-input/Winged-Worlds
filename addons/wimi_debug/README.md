# wimi_debug

Development helpers. By default they only run in debug builds; set
`release_too` to keep them in release.

## WimiFrameStepper

Pause and frame advance for checking hitboxes, animation frames and physics.

- **F9** pauses and resumes; **F10** advances one frame.
- Actions `wimi_debug_pause` and `wimi_debug_step` are registered with those
  default keys unless the project already defines them.
- `toggle_pause()` and `step()` do the same from code.
- Signals: `paused_changed`, `stepped`.

Subclass it when the game has multiple pause owners. Override `_is_paused()
-> bool` to report whether the **stepper's own holder** is active, and
`_set_paused(on: bool)` to acquire/release only that holder. The defaults
read/write `get_tree().paused`, as before. Configure `pause_action` and
`step_action` before adding it to the tree to reuse a game's existing keys.

`step()` while running first pauses; while its own pause is active it
opens one physics tick followed by one process pass, re-acquiring its pause
between them and after the game's callbacks (both priorities `2147483647`).
It waits paused for the next physics boundary, so high rendering FPS cannot
skip physics and a slow frame's catch-up ticks cannot advance it twice.
If another owner keeps the tree
paused, the step is cancelled and the stepper's holder restored immediately:
no `stepped` signal and no delayed advance when the other owner lets go.

## WimiGameTimer + WimiTimerLabel

An in-game timer (IGT) for speedruns, time trials and play-time stats.

```gdscript
timer.start()
timer.split("World 1")
label.text = WimiGameTimer.format_time(timer.time)   # 01:02.345, or 01:02:03.045
```

- The timer counts scaled game time.
- Set `count_while_paused` to keep counting while the tree is paused.
- `WimiTimerLabel` shows a timer, given either as `timer_path` or as `timer`.

## WimiDebugOverlay (CanvasLayer)

A corner overlay showing frames per second and the mean frame time since the
last refresh (`60 FPS  16.7 ms`), process and physics time, draw calls,
objects, node and orphan counts, and static memory.

- `watch("speed", v)` adds your own lines; `unwatch("speed")` removes them.
- **F3** toggles it (action `wimi_debug_overlay`); an empty `toggle_action`
  leaves it to your code (a setting, say).
- Hidden, it has no `_process` and writes no text: only its key is listened for.
  `visible` shows and hides it from code.
- `_is_active()` decides whether it runs (debug builds, or `release_too`):
  override it for a switch of your own, or in a test to check what a release
  build shows. Not active, `watch()` is still safe to call.
- A game that calls `InputMap.load_from_project_settings()` (to restore the
  default keys) loses actions registered at runtime: define
  `wimi_debug_overlay` in its Input Map instead.
- `corner` (`TOP_LEFT`, `TOP_RIGHT`, `BOTTOM_LEFT`, `BOTTOM_RIGHT`) and
  `margin` place it.
- `compact` shows only the first line, plus watched values: with
  `release_too` and no toggle action it is a player's FPS counter.

## WimiSupportReport (static)

A diagnostics report the player saves and attaches to a bug report by hand.
Nothing is uploaded. Works in release builds.

```gdscript
var path := WimiSupportReport.save({"mode": mode, "seed": seed, "settings": prefs.values})
if not path.is_empty():
    OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path))
```

| Call | Returns |
|---|---|
| `data(fields, build)` | schema, build (`build`, else `application/config/version`), engine, OS and version, locale, debug flag, then `fields`, then a note to the player; scrubbed |
| `save(fields, build, directory, keep)` | Writes `data()` as a new `report_<time>.json` in `directory` (`user://support_reports`), keeps the newest `keep` (5). The path, or `""` when it failed or came out over 16 KB |
| `scrub(value)` | `value` with private folders and Steam IDs replaced, through nested dictionaries and arrays |

`scrub` replaces the user data folder, the game's folder and the home folder
with `<user data>`, `<game folder>` and `<home>` (either slash, any case), and
each SteamID64 with `<steam id N>`, the same N wherever the same ID appears,
in strings, keys and numbers, through nested dictionaries, arrays and packed
arrays (which come out as plain arrays). Persona names, chat and raw packets
can't be told apart from other text: keep them out of `fields`.

Origin: MountainBall `scripts/support_report.gd`.
