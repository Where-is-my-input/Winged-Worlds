extends WimiL10nConfig
## What the scan for texts reads in this game (see addons/wimi_l10n/README.md).


func _init() -> void:
	template_path = "res://locale/winged_worlds.pot"
	script_dirs = PackedStringArray(["res://", "res://tools/l10n"])
	skip_files = {
		"res://UI/credits.tscn": "credits.gd translates it line by line",
		"res://system/debug.tscn": "a debug scene the game never opens",
		"res://system/debug.gd": "a debug scene the game never opens",
	}
	key_functions["WimiUiFactory.button"] = [0]
	key_functions["WimiUiFactory.label"] = [0]
	key_functions["_button"] = [1]
	key_functions["_add"] = [1]
	key_functions["_group"] = [0]
	hidden_functions.append_array(["shown_input", "_character", "parse_command_line"])
	hidden_properties.append("audio_buses")
	skip_files["res://UI/game_theme.gd"] = "only colours"
