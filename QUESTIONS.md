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

**Tier B**
- [N22](docs/roadmap-built.md#n22-the-game-in-the-most-used-steam-languages) (the twelve languages). Two choices:
  - Is the Portuguese as you would write it? The two halves are "Visão lateral" and "Grade", a stage is "fase", and swapping is "Trocar de mundo".
  - Do you know native speakers who could read the others before the game is sold? Nobody has yet.

**Tier C**
- [N23](ROADMAP.md#n23) (the menus' pixel font). Which one may I download? All three are free to sell with under the SIL Open Font License 1.1:
  - **Fusion Pixel 12px, proportional** (TakWolf, github.com/TakWolf/fusion-pixel-font, the 51 MB `ttf` zip). My pick: one look for all twelve languages, Chinese, Japanese and Korean included. Only the languages' own files would go in the game.
  - **Pixelify Sans** (Google Fonts): rounder and more playful, but it has no Chinese, Japanese or Korean, so those would need Fusion Pixel beside it.
  - **Galmuri** (quiple, github.com/quiple/galmuri, a 20 MB zip): made for Korean first; the other languages would need checking.

**Tier D**
- [N14](docs/roadmap-built.md#n14-online-multiplayer) (online play). Two choices:
  - A real test needs two PCs with two Steam accounts. Can you try it with a friend?
  - Until the game has a Steam AppID of its own, friends see "Spacewar" while it is open. Do you want one (Steam charges a fee per game) before showing online play to others?
- [N16](docs/roadmap-built.md#n16-more-stages) (50 stages). One choice:
  - Is any of the new stages too hard, too easy or in the wrong place? Nobody has played them yet. Say the number stage select shows.
