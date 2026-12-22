extends SceneTree
## Writes the template (.pot) of a game's texts from its scripts and scenes, and
## checks it and the translations against them:
##
##   godot --headless --path . --script res://addons/wimi_l10n/extract.gd -- [options]
##
##   --config=res://tools/l10n_config.gd   the game's WimiL10nConfig (this is
##               where it is looked for when not given)
##   --check     writes nothing: the texts the template lacks or that are gone
##               from the game, the strings that aren't translated, and what
##               each .po lacks or gets wrong. Exit 1 when the template is old, a
##               string isn't translated or a translation is wrong
##   --update    also brings each .po in line with the new template

const CONFIG_PATH := "res://tools/l10n_config.gd"


func _initialize() -> void:
	quit(run(OS.get_cmdline_user_args()))


## The exit code of a run with `args`.
static func run(args: PackedStringArray) -> int:
	var config_path := CONFIG_PATH
	for arg: String in args:
		if arg.begins_with("--config="):
			config_path = arg.trim_prefix("--config=")
	if not ResourceLoader.exists(config_path):
		printerr("no such config: %s (see WimiL10nConfig)" % config_path)
		return 2
	var config: WimiL10nConfig = (load(config_path) as GDScript).new()
	var scan := WimiL10nScan.new(config)
	scan.scan_all()
	for text: String in scan.untranslated:
		print("not translated: ", text)
	if args.has("--check"):
		return _check(config, scan)
	var error := _write(config.template_path, WimiL10nCatalog.pot_text(scan.entries, ProjectSettings.get_setting("application/config/name")))
	if error != OK:
		printerr("can't write %s (%s)" % [config.template_path, error_string(error)])
		return 1
	print("%d texts written to %s, %d strings not translated" % [scan.entries.size(), config.template_path, scan.untranslated.size()])
	if args.has("--update"):
		var template := _read(config.template_path)
		for path: String in catalogs(config):
			_write(path, WimiL10nCatalog.updated_po(template, _read(path)))
			print("%s: %d to translate" % [path, (WimiL10nCatalog.check(template, _read(path))["missing"] as PackedStringArray).size()])
	return 0


static func _check(config: WimiL10nConfig, scan: WimiL10nScan) -> int:
	var template := _read(config.template_path)
	var changes := WimiL10nCatalog.template_changes(template, scan.entries)
	for kind: String in changes:
		for key: String in changes[kind]:
			print("%s: %s" % [kind, key.c_escape()])
	var wrong := not (changes["added"] as PackedStringArray).is_empty() or not (changes["gone"] as PackedStringArray).is_empty() \
		or not scan.untranslated.is_empty()
	for path: String in catalogs(config):
		var found := WimiL10nCatalog.check(template, _read(path))
		print("%s: %d missing" % [path, (found["missing"] as PackedStringArray).size()])
		for line: String in found["bad"]:
			print("  wrong: ", line)
			wrong = true
	print("%d texts, %s" % [scan.entries.size(), "to put right" if wrong else "all in order"])
	return 1 if wrong else 0


## Every <code>.po of the game.
static func catalogs(config: WimiL10nConfig) -> PackedStringArray:
	var out := PackedStringArray()
	if DirAccess.dir_exists_absolute(config.catalog_dir):
		for file: String in DirAccess.get_files_at(config.catalog_dir):
			if file.ends_with(".po"):
				out.append(config.catalog_dir.path_join(file))
	return out


static func _read(path: String) -> Dictionary:
	return WimiL10nCatalog.parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}


static func _write(path: String, text: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	return OK
