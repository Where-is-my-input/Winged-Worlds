extends WimiTestCase
## WimiStorage used by an editor plugin. The editor runs only @tool scripts: in
## any other, static settings have no value, and a write took the disk for full.

const MODULE := "res://addons/wimi_storage"
const PLUGIN := "@tool
extends EditorPlugin

const Storage := preload(\"res://addons/wimi_storage/wimi_storage.gd\")
const Store := preload(\"res://addons/wimi_storage/wimi_json_store.gd\")
const Lines := preload(\"res://addons/wimi_storage/wimi_json_lines.gd\")


func _enter_tree() -> void:
	var out: Array = []
	for text: String in [\"one\", \"two\"]:
		out.append(Storage.write_text(\"res://made.txt\", text))
	out.append(FileAccess.get_file_as_string(\"res://made.txt\"))
	out.append(FileAccess.get_file_as_string(\"res://made.txt.bak\"))
	var store: RefCounted = Store.new(\"res://made.json\", 1)
	store.call(\"set_value\", \"coins\", 3)
	out.append(store.call(\"write\"))
	var again: RefCounted = Store.new(\"res://made.json\", 1)
	again.call(\"read\")
	out.append(again.call(\"get_value\", \"coins\"))
	out.append(Lines.append(\"res://made.jsonl\", {\"n\": 1}))
	out.append(Lines.read(\"res://made.jsonl\").size())
	print(\"PLUGIN WROTE \", JSON.stringify(out))
"


func test_an_editor_plugin_can_write() -> void:
	var project := temp_dir().path_join("editor_project")
	var plugin := project.path_join("addons/writer")
	var module := project.path_join("addons/wimi_storage")
	for folder: String in [plugin, module]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for file: String in ["wimi_storage.gd", "wimi_json_store.gd", "wimi_json_lines.gd"]:
		_put(module.path_join(file), FileAccess.get_file_as_string(MODULE.path_join(file)))
	_put(plugin.path_join("plugin.gd"), PLUGIN)
	_put(plugin.path_join("plugin.cfg"), "[plugin]\n\nname=\"Writer\"\ndescription=\"\"\nauthor=\"\"\nversion=\"1\"\nscript=\"plugin.gd\"\n")
	# The class names first, as in a project that was opened before; then the plugin.
	_put(project.path_join("project.godot"), "config_version=5\n\n[application]\n\nconfig/name=\"Editor writes\"\n")
	var said := _editor(project)
	_put(project.path_join("project.godot"), "config_version=5\n\n[application]\n\nconfig/name=\"Editor writes\"\n"
		+ "\n[editor_plugins]\n\nenabled=PackedStringArray(\"res://addons/writer/plugin.cfg\")\n")
	said = _editor(project)
	check(said.contains("PLUGIN WROTE [0,0,\"two\",\"one\",true,3.0,0,1]"), "text, its backup, a document and a log line: %s" % said.right(1500))


func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## Opens `project` in a headless editor that imports and quits; what it printed.
func _editor(project: String) -> String:
	var folder := ProjectSettings.globalize_path(project)
	var output: Array = []
	OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", folder, "--import",
		"--log-file", folder.path_join("editor.log")]), output, true)
	return "" if output.is_empty() else str(output[0])
