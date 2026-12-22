# Waiting on you

The questions for the owner from [ROADMAP.md](ROADMAP.md), each linked to its item, in the
roadmap's order. Answer after a question, here. Each answer becomes an item in the roadmap (or a
note that it's kept as it is), and its question comes off this list.

**This file is the owner's to edit.** Claude never writes to it while it has changes not yet
committed: the questions of items landed meanwhile wait, and are added once your answers are
taken in. So save, then say so.

**Tier A**
- [N11](docs/roadmap-built.md#n11-credits-complete-with-licences) (what the game can be sold with). One thing only you can settle:
  - Makaai's characters and logo stay, as you said. Has Makaai agreed to them being in a game that is sold?
- [N21](docs/roadmap-built.md#n21-no-third-party-sounds-music-or-tiles) (the menu music). Do you want to make this track in Suno? It plays on the main menu, stage select and settings, and
  loops, about 1:30. It should feel calm and a little mysterious: two worlds waiting. It replaces a simple tune made by a script. Save it as
  `assets/sound/music/menu.mp3`.
  - Prompt: `instrumental chiptune, calm and mysterious, 80 bpm, minor key with a hopeful lift, music box lead over soft square-wave pads, gentle triangle bass, light bells answering a dark low melody, seamless loop, no vocals, no drums`
- [N21](docs/roadmap-built.md#n21-no-third-party-sounds-music-or-tiles) (stage music, first track). Do you want to make this track in Suno? It plays in the stages, by turns with the other two
  (it plays to its end, then another follows), about 2 minutes. It should help thinking: light, curious, never tiring. It replaces a simple tune made by a script. Save it as
  `assets/sound/music/stage_1.mp3`.
  - Prompt: `instrumental chiptune puzzle game music, light and curious, 100 bpm, plucky square-wave arpeggios, soft triangle bass, airy sky feeling, minimal percussion, simple memorable melody, gentle ending, no vocals`
- [N21](docs/roadmap-built.md#n21-no-third-party-sounds-music-or-tiles) (stage music, second track). Do you want to make this track in Suno? It plays in the stages, by turns with the other two
  (it plays to its end, then another follows), about 2 minutes. It is the dark world's side: deep and starry, tense but not scary. It replaces a simple tune made by a script.
  Save it as `assets/sound/music/stage_2.mp3`.
  - Prompt: `instrumental chiptune puzzle game music, dark and starry, 90 bpm, minor key, low pulsing square bass, sparse echoing bells, slow mysterious melody, dungeon at night, subtle percussion, gentle ending, no vocals`
- [N21](docs/roadmap-built.md#n21-no-third-party-sounds-music-or-tiles) (stage music, third track). Do you want to make this track in Suno? It plays in the stages, by turns with the other two
  (it plays to its end, then another follows), about 2 minutes. It is both worlds together: a bright tune and a dark one answering each other. It replaces a simple tune made by
  a script. Save it as `assets/sound/music/stage_3.mp3`.
  - Prompt: `instrumental chiptune puzzle game music, two melodies in dialogue, one bright and high, one dark and low, 110 bpm, call and response, square and triangle waves, playful but focused, light drums, gentle ending, no vocals`

- [N21](docs/roadmap-built.md#n21-no-third-party-sounds-music-or-tiles) (the new sounds). One choice:
  - Nobody has listened to them yet. Is any sound or tune in the game too loud, too quiet or unpleasant? They are in [assets/sound](assets/sound), for example [the menu tune](assets/sound/music/menu.wav), [a jump](assets/sound/light_jump_1.wav), [a step](assets/sound/dark_step_1.wav) and [dying](assets/sound/death.wav).
    - **Claude's choice (22 December 2026):** keep them all as they are: nothing can be judged without ears, and each group has its own volume in Settings. When playtesting, listen for a jump or a step that tires after a few minutes, and for dying being louder than the rest.

**Tier B**
- [N22](docs/roadmap-built.md#n22-the-game-in-the-most-used-steam-languages) (the twelve languages). Two choices:
  - Is the Portuguese as you would write it? The two halves are "Visão lateral" and "Grade", a stage is "fase", and swapping is "Trocar de mundo".
    - **Claude's choice (22 December 2026):** "Visão lateral", "fase" and "Trocar de mundo" stay. "Grade" became "Visão de cima": alone on a label it reads as bars or a timetable. An online game is now a "partida" ("abrir o jogo" sounded like starting the program), and the grid's moves are "Passo à esquerda" and so on. Look at Settings > Controls and at the online menu.
  - Do you know native speakers who could read the others before the game is sold? Nobody has yet.
    - **Claude's choice (22 December 2026):** each language had a second read by a fresh agent, and about 190 texts were reworded across the eleven. It is still a machine's read, so the question of native speakers stays yours. Spanish is one text for Spain and Latin America, with Spain's "mando" and "ratón".

**Tier D**
- [N14](docs/roadmap-built.md#n14-online-multiplayer) (online play). Two choices:
  - A real test needs two PCs with two Steam accounts. Can you try it with a friend?
  - Until the game has a Steam AppID of its own, friends see "Spacewar" while it is open. Do you want one (Steam charges a fee per game) before showing online play to others?
- [N16](docs/roadmap-built.md#n16-more-stages) (50 stages). One choice:
  - Is any of the new stages too hard, too easy or in the wrong place? Nobody has played them yet. Say the number stage select shows.
    - **Claude's choice (22 December 2026):** the order stays. By the shortest solutions it climbs from about 8 moves to about 20, and each new idea starts in a short stage. The one that stands out is stage 37, with 31 moves between shorter ones: play it first, and if it is a wall it can move to after stage 44.
