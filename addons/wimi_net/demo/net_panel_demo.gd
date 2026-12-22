extends Control
## A minimal multiplayer panel over a WimiNetSession: host (Steam friends,
## Steam public, LAN), list Steam lobbies, join by address, invite, leave, and
## see who is in. Works offline: without Steam the Steam buttons are disabled
## and say why, and "Add a local guest" joins this host from a second session
## in the same process (its own branch and SceneMultiplayer), so the whole
## door can be watched with one window. The panel has a SceneMultiplayer of
## its own (set on its own path), never the root's: a game that installs the
## module keeps its own networking there, which would hear the panel's peers
## come and go (and drop them, never let in by its own door). Adapted from
## Babelteca scripts/ui/multiplayer_panel.gd.

var session: WimiNetSession
var _local_guests: Array[Node] = []
## Where the session sits under the panel (and each local guest under its branch).
var _guest_at: NodePath = NodePath()
## The path the panel's own multiplayer is set on, to let it go as it leaves.
var _own_path: NodePath = NodePath()
var _steam_label: Label
var _session_label: Label
var _status_label: Label
var _offline_box: VBoxContainer
var _online_box: VBoxContainer
var _steam_buttons: Array[Button] = []
var _list: VBoxContainer
var _list_note: Label
var _refresh_button: Button
var _address: LineEdit
var _players: Label
var _invite_button: Button
var _guest_button: Button
var _timer: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_own_path = get_path()
	get_tree().set_multiplayer(SceneMultiplayer.new(), _own_path)
	session = WimiNetSession.new()
	session.name = "Net"
	var config := WimiNetConfig.new()
	config.game_tag = "WimiNetDemo"
	session.config = config
	add_child(session)
	_build()
	session.status.connect(func(text: String) -> void: _set_status(text, Color(0.75, 0.75, 0.8)))
	session.connection_failed.connect(func(reason: String) -> void: _set_status(reason, Color(1.0, 0.45, 0.4)))
	session.session_started.connect(func(_role: int) -> void: _refresh())
	session.session_ended.connect(func(reason: String) -> void:
		_set_status(reason, Color(0.75, 0.75, 0.8))
		_refresh())
	session.roster_changed.connect(_refresh)
	session.lobbies_listed.connect(_fill_list)
	_refresh()


## The session (a child) has already closed its peer on its own way out.
func _exit_tree() -> void:
	_drop_local_guests()
	if not _own_path.is_empty():
		get_tree().set_multiplayer(null, _own_path)


func _build() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 24
	scroll.offset_top = 56
	scroll.offset_right = -24
	scroll.offset_bottom = -24
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)
	v.add_child(_label(tr("Multiplayer"), 28))
	_steam_label = _label("", 16)
	v.add_child(_steam_label)
	_session_label = _label("", 18)
	v.add_child(_session_label)
	_status_label = _label("", 16)
	v.add_child(_status_label)
	v.add_child(HSeparator.new())

	_offline_box = VBoxContainer.new()
	_offline_box.add_theme_constant_override("separation", 6)
	v.add_child(_offline_box)
	_offline_box.add_child(_label(tr("Host"), 20))
	var hosts := HBoxContainer.new()
	_offline_box.add_child(hosts)
	var friends := _button(tr("Steam - friends only"), func() -> void: session.host(WimiNetSession.HostMode.STEAM_FRIENDS))
	var public := _button(tr("Steam - public"), func() -> void: session.host(WimiNetSession.HostMode.STEAM_PUBLIC))
	_steam_buttons = [friends, public]
	hosts.add_child(friends)
	hosts.add_child(public)
	hosts.add_child(_button(tr("LAN - port %d") % session.config.default_port,
		func() -> void: session.host(WimiNetSession.HostMode.LAN)))
	var head := HBoxContainer.new()
	_offline_box.add_child(head)
	var title := _label(tr("Steam sessions"), 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_refresh_button = _button(tr("Refresh"), _request_list)
	head.add_child(_refresh_button)
	_list_note = _label("", 15)
	_offline_box.add_child(_list_note)
	_list = VBoxContainer.new()
	_offline_box.add_child(_list)
	_offline_box.add_child(_label(tr("Join by address (LAN / IP)"), 20))
	var row := HBoxContainer.new()
	_offline_box.add_child(row)
	_address = LineEdit.new()
	_address.placeholder_text = "127.0.0.1  or  192.168.0.10:%d" % session.config.default_port
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.text_submitted.connect(func(_text: String) -> void: _join_address())
	row.add_child(_address)
	row.add_child(_button(tr("Join"), _join_address))

	_online_box = VBoxContainer.new()
	_online_box.add_theme_constant_override("separation", 6)
	v.add_child(_online_box)
	_players = _label("", 17)
	_online_box.add_child(_players)
	var actions := HBoxContainer.new()
	_online_box.add_child(actions)
	_invite_button = _button(tr("Invite friends (Steam)"), func() -> void:
		if not session.invite_friends():
			_set_status(tr("The Steam overlay isn't available: invite from Steam's friends list."), Color(1, 0.8, 0.4)))
	actions.add_child(_invite_button)
	_guest_button = _button(tr("Add a local guest"), _add_local_guest)
	actions.add_child(_guest_button)
	actions.add_child(_button(tr("Leave"), func() -> void:
		_drop_local_guests()
		session.leave_session()))


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 36)
	button.pressed.connect(on_press)
	return button


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5
		_refresh()


func _set_status(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)


func _refresh() -> void:
	if session == null or _steam_label == null:
		return
	var steam_ok := session.steam != null and session.steam.available()
	if steam_ok:
		_steam_label.text = tr("Steam: logged in as %s, AppID %d") % [session.steam.persona_name(), session.config.app_id]
	else:
		_steam_label.text = tr("Steam unavailable: %s LAN still works.") % session.steam.reason()
	for button in _steam_buttons:
		button.disabled = not steam_ok
		button.tooltip_text = "" if steam_ok else session.steam.reason()
	_refresh_button.disabled = not steam_ok
	if not steam_ok:
		_list_note.text = tr("The session list needs Steam running and logged in. On a LAN, join by address below.")
	var busy := session.role != WimiNetSession.Role.OFFLINE or session.in_session() or session.is_connecting()
	_offline_box.visible = not busy
	_online_box.visible = busy
	_session_label.text = session.describe()
	_invite_button.visible = session.is_steam_session()
	_guest_button.visible = session.is_host() and session.transport == WimiNetSession.Transport.ENET
	var lines := PackedStringArray()
	for id: int in session.players:
		lines.append("- %s%s%s" % [session.name_of(id), tr(" (host)") if id == 1 else "",
			tr(" - you") if id == session.my_id() else ""])
	_players.text = (tr("In the session:") + "\n" + "\n".join(lines)) if not lines.is_empty() else ""


func _request_list() -> void:
	_list_note.text = tr("Looking for friends' and public sessions...")
	session.request_lobbies()


func _fill_list(entries: Array) -> void:
	for child in _list.get_children():
		child.queue_free()
	if entries.is_empty():
		_list_note.text = tr("No sessions found.")
		return
	_list_note.text = tr("%d session(s):") % entries.size()
	for entry: Dictionary in entries:
		var row := HBoxContainer.new()
		var text := _label(WimiSteamLobbies.describe(entry, session.config), 16)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var id := int(entry["id"])
		row.add_child(_button(tr("Join"), func() -> void: session.join_steam(id)))
		_list.add_child(row)


func _join_address() -> void:
	var text := _address.text.strip_edges()
	if text.is_empty():
		text = "127.0.0.1"
	var cmd := WimiNetSession.parse_command_line(PackedStringArray(["--join-lan=" + text]), session.config.default_port)
	session.join_lan(String(cmd["address"]), int(cmd["port"]))


## A second session in this process (its own branch and SceneMultiplayer, as
## another game instance would have) joining this host over localhost. RPCs
## find a node by its path under its multiplayer's root, so the guest's session
## sits at the same path under its branch as the host's does under the panel.
func _add_local_guest() -> void:
	var branch := Node.new()
	branch.name = "LocalGuest%d" % (_local_guests.size() + 1)
	get_tree().root.add_child(branch)
	get_tree().set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var at := get_path_to(session)
	_guest_at = at
	var parent: Node = branch
	for i in at.get_name_count() - 1:
		var step := Node.new()
		step.name = at.get_name(i)
		parent.add_child(step)
		parent = step
	var guest := WimiNetSession.new()
	guest.name = at.get_name(at.get_name_count() - 1)
	guest.config = session.config
	guest.fallback_name = tr("Local guest %d") % (_local_guests.size() + 1)
	parent.add_child(guest)
	_local_guests.append(branch)
	guest.join_lan("127.0.0.1", session.config.default_port)


func _drop_local_guests() -> void:
	for branch in _local_guests:
		if is_instance_valid(branch):
			var net := branch.get_node_or_null(_guest_at) as WimiNetSession
			if net != null:
				net.leave_session()
			var path := branch.get_path()
			branch.free()
			get_tree().set_multiplayer(null, path)
	_local_guests.clear()
