extends SceneTree
## Makes the game's sounds: the effects of tools/sound_recipes.gd into assets/sound/, and the
## tunes of tools/tunes.gd into assets/sound/music/. Run it after changing either, then --import:
##   godot --headless --path . --log-file build/sounds.log --script res://tools/bake_sounds.gd
## `-- effects` or `-- music` makes only those. A tune with an .mp3 or .ogg of its name beside it
## is not made: the owner's own track is in.

const Effects := preload("res://tools/sound_recipes.gd")
const Tunes := preload("res://tools/tunes.gd")
const OUT := "res://assets/sound"
const MUSIC := OUT + "/music"


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(MUSIC)
	if not "music" in only:
		for row in WimiSynth.bake(Effects.all(), OUT):
			print("%-14s %5.2f s  peak %6.1f dB  loudest 50 ms %6.1f dB  %s" % [row["name"], row["seconds"], row["peak_db"], row["loudness_db"], error_string(row["error"])])
	if not "effects" in only:
		_bake_music()
	quit()


## As WimiSynth.bake() does: a file each, one that loops with the guard frames past its end, and
## `baked.cfg` for stale_bakes(). bake() itself would hold every note in a buffer as long as the tune.
func _bake_music() -> void:
	var manifest := ConfigFile.new()
	manifest.set_value("baked", "engine_version", WimiSynth.ENGINE_VERSION)
	var tunes := Tunes.all()
	for name: String in tunes:
		if replaced(name):
			continue
		var tune: Dictionary = tunes[name]
		var wav := WimiSynth.to_wav(Tunes.play(tune), Tunes.RATE, bool(tune["loops"]))
		var error := wav.save_to_wav(MUSIC.path_join(name + ".wav"))
		manifest.set_value("fingerprints", name, WimiSynth.fingerprint(tune))
		print("%-14s %5.2f s  loop end %d  %s" % [name, wav.get_length(), wav.loop_end, error_string(error)])
	manifest.save(MUSIC.path_join(WimiSynth.BAKED))


## Whether a track that somebody made stands in the place of the tune `name`.
static func replaced(name: String) -> bool:
	return FileAccess.file_exists(MUSIC.path_join(name + ".mp3")) or FileAccess.file_exists(MUSIC.path_join(name + ".ogg"))
