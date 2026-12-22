# Roadmap

What is planned for Winged Worlds, roughly in order. This file is updated as items land.

## Done

- August 2024: the Godot Wild Jam 72 version. 19 stages in order (`stage_2` to `stage_20`), main
  menu, credits, game over with deaths and time, stage select and colour choice after finishing.

## Now

What's waiting on you, then the work queue, ranked in tiers A to E.

Built items' notes are kept in [docs/roadmap-built.md](docs/roadmap-built.md), in this file's order: each
leaves a one-line stub here that links to them.

Size: **S** is up to a day, **M** a few days, **L** a week or more.

### Waiting on you
The questions for you are in [QUESTIONS.md](QUESTIONS.md). Answer there. You had tier A started as
listed on 21 December 2026; the order from tier B on is still a first draft for you to change.

**Where the game is going (your answer, 21 December 2026):** "grow and sell". It is no longer only a
jam entry: it grows into a game to be sold.

### Work queue (ranked 21 December 2026)
Work goes **top to bottom, one task at a time**. Claude's agents and Codex's tasks count
together. An item that touches the same systems as one in flight, or builds on one, waits for it.
Fixes and improvements come first; new features come last.

**Claiming.** Before starting an item, add `(being built: <name>)` to its line under **Open
items**, commit and push. Skip items already marked.

**The version** (project.godot's `application/config/version`) goes up with every
landing on main: a new feature raises the middle number and sets the last to 0; a fix or a small
change raises the last. Docs-only and test-only changes don't bump.

**Effort follows size.** S items, or changes kept to one or two systems: make the change, run the
tests that cover it, update the item here, commit, and report. L items, or ones across many
systems, are reviewed before they're reported. Each item gets a fresh agent with a full brief.

#### Open items

**Tier A**

**Tier B**
- N8 (S) - progress and colours are kept between sessions (after N4)
- N9 (M) - the settings menu (after N3)
- N10 (S) - the left stick moves the platformer, and controls can be changed (after N9)
- N12 (M) - stages from one list, on the current tile map node (after N2)

**Tier C**
- N13 (L) - a better-looking game (after N12)

**Tier D**
- N14 (L) - online multiplayer (after N3, N5)
- N16 (L) - more stages (after N12, N13)

**Tier E**

#### Added, by date

**Added 21 December 2026:** the first roadmap. N1–N12 come from reading the code and running a
scratch copy on Godot 4.8: what is broken or blocks playing went to A, what is unfinished to B.
N13 and N14 are your two requests from the dashboard that day: N13 is a bigger improvement (C) and
N14 a new feature (D).

**Added 21 December 2026, later:** your answer that this is a game to "grow and sell". N15 and N16 are
new, and N11 moved from B to A: what can't be sold has to be known before new art is made.

#### A. Top priority: performance, bugs and broken controls
- <a id="n1"></a>N1. Move the project to Godot 4.8. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n1-move-the-project-to-godot-48)).
- <a id="n2"></a>N2. First tests. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n2-first-tests)).
- <a id="n3"></a>N3. A pause menu, and a way out of a stage. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n3-a-pause-menu-and-a-way-out-of-a-stage)).
- <a id="n4"></a>N4. Stage select works on a controller and lists only real stages. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n4-stage-select-works-on-a-controller-and-lists-only-real-stages)).
- <a id="n5"></a>N5. One death counts once. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n5-one-death-counts-once)).
- <a id="n6"></a>N6. The clock shows the right time. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n6-the-clock-shows-the-right-time)).
- <a id="n7"></a>N7. Clear out debug leftovers and error spam. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n7-clear-out-debug-leftovers-and-error-spam)).
- <a id="n11"></a>N11. Credits complete, with licences. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n11-credits-complete-with-licences)).
- <a id="n15"></a>N15. A Windows build. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n15-a-windows-build)).

#### B. Small improvements
- <a id="n8"></a>N8. **Progress and colours are kept between sessions (S).** Added 21 December 2026, from the survey.
  - Nothing is saved: closing the game loses the stage reached, the unlocked stage select and the
    chosen colours. Module: `wimi_storage`.
  - **Done when:** the menu offers to continue, and unlocks survive a restart, on the web too.
- <a id="n9"></a>N9. **The settings menu (M).** Added 21 December 2026, from the survey.
  - The menu has a Settings button, hidden, with nothing behind it. Music has its own volume bus;
    sound effects don't. Modules: `wimi_settings`, `wimi_ui`.
  - Music and effects volume, and window mode. Menu text goes through `tr()` here.
  - **Done when:** volumes and window mode change, and are kept.
- <a id="n10"></a>N10. **The left stick moves the platformer, and controls can be changed (S).** Added 21 December 2026, from the survey.
  - On a controller the platformer moves only with the D-pad. No screen shows the controls either.
    Module: `wimi_input`.
  - **Done when:** both worlds play on stick or buttons, keys can be rebound, and the first stage
    shows the controls for the device in use.
- <a id="n12"></a>N12. **Stages from one list, on the current tile map node (M).** Added 21 December 2026, from the survey.
  - The order is a hand-written list in `load_screen.gd`, its numbers two off from the file names. One
    list should feed the order, stage select and the tests.
  - Stages use `TileMap`, which Godot has replaced with `TileMapLayer`.
  - The grid steps by jumping 64 px and undoing it on a collision. `wimi_grid` does this with a
    smooth move; try it here, before the new art.
  - **Done when:** adding a stage is one line, and every stage plays as before.

#### C. Bigger improvements
- <a id="n13"></a>N13. **A better-looking game (L).** Added 21 December 2026, from the dashboard:
  "Make this game more visually appealing, generate assets if necessary".
  - What the survey saw: most of the screen is empty black, with small stages off-centre; the
    blocks are flat black or white squares, and black ones vanish against the background; nothing
    shows which world flips what; the two worlds look alike; menus use Godot's default buttons.
  - Phases, to be split when it starts: **a.** framing, so the stage fills its half (`wimi_camera`);
    **b.** a look for each world, blocks and backgrounds; **c.** feedback on flips, steps, deaths and
    goals; **d.** menus.
  - Assets are generated by script or in Blender and listed in `CREDITS.md`; nothing is downloaded.
  - **Done when:** you like the screenshots of phase b on two stages, then every stage has it.

#### D. New features (last)
- <a id="n14"></a>N14. **Online multiplayer (L).** Added 21 December 2026, from the dashboard:
  "Also add online multiplayer".
  - Assumed until you say otherwise: co-op, one player in each world, on the stages there are.
  - Modules: `wimi_net` (Steam and direct IP, on Steam's test AppID 480), and the `steam-online` skill.
    The host runs both worlds. Today the worlds talk through global signals and each character
    reads the keyboard directly, so input has to be split per player first.
  - Phases, to be split when it starts: **a.** two players on one PC; **b.** the same over a network;
    **c.** Steam lobbies and invites; **d.** disconnects, restarts and stage changes.
  - Neither Steam nor direct IP runs in a browser, and the game exports only to the web today, so
    this needs a Windows build.
  - **Done when:** two PCs finish the game together.

- <a id="n16"></a>N16. **More stages (L).** Added 21 December 2026, from your answer: "grow and sell".
  - 19 stages is a jam-sized game. How many more, and with which new ideas, is asked in
    [QUESTIONS.md](QUESTIONS.md). The tests of N2 grow to show that each new stage can be finished.
  - **Done when:** the number you choose is in, in an order that teaches one idea at a time.

#### E. Lower priority for now

### Loose ends
Bugs and gaps found while building something else, not fixed on the way.

- `system/debug.tscn` and the `debug_*` scenes can't be reached from the game any more.
- Files nothing uses: `WINGED_WORLDS.png`, `sprite_boss_3.png`, `jump_07.wav` to `jump_11.wav`.
- The scripts are untyped; type them as items touch them.

## Later
Ideas outside the queue, not to be started until you say so.
