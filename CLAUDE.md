# Winged Worlds: notes for working in this repo

A puzzle game played in two worlds at once, on a split screen: a side-view platformer
(the light, winged character) and a top-down grid (the dark, horned one). One player drives both.
**Each jump in the platformer flips the blocks, spikes and platforms tied to it in the other
world, and each step on the grid flips the ones tied to it in the platformer.** A stage ends when
both characters reach their hole; a death in either world restarts both. Made in August 2024
for Godot Wild Jam 72 (theme "Light and Dark"; wild cards "Dynamic Perspective" and "What the
Duck"), and now growing into a game to be sold. Code by Ikkisoad, art by Makaai. The export
presets are Web (into `../exports/GWJ72/`) and Windows (into `build/windows/`).

The queue is in [ROADMAP.md](ROADMAP.md), the owner's questions in [QUESTIONS.md](QUESTIONS.md).

## How it is put together

- `system/global.gd` (autoload `Global`): the signals between the worlds, the current stage,
  deaths, the clock, the two colours and the music.
- `UI/main_menu.tscn` starts the game; `system/load_screen.tscn` (`load_screen.gd`) picks the stage
  from `Global.currentStage`. **Numbers are offset:** `currentStage` 0 is `stage_2.tscn`, 18 is
  `stage_20.tscn`, anything else is the game over screen. `stage_1` is not in the game's order.
- `stages/stage_N.tscn` inherits `stage_0.tscn` (two SubViewports) and names one scene from
  `stages/platformer/` and one from `stages/topdow/`. Some stages swap the two sides.
- **`world` on a platform, blocker, spike or door is the world whose signal it listens to,** not the
  one it stands in. A platform in the platformer with `world = 1` (TOPDOWN) flips on grid steps.
- `stages/stage_0.gd` loads, restarts and ends a stage. While `busy`, deaths, goals and pausing are ignored.
- A block with a character on it is `locked`: it flips only once they leave.
- Keys (`world/interactables/button.tscn`) open the doors with the same `triggerValue`.
- Controls: platformer on A/D and W or Space (pad: D-pad); grid on the arrows (pad: face
  buttons); restart on R (pad: left trigger); pause on Esc or P (pad: Start); Alt+Enter for full
  screen.

## Running Godot

- Godot 4.8 (Steam build), not on PATH. From Git Bash:
  `"/g/SteamLibrary/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"`.
- **Run Godot from bash only**, never PowerShell.
- **Always pass `--log-file <path under build/>`** and a timeout.
- Run `--headless --import` after adding or renaming a `class_name`.
- Never kill Godot processes you didn't start.
- Visual work is checked by a windowed screenshot that you look at.

## Tests

`tests/*_test.gd` on `wimi_test`; `tests/game_case.gd` opens stages and sends keys and pad buttons:

```
bash addons/wimi_test/run_tests.sh                 # import + compile check + every suite
bash addons/wimi_test/run_tests.sh --test=res://tests   # the game's own suites, about 15 s
bash addons/wimi_test/run_tests.sh --test=<name>   # one suite
```

A test that plays a stage has to move both characters: a step is often blocked until the other
world has moved, which looks like broken input and isn't.

## Shared modules

Installed: `wimi_test`, `wimi_ui` (the pause menu and stage select, themed by `UI/game_theme.gd`) and
`wimi_debug` (the clock). The roadmap items name the others that apply. They come from
`J:\GitHub Repositories\wimi-components`:

```
bash ../wimi-components/tools/wimi.sh status .
bash ../wimi-components/tools/wimi.sh install . wimi_x
```

Improvements to a module go back to the library (the `share-back` skill).

## Rules

- No Python. Use GDScript, bash, awk, sed or PowerShell.
- Every asset is listed with its licence in `CREDITS.md`, and a test checks it. The in-game credits
  are in `UI/credits.tscn`: change both.
- Git: commit and push finished, tested work to `main` without asking; ask first for
  experimental changes.
