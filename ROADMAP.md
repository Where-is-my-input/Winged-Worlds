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
- N25 (S) - a licences page, and only what the game needs in the builds

**Tier B**

**Tier C**

**Tier D**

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

**Added 21 December 2026, from the dashboard:** N20, full animations for the two characters (C). You picked N14 to go first.

**Added 22 December 2026, from your answers:** N21, N22 and N23. Two players keep sharing the solo game's run, as it is.

**Added 22 December 2026, from a review:** N24 (built the same day) and N25, both in A: the game is to be sold, and licences come first.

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

- <a id="n21"></a>N21. No third-party sounds, music or tiles. ✅ Built 22 December 2026 ([notes](docs/roadmap-built.md#n21-no-third-party-sounds-music-or-tiles)).

- <a id="n24"></a>N24. What an independent review found. ✅ Built 22 December 2026 ([notes](docs/roadmap-built.md#n24-what-an-independent-review-found)).
- <a id="n25"></a>N25. **A licences page, and only what the game needs in the builds (S).** Added 22 December 2026, from the review of N24.
  - GodotSteam and Godot are under the MIT licence, which asks for its notice to go with every copy. The Windows build leaves
    `addons/godotsteam/license.md` out, and the font's licences are inside the pack, where no player can read them.
  - A Licences page opened from the credits, scrolled with a pad, on `WimiLicences` (in `wimi_ui`): Godot, GodotSteam, the font and
    the three it is made from. `license.md` joins the Windows preset's `include_filter`.
  - `system/debu*.tscn` and `stage_1` with its two halves leave both builds (`exclude_filter`).
  - Not built with N24: it has to be checked in an exported build, and the PC was too busy for one.
  - **Done when:** a player can read every licence in both builds, and no debug scene is in them.

#### B. Small improvements
- <a id="n8"></a>N8. Progress and colours are kept between sessions. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n8-progress-and-colours-are-kept-between-sessions)).
- <a id="n9"></a>N9. The settings menu. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n9-the-settings-menu)).
- <a id="n10"></a>N10. The left stick moves the platformer, and controls can be changed. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n10-the-left-stick-moves-the-platformer-and-controls-can-be-changed)).
- <a id="n12"></a>N12. Stages from one list, on the current tile map node. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n12-stages-from-one-list-on-the-current-tile-map-node)).
- <a id="n17"></a>N17. Stages open as they are reached. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n17-stages-open-as-they-are-reached)).
- <a id="n18"></a>N18. The clock stops only while loading. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n18-the-clock-stops-only-while-loading)).

- <a id="n22"></a>N22. The game in the most used Steam languages. ✅ Built 22 December 2026 ([notes](docs/roadmap-built.md#n22-the-game-in-the-most-used-steam-languages)).

#### C. Bigger improvements
- <a id="n13"></a>N13. A better-looking game. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n13-a-better-looking-game)).
- N19. The old pictures leave the game. ✅ Built 21 December 2026 ([notes](docs/roadmap-built.md#n19-the-old-pictures-leave-the-game)).

- N20. The characters have full animations. ✅ Built 22 December 2026 ([notes](docs/roadmap-built.md#n20-the-characters-have-full-animations)).

- <a id="n23"></a>N23. A pixel font for the menus. ✅ Built 22 December 2026 ([notes](docs/roadmap-built.md#n23-a-pixel-font-for-the-menus)).

#### D. New features (last)
- N14. Online multiplayer. ✅ Built 22 December 2026 ([notes](docs/roadmap-built.md#n14-online-multiplayer)).

- N16. More stages. ✅ Built 22 December 2026 ([notes](docs/roadmap-built.md#n16-more-stages)).

#### E. Lower priority for now

### Loose ends
Bugs and gaps found while building something else, not fixed on the way.

- `system/debug.tscn` and the `debug_*` scenes can't be reached from the game any more.
- A tap on the grid shorter than one physics frame (1/60 s) is lost: `CharacterBody2D.gd` only reads what is held.
- Most of the scripts in `world/` are untyped; type them as items touch them.
- `CLAUDE.md`, "Shared modules", does not name `wimi_net` and GodotSteam, which online play is built on.
- Spanish is one text for Spain and Latin America ("mando", "ratón"); Steam lists the two apart.

## Later
Ideas outside the queue, not to be started until you say so.
