# Roadmap

What is planned for Winged Worlds, roughly in order. This file is updated as items land.

## Done

- August 2024: the Godot Wild Jam 72 version. 19 stages in order (`stage_2` to `stage_20`), main
  menu, credits, game over with deaths and time, stage select and colour choice after finishing.

## Now

What's waiting on you, then the work queue, ranked in tiers A to E.

Built items' notes will be kept in `docs/roadmap-built.md`, in this file's order: each leaves a
one-line stub here that links to them.

Size: **S** is up to a day, **M** a few days, **L** a week or more.

### Waiting on you
The questions for you are in [QUESTIONS.md](QUESTIONS.md). Answer there. **Nothing is built until
you have ranked this list:** it is a first draft from a survey of the game.

**Where the game is going (your answer, 21 December 2026):** "grow and sell". It is no longer only a
jam entry: it grows into a game to be sold.

### Work queue (ranked 21 December 2026)
Work goes **top to bottom, one task at a time**. Claude's agents and Codex's tasks count
together. An item that touches the same systems as one in flight, or builds on one, waits for it.
Fixes and improvements come first; new features come last.

**Claiming.** Before starting an item, add `(being built: <name>)` to its line under **Open
items**, commit and push. Skip items already marked.

**The version** (project.godot's `application/config/version`, which N1 adds) goes up with every
landing on main: a new feature raises the middle number and sets the last to 0; a fix or a small
change raises the last. Docs-only and test-only changes don't bump.

**Effort follows size.** S items, or changes kept to one or two systems: make the change, run the
tests that cover it, update the item here, commit, and report. L items, or ones across many
systems, are reviewed before they're reported. Each item gets a fresh agent with a full brief.

#### Open items

**Tier A**
- N1 (S) - move the project to Godot 4.8
- N2 (S) - first tests: every stage opens and stage 2 can be finished (after N1)
- N3 (M) - a pause menu, and a way out of a stage (after N1)
- N4 (S) - stage select works on a controller and lists only real stages (after N1)
- N5 (S) - one death counts once
- N6 (S) - the clock shows the right time
- N7 (S) - clear out debug leftovers and error spam (after N3)
- N11 (S) - credits complete, with licences that allow selling, and a game over that says how to leave
- N15 (S) - a Windows build (after N1)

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
- <a id="n1"></a>N1. **Move the project to Godot 4.8 (S).** Added 21 December 2026, from the survey.
  - It is marked 4.3. A scratch copy imported on 4.8 without errors, all 20 stage scenes opened, and
    stage 2 was finished on a controller into the next one. So this is an update, not a repair.
  - Commit the rewritten import files and the new `.uid` files, ignore `build/`, add the version
    number, and check that the Web export still builds and runs (not tried in the survey).
  - **Done when:** opening the project on 4.8 changes no files, and the web build plays.
- <a id="n2"></a>N2. **First tests (S).** Added 21 December 2026, from the survey. There are none.
  - With `wimi_test`: every stage opens with both characters and no errors; stage 2 is finished by
    simulated input, moving both worlds in turn; a jump flips the grid's blocks and a step flips
    the platforms; a death restarts both worlds.
  - **Done when:** one command runs them, and a broken stage fails it.
- <a id="n3"></a>N3. **A pause menu, and a way out of a stage (M).** Added 21 December 2026, from the survey.
  - Once a stage starts there is no pause and no way back to the menu: Esc and Start do nothing.
  - Resume, restart, stage select and main menu, on keyboard and controller. Modules: `wimi_ui`,
    `wimi_input`.
  - **Done when:** Esc or Start pauses any stage, and every choice works on a controller.
- <a id="n4"></a>N4. **Stage select works on a controller and lists only real stages (S).** Added 21 December 2026, from the survey.
  - Nothing has focus when it opens, so a controller can't use it at all, and there is no way back.
  - The slider goes from 0 to 20, but only 0 to 18 are stages: 19 opens the game over screen, and
    20 does by the same rule.
  - It doesn't reset the clock or the deaths, so a run from here shows the wrong totals.
  - **Done when:** a controller can pick any stage, start it and go back, and stages count from 1.
- <a id="n5"></a>N5. **One death counts once (S).** Added 21 December 2026, from the survey.
  - Three restarts close together (R pressed fast, or two hits at once) count three deaths and
    restart the stage three times over.
  - **Done when:** a restart already under way ignores new ones, with a test.
- <a id="n6"></a>N6. **The clock shows the right time (S).** Added 21 December 2026, from the survey.
  - Hours are divided by 60 once too often: at 1h01m01s it reads 0 hours.
  - Hundredths are printed as thousandths: 2.46 seconds shows as 02.046.
  - `wimi_debug` has an in-game timer with its label. Decide there whether loading time counts.
  - **Done when:** a test checks both cases.
- <a id="n7"></a>N7. **Clear out debug leftovers and error spam (S).** Added 21 December 2026, from the survey.
  - P pauses and N steps one frame in the last stage (and in `stage_1`): the debugger was left in.
  - The main menu writes every key press and mouse move to the log.
  - Stages 9 and 19 use moving platforms that don't move, and log hundreds of errors a second.
    They need a still platform there.
  - **Done when:** a full run leaves a clean log.

- <a id="n11"></a>N11. **Credits complete, with licences (S).** Added 21 December 2026, from the survey.
  - The menu music, `fr4s - 8bit2.mp3`, isn't in the credits. "Dark Ambient" and "Concentration"
    are, but no file has those names. No licence is written down for anything.
  - Write `CREDITS.md`, match every file to its source, and list what can't be traced for you.
  - The game over screen leaves only with Esc, X, Backspace or B, and doesn't say so.
  - **Raised to tier A (21 December 2026):** the game is to be sold, so every file needs a licence that
    allows it. The jam's card images on the menu go too, and anything that can't be sold is replaced.
  - **Done when:** every asset has a source and a licence, or is on a list for you.
- <a id="n15"></a>N15. **A Windows build (S).** Added 21 December 2026, from your answer: "grow and sell".
  - The only export preset is Web. Add a Windows one, with its icon and version, and check the pack with
    `wimi_release`. Nothing is uploaded: the store page, the price and the dates are yours.
  - **Done when:** the exported game plays from menu to game over outside the editor.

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
