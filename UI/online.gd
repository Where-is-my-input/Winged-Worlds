extends Control
## Playing with somebody over the network: open a game or join one, then, once
## both are in, who has which world and what to play. The host chooses.

const FRIENDS_EVERY := 5.0

## Finds the games open on this network, and calls out the one opened here.
var finder := WimiLanFinder.new()

var _session: NetSession = Global.online.session
var _status: Label
var _find: VBoxContainer
var _steam: Button
var _games: VBoxContainer
var _nothing: Label
var _address: LineEdit
var _waiting: VBoxContainer
var _invite: Button
var _halves := WorldHalves.new()
var _lobby: HBoxContainer
var _continue: Button
var _select: Button
var _friends: Array = []
## What the list of games shows now, so it is built anew only when it changes.
var _listed: Array = []


func _ready() -> void:
	theme = GameTheme.build()
	WorldsBackdrop.behind(self)
	var page := MarginContainer.new()
	page.set_anchors_preset(PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_top", 28)
	page.add_theme_constant_override("margin_bottom", 28)
	add_child(page)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	page.add_child(column)
	_card(column).add_child(WimiUiFactory.label("Play online", &"TitleLabel", false, HORIZONTAL_ALIGNMENT_CENTER))
	column.add_child(_halves)
	var foot := VBoxContainer.new()
	foot.custom_minimum_size.x = 460
	foot.add_theme_constant_override("separation", 12)
	_card(column).add_child(foot)
	_status = WimiUiFactory.label("", &"", true, HORIZONTAL_ALIGNMENT_CENTER)
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	foot.add_child(_status)
	_build_find(foot)
	_build_waiting(foot)
	_build_lobby(foot)
	var focus := WimiFocus.new()
	focus.root = self
	add_child(focus)
	finder.session = _session
	add_child(finder)
	finder.changed.connect(_list_games)
	Global.online.changed.connect(_show)
	_session.status.connect(_say)
	_session.connection_failed.connect(_failed)
	_session.lobbies_listed.connect(_friends_found)
	var again := Timer.new()
	again.wait_time = FRIENDS_EVERY
	again.autostart = true
	again.timeout.connect(_look_for_friends)
	add_child(again)
	if _session.is_connecting():
		_say(tr("Joining..."))
	_show()
	_look_for_friends()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _address.is_editing():
		get_viewport().set_input_as_handled()
		_back()


func _build_find(foot: Control) -> void:
	_find = _column(foot)
	_steam = _button(_find, "Open a game for Steam friends", _open_on_steam)
	_steam.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_button(_find, "Open a game on this network", _open_here)
	_nothing = WimiUiFactory.label("Looking for open games...", &"", false, HORIZONTAL_ALIGNMENT_CENTER)
	_find.add_child(_nothing)
	_games = _column(_find)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_find.add_child(row)
	_address = LineEdit.new()
	_address.name = "Address"
	_address.placeholder_text = "Address" # l10n
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.context_menu_enabled = false # Its words are the engine's, in English only.
	_address.text_submitted.connect(func(_text: String) -> void: _join_address())
	WimiMenuNav.text_row(_address)
	row.add_child(_address)
	_button(row, "Join", _join_address)
	_button(_find, "Back", _back)


func _build_waiting(foot: Control) -> void:
	_waiting = _column(foot)
	_invite = _button(_waiting, "Invite a friend", _ask_a_friend)
	_button(_waiting, "Cancel", _back)


func _build_lobby(foot: Control) -> void:
	_lobby = HBoxContainer.new()
	_lobby.alignment = BoxContainer.ALIGNMENT_CENTER
	_lobby.add_theme_constant_override("separation", 12)
	foot.add_child(_lobby)
	_continue = _button(_lobby, "Continue", Global.continueRun)
	_button(_lobby, "New game", Global.playStage.bind(0))
	_select = _button(_lobby, "Stage select", func() -> void: get_tree().change_scene_to_file("res://UI/stage_select.tscn"))
	_button(_lobby, "Swap worlds", Global.online.swap_worlds)
	_button(_lobby, "Leave", _back)


func _show() -> void:
	var online := Global.online
	var together := online.together()
	var trying := online.is_open() or _session.is_connecting() or _session.is_opening_lobby()
	_find.visible = not trying
	_waiting.visible = trying and not together
	_lobby.visible = together
	_halves.visible = together
	finder.look(_find.visible)
	_invite.visible = _session.is_steam_session() and online.is_host()
	_steam.disabled = not _session.steam.available()
	_steam.text = tr("Open a game for Steam friends") if not _steam.disabled else _session.steam.reason()
	_steam.focus_mode = Control.FOCUS_NONE if _steam.disabled else Control.FOCUS_ALL
	if together:
		_show_lobby()
	elif not online.notice.is_empty():
		_say(online.notice)
		online.notice = ""
	_list_games()
	if not get_viewport().gui_get_focus_owner() or not get_viewport().gui_get_focus_owner().is_visible_in_tree():
		_focus_first()


func _show_lobby() -> void:
	var online := Global.online
	for seat: Players.Seat in [Players.Seat.SIDE, Players.Seat.GRID]:
		_halves.who[seat].text = online.name_in(seat)
		_halves.how[seat].text = tr("You") if Global.players.is_mine(seat) else ""
	for button: Button in _lobby.get_children():
		button.visible = online.is_host() or button.name == &"Leave"
	_continue.visible = _continue.visible and not Global.progress.run().is_empty()
	_select.visible = _select.visible and Global.progress.has_choice()
	_say(tr("Ready?") if online.is_host() else tr("%s starts the game") % online.other_name())


func _focus_first() -> void:
	for part: Control in [_find, _waiting, _lobby]:
		if part.visible:
			for button: Button in part.find_children("*", "Button", true, false):
				if button.is_visible_in_tree() and not button.disabled:
					button.grab_focus()
					return


func _say(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


func _failed(reason: String) -> void:
	_show()
	_say(reason)


func _open_on_steam() -> void:
	_session.host(WimiNetSession.HostMode.STEAM_FRIENDS)
	_show()


func _open_here() -> void:
	_session.fallback_name = tr("Player %d") % 1
	_session.host_lan()
	_show()
	if Global.online.is_host():
		_say(tr("Waiting for the other player.\nThis PC's address: %s") % _own_address())


func _join_address() -> void:
	var asked := WimiNetSession.parse_command_line(["--join-lan=" + _address.text.strip_edges()], NetSession.PORT)
	if _address.text.strip_edges().is_empty():
		_say(tr("Write the other PC's address first."))
		return
	_join(str(asked["address"]), int(asked["port"]))


func _join(address: String, port := NetSession.PORT) -> void:
	_session.fallback_name = tr("Player %d") % 2
	_session.join_lan(address, port)
	_show()


func _join_friend(lobby: int) -> void:
	_session.join_steam(lobby)
	_show()


func _ask_a_friend() -> void:
	if not _session.invite_friends():
		_say(tr("Steam's window didn't open. Friends can also join from your name in their friends list."))


func _look_for_friends() -> void:
	if _find.visible and _session.steam.available():
		_session.request_lobbies(false)
	# Steam may have started since.
	if _find.visible and _steam.disabled == _session.steam.available():
		_show()


func _friends_found(entries: Array) -> void:
	_friends = entries.filter(func(entry: Dictionary) -> bool: return entry["friend"] and entry["players"] < 2)
	_list_games()


func _list_games() -> void:
	var found: Array = []
	for entry: Dictionary in _friends:
		found.append([tr("Join %s") % str(entry["host"]), entry["id"]])
	for game in finder.games():
		found.append([tr("Join the game at %s") % str(game["address"]), game])
	_nothing.visible = found.is_empty()
	if found == _listed:
		return
	_listed = found
	var had_focus := _games.is_ancestor_of(get_viewport().gui_get_focus_owner()) if get_viewport().gui_get_focus_owner() else false
	for button in _games.get_children():
		_games.remove_child(button)
		button.queue_free()
	for game: Array in found:
		var there: Variant = game[1]
		var join := _join_friend.bind(there) if there is int else _join.bind(there["address"], there["port"])
		_button(_games, game[0] as String, join).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if had_focus and _find.visible:
		_focus_first()


## Out of whatever is going on, or back to the main menu.
func _back() -> void:
	if _find.visible and not _session.is_connecting():
		Global.goHome()
		return
	Global.online.leave()
	_say("")
	_show()


## The address of this PC on its network, as the other player would write it.
static func _own_address() -> String:
	var found := Array(IP.get_local_addresses()).filter(func(address: String) -> bool:
		return address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254.") and not address.begins_with("192.168.56."))
	for start: String in ["192.168.", "10."]:
		for address: String in found:
			if address.begins_with(start):
				return address
	return found[0] if not found.is_empty() else "127.0.0.1"


func _card(column: Control) -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(card)
	return card


func _column(inside: Control) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.add_theme_constant_override("separation", 12)
	inside.add_child(made)
	return made


func _button(inside: Control, text: String, chosen: Callable) -> Button:
	var made := GameFont.keep_size(WimiUiFactory.button(text, chosen))
	made.name = text.to_pascal_case().validate_node_name()
	made.custom_minimum_size.x = 180
	inside.add_child(made)
	return made
