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

## B. Small improvements

### N8. Progress and colours are kept between sessions

- <a id="n8"></a>N8. **Progress and colours are kept between sessions (S).** Added 21 December 2026, from the survey.
  - Nothing is saved: closing the game loses the stage reached, the unlocked stage select and the
    chosen colours. Module: `wimi_storage`.
  - **Done when:** the menu offers to continue, and unlocks survive a restart, on the web too.
  - ✅ **Built (21 December 2026).** The menu offers **Continue** when a run has at least one stage behind
    it, with its deaths and clock. Finishing the game, the stages reached and the two colours are kept.
    Opening a new game replaces the run to continue only once its first stage is done.
    - Stages are kept by name in `user://progress.json` (`system/progress.gd`, on `wimi_storage` 1.8.0), so a
      new order does not move the player. A broken file falls back to its backup, or starts afresh.
    - **Tests:** `progress_test.gd`.
    - Checked in a browser too: the first stage finished, the page reloaded, and Continue was there.
    - **Try by hand:** close the window in the middle of a stage, open the game again and continue.

### N9. The settings menu

- <a id="n9"></a>N9. **The settings menu (M).** Added 21 December 2026, from the survey.
  - The menu has a Settings button, hidden, with nothing behind it. Music has its own volume bus;
    sound effects don't. Modules: `wimi_settings`, `wimi_ui`.
  - Music and effects volume, and window mode. Menu text goes through `tr()` here.
  - **Done when:** volumes and window mode change, and are kept.
  - ✅ **Built (21 December 2026).** Settings, in the main menu and the pause menu: volume for everything,
    music and sound effects (a new `SFX` bus), window mode, vertical sync, frame limit, and controls (N10).
    Kept in `user://settings.cfg`. Alt+Enter changes the same window setting.
    - On `wimi_settings` 1.7.2 and `wimi_input` 1.2.1; `system/game_settings.gd` is the autoload `Settings`.
    - Menu text goes through Godot's translation. The game has English only so far.
    - **Tests:** `settings_test.gd`.
    - **For you to decide:** which languages the game is sold in.

### N10. The left stick moves the platformer, and controls can be changed

- <a id="n10"></a>N10. **The left stick moves the platformer, and controls can be changed (S).** Added 21 December 2026, from the survey.
  - On a controller the platformer moves only with the D-pad. No screen shows the controls either.
    Module: `wimi_input`.
  - **Done when:** both worlds play on stick or buttons, keys can be rebound, and the first stage
    shows the controls for the device in use.
  - ✅ **Built (21 December 2026).** The left stick walks and, pushed well up, jumps; the right stick steps on
    the grid. The D-pad and face buttons still work. Every control can be changed in Settings, and the
    first stage shows them for the keyboard or the controller, whichever was used last.
    - A half-pushed stick walks at full speed, and one step on the grid is always one tile.
    - **Tests:** `settings_test.gd`. Simulated controller input; no real controller was used.
    - **Try by hand:** whether jumping with the stick happens by accident (it takes 80% up).

### N12. Stages from one list, on the current tile map node

- <a id="n12"></a>N12. **Stages from one list, on the current tile map node (M).** Added 21 December 2026, from the survey.
  - The order is a hand-written list in `load_screen.gd`, its numbers two off from the file names. One
    list should feed the order, stage select and the tests.
  - Stages use `TileMap`, which Godot has replaced with `TileMapLayer`.
  - The grid steps by jumping 64 px and undoing it on a collision. `wimi_grid` does this with a
    smooth move; try it here, before the new art.
  - **Done when:** adding a stage is one line, and every stage plays as before.
  - ✅ **Built (21 December 2026).** `system/stages.gd` lists the stages; the order, stage select, saved
    progress and tests read it. Every tile map is a `TileMapLayer`. The grid character slides from tile to
    tile, on `wimi_grid` 1.1.0.
    - Only the picture and the camera slide (0.16 s): the character is on the next tile at once, so
      puzzles and bullets keep their timing.
    - **The numbers:** all 39,381 tiles are the same before and after. The same random inputs (3 runs of 40
      on each of the 20 stages) left the old and the new game in the same state all 2,326 times.
    - The replay caught a wall that could be walked through on stage 13 with a direction held while it
      loaded. It is fixed in the module, and a test holds it.
    - **Tests:** `stages_test.gd`, `progress_test.gd`, and the module's own.

### N17. Stages open as they are reached

- <a id="n17"></a>N17. **Stages open as they are reached (S).** Added 21 December 2026, from your answer on N4: "as they
  are reached".
  - ✅ **Built (21 December 2026).** Stage select is in the menus from the second stage on, with the stages not
    reached yet greyed out. Finishing the game opens all of them, and the colours as before.
    - **Tests:** `stage_select_test.gd`, `progress_test.gd`.

### N18. The clock stops only while loading

- <a id="n18"></a>N18. **The clock stops only while loading (S).** Added 21 December 2026, from your answer on N6: "fine only
  on loads".
  - ✅ **Built (21 December 2026).** The clock runs on in the pause menu, and stops while a stage loads and
    between stages. It also stops when the run is left for the menu.
    - **Tests:** `clock_test.gd`.

## C. Bigger improvements

### N13. A better-looking game

- <a id="n13"></a>N13. **A better-looking game (L).** Added 21 December 2026, from the dashboard:
  "Make this game more visually appealing, generate assets if necessary".
  - What the survey saw: most of the screen is empty black, with small stages off-centre; the
    blocks are flat black or white squares, and black ones vanish against the background; nothing
    shows which world flips what; the two worlds look alike; menus use Godot's default buttons.
  - Phases: **a.** framing, so the stage fills its half; **b.** a look for each world, blocks and
    backgrounds; **c.** feedback on flips, steps, deaths and goals; **d.** menus.
  - Assets are generated by script or in Blender and listed in `CREDITS.md`; nothing is downloaded.
  - **Your answers (21 December 2026):** "The logo stays, everything else can be remade. The characters should
    still be the same, but with updated visuals". "Proper pixel art, but keep the light and dark theme".
    Choosing the two colours after finishing the game stays. On the look of stages 2 and 11: "Yes, every stage".
  - **Done when:** you like the screenshots of phase b on two stages, then every stage has it.
  - ✅ **Built (21 December 2026).**
    - **Framing:** every stage is centred and as large as its half allows (2, 1.5 or 1 times), and the camera
      stops at the edges of the bigger ones, turrets, keys and exits included (`stages/stage.gd`).
    - **The look:** a bright sky with pale marble for the platformer, a purple stone room at night for the
      grid. Solid blocks look solid and passable ones are dashed outlines; an arrow means a jump flips them,
      a cross a step. They keep the player's two colours. The characters breathe, walk and jump. Every
      picture is drawn by `tools/pixel_art.gd` into `assets/img/pixel/`, and put on a stage as it loads by
      `world/look/world_look.gd`, so a new stage gets it by itself.
    - **Effects:** blocks flash as they flip, dust under steps, jumps and landings, sparks from keys and
      doors, the exit draws the character in, and a death bursts over the loading screen, which now shows
      the two empty worlds instead of a grey panel.
    - **Menus:** the two worlds behind every menu, stone panels with gold for what is chosen, and on the main
      menu the two characters on blocks in the player's colours, which swap as the menu is used.
    - **The numbers:** 2,326 replayed states on 20 stages the same as before; about 10 ms more to load a
      stage, 49 ms on the first.
    - The next stage opens half a second after the last exit, so that exit is seen; the clock does not count it.
    - **Tests:** `framing_test.gd`, `look_test.gd`. Built by Opus 5.6 in the owner's session, and reviewed by an
      Opus agent at high effort: seven findings, all fixed.
    - **Try by hand:** play a few stages, die once, finish one, and use the main menu.
    - **For you to decide:** the menus' font.

### N19. The old pictures leave the game
- N19. **The old pictures leave the game (S).** Added 21 December 2026, from N13: the new art covers the old
  pictures as a stage loads, but they still ship with it, some with no known source (N11).
  - The scenes use the new pictures themselves, and the unused old files and their credits go. The two original
    characters are kept in the repo as the reference, out of the builds.
  - **Done when:** no build has a picture that is not drawn by the script, bar the logo and the tile set.
  - ✅ **Built (21 December 2026).** Nothing looks or plays differently; the editor now shows the new pictures too.
    - **Gone:** the old door, duck, key, skull, exit, traps and bullet, Godot's `icon.svg`, and the bullet's credit.
    - **Kept in `tools/reference/`, never shipped:** Makaai's `solo_alya`, `solo_yael` and `sprite_boss_3` (the two
      characters together).
    - **The numbers:** 2,326 replayed states the same as before.
    - **Tests:** two new in `look_test.gd` (every picture is drawn by the script, every piece uses it). Built by
      Opus 5.6 in the owner's session.

### N20. The characters have full animations
- N20. **The characters have full animations (M).** Added 21 December 2026, from the dashboard:
  "Make sure the new character sprites also have animations".
  - Before, each had five frames: two to breathe, two to walk, one in the air (N13).
  - **Done when:** everything a character does has a moving picture of its own.
  - ✅ **Built (22 December 2026).** Nineteen frames each, in Makaai's design as it was.
    - **Waiting:** they breathe, blink, and now and then beat their wing.
    - **Moving:** a six-frame walk on two legs with the hair swaying; on the grid each step is one foot, then the
      other. Jumping: the wing beats on the way up, opens at the top, and lifts with the hair on the way down; then
      a squash on landing. Into a wall, the dark one leans against it and winces.
    - **Ends:** a death throws the character up, hurt, and out of the world; at the exit they go in glad.
    - The main menu's two use them as well.
    - **How:** `tools/pixel_art.gd` takes each character apart (wing, hair, legs, eyes) and poses the parts from one
      table, `POSES`; `world/look/character_look.gd` picks the frame. The dark one's open wing is a new drawing.
    - **The numbers:** 2,326 replayed states, none different.
    - **Tests:** in `look_test.gd`: every action shows its frames, every frame is drawn, whole, and stands on the
      ground. Built by Opus 5.6 in the owner's session.
    - **Try by hand:** jump, walk, bump into a wall, die, finish a stage, and wait a few seconds.

### N14. Online multiplayer
- N14. **Online multiplayer (L).** Added 21 December 2026, from the dashboard:
  "Also add online multiplayer".
  - Co-op, one player in each world (**your answer, 21 December 2026:** "yes"), on the stages there are.
  - Modules: `wimi_net` (Steam and direct IP, on Steam's test AppID 480), and the `steam-online` skill.
    The host runs both worlds. Today the worlds talk through global signals and each character
    reads the keyboard directly, so input has to be split per player first.
  - **Your answers (21 December 2026):** online on Windows through Steam, with the web version staying
    single-player: "Fine". Two players on the same PC first: "yes".
  - Phases, to be split when it starts: **a.** two players on one PC; **b.** the same over a network;
    **c.** Steam lobbies and invites; **d.** disconnects, restarts and stage changes.
  - ✅ **Phase a built (22 December 2026): two players on one PC.** **Two players** on the main menu opens a join
    screen: whoever presses first takes the light world, the next one the dark world; they can swap. It works with
    two controllers, a controller and the keyboard, or both on the keyboard, on Windows and on the web.
    - With a controller each, A jumps and the grid takes the D-pad or either stick. Each device moves only its own
      world; either player can pause and restart. **One player** on the menu goes back.
    - An unplugged controller pauses the game and says whose it is; it plays on when plugged in again.
    - Any controller's stick now walks the menus, not only the first controller's.
    - **How:** `system/players.gd` (`Global.players`) gives each world `seat_*` actions tied to its player's device.
      Characters read `Global.players.action()`, which phase b can feed from the network. Module: `wimi_input`
      (the pad registry).
    - **The numbers:** one player is as before: 2,326 replayed states, none different.
    - **Tests:** `two_players_test.gd`, 17 tests, one finishing a stage on two controllers. Built by Opus 5.6 in the
      owner's session; an Opus review at high effort found ten problems, all fixed.
    - **Try by hand:** real controllers, one pulled out in the middle of a stage.
    - **Your answer (22 December 2026):** "Shared". Two players go on sharing the solo game's saved run.
  - Neither Steam nor direct IP runs in a browser: online play is for the Windows build (N15).
  - **Done when:** two PCs finish the game together.
  - ✅ **Phases b, c and d built (22 December 2026): online play.** **Play online** on the main menu opens a game for
    Steam friends or on the same network, or joins one: friends' games and games on the network are listed, and an
    address can be written. Both see who has which world; the host swaps them, and picks Continue, New game or a stage.
    - Either player can pause (the other sees who did) and restart. When one leaves, the other is told and is back on
      the online screen; the run is kept with the host, and goes on with Continue when the friend is back.
    - A guest's own saved run is never touched. Stages reached together open in the guest's game too.
    - An invite can be taken at any time, also in the middle of a game alone.
    - **How:** not the host running both worlds, as first planned: each PC runs its own player's character, so nobody
      waits for the network to jump, and tells what it did (`system/online/online_link.gd`). The other character is
      shown a few hundredths of a second behind. The host starts, restarts and ends stages (`online_stage.gd`,
      `online.gd`). `NetSession.PROTOCOL` must go up when a message, a rule or a stage changes. Port 47283.
    - Modules: `wimi_net` 1.10.0, GodotSteam 4.23.2, on Steam's test AppID 480. `wimi_grid` got `follow_step` (1.2.0).
    - **The numbers:** alone, 2,326 replayed states, none different.
    - **Tests:** `online_test.gd` (25), and `bash tests/two_games.sh [far|bad]`: two real copies of the game play a
      stage together over a simulated line, with up to 70 ms of delay each way, 3% loss and spikes, and end every part
      in the same state. An Opus review at high effort found seven problems, all fixed. Built by Opus 5.6.
    - **Not tested:** two PCs, and Steam itself between two accounts (lobby, invites, overlay).
    - **Try by hand:** two PCs, two Steam accounts: open, invite, play a stage, pause, leave, come back.

### N16. More stages

- <a id="n16"></a>N16. **More stages (L).** Added 21 December 2026, from your answer: "grow and sell".
  - 19 stages is a jam-sized game. **Your answers (21 December 2026):** "50" stages, and "Add new mechanics".
    The mechanics are proposed and tried in a stage each before the rest is built on them. The tests of N2
    grow to show that each new stage can be finished.
  - **Done when:** 50 stages are in, in an order that teaches one idea at a time.
  - ✅ **Built (22 December 2026).** 31 new stages among the 19 old ones, which are unchanged. Four new ideas, each first
    in an easy stage of its own:
    - **Plates and gates** (from stage 11): a gate is open only while somebody, or a crate, stands on its plate, often in the other world.
    - **Slow blocks** (from stage 21): they flip on every second or third jump or step; lights on them count down.
    - **Crates** (from stage 30): pushed on the grid, they move a platform in the light world, with whoever rides it.
    - **Gravity** (from stage 39): a tile on the grid turns the light world upside down each time it is stepped on.
    - Gems of the same colour and shape show what belongs together. Stage select shows ten to a row.
    - **How:** stages 21 to 51 (by file) are text maps in `stages/maps/` (see its README). `tools/build_stages.gd` writes their
      scenes and finds their shortest solution; with `--check` it also names any key, plate, crate or turning tile that
      could be ignored. None can. `NetSession.PROTOCOL` is 2: both players need this version.
    - **The numbers:** 7 to 33 moves to finish a new stage. The old stages: 2,326 replayed states, none different.
    - **Tests:** `new_stages_test.gd` plays every new stage to its end with a player's inputs; `mechanics_test.gd` covers each new
      rule, `online_test.gd` crates and gravity over the network. An Opus review at high effort found eight problems, all
      fixed: among them a platform that could crush its rider and two shortcuts. Built by Opus 5.6.
    - **Not covered:** nobody has played them yet, so how hard each feels, and the order, are a guess. The old 19 are opened by
      the tests, and only the first is played to its end. In about a dozen new stages some blocks never have to flip.
    - **Try by hand:** stages 11, 21, 30 and 39 without reading this first: is each new idea clear?
    - **For you to decide:** the order, and whether any stage is too hard or too easy.

### N21. No third-party sounds, music or tiles

- <a id="n21"></a>N21. **No third-party sounds, music or tiles (M).** Added 22 December 2026, from your answer on N11: "Remove all third
  party assets, beside's Makaai's".
  - Out: every sound effect, the four music tracks, the dungeon tileset and the jam's cards, with their credits.
  - In their place, sounds and simple music made by the game's own scripts. The music is a stand-in until you bring tracks.
  - Makaai's logo and characters stay. The other old pictures were yours ("They were mine") and left the game in N19.
  - The engine and GodotSteam (online play) stay: they are software the game runs on, and their credits stay with them.
  - **Done when:** nothing in the repo or a build was made by anyone but you, Makaai or the game's scripts, bar that software.
  - ✅ **Built (22 December 2026).** Ten new sound effects and four tunes, all made by scripts; everything from others is deleted.
    - **How:** `tools/bake_sounds.gd` writes `assets/sound/` from the recipes in `tools/sound_recipes.gd` and the notes in `tools/tunes.gd`.
      The old tileset was never seen in play; `tools/pixel_art.gd` draws its replacement, for the editor. Uses `wimi_audio` 1.8.0.
    - **The numbers:** tunes of 42 to 48 seconds; 8.1 MB of music in place of 13.8 MB, about 1.7 MB in a build. 2,326 replayed states, none different.
    - **Tests:** `sounds_test.gd` (sounds match their recipes, none silent or clipping, the menu loops, stage tunes end). 128 tests pass.
      Built by Opus 5.6, medium effort.
    - **Not checked:** nobody has listened to them. Jumps, steps, shots and music are quieter than before on purpose.
    - **Try by hand:** the menu for a minute, then a stage with a door, a gate and a death.
    - **For you to decide:** whether the sounds and tunes please you, and your own tracks (prompts in QUESTIONS.md).

### N22. The game in the most used Steam languages

- <a id="n22"></a>N22. **The game in the most used Steam languages (M).** Added 22 December 2026, from your answer on N9: "All most popular
  steam languages".
  - English, Simplified and Traditional Chinese, Russian, Spanish, Brazilian Portuguese, German, Japanese, French, Polish, Turkish
    and Korean. The game starts in the system's language, and Settings changes it.
  - **Done when:** every text shows, and fits, in all twelve.
  - ✅ **Built (22 December 2026).** Twelve languages: 172 texts, in English and eleven translations (`locale/*.po`). The game starts in
    the system's language; **Settings > General > Language** changes everything at once.
    - Settings has a General tab and a larger panel, the hints and online buttons are wider, and some online messages were reworded.
    - A browser has no Chinese, Japanese or Korean letters of its own, so the web build left those four out until N23 brought a font.
    - **How:** the English text is the key; `CLAUDE.md` says how to add or change one. Uses `wimi_l10n` 1.2.0 and `wimi_settings`' language row.
    - **Tests:** `language_test.gd` (12): no text is missed, every language has them all, choosing one is kept, no button's text is cut.
      Every screen was looked at in all twelve. Built by Opus 5.6, medium effort.
    - **Not checked:** no native speaker has read them. Letters on Linux, Steam Deck and macOS; Steam's own messages live.
    - **Try by hand:** change the language with a controller, and read the Portuguese.
    - **For you to decide:** wording. In Portuguese: "Visão lateral" and "Grade" for the two halves, "fase", "Trocar de mundo".

### N23. A pixel font for the menus

- <a id="n23"></a>N23. **A pixel font for the menus (S).** Added 22 December 2026, from your answer on N13: "Yes".
  - It has to be downloaded, so you pick it first (in QUESTIONS.md). It must cover the twelve languages of N22.
  - **Done when:** every menu and hint uses it, sharp at every window size, in every language.
  - **Your answer (22 December 2026):** "Fusion Pixel".
  - ✅ **Built (22 December 2026).** Every menu, hint and message is in Fusion Pixel, in all twelve languages, also in a browser: Chinese,
    Japanese and Korean are offered there now. Each of those has the font's own version, with the letter shapes its readers expect.
    - Texts are drawn at 12, 24, 36 or 48 so the pixels stay even; buttons grow with their words instead of shrinking them. The settings
      panel, the hints and the two-player cards are wider. Some Spanish control names are shorter.
    - **The numbers:** five font files, 36 MB in the repo, about 12 MB in a build.
    - **Licence:** SIL Open Font License 1.1. The game may be sold with it; its licence files go with every build, and the credits name it.
    - **Tests:** `language_test.gd` checks that the font has every letter of every language, that no size is uneven and that nothing is cut.
      Every screen was looked at in all twelve, and one at full HD. Built by Opus 5.6 in the owner's session.
    - **Try by hand:** the game at your own screen's size: at sizes that aren't a whole multiple, some strokes are one screen pixel thicker.

### N24. What an independent review found

- <a id="n24"></a>N24. **What an independent review found (S).** Added 22 December 2026, from a second reading of the code and of the eleven translations.
  - ✅ **Built (22 December 2026).**
    - **Address field, online:** Backspace deletes, and X, W and S can be typed. They ended the typing, and a second Backspace left the screen.
    - **Left trigger:** holding or slowly letting go of it restarts once. It could restart again and count a second death. Pause bound to a trigger too.
    - **Quit** on the main menu (not in a browser): in full screen a controller had no way out of the game.
    - **Pause:** Esc always pauses, and Start does when no button is bound to it, so a stage can always be left.
    - **Settings** are written half a second after a change: closing the browser's tab lost what was changed since Settings was opened.
    - **The ending** counts as soon as the last stage is over, even if the other player drops before the results.
    - **Online:** the host no longer believes a guest who says the host's own character arrived or took a key. No message changed.
    - **The colours** of a finished game sit side by side, so the menu fits; the picker shows only what has no English words.
    - **Texts:** about 190 reworded. Chinese no longer says 开房间 (slang for a hotel room), "Window mode" no longer names one of its own
      options, and "open the game" no longer sounds like starting the program in seven languages. In Portuguese an online game is a "partida".
    - **Modules:** `wimi_ui` 1.17.3 (the address field, shared back), `wimi_net` 1.13.0 (updated, nothing it adds is used).
    - **Tests:** eight new: restart, pause, menus, online, settings and `wimi_ui`. Only the suites this touches were run, the PC being busy.
      Found and built by Opus 5.6.
    - **Not checked:** nothing was looked at on screen, a real trigger, the colour picker in use, and the new texts by native speakers.
    - **Try by hand:** finish the game once and open a colour; hold the left trigger; type an address online.
