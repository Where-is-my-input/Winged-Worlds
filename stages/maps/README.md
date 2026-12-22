# Stages drawn as maps

Stages 21 to 51 are text files here. To change one, or add one:

1. Edit or add `stage_N.txt`. Delete what follows `solution:` when the way through changed. The letters are
   listed in `tools/stage_map.gd`.
2. Make its scenes, and its shortest solution, from Git Bash:

   ```
   "/g/SteamLibrary/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe" --headless --path . \
       --log-file build/stages.log --script res://tools/build_stages.gd -- stage_N
   ```

   With no stage named it makes them all. `--solve` solves again where a solution is written.
3. A new stage is also one line in `system/stages.gd`. Raise `NetSession.PROTOCOL` for any change here.
4. `bash addons/wimi_test/run_tests.sh --test=new_stages` plays every written solution in the real game.

The scenes (`stage_N.tscn`, `platformer_stage_N.tscn`, `topdown_stage_N.tscn`) are written over each time: change the map, not them.

How far the light character gets: one tile up, two or three across, and it needs a whole tile of head room. A
platform lies along the top of its tile, so it is reached from the same row, and not walked under.
