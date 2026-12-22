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
listed on 21 December 2026, then tier B; for the rest you said "any order".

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

**Tier C**
- N13 (L) - a better-looking game (a built; b on trial, waiting on you)

**Tier D**
- N14 (L) - online multiplayer
- N16 (L) - more stages (after N13)

**Tier E**

#### Added, by date

**Added 21 December 2026:** the first roadmap. N1–N12 come from reading the code and running a
scratch copy on Godot 4.8: what is broken or blocks playing went to A, what is unfinished to B.
N13 and N14 are your two requests from the dashboard that day: N13 is a bigger improvement (C) and
N14 a new feature (D).

**Added 21 December 2026, later:** your answer that this is a game to "grow and sell". N15 and N16 are
new, and N11 moved from B to A: what can't be sold has to be known before new art is made.

**Added 21 December 2026, from your answers:** N17 and N18, two small changes from what you said on N4 and
N6, built with tier B. Your answers on N13, N14 and N16 are in those items. `stage_1` stays out on purpose, and
restarting counts as a death, as it is.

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
- <a id="n8"></a>N8. Progress and colours are kept between sessions. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n8-progress-and-colours-are-kept-between-sessions)).
- <a id="n9"></a>N9. The settings menu. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n9-the-settings-menu)).
- <a id="n10"></a>N10. The left stick moves the platformer, and controls can be changed. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n10-the-left-stick-moves-the-platformer-and-controls-can-be-changed)).
- <a id="n12"></a>N12. Stages from one list, on the current tile map node. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n12-stages-from-one-list-on-the-current-tile-map-node)).
- <a id="n17"></a>N17. Stages open as they are reached. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n17-stages-open-as-they-are-reached)).
- <a id="n18"></a>N18. The clock stops only while loading. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n18-the-clock-stops-only-while-loading)).

#### C. Bigger improvements
- <a id="n13"></a>N13. **A better-looking game (L).** Added 21 December 2026, from the dashboard:
  "Make this game more visually appealing, generate assets if necessary".
  - What the survey saw: most of the screen is empty black, with small stages off-centre; the
    blocks are flat black or white squares, and black ones vanish against the background; nothing
    shows which world flips what; the two worlds look alike; menus use Godot's default buttons.
  - **a. Framing: built (21 December 2026).** Every stage is centred and as large as its half allows (2, 1.5 or 1
    times), and the camera stops at the edges of the bigger ones, turrets, keys and goals included. The controls
    hint has a dark backing. Tests: `framing_test`; 2,326 replayed states as before.
  - **b. The look: on trial on stages 2 and 11,** waiting for your eyes on the screenshots.
  - Phases, to be split when it starts: **a.** framing, so the stage fills its half (`wimi_camera`);
    **b.** a look for each world, blocks and backgrounds; **c.** feedback on flips, steps, deaths and
    goals; **d.** menus.
  - Assets are generated by script or in Blender and listed in `CREDITS.md`; nothing is downloaded.
  - **Your answers (21 December 2026):** "The logo stays, everything else can be remade. The characters should
    still be the same, but with updated visuals". "Proper pixel art, but keep the light and dark theme".
    Choosing the two colours after finishing the game stays.
  - **Done when:** you like the screenshots of phase b on two stages, then every stage has it.

#### D. New features (last)
- <a id="n14"></a>N14. **Online multiplayer (L).** Added 21 December 2026, from the dashboard:
  "Also add online multiplayer".
  - Co-op, one player in each world (**your answer, 21 December 2026:** "yes"), on the stages there are.
  - Modules: `wimi_net` (Steam and direct IP, on Steam's test AppID 480), and the `steam-online` skill.
    The host runs both worlds. Today the worlds talk through global signals and each character
    reads the keyboard directly, so input has to be split per player first.
  - **Your answers (21 December 2026):** online on Windows through Steam, with the web version staying
    single-player: "Fine". Two players on the same PC first: "yes".
  - **a. Framing: built (21 December 2026).** Every stage is centred and as large as its half allows (2, 1.5 or 1
    times), and the camera stops at the edges of the bigger ones, turrets, keys and goals included. The controls
    hint has a dark backing. Tests: `framing_test`; 2,326 replayed states as before.
  - **b. The look: on trial on stages 2 and 11,** waiting for your eyes on the screenshots.
  - Phases, to be split when it starts: **a.** two players on one PC; **b.** the same over a network;
    **c.** Steam lobbies and invites; **d.** disconnects, restarts and stage changes.
  - Neither Steam nor direct IP runs in a browser: online play is for the Windows build (N15).
  - **Done when:** two PCs finish the game together.

- <a id="n16"></a>N16. **More stages (L).** Added 21 December 2026, from your answer: "grow and sell".
  - 19 stages is a jam-sized game. **Your answers (21 December 2026):** "50" stages, and "Add new mechanics".
    The mechanics are proposed and tried in a stage each before the rest is built on them. The tests of N2
    grow to show that each new stage can be finished.
  - **Done when:** 50 stages are in, in an order that teaches one idea at a time.

#### E. Lower priority for now

### Loose ends
Bugs and gaps found while building something else, not fixed on the way.

- `system/debug.tscn` and the `debug_*` scenes can't be reached from the game any more.
- Files nothing uses: `WINGED_WORLDS.png`, `sprite_boss_3.png`, `jump_07.wav` to `jump_11.wav`.
- Most of the scripts in `world/` are untyped; type them as items touch them.

## Later
Ideas outside the queue, not to be started until you say so.
