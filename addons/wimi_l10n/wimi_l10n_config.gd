class_name WimiL10nConfig
extends Resource
## What WimiL10nScan reads and how it tells a text players see from any other
## string. A game's own is a script that extends this and fills it in _init();
## the defaults are Godot's own names.
##
##   # res://tools/l10n_config.gd
##   extends WimiL10nConfig
##
##   func _init() -> void:
##       template_path = "res://locale/mygame.pot"
##       skip_files["res://signs/shop_names.gd"] = "shop names stay as they are"
##       text_functions["_label"] = [0]

## The template (.pot) of the game's texts.
@export var template_path: String = "res://locale/game.pot"
## Where each language's <code>.po is.
@export var catalog_dir: String = "res://locale"

@export_group("What is read")
## Folders whose .gd files are read, with everything under them.
@export var script_dirs: PackedStringArray = PackedStringArray(["res://"])
## Folders whose .tscn files are read.
@export var scene_dirs: PackedStringArray = PackedStringArray(["res://"])
## Folders left out. Those that start with a dot, and those with a .gdignore,
## always are.
@export var skip_dirs: PackedStringArray = PackedStringArray(["res://addons", "res://tests", "res://build", "res://tools"])
## Files left out: path -> why.
@export var skip_files: Dictionary = {}

@export_group("Scripts")
## Calls that translate, or only mark, a text: name -> the places (from 0) of
## the arguments that are keys. A name with a dot ("Net.message") counts only
## when called on that object.
@export var key_functions: Dictionary = {
	"tr": [0], "atr": [0], "translate": [0], "tr_n": [0, 1], "atr_n": [0, 1], "translate_plural": [0, 1],
	"WimiMsg.make": [0],
}
## Calls that show what they are given: name -> the places of those arguments.
## Any letter in a literal there has to go through a key function.
@export var text_functions: Dictionary = {
	"set_text": [0], "set_tooltip_text": [0], "set_placeholder": [0], "add_text": [0], "append_text": [0],
	"add_item": [0], "add_icon_item": [1], "add_check_item": [0], "add_radio_check_item": [0], "add_separator": [0],
	"add_submenu_item": [0], "set_item_text": [1], "set_item_tooltip": [1], "add_tab": [0], "set_tab_title": [1],
	"set_tab_tooltip": [1], "draw_string": [2], "draw_string_outline": [2], "draw_multiline_string": [2],
	"add_button": [0], "add_cancel_button": [0],
}
## Fields of a dictionary whose value is a text (or a list of them) translated
## where it is shown: with "title", {"id": "hall", "title": "The Hall"} marks "The Hall".
@export var key_fields: PackedStringArray = PackedStringArray()
## Constants, variables and parameters that hold such texts, at any depth: with
## "LINES", const LINES: Array[String] = [...].
@export var key_variables: PackedStringArray = PackedStringArray()
## Whether one capitalised word on its own ("Rain") reads as a text. Off, for a game whose
## poses, bones and materials are named so, it is caught only where it is shown directly,
## like a lower-case one.
@export var lone_words: bool = true
## Properties, or variables, whose text is shown.
@export var text_properties: PackedStringArray = PackedStringArray([
	"text", "tooltip_text", "placeholder_text", "dialog_text", "ok_button_text", "cancel_button_text",
])
## Calls that never show what they are given.
@export var hidden_functions: PackedStringArray = PackedStringArray([
	"print", "prints", "printt", "printraw", "printerr", "print_rich", "print_debug", "print_verbose",
	"push_warning", "push_error", "assert", "breakpoint",
	"get_node", "get_node_or_null", "has_node", "find_child", "find_children", "load", "preload", "NodePath",
	"StringName", "connect", "disconnect", "is_connected", "emit_signal", "has_signal", "add_user_signal",
	"has_method",
	"has", "erase", "has_meta", "remove_meta",
	"add_to_group", "remove_from_group", "is_in_group", "get_nodes_in_group", "get_first_node_in_group", "call_group",
	"set_group", "set_shader_parameter", "get_shader_parameter", "set_instance_shader_parameter",
	"has_section", "has_section_key", "get_section_keys", "erase_section",
	"get_setting", "has_setting", "set_setting", "get_setting_with_override",
	"is_action", "is_action_pressed", "is_action_released", "is_action_just_pressed", "is_action_just_released",
	"get_action_strength", "get_axis", "get_vector", "has_action", "add_action", "erase_action",
	"action_get_events", "action_add_event", "action_erase_event", "event_is_action",
	"begins_with", "ends_with", "contains", "containsn", "find", "findn", "rfind", "count", "replace", "replacen",
	"split", "rsplit", "get_slice", "trim_prefix", "trim_suffix", "match", "matchn", "compile", "create_from_string",
	"class_exists", "is_class", "get_singleton", "has_singleton", "has_feature",
	"add_theme_color_override", "add_theme_font_override", "add_theme_font_size_override",
	"add_theme_constant_override", "add_theme_stylebox_override", "add_theme_icon_override",
	"get_theme_color", "get_theme_font", "get_theme_font_size", "get_theme_constant", "get_theme_stylebox",
	"get_theme_icon", "set_color", "set_font", "set_font_size", "set_constant", "set_stylebox", "set_icon",
	"set_type_variation", "tween_property", "tween_method", "play", "has_animation", "get_animation", "travel",
	"file_exists", "dir_exists", "path_join", "remove", "rename", "copy", "get_environment", "has_environment",
	"get_bus_index", "find_bone", "shell_open", "execute", "create_process", "parse_string", "warn", "log",
	"export_group", "export_subgroup", "export_category", "export_range", "export_file", "export_enum",
	"rpc_config", "add_child_named",
])
## Calls some of whose arguments are names and never shown: name -> the places of
## those. The others may be shown (what get() falls back to).
@export var hidden_arguments: Dictionary = {
	"get": [0], "set": [0], "get_or_add": [0], "set_deferred": [0], "set_indexed": [0], "get_indexed": [0],
	"get_meta": [0], "set_meta": [0], "get_value": [0, 1], "set_value": [0, 1], "call": [0], "callv": [0],
	"call_deferred": [0],
}
## Properties and variables that never hold a text. A name that ends in _path,
## _dir, _file, _scene, _group, _action, _key or _id (in either case) never does.
@export var hidden_properties: PackedStringArray = PackedStringArray([
	"name", "unique_name", "theme_type_variation", "type", "id", "key", "kind", "action", "bus", "animation",
	"group", "path", "scene", "code", "shader", "source_code", "locale", "language", "tag",
	"editor_description", "resource_name", "resource_path",
])

@export_group("Scenes")
## Properties whose text is shown (and translated by the node itself), besides
## a TabContainer's tabs and an OptionButton's or a menu's items.
@export var scene_properties: PackedStringArray = PackedStringArray([
	"text", "tooltip_text", "placeholder_text", "title", "dialog_text", "ok_button_text", "cancel_button_text",
])
