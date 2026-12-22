# Credits

Every file in the game that someone made, and what it may be used for. Checked on 22 December 2026:
nothing here was made by anyone but Ikkisoad, Makaai and the game's own scripts, bar the software
the game runs on.

Code: Ikkisoad. Art: Makaai.

## Software by others

| Part | Work | Author | Licence | Source |
|---|---|---|---|---|
| Engine and its default font | Godot Engine | its contributors | MIT, font under its own licence | https://godotengine.org/license |
| Steam online play | `addons/godotsteam/`: GodotSteam GDExtension 4.23.2, with the Steamworks SDK's redistributable libraries | GP Garcia, Chris Ridenour and contributors; Valve | MIT (`addons/godotsteam/license.md`); the Steamworks files under Valve's SDK terms | https://godotsteam.com |

## Made for the game

| File | Work | Made with |
|---|---|---|
| `assets/img/pixel/` `light_wall`, `dark_wall`, `dark_floor`, `sky`, `night`, `spikes`, `door`, `door_tall`, `key`, `goal`, `turret`, `charge`, `bullet`, `moon`, `duck`, `gate`, `plate`, `plate_side`, `crate`, `twin`, `ledge`, `turn_tile`, `map_tiles` | The new pixel art | Drawn by `tools/pixel_art.gd` |
| `assets/img/pixel/` `alya`, `yael` | The two characters, redrawn as pixel art from Makaai's `solo_alya` and `solo_yael` (kept in `tools/reference/`, never shipped; their agreement covers these too, see below) | Drawn by `tools/pixel_art.gd` |
| `assets/sound/` `light_jump_1`, `light_jump_2`, `light_jump_3`, `dark_step_1`, `dark_step_2`, `dark_step_3`, `death`, `door`, `gate`, `shot` | The sound effects | Made by `tools/bake_sounds.gd` from `tools/sound_recipes.gd` (`baked.cfg` says from which version) |
| `assets/sound/music/` `menu`, `stage_1`, `stage_2`, `stage_3` | The music, simple tunes until Ikkisoad's own tracks are in | Made by `tools/bake_sounds.gd` from the notes in `tools/tunes.gd` |

## Not settled: must be before the game is sold

| File | What is missing |
|---|---|
| `assets/img/logo/`, and the characters in `assets/img/pixel/` | Makaai's logo, and characters redrawn from theirs: needs their agreement to sell the game with them. |
