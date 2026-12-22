# Winged Worlds: notes for working in this repo

A puzzle game played in two worlds at once, on a split screen: a side-view platformer
(the light, winged character) and a top-down grid (the dark, horned one). One player drives both.
**Each jump in the platformer flips the blocks, spikes and platforms tied to it in the other
world, and each step on the grid flips the ones tied to it in the platformer.** A stage ends when
both characters reach their hole; a death in either world restarts both. Made in August 2024
for Godot Wild Jam 72 (theme "Light and Dark"; wild cards "Dynamic Perspective" and "What the
Duck"), and now growing into a game to be sold. Code by Ikkisoad, art by Makaai. The only export
preset is Web (N15).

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
- A block with a character on it is `locked`: it flips only once they leave.
- Keys (`world/interactables/button.tscn`) open the doors with the same `triggerValue`.
- Controls: platformer on A/D and W or Space (pad: D-pad); grid on the arrows (pad: face
  buttons); restart on R (pad: left trigger); Alt+Enter for full screen.

## Running Godot

- Godot 4.8 (Steam build), not on PATH. From Git Bash:
  `"/g/SteamLibrary/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"`.
  The project is still marked 4.3 (N1): **until N1 lands, run it in a scratch copy**, since
  opening it here rewrites its import files.
- **Run Godot from bash only**, never PowerShell.
- **Always pass `--log-file <path under build/>`** and a timeout.
- Run `--headless --import` after adding or renaming a `class_name`.
- Never kill Godot processes you didn't start.
- Visual work is checked by a windowed screenshot that you look at.

## Tests

None yet (N2). They will be `tests/*_test.gd` on `wimi_test`:

```
bash addons/wimi_test/run_tests.sh                 # import + compile check + every suite
bash addons/wimi_test/run_tests.sh --test=<name>   # one suite
```

A test that plays a stage has to move both characters: a step is often blocked until the other
world has moved, which looks like broken input and isn't.

## Shared modules

No `addons/wimi_*` is installed yet; the roadmap items name the ones that apply. They come from
`J:\GitHub Repositories\wimi-components`:

```
bash ../wimi-components/tools/wimi.sh status .
bash ../wimi-components/tools/wimi.sh install . wimi_x
```

Improvements to a module go back to the library (the `share-back` skill).

## Rules

- No Python. Use GDScript, bash, awk, sed or PowerShell.
- Every third-party asset is listed with its licence in `CREDITS.md` (to be written, N11; the
  in-game credits are in `UI/credits.tscn`).
- Git: commit and push finished, tested work to `main` without asking; ask first for
  experimental changes.
