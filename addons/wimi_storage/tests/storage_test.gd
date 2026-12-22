extends WimiTestCase


func test_read_bytes_round_trip_and_fallback() -> void:
	var path := temp_dir().path_join("binary.save")
	var first := PackedByteArray([0, 255, 128, 1])
	var latest := PackedByteArray([0, 254, 127, 2])
	check(WimiStorage.read_bytes(path).is_empty(), "missing bytes return empty")
	check_eq(WimiStorage.write_bytes(path, first), OK, "write binary")
	check_eq(WimiStorage.write_bytes(path, latest), OK, "replace binary")
	check_eq(WimiStorage.read_bytes(path), latest, "binary bytes survive unchanged")
	var accepts_first := func(bytes: PackedByteArray) -> bool: return bytes == first
	check_eq(WimiStorage.read_bytes(path, accepts_first), first, "validator rejects primary, accepts backup")
	check(WimiStorage.read_bytes(path, func(_bytes: PackedByteArray) -> bool: return false).is_empty(),
			"both rejected return empty")
	for bad: PackedByteArray in [PackedByteArray(), PackedByteArray([1, 2, 3, 4, 5])]:
		WimiStorage.write_bytes(path, bad, false)
		check_eq(WimiStorage.read_bytes(path, Callable(), 4), first, "empty or oversized primary uses backup")
	DirAccess.remove_absolute(path)
	check_eq(WimiStorage.read_bytes(path), first, "missing primary uses backup")
	check(WimiStorage.read_bytes(path, Callable(), 3).is_empty(), "oversized backup is rejected too")
	WimiStorage.delete(path)
	WimiStorage.write_bytes(path, PackedByteArray(), false)
	check(WimiStorage.read_bytes(path).is_empty(), "empty primary alone returns empty")


func test_json_round_trip_and_backup() -> void:
	var path := temp_dir().path_join("save.json")
	check_eq(WimiStorage.write_json(path, {"coins": 1}), OK, "first write")
	check_eq(WimiStorage.write_json(path, {"coins": 2}), OK, "second write")
	check_eq(WimiStorage.read_json_dict(path).get("coins"), 2.0, "reads the latest")
	check(FileAccess.file_exists(path + ".bak"), "the previous file is kept as .bak")
	check(not FileAccess.file_exists(path + ".tmp"), "no temp file is left")
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".bak"))
	check_eq((backup as Dictionary).get("coins"), 1.0, "the backup holds the previous contents")


func test_corrupt_file_falls_back_to_backup() -> void:
	var path := temp_dir().path_join("corrupt.json")
	WimiStorage.write_json(path, {"level": 3})
	WimiStorage.write_json(path, {"level": 4})
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	check_eq(WimiStorage.read_json_dict(path).get("level"), 3.0, "a corrupt file reads its backup")
	# Writing again must not replace the good backup with the corrupt file.
	WimiStorage.write_json(path, {"level": 5})
	check_eq(WimiStorage.read_json_dict(path).get("level"), 5.0, "the new save reads back")
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".bak"))
	check(backup is Dictionary and (backup as Dictionary).get("level") == 3.0, "the corrupt file never became the backup")


func test_json_sorted_and_full_precision() -> void:
	# Keys out of order, floats whose short form is not their exact value, and
	# text that is more than ASCII: everything the two options change.
	var data := {"zeta": 0.1 + 0.2, "alpha": [1.0 / 3.0, 2, PI], "name": "Kavelör", "mid": {"y": 1e-7, "b": 123456.789012345}}
	var path := temp_dir().path_join("exact.json")
	check_eq(WimiStorage.write_json(path, data, "\t"), OK, "default write")
	var default_bytes := FileAccess.get_file_as_bytes(path)
	check_eq(default_bytes, JSON.stringify(data, "\t", false).to_utf8_buffer(), "the default writes what it always wrote")
	check_eq(WimiStorage.write_json(path, data), OK, "compact default write")
	check_eq(FileAccess.get_file_as_bytes(path), JSON.stringify(data, "", false).to_utf8_buffer(), "and compact without an indent, as always")
	check_eq(WimiStorage.write_json(path, data, "\t", true, true, true), OK, "sorted, full-precision write")
	var exact_bytes := FileAccess.get_file_as_bytes(path)
	check_eq(exact_bytes, JSON.stringify(data, "\t", true, true).to_utf8_buffer(),
			"with both options, byte for byte what JSON.stringify(data, indent, true, true) writes")
	check(exact_bytes != default_bytes, "and the options really change the file")
	var read: Dictionary = WimiStorage.read_json_dict(path)
	check_eq(read.get("zeta"), 0.1 + 0.2, "a full-precision float reads back exactly")
	check_eq(read.keys()[0], "alpha", "keys come out sorted")
	check_eq(WimiStorage.write_json(path, data, "\t", true, true, false), OK, "sorted only")
	check_eq(FileAccess.get_file_as_bytes(path), JSON.stringify(data, "\t", true, false).to_utf8_buffer(), "each option works on its own: sorting")
	check_eq(WimiStorage.write_json(path, data, "\t", true, false, true), OK, "full precision only")
	check_eq(FileAccess.get_file_as_bytes(path), JSON.stringify(data, "\t", false, true).to_utf8_buffer(), "and full precision")
	check(FileAccess.file_exists(path + ".bak"), "the options leave the backup as it was")


func test_missing_file() -> void:
	var path := temp_dir().path_join("nothing.json")
	check(WimiStorage.read_json(path) == null, "missing JSON reads null")
	check(WimiStorage.read_json_dict(path).is_empty(), "missing JSON dict reads {}")
	check(WimiStorage.read_config(path).get_sections().is_empty(), "missing config reads empty")
	check(not WimiStorage.exists(path), "exists() is false")


func test_config_round_trip() -> void:
	var path := temp_dir().path_join("settings.cfg")
	var config := ConfigFile.new()
	config.set_value("audio", "master", 0.5)
	check_eq(WimiStorage.write_config(path, config), OK, "config write")
	check_eq(WimiStorage.read_config(path).get_value("audio", "master"), 0.5, "config read")


func test_delete_removes_backup_too() -> void:
	var path := temp_dir().path_join("gone.json")
	WimiStorage.write_json(path, {"a": 1})
	WimiStorage.write_json(path, {"a": 2})
	WimiStorage.delete(path)
	check(not WimiStorage.exists(path), "neither file nor backup remain")
	check(WimiStorage.read_json(path) == null, "a deleted save cannot come back")


func test_list_and_new_path() -> void:
	var dir := temp_dir().path_join("slots")
	var first := WimiStorage.new_path(dir, "slot")
	check(first.ends_with("slot_1.json"), "first new path is slot_1")
	WimiStorage.write_json(first, {})
	check(WimiStorage.new_path(dir, "slot").ends_with("slot_2.json"), "next new path skips existing")
	var listed := WimiStorage.list_files(dir)
	check_eq(listed.size(), 1, "list_files ignores .bak/.tmp")
	check_eq(listed[0]["name"], "slot_1", "list_files names the slot")


func test_json_store_versions() -> void:
	var path := temp_dir().path_join("progress.json")
	var v1 := WimiJsonStore.new(path, 1)
	check(v1.read(), "loading a missing file is fine")
	v1.set_value("stage", "a")
	check(v1.write(), "v1 saves")
	var v2 := WimiJsonStore.new(path, 2)
	v2.migrate = func(data: Dictionary, from: int) -> Dictionary:
		if from < 2:
			data["stars"] = 0
		return data
	check(v2.read(), "v2 loads a v1 file")
	check_eq(v2.get_value("stars"), 0, "migration ran")
	check_eq(v2.get_value("stage"), "a", "old data survives migration")
	v2.write()
	var old := WimiJsonStore.new(path, 1)
	check(not old.read(), "an older build refuses a newer file")
	check(old.read_only, "and marks itself read-only")
	check(not old.write(), "so it never overwrites the newer file")
	check_eq(WimiJsonStore.new(path, 2).read(), true, "the newer file is intact")


func test_json_store_in_memory() -> void:
	var store := WimiJsonStore.new("", 1)
	store.set_value("x", 1)
	check(store.write(), "an empty path saves to nowhere")
	check(store.read(), "and loads nothing")
	check(store.data.is_empty(), "read() resets data")


func test_backup_size_limit() -> void:
	# A file past the default limit (a big map) becomes the backup only when
	# the write gives a limit that fits it.
	var path := temp_dir().path_join("big.json")
	var big := "\"" + "x".repeat(WimiStorage.DEFAULT_MAX_BYTES + 16) + "\""
	check_eq(WimiStorage.write_text(path, "\"first\""), OK, "a small first write")
	check_eq(WimiStorage.write_text(path, big), OK, "a write past the default limit")
	check_eq(WimiStorage.write_text(path, "\"third\""), OK, "written over with the default limit")
	check_eq(FileAccess.get_file_as_string(path + ".bak"), "\"first\"",
			"by default a file past the limit never becomes the backup: the one before it stays")
	check_eq(WimiStorage.write_text(path, big), OK, "past the default limit again")
	check_eq(WimiStorage.write_text(path, "\"fifth\"", true, big.length()), OK, "written over with a limit that fits it")
	var backup := FileAccess.open(path + ".bak", FileAccess.READ)
	check_eq(backup.get_length(), big.length(), "with a limit that fits, the big file is the backup")
	backup.close()
	check_eq(WimiStorage.read_text(path + ".bak", Callable(), big.length()).length(), big.length(),
			"and reads back whole with that limit")
	# write_json's check that the file still parses takes the limit too.
	var small := temp_dir().path_join("small.json")
	WimiStorage.write_json(small, {"n": 1})
	WimiStorage.write_json(small, {"n": 2}, "", true, false, false, 4)
	check(not FileAccess.file_exists(small + ".bak"), "write_json keeps no backup of a file past its limit")
	WimiStorage.write_json(small, {"n": 3}, "", true, false, false, 64)
	check_eq(WimiStorage.read_json_dict(small + ".bak").get("n"), 2.0, "and keeps one within it")
	WimiStorage.delete(path)
	WimiStorage.delete(small)


func test_temporary_of_its_own() -> void:
	var path := temp_dir().path_join("shared.json")
	var own := "%s.tmp%d" % [path, OS.get_process_id()]
	# Another process's temp, half written as it is killed.
	var other := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	other.store_string("{ half")
	other.close()
	check_eq(WimiStorage.write_text(path, "{\"a\": 1}", false, WimiStorage.DEFAULT_MAX_BYTES, own), OK,
			"written through a temp of its own")
	check(not FileAccess.file_exists(own), "its own temp is renamed into place, none left")
	check_eq(FileAccess.get_file_as_string(path + ".tmp"), "{ half", "the shared .tmp is never touched")
	check_eq(WimiStorage.read_json_dict(path).get("a"), 1.0, "the file reads back")
	check(not FileAccess.file_exists(path + ".bak"), "no backup asked for, none kept")
	check_eq(WimiStorage.write_text(path, "{\"a\": 2}", true, WimiStorage.DEFAULT_MAX_BYTES, own), OK,
			"written again, keeping a backup")
	check_eq(WimiStorage.read_json_dict(path + ".bak").get("a"), 1.0, "the backup holds the one before")
	WimiStorage.delete(path)


func test_config_bytes_match_config_file_save() -> void:
	var config := ConfigFile.new()
	config.set_value("", "top", [1, 2.5, {"k": Color(0.1, 0.2, 0.3)}])
	config.set_value("audio", "master", 0.5)
	config.set_value("odd]name", "key with space", "quote \" and Kavelör")
	var path := temp_dir().path_join("exact.cfg")
	var reference := temp_dir().path_join("reference.cfg")
	check_eq(config.save(reference), OK, "ConfigFile.save writes the reference")
	check_eq(WimiStorage.write_config(path, config), OK, "config write")
	check_eq(FileAccess.get_file_as_bytes(path), FileAccess.get_file_as_bytes(reference),
			"byte for byte what ConfigFile.save writes")
	check_eq(WimiStorage.read_config(path).get_value("odd]name", "key with space"), "quote \" and Kavelör",
			"a section with ] in its name reads back")
	check(not FileAccess.file_exists(path + ".tmp"), "no temp file is left")
	config.set_value("audio", "master", 0.25)
	check_eq(WimiStorage.write_config(path, config), OK, "written again")
	check_eq(WimiStorage.read_config(path + ".bak").get_value("audio", "master"), 0.5, "the one before is the backup")
	config.set_value("audio", "master", 0.125)
	check_eq(WimiStorage.write_config(path, config, false), OK, "written without a backup")
	check_eq(WimiStorage.read_config(path + ".bak").get_value("audio", "master"), 0.5,
			"the backup is left as it was")
	check_eq(WimiStorage.read_config(path).get_value("audio", "master"), 0.125, "the new one reads back")
	WimiStorage.delete(path)
	DirAccess.remove_absolute(reference)


func test_missing_file_reads_its_backup_only_when_cut_off() -> void:
	var path := temp_dir().path_join("deletable.json")
	WimiStorage.write_json(path, {"n": 1})
	WimiStorage.write_json(path, {"n": 2})
	DirAccess.remove_absolute(path)
	check_eq(WimiStorage.read_json_dict(path).get("n"), 1.0, "by default a missing file reads its backup, as ever")
	check(WimiStorage.read_json_dict(path, WimiStorage.DEFAULT_MAX_BYTES, false).is_empty(),
			"backup_if_missing off: a missing file with no temp beside it was deleted, and reads nothing")
	check(WimiStorage.read_json(path, WimiStorage.DEFAULT_MAX_BYTES, false) == null, "read_json the same")
	check(WimiStorage.read_text(path, Callable(), WimiStorage.DEFAULT_MAX_BYTES, false).is_empty(), "read_text the same")
	check(WimiStorage.read_bytes(path, Callable(), WimiStorage.DEFAULT_MAX_BYTES, false).is_empty(),
			"read_bytes the same")
	for temp: String in [path + ".tmp", "%s.tmp%d" % [path, 4242]]:
		var cut := FileAccess.open(temp, FileAccess.WRITE)
		cut.store_string("{\"n\": 3}")
		cut.close()
		check(WimiStorage.cut_off(path), "%s beside it: a save was cut off" % temp.get_file())
		check_eq(WimiStorage.read_json_dict(path, WimiStorage.DEFAULT_MAX_BYTES, false).get("n"), 1.0,
				"...the file lost between being taken away and the new one put in: its backup reads")
		DirAccess.remove_absolute(temp)
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("{ cut")
	broken.close()
	check_eq(WimiStorage.read_json_dict(path, WimiStorage.DEFAULT_MAX_BYTES, false).get("n"), 1.0,
			"a file there but broken still reads its backup")
	DirAccess.remove_absolute(path)
	var config_path := temp_dir().path_join("deletable.cfg")
	var config := ConfigFile.new()
	config.set_value("a", "n", 1)
	WimiStorage.write_config(config_path, config)
	config.set_value("a", "n", 2)
	WimiStorage.write_config(config_path, config)
	DirAccess.remove_absolute(config_path)
	check_eq(WimiStorage.read_config(config_path).get_value("a", "n"), 1, "a missing config reads its backup by default")
	check(WimiStorage.read_config_or_null(config_path, true, 1 << 20, false) == null
			and WimiStorage.read_config(config_path, 1 << 20, false).get_sections().is_empty(),
			"...and nothing with backup_if_missing off")
	# Its backup dropped before the file is written afresh.
	var temp := WimiStorage.process_temp(config_path)
	FileAccess.open(temp, FileAccess.WRITE).close()
	WimiStorage.drop_orphan_backup(config_path)
	check(FileAccess.file_exists(config_path + ".bak"), "a cut-off save's backup is never dropped")
	DirAccess.remove_absolute(temp)
	WimiStorage.drop_orphan_backup(config_path)
	check(not FileAccess.file_exists(config_path + ".bak"), "a deleted file's backup is dropped")
	WimiStorage.write_config(config_path, config)
	WimiStorage.write_config(config_path, config)
	WimiStorage.drop_orphan_backup(config_path)
	check(FileAccess.file_exists(config_path + ".bak"), "the backup of a file that is there stays")
	WimiStorage.delete(path)
	WimiStorage.delete(config_path)


func test_temps_of_and_delete() -> void:
	var path := temp_dir().path_join("temps.json")
	WimiStorage.write_json(path, {"a": 1})
	WimiStorage.write_json(path, {"a": 2})
	var made: Array[String] = []
	for suffix: String in [".tmp", ".tmp7", ".tmp123456", ".tmpx", ".tmp-1", ".tmp.bak", ".tmp7x"]:
		made.append(path + suffix)
		FileAccess.open(path + suffix, FileAccess.WRITE).close()
	var temps := Array(WimiStorage.temps_of(path)).map(func(p: String) -> String: return p.get_file())
	temps.sort()
	check_eq(temps, ["temps.json.tmp", "temps.json.tmp123456", "temps.json.tmp7"],
			"its temps: .tmp and any process's .tmp<digits>, nothing else")
	check_eq(WimiStorage.process_temp(path), "%s.tmp%d" % [path, OS.get_process_id()], "this process's own")
	WimiStorage.delete(path)
	check(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak")
			and WimiStorage.temps_of(path).is_empty(), "delete takes the file, its backup and every temp")
	check(FileAccess.file_exists(path + ".tmpx") and FileAccess.file_exists(path + ".tmp.bak"),
			"...and nothing else beside it")
	for other: String in made:
		if FileAccess.file_exists(other):
			DirAccess.remove_absolute(other)


func test_a_temp_gone_never_takes_the_file() -> void:
	var path := temp_dir().path_join("raced.cfg")
	var absolute := ProjectSettings.globalize_path(path)
	check_eq(WimiStorage.write_text(path, "first"), OK, "first")
	check_eq(WimiStorage.write_text(path, "second"), OK, "second")
	# Two writers through one temp: the first renamed it in, the second's is gone.
	var shared := absolute + ".tmp"
	check(not FileAccess.file_exists(shared), "no temp left")
	check_eq(WimiStorage._replace(absolute, shared, true, WimiStorage.DEFAULT_MAX_BYTES), ERR_FILE_NOT_FOUND,
			"putting a temp that is gone in place fails")
	check_eq(FileAccess.get_file_as_string(path), "second", "...and the file is still there, as it was")
	check_eq(FileAccess.get_file_as_string(path + ".bak"), "first", "...its backup too")
	# Two processes, each through a temp of its own, saving at once.
	var writers: Array[Thread] = []
	for n in 2:
		var thread := Thread.new()
		thread.start(func() -> void:
			for _i in 30:
				WimiStorage.write_text(path, "writer %d" % n, true, WimiStorage.DEFAULT_MAX_BYTES,
						"%s.tmp%d" % [path, 900 + n]))
		writers.append(thread)
	for thread in writers:
		thread.wait_to_finish()
	var last := FileAccess.get_file_as_string(path)
	check(last == "writer 0" or last == "writer 1", "two writers at once: the file is there, one's whole (%s)" % last)
	WimiStorage.delete(path)


func test_config_write_read_back_first() -> void:
	var path := temp_dir().path_join("checked.cfg")
	var config := ConfigFile.new()
	config.set_value("audio", "master", 0.5)
	config.set_value("video", "vsync", true)
	check_eq(WimiStorage.write_config(path, config), OK, "a first write")
	var good := FileAccess.get_file_as_bytes(path)
	var probe := temp_dir().path_join("probe.cfg")
	check(WimiStorage._config_written(path, config), "a whole one is all of the config")
	check(not WimiStorage._config_written(probe, config), "a missing one is not")
	for bad: PackedByteArray in [PackedByteArray(), good.slice(0, good.size() >> 1),
			"[audio]\n\nmaster=0.5\n".to_utf8_buffer()]:
		var file := FileAccess.open(probe, FileAccess.WRITE)
		file.store_buffer(bad)
		file.close()
		check(not WimiStorage._config_written(probe, config), "an empty, cut-off or short one is not (%d bytes)" % bad.size())
	DirAccess.remove_absolute(probe)
	check(WimiStorage._config_written(probe, ConfigFile.new()) == false, "an empty config's missing file is not")
	# A save that fails replaces nothing.
	var folder := temp_dir().path_join("a_folder.tmp99")
	DirAccess.make_dir_recursive_absolute(folder)
	config.set_value("audio", "master", 0.25)
	check(WimiStorage.write_config(path, config, true, folder) != OK, "a temp that can't be written: the write fails")
	check_eq(FileAccess.get_file_as_bytes(path), good, "...and the file is left as it was")
	DirAccess.remove_absolute(folder)
	var own := WimiStorage.process_temp(path)
	check_eq(WimiStorage.write_config(path, config, true, own), OK, "through a temp of its own")
	check(not FileAccess.file_exists(own) and WimiStorage.read_config(path).get_value("audio", "master") == 0.25,
			"...renamed into place, none left")
	WimiStorage.delete(path)


func test_old_temps_swept() -> void:
	var path := temp_dir().path_join("swept.json")
	var other := "%s.tmp%d" % [path, 31337]
	FileAccess.open(other, FileAccess.WRITE).close()
	WimiStorage.write_json(path, {"a": 1})
	check(FileAccess.file_exists(other), "another process's fresh temp is left alone: its save may be under way")
	var before := WimiStorage.stale_temp_seconds
	WimiStorage.stale_temp_seconds = -1
	WimiStorage.write_json(path, {"a": 2})
	WimiStorage.stale_temp_seconds = before
	check(not FileAccess.file_exists(other), "one older than stale_temp_seconds goes as the file is next written")
	WimiStorage.delete(path)


func test_a_disk_that_fills_up_never_replaces_a_file() -> void:
	# The disk says nothing at flush or close (simulated_free_bytes): the write is counted instead.
	var path := temp_dir().path_join("full.bin")
	var good := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8])
	check_eq(WimiStorage.write_bytes(path, good), OK, "a file written on a disk with room")
	var big := PackedByteArray()
	big.resize(64)
	big.fill(9)
	for free in [0, 1, 40, 63]:
		WimiStorage.simulated_free_bytes = free
		check_eq(WimiStorage.write_bytes(path, big), ERR_FILE_CANT_WRITE, "%d bytes free of 64: the write fails" % free)
		WimiStorage.simulated_free_bytes = -1
		check_eq(FileAccess.get_file_as_bytes(path), good, "...the file is as it was (%d free)" % free)
		check(WimiStorage.temps_of(path).is_empty(), "...and no temp is left (%d free)" % free)
	WimiStorage.simulated_free_bytes = 64
	check_eq(WimiStorage.write_bytes(path, big), OK, "exactly enough room is enough")
	check_eq(WimiStorage.simulated_free_bytes, 0, "...and uses it up")
	WimiStorage.simulated_free_bytes = -1
	check_eq(FileAccess.get_file_as_bytes(path), big, "the file is the new one")
	check_eq(FileAccess.get_file_as_bytes(path + ".bak"), good, "...and the backup is the last good one")
	# The same through JSON and a ConfigFile.
	var json_path := temp_dir().path_join("full.json")
	WimiStorage.write_json(json_path, {"level": 3})
	WimiStorage.simulated_free_bytes = 5
	check(WimiStorage.write_json(json_path, {"level": 4, "name": "a longer save"}) != OK, "a JSON save that doesn't fit fails")
	WimiStorage.simulated_free_bytes = -1
	check_eq(WimiStorage.read_json_dict(json_path).get("level"), 3.0, "...and the save is still the last one")
	var config_path := temp_dir().path_join("full.cfg")
	var config := ConfigFile.new()
	config.set_value("audio", "master", 0.5)
	WimiStorage.write_config(config_path, config)
	config.set_value("audio", "sfx", 0.75)
	config.set_value("display", "vsync", true)
	var good_config := FileAccess.get_file_as_bytes(config_path)
	for free in [0, 10, 20, 30]:
		WimiStorage.simulated_free_bytes = free
		check_eq(WimiStorage.write_config(config_path, config), ERR_FILE_CANT_WRITE, "a config that doesn't fit (%d bytes free) fails" % free)
		WimiStorage.simulated_free_bytes = -1
		check_eq(FileAccess.get_file_as_bytes(config_path), good_config, "...and the file is as it was (%d free)" % free)
		check(WimiStorage.temps_of(config_path).is_empty(), "...no temp is left (%d free)" % free)
	WimiStorage.delete(path)
	WimiStorage.delete(json_path)
	WimiStorage.delete(config_path)


func test_a_config_from_a_newer_build_is_never_overwritten() -> void:
	var path := temp_dir().path_join("newer.cfg")
	var config := ConfigFile.new()
	config.set_value("meta", "version", 1)
	config.set_value("audio", "master", 0.5)
	check_eq(WimiStorage.write_config(path, config, true, "", 1), OK, "a file of the supported version is written")
	check(not WimiStorage.newer_config(path, 1), "...and is not newer")
	check(WimiStorage.newer_config(path, 0), "...it is newer than version 0")
	var newer := ConfigFile.new()
	newer.set_value("meta", "version", 2)
	newer.set_value("audio", "master", 0.9)
	newer.set_value("future", "key", "kept")
	check_eq(newer.save(path), OK, "a build that writes version 2 saves")
	var bytes := FileAccess.get_file_as_bytes(path)
	check(WimiStorage.newer_config(path, 1), "version 2 is newer than 1")
	check_eq(WimiStorage.write_config(path, config, true, "", 1), ERR_FILE_UNRECOGNIZED, "version 1 refuses to write over it")
	check_eq(FileAccess.get_file_as_bytes(path), bytes, "...the file is untouched")
	check(not FileAccess.file_exists(path + ".bak"), "...and nothing was put in its backup")
	check(WimiStorage.temps_of(path).is_empty(), "...no temp is left")
	check_eq(WimiStorage.write_config(path, config), OK, "a caller that gives no version writes as before")
	WimiStorage.delete(path)
	check(not WimiStorage.newer_config(path, 1), "a missing file is not newer")
	var spoiled := FileAccess.open(path, FileAccess.WRITE)
	spoiled.store_string("[meta\nversion=9")
	spoiled.close()
	check(not WimiStorage.newer_config(path, 1), "a file that doesn't read is not newer")
	var textual := ConfigFile.new()
	textual.set_value("meta", "version", "2")
	check_eq(textual.save(path), OK, "a version that isn't a whole number...")
	check(not WimiStorage.newer_config(path, 1), "...is not newer")
	WimiStorage.delete(path)


func test_a_config_that_was_cut_short_is_not_taken_for_the_whole() -> void:
	# ConfigFile takes the end of a file mid-line or mid-value for its end: a prefix of a saved file parses.
	var path := temp_dir().path_join("cut.cfg")
	var config := ConfigFile.new()
	config.set_value("meta", "version", 1)
	config.set_value("audio", "master", 0.75)
	config.set_value("input", "bindings", {"jump": {"type": "key", "physical": 32}})
	check_eq(WimiStorage.write_config(path, config), OK, "a good file")
	var good := FileAccess.get_file_as_bytes(path)
	check(good.size() > 0 and good[good.size() - 1] == 10, "ConfigFile ends its files with a newline")
	var complete := func(parsed: ConfigFile) -> bool: return parsed.has_section_key("input", "bindings")
	config.set_value("audio", "master", 0.5)
	WimiStorage.write_config(path, config)
	check_eq(WimiStorage.read_config(path).get_value("audio", "master"), 0.5, "the second save is the file")
	check_eq(FileAccess.get_file_as_bytes(path + ".bak"), good, "...and the first is the backup")
	var current := FileAccess.get_file_as_bytes(path)
	# Cut mid-line; the file still parses.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(current.slice(0, current.size() / 2))
	file.close()
	check_eq(WimiStorage.read_config(path).get_value("audio", "master"), 0.75, "a file cut mid-line reads the backup")
	check_eq(WimiStorage.read_config_or_null(path, false).get_value("meta", "version"), 1, "...by itself it is still read when nothing else is")
	# Cut between two lines: whole lines, no final key. Only `complete` can tell.
	var text := current.get_string_from_utf8()
	var keep := text.substr(0, text.find("[input]"))
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(keep)
	file.close()
	check(keep.ends_with("\n"), "a cut at the end of a line ends with a newline")
	check_eq(WimiStorage.read_config(path).get_value("audio", "master"), 0.5, "...and without a check reads as a short file")
	check_eq(WimiStorage.read_config(path, 1 << 20, true, complete).get_value("audio", "master"), 0.75, "...but with `complete` it reads the backup")
	check(WimiStorage.read_config_or_null(path, false, 1 << 20, true, complete) == null, "...and by itself it is not read")
	# A save over it never makes it the backup.
	config.set_value("audio", "master", 0.25)
	check_eq(WimiStorage.write_config(path, config, true, "", 0, complete), OK, "a save over a short file works")
	check_eq(WimiStorage.read_config(path).get_value("audio", "master"), 0.25, "...and reads back")
	check_eq(FileAccess.get_file_as_bytes(path + ".bak"), good, "...the short file did not become the backup")
	# Without a final newline and with nothing else, a hand-edited file is still read.
	WimiStorage.delete(path)
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[meta]\nversion=1\n[audio]\nmaster=0.5")
	file.close()
	check_eq(WimiStorage.read_config(path).get_value("audio", "master"), 0.5, "a file without a final newline and no backup is read")
	WimiStorage.write_config(path, config)
	check(not FileAccess.file_exists(path + ".bak"), "...and is not kept as a backup")
	WimiStorage.delete(path)


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else "(none)"


## Every file under `dir` with its contents and time, to see that nothing changed.
func _snapshot(dir: String) -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at(dir):
		var path := dir.path_join(file)
		out[path] = [_text(path), FileAccess.get_modified_time(path)]
	for sub in DirAccess.get_directories_at(dir):
		out[dir.path_join(sub)] = true
		out.merge(_snapshot(dir.path_join(sub)))
	return out


func test_carry_over_copies_once() -> void:
	var from := temp_dir().path_join("carry/Old Name")
	var to := temp_dir().path_join("carry/New Name")
	_put(from.path_join("save.json"), "old save")
	_put(from.path_join("save.json.bak"), "old backup")
	_put(from.path_join("save.json.tmp12"), "cut off")
	_put(from.path_join("replays/a.csv"), "a")
	_put(from.path_join("replays/empty.csv"), "")
	_put(from.path_join("replays/deep/b.csv"), "b")
	_put(from.path_join("replays/b.csv.tmp"), "cut off")
	_put(from.path_join("logs/godot.log"), "not asked for")
	var before := _snapshot(from)
	var items := PackedStringArray(["save.json", "replays", "never_was.json"])
	check_eq(WimiStorage.carry_over(from, to, items), OK, "carried over")
	check_eq(_text(to.path_join("save.json")), "old save", "a file comes over")
	check_eq(_text(to.path_join("save.json.bak")), "old backup", "with its backup")
	check_eq(_text(to.path_join("replays/a.csv")), "a", "a folder's files come over")
	check_eq(_text(to.path_join("replays/empty.csv")), "", "an empty one too")
	check_eq(_text(to.path_join("replays/deep/b.csv")), "b", "and its subfolders'")
	check(not DirAccess.dir_exists_absolute(to.path_join("logs")), "what was not asked for stays")
	check(not FileAccess.file_exists(to.path_join("replays/b.csv.tmp")), "temps stay")
	check(not WimiStorage.cut_off(to.path_join("save.json")), "no temp is left or carried")
	check(not WimiStorage.exists(to.path_join("never_was.json")), "an item that was never there is passed over")
	check_eq(_snapshot(from), before, "the old folder is untouched")
	WimiStorage.delete(to.path_join("save.json"))
	DirAccess.remove_absolute(to.path_join("replays/a.csv"))
	check_eq(WimiStorage.carry_over(from, to, items), OK, "called again")
	check(not WimiStorage.exists(to.path_join("save.json")), "a file deleted since stays deleted")
	check(not FileAccess.file_exists(to.path_join("replays/a.csv")), "in a folder too")


func test_carry_over_never_overwrites() -> void:
	var from := temp_dir().path_join("own/Old")
	var to := temp_dir().path_join("own/New")
	for name: String in ["a.json", "b.json", "c.json"]:
		_put(from.path_join(name), "old")
		_put(from.path_join(name + ".bak"), "old backup")
	_put(to.path_join("a.json"), "new")
	_put(to.path_join("b.json.bak"), "new backup")
	check_eq(WimiStorage.carry_over(from, to, ["a.json", "b.json", "c.json"]), OK, "carried over")
	check_eq(_text(to.path_join("a.json")), "new", "a file already there is kept")
	check_eq(_text(to.path_join("a.json.bak")), "(none)", "and gets no old backup")
	check_eq(_text(to.path_join("b.json.bak")), "new backup", "a backup already there is kept")
	check_eq(_text(to.path_join("b.json")), "(none)", "and no old file takes its place")
	check_eq(_text(to.path_join("c.json")), "old", "the others come over")


func test_carry_over_without_an_old_folder() -> void:
	var from := temp_dir().path_join("fresh/Old")
	var to := temp_dir().path_join("fresh/New")
	check_eq(WimiStorage.carry_over(from, to, ["save.json"]), OK, "no old folder is fine")
	check(not DirAccess.dir_exists_absolute(to), "and nothing is written")
	_put(to.path_join("save.json"), "mine")
	check_eq(WimiStorage.carry_over(to, to, ["save.json"]), OK, "the same folder is fine")
	check_eq(Array(DirAccess.get_files_at(to)), ["save.json"], "and nothing is written there")
	check_eq(WimiStorage.renamed_user_dir("Old Name").get_base_dir(), OS.get_user_data_dir().get_base_dir(),
			"the old folder is beside the one of now")
	check_eq(WimiStorage.renamed_user_dir("Old Name").get_file(), "Old Name", "with the old name")


func test_carry_over_cut_short_is_tried_again() -> void:
	var from := temp_dir().path_join("short/Old")
	var to := temp_dir().path_join("short/New")
	_put(from.path_join("a.json"), "12345")
	_put(from.path_join("a.json.bak"), "1234567")
	_put(from.path_join("b.json"), "123456789")
	# The disk takes the first file and part of the second.
	WimiStorage.simulated_free_bytes = 8
	var error := WimiStorage.carry_over(from, to, ["a.json", "b.json"])
	WimiStorage.simulated_free_bytes = -1
	check_eq(error, ERR_FILE_CANT_WRITE, "a full disk is an error")
	check_eq(Array(DirAccess.get_files_at(to)), ["a.json"], "no half file, no temp and no mark is left")
	check_eq(WimiStorage.carry_over(from, to, ["a.json", "b.json"]), OK, "the next call finishes")
	check_eq(_text(to.path_join("a.json")), "12345", "the first file as it was")
	check_eq(_text(to.path_join("a.json.bak")), "1234567", "its backup")
	check_eq(_text(to.path_join("b.json")), "123456789", "and the rest")
	check(FileAccess.file_exists(to.path_join(".carried_over")), "now with the mark")


func test_append_line_only_ever_adds() -> void:
	var path := temp_dir().path_join("logs/rows.csv")
	check_eq(WimiStorage.append_line(path, "a,b\n1,2"), OK, "a new file and its folder: the header and a row together")
	check_eq(_text(path), "a,b\n1,2\n", "as given, a newline after them")
	check_eq(WimiStorage.append_line(path, "3,ねこ"), OK, "another row")
	check_eq(_text(path), "a,b\n1,2\n3,ねこ\n", "after the ones there, as UTF-8")
	check_eq(Array(DirAccess.get_files_at(path.get_base_dir())), ["rows.csv"], "no backup and no temp beside it")
	# A game killed mid-append, or an editor that drops the last newline.
	_put(path, "a,b\n1,")
	check_eq(WimiStorage.append_line(path, "3,4"), OK, "after a torn line")
	check_eq(_text(path), "a,b\n1,\n3,4\n", "the next row starts a line of its own")


func test_an_append_that_does_not_fit_is_taken_back() -> void:
	var path := temp_dir().path_join("full_rows.csv")
	for free in [0, 1, 3]:
		WimiStorage.simulated_free_bytes = free
		check_eq(WimiStorage.append_line(path, "a,b"), ERR_FILE_CANT_WRITE, "%d bytes free of 4: a new file fails" % free)
		WimiStorage.simulated_free_bytes = -1
		check(not FileAccess.file_exists(path), "...and isn't left half written (%d free)" % free)
	WimiStorage.append_line(path, "a,b")
	for free in [0, 1, 3]:
		WimiStorage.simulated_free_bytes = free
		check_eq(WimiStorage.append_line(path, "1,2"), ERR_FILE_CANT_WRITE, "%d bytes free of 4: a row fails" % free)
		WimiStorage.simulated_free_bytes = -1
		check_eq(_text(path), "a,b\n", "...and the file is as it was (%d free)" % free)
	WimiStorage.simulated_free_bytes = 4
	check_eq(WimiStorage.append_line(path, "1,2"), OK, "exactly enough room is enough")
	WimiStorage.simulated_free_bytes = -1
	check_eq(_text(path), "a,b\n1,2\n", "the row is in")
	check(WimiStorage.append_line(path.path_join("under_a_file.csv"), "1") != OK, "a folder that can't be made is an error")


func test_a_save_can_be_read_at_every_moment_of_a_write() -> void:
	# What is there before the write (the file, its backup), whether a backup is asked for, what the write leaves.
	var cases: Array[Dictionary] = [
		{"file": "two", "backup": "one", "keep": true, "limit": 1000, "gap": "two", "after": "two"},
		{"file": "two", "backup": "", "keep": true, "limit": 1000, "gap": "two", "after": "two"},
		{"file": "two", "backup": "", "keep": false, "limit": 1000, "gap": "two", "after": ""},
		{"file": "two", "backup": "one", "keep": false, "limit": 1000, "gap": "two", "after": "one"},
		{"file": "past the limit", "backup": "", "keep": true, "limit": 5, "gap": "past the limit", "after": ""},
		{"file": "past the limit", "backup": "one", "keep": true, "limit": 5, "gap": "past the limit", "after": "one"},
		{"file": "", "backup": "one", "keep": true, "limit": 1000, "gap": "one", "after": "one"},
	]
	var path := temp_dir().path_join("moments.txt")
	for case in cases:
		var seen: Dictionary = {}
		var before := func() -> void:
			WimiStorage.delete(path)
			for part: Array in [[path, case["file"]], [path + ".bak", case["backup"]]]:
				if part[0] == path or not String(part[1]).is_empty():
					FileAccess.open(String(part[0]), FileAccess.WRITE).store_string(String(part[1]))
		before.call()
		WimiStorage.replace_step = func(step: String) -> bool:
			seen[step] = [WimiStorage.read_text(path), WimiStorage.read_text(path, Callable(), 1000, false)]
			# What stands in while the new one goes over the file (Windows takes that away first).
			if step == "moved":
				seen["stand_in"] = FileAccess.get_file_as_string(path + ".bak") if FileAccess.file_exists(path + ".bak") else ""
			return false
		var label := "%s" % [case]
		check_eq(WimiStorage.write_text(path, "three", case["keep"], case["limit"]), OK, "written: " + label)
		check_eq(seen.get("moved"), [case["gap"], case["gap"]], "before the new one is in, the old one reads: " + label)
		check_eq(seen.get("stand_in"), "one" if case["file"] == "" or case["backup"] == "one" and case["after"] == "one" else case["file"],
				"with a backup standing in: " + label)
		check_eq(seen.get("placed"), ["three", "three"], "then the new one: " + label)
		var left := FileAccess.get_file_as_string(path + ".bak") if FileAccess.file_exists(path + ".bak") else ""
		check_eq(left, case["after"], "the backup left: " + label)
		# The game killed at each of those moments, and saving again when it is next played.
		for step: String in ["moved", "placed"]:
			before.call()
			WimiStorage.replace_step = func(at: String) -> bool: return at == step
			WimiStorage.write_text(path, "three", case["keep"], case["limit"])
			WimiStorage.replace_step = Callable()
			var expected: String = case["gap"] if step == "moved" else "three"
			check_eq(WimiStorage.read_text(path), expected, "killed when %s: %s" % [step, label])
			check_eq(WimiStorage.write_text(path, "four"), OK, "...and it saves again")
			check_eq(WimiStorage.read_text(path), "four", "...reading that")
	WimiStorage.replace_step = Callable()
	WimiStorage.delete(path)


func test_the_backup_is_the_old_file_itself_never_a_fresh_copy() -> void:
	# After a power cut only what was written a while before is sure to be on the disk: a backup copied as the new
	# file is written could be lost with it.
	var path := temp_dir().path_join("moved.json")
	WimiStorage.write_json(path, {"n": 1})
	WimiStorage.write_json(path, {"n": 2})
	var there: Array = []
	WimiStorage.replace_step = func(step: String) -> bool:
		if step == "moved":
			there.append_array([FileAccess.file_exists(path), WimiStorage.read_json_dict(path + ".bak").get("n"),
					WimiStorage.cut_off(path)])
		return false
	WimiStorage.write_json(path, {"n": 3})
	WimiStorage.replace_step = Callable()
	check_eq(there, [false, 2.0, true], "the file was renamed to its backup, with the new one's temp beside it")
	WimiStorage.delete(path)


func test_a_file_that_cannot_be_replaced_is_left_as_it_was() -> void:
	var path := temp_dir().path_join("held.txt")
	WimiStorage.write_text(path, "one")
	WimiStorage.write_text(path, "two")
	# Held open (an antivirus, another program): Windows won't move it, other systems do.
	var held := FileAccess.open(path, FileAccess.READ)
	var error := WimiStorage.write_text(path, "three")
	check_eq(FileAccess.get_file_as_string(path), "three" if error == OK else "two", "held open: the new one, or the old one whole")
	check_eq(WimiStorage.read_text(path + ".bak"), "two", "...and a backup")
	check(WimiStorage.temps_of(path).is_empty(), "...no temp left")
	held.close()
	check_eq(WimiStorage.write_text(path, "four"), OK, "let go of, it is written")
	# The new file can't be put in: here, its temp disappears once the old one is out of the way.
	WimiStorage.replace_step = func(step: String) -> bool:
		if step == "moved":
			DirAccess.remove_absolute(path + ".tmp")
		return false
	check(WimiStorage.write_text(path, "five") != OK, "a temp lost on the way: the write fails")
	WimiStorage.replace_step = Callable()
	check_eq(FileAccess.get_file_as_string(path), "four", "...and the file is put back")
	if FileAccess.set_read_only_attribute(path, true) == OK and FileAccess.get_read_only_attribute(path):
		check(WimiStorage.write_text(path, "six") != OK, "a read-only file is not written over")
		check_eq(FileAccess.get_file_as_string(path), "four", "...nor moved away")
		check(WimiStorage.temps_of(path).is_empty(), "...no temp left")
		FileAccess.set_read_only_attribute(path, false)
	WimiStorage.delete(path)


func test_a_save_left_only_as_its_backup_is_listed() -> void:
	var dir := temp_dir().path_join("half_saved")
	WimiStorage.write_json(dir.path_join("a.save"), {"n": 1})
	WimiStorage.write_json(dir.path_join("b.save"), {"n": 1})
	WimiStorage.write_json(dir.path_join("b.save"), {"n": 2})
	WimiStorage.replace_step = func(step: String) -> bool: return step == "moved"
	WimiStorage.write_json(dir.path_join("a.save"), {"n": 2})
	WimiStorage.replace_step = Callable()
	check(not FileAccess.file_exists(dir.path_join("a.save")), "a save cut off with the file moved away")
	for backup_if_missing in [true, false]:
		var listed := WimiStorage.list_files(dir, ".save", backup_if_missing)
		var names := listed.map(func(entry: Dictionary) -> String: return entry["name"])
		names.sort()
		check_eq(names, ["a", "b"], "both saves are listed, once each")
		for entry in listed:
			check_eq(String(entry["path"]).get_extension(), "save", "...by their own path")
			check(int(entry["modified"]) > 0, "...with a time")
			check(not WimiStorage.read_json_dict(entry["path"]).is_empty(), "...which reads")
	DirAccess.remove_absolute(dir.path_join("a.save.tmp"))
	check_eq(WimiStorage.list_files(dir, ".save").size(), 2, "with no temp left, still listed, as it still reads")
	check_eq(WimiStorage.list_files(dir, ".save", false).size(), 1, "but not where a file the player deletes is gone")
	WimiStorage.delete(dir.path_join("a.save"))
	WimiStorage.delete(dir.path_join("b.save"))


func test_json_store_reads_the_backup_of_a_file_of_another_shape() -> void:
	var path := temp_dir().path_join("shape.json")
	var store := WimiJsonStore.new(path, 1)
	for stage: String in ["a", "b"]:
		store.set_value("stage", stage)
		check(store.write(), "saved")
	for bad: String in ["{}", "{\"data\": []}", "[1]", "{ cut", "{\"data\": {\"stage\""]:
		FileAccess.open(path, FileAccess.WRITE).store_string(bad)
		check(store.read(), "%s: the backup is read" % bad)
		check_eq(store.get_value("stage"), "a", "...its data")
		check(store.write(), "...saved again")
		check_eq(WimiStorage.read_json_dict(path + ".bak").get("data"), {"stage": "a"}, "...and %s never became the backup" % bad)
	WimiStorage.delete(path)
	FileAccess.open(path, FileAccess.WRITE).store_string("{}")
	check(not store.read(), "with no backup it is still unreadable")
	check_eq(store.last_error, "unreadable file", "...and says so")
	WimiStorage.delete(path)


func test_a_file_a_power_cut_left_full_of_zeros_reads_its_backup() -> void:
	var zeros := PackedByteArray()
	zeros.resize(40)
	var path := temp_dir().path_join("zeros.json")
	var config_path := temp_dir().path_join("zeros.cfg")
	var config := ConfigFile.new()
	for n in 2:
		WimiStorage.write_json(path, {"n": n})
		config.set_value("a", "n", n)
		WimiStorage.write_config(config_path, config)
	for damaged: String in [path, config_path]:
		FileAccess.open(damaged, FileAccess.WRITE).store_buffer(zeros)
	check_eq(WimiStorage.read_json_dict(path).get("n"), 0.0, "JSON")
	check_eq(WimiStorage.read_config(config_path).get_value("a", "n"), 0, "a ConfigFile")
	WimiStorage.write_json(path, {"n": 5})
	check_eq(WimiStorage.read_json_dict(path + ".bak").get("n"), 0.0, "and the damaged file never becomes the backup")
	WimiStorage.delete(path)
	WimiStorage.delete(config_path)


func test_a_file_name_comes_out_of_any_text() -> void:
	var cases := {
		"Casa da Ana": "Casa da Ana", "Ação & Emoção": "Ação & Emoção", "野菜の部屋": "野菜の部屋", "ガレージ2": "ガレージ2",
		"../../etc/passwd": "etc_passwd", "..\\..\\Startup\\x": "Startup_x", "C:\\Windows\\win": "C__Windows_win", "/tmp/a": "tmp_a",
		"user://settings": "user___settings", "a:b*c?d\"e<f>g|h": "a_b_c_d_e_f_g_h", "Fim...": "Fim", "  .oculta. ": "oculta", "a..b": "a.b",
		"CON": "_CON", "nul": "_nul", "Com1": "_Com1", "LPT9.txt": "_LPT9.txt", "AUX .x": "_AUX .x", "COM¹": "_COM¹", "Console": "Console",
		"": "", "...": "", " . . ": "", "★☆!?": "", "🏠": "", "/": "", "a\nb\tc\u202e\u0007d": "abcd", "7": "7",
	}
	for text: String in cases:
		check_eq(WimiStorage.safe_file_name(text), cases[text], "the name out of \"%s\"" % text.c_escape())
	check_eq(WimiStorage.safe_file_name("野".repeat(300)).length(), 60, "a huge one is cut")
	check_eq(WimiStorage.safe_file_name("abc def", 4), "abc", "...at the length asked for, no space left at the end")


func test_a_free_path_is_nobodys_file() -> void:
	var dir := temp_dir().path_join("names/in/levels")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	WimiStorage.write_text(dir.path_join("casa.json"), "mine")
	WimiStorage.write_text(dir.path_join("Lone copy.json.bak"), "somebody's", false)
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(dir.path_join("Folder.json")))
	var names := ["Casa", "Casa", "CASA", "Lone copy", "Folder", "../../out", "..\\..\\out", "C:\\out", "CON", "aux.json", "野菜の部屋"]
	for text: String in names:
		var path := WimiStorage.free_path(dir, WimiStorage.safe_file_name(text))
		check(not FileAccess.file_exists(path), "%s: not there yet" % path)
		check_eq(WimiStorage.write_text(path, text), OK, "%s: can be written" % path)
		check(DirAccess.get_files_at(dir).has(path.get_file()), "...right in the folder")
		check_eq(WimiStorage.read_text(path), text, "...with its own text")
	var files := DirAccess.get_files_at(dir)
	for file: String in ["Casa (2).json", "Casa (3).json", "CASA (4).json", "Lone copy (2).json", "Folder (2).json", "out.json",
			"out (2).json", "C__out.json", "_CON.json", "_aux.json.json", "野菜の部屋.json"]:
		check(files.has(file), "there is %s: %s" % [file, files])
	check_eq(files.size(), names.size() + 2, "a file each")
	check_eq(WimiStorage.read_text(dir.path_join("casa.json")), "mine", "the one that had the name is as it was")
	check_eq(DirAccess.get_files_at(temp_dir().path_join("names")).size() + DirAccess.get_files_at(temp_dir().path_join("names/in")).size(), 0,
		"nothing outside the folder")
	check_eq(WimiStorage.free_path(dir, "Casa", ".json", 3), "", "no free one within the limit")
