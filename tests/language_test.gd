extends "res://tests/game_case.gd"
## The game in its twelve languages: every text is translated, the choice is kept and
## shows at once, and nothing is cut.

const ENGLISH := "en"
## What a screen shows as it is: people, and what is printed on the keys and buttons.
const AS_THEY_ARE: Array[String] = ["Ikkisoad", "Makaai", "Back / Share", "A", "D", "P", "R", "W"]
## wimi_net's messages no player of this game gets to: Steam kept off on purpose,
## something the game says or prevents itself, and descriptions it never asks for.
const NEVER_SHOWN: Array[String] = ["steam_off_opted_out", "steam_off_server", "steam_off_tests", "steam_off_headless",
	"steam_old_editor_dll", "enter_address", "status_hosting_lan", "status_the_host", "you_left", "left_for_other",
	"snapshot_corrupt", "lobby_friend", "steam_host_no_answer"]

var settings: GameSettings
var config: WimiL10nConfig
var pseudo: WimiPseudoTranslation


func before_each() -> void:
	super()
	settings = get_node("/root/Settings")
	settings.reset_all()
	config = (load("res://tools/l10n_config.gd") as GDScript).new()


func after_each() -> void:
	if pseudo:
		pseudo.turn_off()
		pseudo = null
	settings.system_locale = ENGLISH
	settings.reset_all()
	TranslationServer.set_locale(ENGLISH)
	Global.players.seat_one()
	await super()


func template() -> Dictionary:
	return WimiL10nCatalog.parse(FileAccess.get_file_as_string(config.template_path))


func test_every_text_is_in_the_template() -> void:
	var scan := WimiL10nScan.new(config)
	scan.scan_all()
	check_eq(scan.untranslated, PackedStringArray(), "strings no language can change")
	var changes := WimiL10nCatalog.template_changes(template(), scan.entries)
	check_eq(changes["added"], PackedStringArray(), "run addons/wimi_l10n/extract.gd -- --update")
	check_eq(changes["gone"], PackedStringArray(), "run addons/wimi_l10n/extract.gd -- --update")


func test_every_language_has_every_text() -> void:
	check_eq(settings.language_codes.size(), 12)
	check_eq(settings.language_names.size(), 12)
	for code in settings.language_codes:
		if code == ENGLISH:
			continue
		var found := WimiL10nCatalog.check(template(), WimiL10nCatalog.parse(FileAccess.get_file_as_string("res://locale/%s.po" % code)))
		check_eq(found["missing"], PackedStringArray(), code)
		check_eq(found["bad"], PackedStringArray(), code + ": its %s and %d")
		settings.set_language(code)
		check_eq(TranslationServer.get_locale(), code)
		check_ne(tr("Settings"), "Settings", code + " is loaded")


func test_the_japanese_menus_talk_like_japanese_games() -> void:
	var catalog := WimiL10nCatalog.parse(FileAccess.get_file_as_string("res://locale/ja.po"))
	check_eq(catalog["New game"]["str"], "はじめから")
	check_eq(catalog["Continue"]["str"], "つづきから")
	for id: String in catalog:
		check(not str(catalog[id]["str"]).contains("あなた"), id)


## The template lists the modules' texts by hand: a new one in a module shows here.
func test_the_messages_of_the_connection_are_all_known() -> void:
	var texts := template()
	var net: NetSession = get_node("/root/Net")
	for key: String in WimiNetConfig.DEFAULT_TEXTS:
		if not key in NEVER_SHOWN and not key.begins_with("describe_"):
			var text: String = net.config.texts.get(key, WimiNetConfig.DEFAULT_TEXTS[key])
			check(texts.has(text), "%s: %s" % [key, text])
	for table: Dictionary in [WimiInputEvents.AXIS_NAMES, WimiInputEvents.MOUSE_BUTTON_NAMES]:
		for names: Variant in table.values():
			for text: String in (names if names is Array else [names]):
				check(texts.has(text), text)


func test_the_credits_headings_are_known() -> void:
	var menu := await open("res://UI/main_menu.tscn")
	var texts := template()
	for label: Label in menu.credits.find_children("*", "Label"):
		for line in label.text.split("\n", false):
			# "Work - author", a site, or one of the two who made the game.
			if not line.contains(" - ") and not line.contains(".org/") and not line in AS_THEY_ARE:
				check(texts.has(line), "for credits.gd: " + line)


func test_the_game_starts_in_the_system_s_language() -> void:
	for pair: Array in [["pt_PT", "pt_BR"], ["pt_BR", "pt_BR"], ["zh_HK", "zh_TW"], ["zh_SG", "zh_CN"], ["es_MX", "es"], ["ja_JP", "ja"], ["it_IT", "en"], ["en_GB", "en"]]:
		settings.system_locale = pair[0]
		settings._apply_language()
		check_eq(TranslationServer.get_locale(), pair[1], pair[0] as String)


func test_a_browser_offers_every_language() -> void:
	for code: String in GameSettings.LANGUAGES:
		check(GameSettings.can_show(GameSettings.LANGUAGES[code] as String, true), code)


func test_the_font_has_every_letter_of_every_language() -> void:
	for code: String in GameSettings.LANGUAGES:
		settings.set_language(code)
		check_eq(GameFont.current().base_font, GameFont.FILES.get(code, GameFont.FILES[""]), code)
		if code == ENGLISH:
			continue
		var catalog := WimiL10nCatalog.parse(FileAccess.get_file_as_string("res://locale/%s.po" % code))
		for id: String in catalog:
			check(GameSettings.can_show((id + str(catalog[id]["str"])).replace("\n", "").replace("\u0004", ""), true), "%s: %s" % [code, catalog[id]["str"]])


func test_the_chosen_language_shows_at_once_and_is_kept() -> void:
	var menu := await open("res://UI/main_menu.tscn")
	menu._on_settings_pressed()
	var chooser: OptionButton = menu.settings_menu.find_child("Language", true, false)
	check_eq(chooser.item_count, 13, "the system's, and twelve")
	chooser.grab_focus()
	var german := settings.language_codes.find("de") + 1
	check_eq(chooser.get_item_text(german), "Deutsch")
	chooser.select(german)
	chooser.item_selected.emit(german)
	await settle()
	check(menu.settings_menu.is_open())
	check_eq((menu.settings_menu.find_child("Title", true, false) as Label).text, "Einstellungen")
	check_eq(focused(), "Language", "the player stays where they were")
	check_eq(menu.credits_button.atr(menu.credits_button.text), "Credits")
	check_eq(menu.play.atr(menu.play.text), "Spielen")
	var kept := settings.to_config()
	settings.reset_all()
	check_eq(TranslationServer.get_locale(), ENGLISH)
	settings.from_config(kept)
	settings.apply_all()
	check_eq(settings.language, "de")
	check_eq(TranslationServer.get_locale(), "de")


func test_the_hints_in_a_stage_change_too() -> void:
	var stage := await open_stage(2)
	var hint: ControlsHint = stage.get_children().filter(func(node: Node) -> bool: return node is ControlsHint)[0]
	check(hint._grid.text.contains("Step: Up / Left"), hint._grid.text)
	settings.set_language("pt_BR")
	await settle()
	check(hint._side_view.text.contains("Pular: W"), hint._side_view.text)
	check(hint._grid.text.contains("Andar: Cima / Esquerda"), hint._grid.text)


func test_keys_and_buttons_keep_their_names() -> void:
	settings.set_language("de")
	check_eq(GameSettings.input_name(WimiInputEvents.key(KEY_SPACE)), "Leertaste")
	check_eq(GameSettings.input_name(WimiInputEvents.key(KEY_A)), "A")
	check_eq(GameSettings.input_name(WimiInputEvents.pad_button(JOY_BUTTON_BACK), WimiInputEvents.PadStyle.XBOX), "Back", "not what the menus call going back")
	var menu := await open("res://UI/main_menu.tscn")
	menu.settings_menu.open()
	menu.settings_menu._begin_capture("pause", WimiInputEvents.Slot.KEYBOARD)
	menu.settings_menu._finish_capture(WimiInputEvents.key(KEY_HOME))
	check(menu.settings_menu._hint.text.contains("Pos1"), menu.settings_menu._hint.text)


## Every screen as [its name, a call that shows it and gives its root].
func screens() -> Array[Array]:
	return [
		["main menu", _main_menu], ["settings", _settings_menu], ["stage select", open.bind("res://UI/stage_select.tscn")],
		["two players", _two_players.bind(false)], ["two joined", _two_players.bind(true)],
		["online", _online.bind(false)], ["online lobby", _online.bind(true)], ["game over", open.bind("res://UI/game_over.tscn")],
	]


func _main_menu() -> Node:
	Global.progress.reach(12)
	Global.progress.keep_run(3, 2, 50.0)
	return await open("res://UI/main_menu.tscn")


func _settings_menu() -> Node:
	return (await _main_menu()).settings_menu


func _two_players(both: bool) -> Node:
	var join := await open("res://UI/two_players.tscn")
	if both:
		join.joined.assign([Players.KEYBOARD, Players.KEYBOARD])
		join._show()
	return join


func _online(together: bool) -> Node:
	var screen := await open("res://UI/online.tscn")
	screen._steam.text = tr("Open a game for Steam friends")
	if together:
		for part: Control in [screen._find, screen._waiting]:
			part.visible = false
		for part: Control in [screen._lobby, screen._halves] + screen._lobby.get_children():
			part.visible = true
		# Players may be called what a button says.
		screen._halves.who[0].text = "Continue"
		screen._halves.who[1].text = "Back"
		screen._halves.how[0].text = tr("You")
	return screen


func test_every_screen_goes_through_the_translation_once() -> void:
	pseudo = WimiPseudoTranslation.turn_on(true)
	var fixed := PackedStringArray(settings.language_names)
	fixed.append_array(AS_THEY_ARE)
	for screen: Array in screens():
		var root: Node = await (screen[1] as Callable).call()
		await settle()
		if screen[0] == "online lobby":
			check_eq(WimiPseudoTranslation.problems(root._halves, ["Continue", "Back"]), PackedStringArray(), "the players' names")
			root._halves.free()
		# The credits' works and authors stay as they are, and the module asks for the words
		# printed on a controller's buttons, which no language has.
		check_eq(Array(WimiPseudoTranslation.problems(root, fixed)).filter(func(line: String) -> bool:
			return not line.begins_with("credits/") and not line.contains("_1 (text): a name")), [], screen[0] as String)
	var stage := await open_stage(2)
	stage.pause_menu.open()
	check_eq(Array(WimiPseudoTranslation.problems(stage, fixed)).filter(func(line: String) -> bool:
		return not line.contains("_1 (text): a name")), [], "a stage, paused")


func test_nothing_is_cut_in_any_language() -> void:
	for screen: Array in screens() + [["pause", _pause]]:
		var root: Node = await (screen[1] as Callable).call()
		for code in settings.language_codes:
			settings.set_language(code)
			await get_tree().process_frame
			await get_tree().process_frame
			if screen[0] == "settings":
				var tabs: TabContainer = root._tabs
				root.open()
				for tab in tabs.get_tab_count():
					tabs.current_tab = tab
					await get_tree().process_frame
					_check_fits(root, "%s, %s %d" % [code, screen[0], tab])
			else:
				if screen[0] == "two joined":
					root._show()
				await get_tree().process_frame
				_check_fits(root, "%s, %s" % [code, screen[0]])
		settings.set_language("")


func _pause() -> Node:
	Global.progress.reach(12)
	var stage := await open_stage(2)
	stage.pause_menu.open()
	return stage.pause_menu


func _check_fits(root: Node, where: String) -> void:
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for control: Control in root.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or not (control is Button or control is Label):
			continue
		var text: String = control.atr(control.get("text") as String)
		var drawn := control.get_theme_font_size("font_size")
		check(text.is_empty() or drawn % GameFont.SMALL == 0, "%s: its pixels are uneven at %d: %s" % [where, drawn, text])
		if text.is_empty() or _in_a_scroll(control):
			if not control is Button or text.is_empty():
				continue
		elif not screen.grow(1.0).encloses(control.get_global_rect()):
			check(false, "%s: off the screen: %s" % [where, text])
		if control is Button:
			var size_ := control.get_theme_font_size("font_size")
			var style := control.get_theme_stylebox("normal")
			var room := control.size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)
			var width := control.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
			check(width <= room + 1.0, "%s: cut: %s (%d of %d)" % [where, text, width, room])


func _in_a_scroll(control: Control) -> bool:
	var above := control.get_parent()
	while above:
		if above is ScrollContainer:
			return true
		above = above.get_parent()
	return false
