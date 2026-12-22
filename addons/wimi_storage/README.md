# wimi_storage

Crash-safe saving. Every write goes to `<path>.tmp` and is counted. The
current file is then renamed to `<path>.bak`, and the temp file into its
place. A game killed at any moment of a save keeps either the old file or the
new one, never a half-written one, and one of them always reads (between the
two renames, the old one as the backup). Reads fall back to the `.bak` when the file is
missing or corrupt. Every write is counted: a temp that came out shorter than
what was written (a disk that fills up says nothing at flush or close) never
replaces the file (`ERR_FILE_CANT_WRITE`, the temp removed). A save never takes
the file away without its temp to put in its place (two processes writing
through one temp), and temps left by saves
cut off more than ten minutes before (`stale_temp_seconds`) go as the file is
next written.

**A power cut** is not a killed game. Godot hands a file to the system, which
puts it on the disk some seconds later, so the file saved last may be found
damaged, empty or full of zeros. Its backup is the file of the save before,
never a copy made with the new one (since 1.9), so it is safe when that save
was longer ago than those seconds, and reads take it when the file fails.
JSON and ConfigFile notice a damaged file by themselves; `read_bytes` and
`read_text` need a `validator`. Not promised: the last save itself, two saves
within a few seconds of each other, and files written without a backup.

## WimiStorage (static)

```gdscript
WimiStorage.write_json("user://save_1.json", {"coins": 3})
var save := WimiStorage.read_json_dict("user://save_1.json")   # {} when none
WimiStorage.write_json(path, data, "\t", true, true, true)      # sorted keys, full-precision floats
WimiStorage.write_config("user://settings.cfg", config)
var config := WimiStorage.read_config("user://settings.cfg")    # empty ConfigFile when none
```

| Function | Purpose |
|---|---|
| `write_bytes(path, bytes, keep_backup, backup_max_bytes, temporary)` / `write_text(path, text, keep_backup, backup_max_bytes, temporary)` | Atomic write. The file replaced becomes the `.bak` only when non-empty and no bigger than `backup_max_bytes` (default 16 MiB: give more for files that grow past it, such as big maps). With `keep_backup` false and no `.bak` there, the old file is `.bak` only while the new one goes in. A file marked read-only is refused (`ERR_FILE_NO_PERMISSION`). `temporary` is the file written first, `<path>.tmp` when empty: a name per process (`<path>.tmp<pid>`) keeps two processes saving one file apart |
| `read_bytes(path, validator, max_bytes, backup_if_missing)` | File bytes, then `.bak` if missing, empty, too large or rejected by the optional byte validator; empty `PackedByteArray` if neither is usable (default limit: 16 MiB). With `backup_if_missing` false (every read takes it), a missing file reads its `.bak` only when a save of it was cut off (`cut_off`): a file the player or a sync deleted stays deleted |
| `read_text(path, validator, max_bytes, backup_if_missing)` | File text, or the backup's when the file fails `validator` |
| `write_json(path, data, indent, keep_backup, sort_keys, full_precision, backup_max_bytes, temporary)` / `read_json(path, max_bytes, backup_if_missing)` / `read_json_dict(path, max_bytes, backup_if_missing)` | JSON. A corrupt file never becomes the backup. `sort_keys` and `full_precision` (both off by default) are `JSON.stringify`'s own, for files that must stay byte for byte what a game already wrote. Reads parse each file once, quietly |
| `append_line(path, line)` | Adds a line to the end of a text log or a CSV, creating the file and its folder: what is there is never written again, a torn last line (a game killed mid-append) costs only itself, and an append that fails or comes out short is taken back. `line` may hold several lines (a new file's header and first row). No backup, no temp |
| `write_config(path, config, keep_backup, temporary, supported_version, complete)` / `read_config(path, max_bytes, backup_if_missing, complete)` / `read_config_or_null(path, use_backup, max_bytes, backup_if_missing, complete)` | ConfigFile, written byte for byte as `ConfigFile.save` writes it, and read back before it replaces the file: `ConfigFile.save` may say OK for a write that failed. A file that was cut short still parses (ConfigFile takes a file's end, even mid-line, for its end), so a file that doesn't end with a newline is read only when nothing whole is found (the backup first), and `complete` (`func(config) -> bool`: the last key its writer always writes is there) makes a file that fails it read like an unreadable one, so the good backup is read, and a cut file never becomes the backup |
| `newer_config(path, supported_version, section, key)` | Whether a ConfigFile says it was written by a newer build (`[meta] version` above `supported_version`). `write_config(..., supported_version)` refuses such a file: `ERR_FILE_UNRECOGNIZED`, nothing written |
| `process_temp(path)` | This process's own temp, `<path>.tmp<pid>`, for a file two processes may save at once |
| `temps_of(path)` / `cut_off(path)` | The temps beside a file (`.tmp`, any `.tmp<digits>`); whether there is one: a save was cut off |
| `drop_orphan_backup(path)` | Removes the `.bak` of a file that is gone with no save cut off, before it is written afresh |
| `exists(path)` | True if the file or its backup exists |
| `delete(path)` | Removes the file, `.bak` and every temp, so a deleted save can't come back |
| `list_files(dir, ext, backup_if_missing)` | Save slots, newest first. A save whose `.bak` is all that is left (cut off between the two renames) is listed as itself, and its path reads the backup; with `backup_if_missing` false only when a save of it was cut off |
| `new_path(dir, prefix, ext)` | A path that doesn't exist yet |
| `safe_file_name(text, max_length)` | A file name (no extension) out of any text a player or a stranger wrote: every script's letters stay, folder separators and what a system refuses become `_`, control and invisible characters go, a name Windows keeps for a device (`CON`, `nul.txt`) gets a `_` in front. Never a path. `""` when no letter or number is left: have a name ready for that |
| `free_path(dir, name, ext, limit)` | A path nobody uses for a file called `name`: `Casa.json`, then `Casa (2).json`. Minds case and a `.bak` left alone; `""` when `limit` (999) are taken |
| `carry_over(from, to, items, mark)` / `renamed_user_dir(folder_name)` | A renamed game's files, copied once from its old user folder (below) |

### A renamed game

Godot names `user://` after `application/config/name`, so a game that changes
its name starts in an empty folder. At startup, before anything reads a file:

```gdscript
var error := WimiStorage.carry_over(WimiStorage.renamed_user_dir("Old Name"), "user://", ["save.json", "replays"])
```

- The items are files and folders inside the old folder. A file brings its
  `.bak`; temps stay behind. The old folder is only read.
- A file already in the new folder is never replaced, nor given the old one's
  backup. Each copy is whole or not there.
- Done once: a mark (`.carried_over`) stays in the new folder, so a file the
  player deletes later stays deleted. It is written only when every copy
  worked; after an error (returned) the next start tries again.
- No old folder: `OK`, nothing written.
- Tests of the game give folders of their own for both, never the real ones.
- Copies carry the time they were made, so `list_files` can't tell which old
  save was the newest.

## WimiUserFiles (static)

Keeps whatever is run with `--script` (a test by hand, a balance simulation, a tool)
off the player's files, from inside the game:

```gdscript
var save := WimiStorage.read_json_dict(WimiUserFiles.path("user://save.json"))
```

In the game that is `user://save.json`. In a script run it is a copy in a folder of the
run's own in the system's temp folder, which goes as the run ends (or, killed, when the
next one starts; Windows). Games the run starts belong to it: `path()` is each one's own,
`shared_path()` one for all. `is_players()`, `is_script_run()`, `run_dir()`; and for two
instances on one machine `slot()` (`-- --save-slot=two`) with `slotted(path, slot)`.

## WimiJsonStore

A versioned document: `{"version": n, "data": {...}}`.

```gdscript
var progress := WimiJsonStore.new("user://progress.json", 2)
progress.migrate = func(data: Dictionary, from: int) -> Dictionary:
    if from < 2: data["stars"] = {}
    return data
progress.read()
progress.set_value("last_stage", "1-3")
progress.write()
```

- A file from a newer build is refused and marked `read_only`, so a downgrade
  can't overwrite it.
- A file that isn't such a document (it won't parse, or was cleared to `{}`)
  is read from its backup, and never becomes the backup.
- An empty path keeps everything in memory, which is handy in tests.

## WimiJsonLines (static)

An append-only log, one JSON value per line (JSON Lines): attempt
histories, match records, event logs that only grow. Each append writes one
line instead of rewriting the file.

```gdscript
WimiJsonLines.append("user://attempts.jsonl", {"word": word, "ok": ok})
var recent := WimiJsonLines.read("user://attempts.jsonl", 50)   # the newest 50, oldest first
```

| Function | Purpose |
|---|---|
| `append(path, entry)` | Adds one line, creating the file and its folder |
| `read(path, last)` | Every entry, or the newest `last`; `[]` when there is no file |

It appends through `WimiStorage.append_line`: a game killed mid-append leaves at
most a torn last line, and one that fails leaves the log as it was. `read` skips
lines that don't parse, and the next `append` starts a fresh line, so
nothing else is lost.

## WimiTopList

The best few results of each board (a level, a difficulty) on this machine, in one file (1.12):

```gdscript
var times := WimiTopList.new(WimiUserFiles.path("user://times.json"), "time_ms", true, 5)
var rank := times.add("level_3", {"time_ms": 61250, "name": "Ana"})   # 0: the best; -1: not on it
for entry in times.top("level_3"):
	print(entry["name"])
```

`rank_of(board, number)` asks without adding, `clear(board)`, `boards()`, `reload()`. `clean` is a
Callable that checks an entry read from the file; an empty path keeps the boards in memory.

## Tests

`tests/storage_editor_test.gd` opens a small project in a headless editor whose
plugin writes through all three classes (they are `@tool` scripts since 1.10: in
any other, the editor leaves static settings without a value, and every write
from a plugin took the disk for full).

`tests/storage_test.gd` covers a save killed at each step of being put in place (the `replace_step` test seam: what reads at that moment, and after), a file held open or read-only, a save left only as its backup, a disk that fills up (the `simulated_free_bytes` test seam cuts a write to what the pretend disk holds, without any error), a config from a newer build that is never overwritten, a config cut short (mid-line, or between two lines with `complete`) that reads the backup, the backup fallback, corrupt files, delete,
slot listing, lines appended to a text file (a torn last line, a full disk), a renamed game's files carried over (once, never over a file there, the old folder untouched, tried again after a full disk), sorted and full-precision JSON (byte for byte), the backup's size
limit (a file past 16 MiB), a temp file of its own, a config written byte for
byte as ConfigFile.save writes it, migration and
the newer-version refusal. `tests/json_lines_test.gd`
covers append order, reading the newest entries and a torn last line.

`tests/user_files_test.gd` runs a small project for real, as the game and with
`--script`: the player's paths in the one, a folder of the run's own in the
other, shared with the game it starts and gone at the end; and which folders of
earlier runs are taken away.
