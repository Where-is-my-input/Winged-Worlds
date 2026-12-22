# Roadmap: built items

The finished items of [ROADMAP.md](../ROADMAP.md), each word for word as it stood, in the roadmap's
order, with what was built.

## A. Top priority: performance, bugs and broken controls

### N1. Move the project to Godot 4.8

- <a id="n1"></a>N1. **Move the project to Godot 4.8 (S).** Added 21 December 2026, from the survey.
  - It is marked 4.3. A scratch copy imported on 4.8 without errors, all 20 stage scenes opened, and
    stage 2 was finished on a controller into the next one. So this is an update, not a repair.
  - Commit the rewritten import files and the new `.uid` files, ignore `build/`, add the version
    number, and check that the Web export still builds and runs (not tried in the survey).
  - **Done when:** opening the project on 4.8 changes no files, and the web build plays.
  - ✅ **Built (21 December 2026).** The project is on 4.8, with its import files and `.uid` files, and version 0.1.0.
    - **Tests:** the web build was made and played in a browser: menu, first stage, a jump flipping the grid.
    - **Also:** neither build carries the tests or the modules' demos.

### N2. First tests

- <a id="n2"></a>N2. **First tests (S).** Added 21 December 2026, from the survey. There are none.
  - With `wimi_test`: every stage opens with both characters and no errors; stage 2 is finished by
    simulated input, moving both worlds in turn; a jump flips the grid's blocks and a step flips
    the platforms; a death restarts both worlds.
  - **Done when:** one command runs them, and a broken stage fails it.
  - ✅ **Built (21 December 2026).** `bash addons/wimi_test/run_tests.sh --test=res://tests` runs them.
    - **The numbers:** 25 tests with the later items' ones, about 15 seconds after the import.
    - **Not covered:** only the first stage is played to its end; the others are opened, not solved.

### N3. A pause menu, and a way out of a stage

- <a id="n3"></a>N3. **A pause menu, and a way out of a stage (M).** Added 21 December 2026, from the survey.
  - Once a stage starts there is no pause and no way back to the menu: Esc and Start do nothing.
  - Resume, restart, stage select and main menu, on keyboard and controller. Modules: `wimi_ui`,
    `wimi_input`.
  - **Done when:** Esc or Start pauses any stage, and every choice works on a controller.
  - ✅ **Built (21 December 2026).** Esc, P or Start pauses any stage: resume, restart, stage select (once
    unlocked), main menu. The button that closes the menu moves nobody: the game goes on once it is let go.
    - **Tests:** `pause_test.gd`: opening, closing, restarting and leaving on keys and pad, and no pause while a stage loads.
    - **Try by hand:** pause in mid-jump, and close with B or Space held.
    - **For you to decide:** a restart from here counts as a death, as R does.

### N4. Stage select works on a controller and lists only real stages

- <a id="n4"></a>N4. **Stage select works on a controller and lists only real stages (S).** Added 21 December 2026, from the survey.
  - Nothing has focus when it opens, so a controller can't use it at all, and there is no way back.
  - The slider goes from 0 to 20, but only 0 to 18 are stages: 19 opens the game over screen, and
    20 does by the same rule.
  - It doesn't reset the clock or the deaths, so a run from here shows the wrong totals.
  - **Done when:** a controller can pick any stage, start it and go back, and stages count from 1.
  - ✅ **Built (21 December 2026).** Nineteen buttons, numbered from 1, instead of the slider. A pad picks, starts
    and goes back. A run from here starts its own clock and deaths, and the stage music plays.
    - **Tests:** `stage_select_test.gd`: every button opens its stage.
    - **For you to decide:** still unlocked only by finishing the game, and `stage_1` is still left out.

### N5. One death counts once

- <a id="n5"></a>N5. **One death counts once (S).** Added 21 December 2026, from the survey.
  - Three restarts close together (R pressed fast, or two hits at once) count three deaths and
    restart the stage three times over.
  - **Done when:** a restart already under way ignores new ones, with a test.
  - ✅ **Built (21 December 2026).** A stage that is loading, restarting or ending ignores further deaths and goals.
    - **Tests:** `restart_test.gd`.
    - **For you to decide:** R still counts as a death.

### N6. The clock shows the right time

- <a id="n6"></a>N6. **The clock shows the right time (S).** Added 21 December 2026, from the survey.
  - Hours are divided by 60 once too often: at 1h01m01s it reads 0 hours.
  - Hundredths are printed as thousandths: 2.46 seconds shows as 02.046.
  - `wimi_debug` has an in-game timer with its label. Decide there whether loading time counts.
  - **Done when:** a test checks both cases.
  - ✅ **Built (21 December 2026).** The clock is `wimi_debug`'s timer, shown as 01:01:01.250.
    - **Tests:** `clock_test.gd`.
    - **For you to decide:** it stops in the pause menu and while a stage loads. Speedrunners may prefer it to run on.

### N7. Clear out debug leftovers and error spam

- <a id="n7"></a>N7. **Clear out debug leftovers and error spam (S).** Added 21 December 2026, from the survey.
  - P pauses and N steps one frame in the last stage (and in `stage_1`): the debugger was left in.
  - The main menu writes every key press and mouse move to the log.
  - Stages 9 and 19 use moving platforms that don't move, and log hundreds of errors a second.
    They need a still platform there.
  - **Done when:** a full run leaves a clean log.
  - ✅ **Built (21 December 2026).** The debugger is out of `stage_1` and `stage_20`, the menu logs nothing, and stages 9
    and 19 use plain platforms where they never moved.
    - **Tests:** every stage opens without one error in the log.

### N11. Credits complete, with licences

- <a id="n11"></a>N11. **Credits complete, with licences (S).** Added 21 December 2026, from the survey.
  - The menu music, `fr4s - 8bit2.mp3`, isn't in the credits. "Dark Ambient" and "Concentration"
    are, but no file has those names. No licence is written down for anything.
  - Write `CREDITS.md`, match every file to its source, and list what can't be traced for you.
  - The game over screen leaves only with Esc, X, Backspace or B, and doesn't say so.
  - **Raised to tier A (21 December 2026):** the game is to be sold, so every file needs a licence that
    allows it. The jam's card images on the menu go too, and anything that can't be sold is replaced.
  - **Done when:** every asset has a source and a licence, or is on a list for you.
  - ✅ **Built (21 December 2026), but some files wait on you.** `CREDITS.md` lists every file, and a test fails when
    one is missing. The in-game credits have the licences. The jam cards are off the menu and out of the builds.
    Game over has a Main menu button. A pad no longer presses the menu under the credits.
    - Everything found on OpenGameArt may be sold with, if credited. Two tracks credited before, "Dark Ambient" and
      "Concentration", were in no file and are off the list.
    - **For you to decide:** the menu music has no known source, and Makaai's art needs their agreement.

### N15. A Windows build

- <a id="n15"></a>N15. **A Windows build (S).** Added 21 December 2026, from your answer: "grow and sell".
  - The only export preset is Web. Add a Windows one, with its icon and version, and check the pack with
    `wimi_release`. Nothing is uploaded: the store page, the price and the dates are yours.
  - **Done when:** the exported game plays from menu to game over outside the editor.
  - ✅ **Built (21 December 2026).** A "Windows" preset makes one file, `build/windows/WingedWorlds.exe`.
    - **Tests:** the exe starts and stays up. The packed game went from the menu through every stage to game over, stage select
      and back on simulated pad input, with the goals of each stage triggered rather than played.
    - **Not done:** the file isn't signed, so Windows may warn about it.
