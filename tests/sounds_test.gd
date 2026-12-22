extends "res://tests/game_case.gd"
## The sounds and the music: made by the game's own scripts, up to date, and used as they should be.

const Effects := preload("res://tools/sound_recipes.gd")
const Tunes := preload("res://tools/tunes.gd")
const Bake := preload("res://tools/bake_sounds.gd")
const MENU_MUSIC := "res://system/audio/audioMainMenu.tscn"
const STAGE_MUSIC := "res://system/audio/audio_in_game.tscn"
## Words from the names of the files by others that were here before.
const GONE: Array[String] = ["/jump_", "platformer_jumping", "mutantdie", "Key Jiggle", "8bit", "beauty_of_chaos", "puzzle-1", "main_menu/",
	"dungeon_tiles", "wild_jam"]


func test_every_sound_is_as_its_recipe_says() -> void:
	check_eq(WimiSynth.stale_bakes(Effects.all(), Bake.OUT), PackedStringArray(), "effects: run tools/bake_sounds.gd")
	var stale: Array[String] = []
	for name in WimiSynth.stale_bakes(Tunes.all(), Bake.MUSIC):
		if not Bake.replaced(name):
			stale.append(name)
	check_eq(stale, [] as Array[String], "music: run tools/bake_sounds.gd")


func test_every_sound_file_is_made_here_and_used() -> void:
	var used := _used()
	for folder: Array in [[Bake.OUT, Effects.all()], [Bake.MUSIC, Tunes.all()]]:
		for file in DirAccess.get_files_at(folder[0]):
			if file.get_extension() == "wav":
				check((folder[1] as Dictionary).has(file.get_basename()), file + " has a recipe")
				check(used.has(str(folder[0]).path_join(file)) or Bake.replaced(file.get_basename()), file + " is heard somewhere")


func test_every_sound_the_game_uses_is_there() -> void:
	var used := _used()
	check(used.size() >= 14, "%d sounds" % used.size())
	for path: String in used:
		check(load(path) is AudioStream, "%s, in %s" % [path, used[path]])


func test_none_is_silent_or_clips() -> void:
	for path: String in _used():
		if path.get_extension() != "wav":
			continue
		var level := WimiSynth.analyze(AudioStreamWAV.load_from_file(path))
		check_eq(int(level["clipped"]), 0, path + ": no clipping")
		check(float(level["peak_db"]) < -0.9 and float(level["loudness_db"]) > -30.0, "%s: %.1f dB, peak %.1f" % [path, level["loudness_db"], level["peak_db"]])


func test_the_menu_music_goes_round_and_a_stage_track_ends() -> void:
	var menu: AudioStreamPlayer = (load(MENU_MUSIC) as PackedScene).instantiate()
	check(_loops(menu.stream), "the menu's loops: tick Loop where it is imported")
	menu.free()
	var stage: AudioStreamPlayer = (load(STAGE_MUSIC) as PackedScene).instantiate()
	var tracks: AudioStreamRandomizer = stage.stream
	check_eq(tracks.streams_count, 3, "three tracks")
	for i in tracks.streams_count:
		check(not _loops(tracks.get_stream(i)), "track %d ends, so another can follow" % (i + 1))
	check(stage.finished.is_connected(Callable(stage, "_on_finished")), "and one does")
	stage.free()


func test_the_menu_tune_wraps_without_a_click() -> void:
	if Bake.replaced("menu"):
		return
	var held: AudioStreamWAV = load(Bake.MUSIC + "/menu.wav")
	var samples := WimiSynth.decode_wav(AudioStreamWAV.load_from_file(Bake.MUSIC + "/menu.wav"))
	var end := samples.size() - WimiSynth.WRAP_GUARD
	check_eq(held.loop_end, end, "imported to turn where the tune does")
	var step := 0.0
	for i in range(end - 2000, end - 1):
		step = maxf(step, absf(samples[i + 1] - samples[i]))
	check(absf(samples[0] - samples[end - 1]) <= step * 1.5, "from its last sample to its first is a step like any other")


func test_the_tunes_are_written_in_whole_bars() -> void:
	check_near(Tunes.pitch("A4"), 440.0, 0.001, "A4")
	check_near(Tunes.pitch("C4"), 261.626, 0.01, "C4")
	check_near(Tunes.pitch("Bb3"), 233.082, 0.01, "Bb3")
	var tunes := Tunes.all()
	for name: String in tunes:
		var tune: Dictionary = tunes[name]
		var bars := str(tune["chords"]).split(" ").size()
		check(Tunes.seconds(tune) >= 30.0 and Tunes.seconds(tune) <= 60.0, name + ": 30 to 60 s")
		for track: Dictionary in tune["tracks"]:
			if track.has("notes"):
				var long := 0
				for word in str(track["notes"]).split(" ", false):
					long += int(word.split(":")[1])
				check_eq(long, bars * 8, "%s: the %s's line is as long as its chords" % [name, track["voice"]])


func test_nothing_names_a_file_that_was_somebody_elses() -> void:
	for file in _texts("res://"):
		var text := FileAccess.get_file_as_string(file)
		for line in text.split("\n"):
			if line.contains("res://assets/") or line.contains("exclude_filter"):
				for word in GONE:
					check(not line.contains(word), "%s: %s" % [file, line.strip_edges()])


func _loops(stream: AudioStream) -> bool:
	if stream is AudioStreamWAV:
		return (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED
	return bool(stream.get("loop"))


## Every sound file a scene or script names, and one that does.
func _used() -> Dictionary:
	var found := {}
	var named := RegEx.create_from_string("\"(res://assets/sound/[^\"]+\\.(wav|mp3|ogg))\"")
	for file in _texts("res://"):
		for hit in named.search_all(FileAccess.get_file_as_string(file)):
			found[hit.get_string(1)] = file
	return found


## The game's scenes, scripts and settings; not the addons', the tests' or build/.
func _texts(folder: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() in ["tscn", "gd", "tres", "cfg", "godot"]:
			found.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		if not inner in ["addons", "tests", "build", "docs"] and not inner.begins_with("."):
			found.append_array(_texts(folder.path_join(inner)))
	return found
