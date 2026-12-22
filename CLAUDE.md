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

- `system/global.gd` (autoload `Global`): the signals between the worlds, the run being played (stage,
  deaths, clock), the two colours and the music. `system/progress.gd` keeps the run, the stages reached
  and the colours in `user://progress.json`.
- `system/game_settings.gd` (autoload `Settings`): volumes, window and controls, and the device in use.
- `UI/main_menu.tscn` starts the game; `system/load_screen.tscn` (`load_screen.gd`) picks the stage
  at `Global.currentStage` in `system/stages.gd`, the one list of the order: **a new stage is one line
  there.** Numbers are offset: 0 is `stage_2.tscn`; past the last is game over. `stage_1` is out on purpose.
- `stages/stage_N.tscn` inherits `stage_0.tscn` (two SubViewports) and names one scene from
  `stages/platformer/` and one from `stages/topdow/`. Some stages swap the two sides.
- **`world` on a platform, blocker, spike or door is the world whose signal it listens to,** not the
  one it stands in. A platform in the platformer with `world = 1` (TOPDOWN) flips on grid steps.
- `stages/stage_0.gd` loads, restarts and ends a stage. While `busy`, deaths, goals and pausing are ignored.
- A block with a character on it is `locked`: it flips only once they leave.
- **The sounds and music** in `assets/sound/` are made by `tools/bake_sounds.gd` from `tools/sound_recipes.gd` and `tools/tunes.gd`: change them there and run it, then `--import`.
  An owner's track takes a tune's place by its path in `system/audio/`: the menu's is imported with Loop on, the stages' without.
- **The pictures** in `assets/img/pixel/` are drawn by `tools/pixel_art.gd`: change them there and run it. `world/look/world_look.gd`
  adds the scenery, the blocks' look (`BlockLook`) and the effects as a stage loads. Originals: `tools/reference/`, never shipped.
- Keys (`world/interactables/button.tscn`) open the doors with the same `triggerValue`.
- **Stages 21 to 51 are text maps** in `stages/maps/` (its README): `tools/build_stages.gd` writes their scenes and finds their shortest
  solution, and `new_stages_test` plays it. Change the map, never those scenes. Plates hold gates open, crates move twin platforms
  (`triggerValue` ties them), `every` makes a block flip on each second or third move, and a tile on the grid turns gravity over.
- The grid character is on the next tile at once and only its `Picture` slides (`wimi_grid`), so rules and
  physics see whole tiles. Sounds go on the `SFX` bus, music on `BGM`.
- Default controls: platformer on A/D and W or Space (pad: D-pad or left stick); grid on the arrows (pad: face
  buttons or right stick); restart on R (pad: left trigger); pause on Esc or P (pad: Start); Alt+Enter for full
  screen. Players can change them: show `Settings.shown_input()`, not a fixed key.
- Two players (`UI/two_players.gd`): `system/players.gd` ties each world to one device. Read a character's input through
  `Global.players.action()`, never the action itself.

- Online (`system/online/`): each PC runs its own player's character and tells what it did; the host starts, restarts and ends
  stages. Check `body.is_mine()` before a character's touch counts, and raise `NetSession.PROTOCOL` when a stage, rule or message changes.

- **The font** of every text is `GameFont.current()` (`UI/game_font.gd`, Fusion Pixel); it turns into the language's own file. Font sizes are multiples of 12, never bold: `language_test` checks.
- **Texts and languages:** the English is the key: `tr("...")`, a scene node, or a `# l10n` mark; a module's text goes in `tools/l10n/module_texts.gd`. After adding or changing
  one run `addons/wimi_l10n/extract.gd -- --update` (it drops the notes in the `.po` files: keep them with git), translate it in all eleven `locale/*.po`, and `language_test` checks
  the lot. A label showing a name or a text already through `tr()` has its auto translate off. A new language: a `.po`, `project.godot` and `GameSettings.LANGUAGES`.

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
bash addons/wimi_test/run_tests.sh --test=res://tests   # the game's own suites, about 40 s; WIMI_TEST_PARTS=3 before it splits them
bash addons/wimi_test/run_tests.sh --test=<name>   # one suite
bash tests/two_games.sh far                        # two real games play together over a simulated line, about 30 s
```

A test that plays a stage has to move both characters: a step is often blocked until the other
world has moved, which looks like broken input and isn't.

## Shared modules

Installed: `wimi_test`, `wimi_ui` (the pause menu and stage select, themed by `UI/game_theme.gd`) and
`wimi_debug` (the clock), `wimi_audio` (WimiSynth, for the baked sounds), `wimi_settings`, `wimi_input`, `wimi_storage`, `wimi_grid`, `wimi_camera` and `wimi_l10n`. The roadmap items name the others that apply. They come from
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

<!-- wimi-dashboard:rules {"tasks":5} -->
## Project rules

Set by the owner on this project's Rules tab in the WIMI Dashboard, which
rewrites this block: change them there. Where they differ from the shared
rules in `~/.claude/CLAUDE.md` or a skill (the `roadmap` skill's one task at a
time, for one), these win.

- **Tasks at once:** up to 5, Claude agents and Codex tasks counted together.
  Run items side by side only when they don't touch the same systems, each in
  its own worktree or branch, and land them on `main` one at a time.
<!-- /wimi-dashboard:rules -->
