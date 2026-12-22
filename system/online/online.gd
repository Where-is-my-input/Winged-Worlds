class_name Online
extends Node
## Playing with somebody over the network, on `Global.online`: who has which
## world, starting stages together, and what happens when one leaves. A stage's
## own part is `OnlineStage`.

## The other player came or went, or the worlds were swapped.
signal changed

const SCREEN := "res://UI/online.tscn"

## The connection; null where there is none (the web version).
var session: NetSession = null
var link: OnlineLink:
	get: return session.link if session else null
## What the online screen should tell first ("Ana left").
var notice := ""

## The world the host plays.
var _host_seat := Players.Seat.SIDE
## Leaving because the player here chose to.
var _leaving := false


func _ready() -> void:
	session = get_node_or_null("/root/Net") as NetSession
	if session == null or not is_possible():
		session = null
		return
	session.peer_joined.connect(_joined)
	session.peer_left.connect(_left)
	session.session_started.connect(_started)
	session.session_ended.connect(_ended)
	session.roster_changed.connect(changed.emit)
	session.invite_handler = _invited
	session.link.heard.connect(_heard)
	if not WimiSettings.is_script_run():
		_from_the_command_line.call_deferred()


## Neither Steam nor a direct connection runs in a browser.
static func is_possible() -> bool:
	return not OS.has_feature("web")


func is_open() -> bool:
	return session != null and session.in_session()


## Two players, connected.
func together() -> bool:
	return is_open() and session.other() != 0


func is_host() -> bool:
	return session != null and session.is_host()


func is_guest() -> bool:
	return session != null and session.is_guest()


func other_name() -> String:
	return session.name_of(session.other()) if together() else ""


func name_in(seat: Players.Seat) -> String:
	if not is_open():
		return ""
	return session.name_of(session.my_id()) if Global.players.is_mine(seat) else other_name()


func swap_worlds() -> void:
	if is_host():
		_host_seat = _other_seat(_host_seat)
		_take_seats()


## Host: the stage at Global.currentStage starts for both, `after` seconds from now.
func start(after: float) -> void:
	if is_host() and together():
		link.say(OnlineLink.Kind.START, {"stage": Global.currentStage, "deaths": Global.deaths,
				"time": Global.timer.time, "after": after})


## Host: out of the stage, the guest back to the online screen.
func call_back() -> void:
	link.say(OnlineLink.Kind.LOBBY)


## Leaves the other player, by choice: the caller goes where it wants next.
func leave() -> void:
	if session == null:
		return
	_leaving = true
	session.leave_session()
	_leaving = false
	if Global.players.is_online():
		Global.players.seat_one()


func go_to_screen() -> void:
	Global.leaveRun()
	get_tree().paused = false
	var now := get_tree().current_scene
	if now == null or now.scene_file_path != SCREEN:
		get_tree().change_scene_to_file(SCREEN)


func _from_the_command_line() -> void:
	if not session.start_from_command_line().is_empty():
		go_to_screen()


func _started(_role: int) -> void:
	link.reset()
	notice = ""
	changed.emit()


func _joined(_id: int, _info: Dictionary) -> void:
	if is_host():
		link.reset()
		_take_seats()


func _take_seats() -> void:
	Global.players.seat_online(_host_seat)
	link.say(OnlineLink.Kind.SEATS, _other_seat(_host_seat))
	changed.emit()


func _left(_id: int, info: Dictionary) -> void:
	if is_host() and not _leaving:
		_back_with(tr("%s left") % str(info.get("name", "")))


func _ended(reason: String) -> void:
	if not _leaving:
		_back_with(reason)


func _back_with(words: String) -> void:
	notice = words
	Global.players.seat_one()
	# The results stay until they are read; they lead to the online screen.
	var now := get_tree().current_scene
	if now == null or now.scene_file_path != "res://UI/game_over.tscn":
		go_to_screen()
	changed.emit()


## A Steam invite taken: the run is kept, and the screen shows it connecting.
func _invited(lobby_id: int) -> bool:
	leave()
	notice = ""
	go_to_screen()
	session.join_steam(lobby_id)
	changed.emit()
	return true


func _heard(kind: OnlineLink.Kind, value: Variant) -> void:
	match kind:
		OnlineLink.Kind.SEATS:
			if value in [Players.Seat.SIDE, Players.Seat.GRID]:
				Global.players.seat_online(value as Players.Seat)
				changed.emit()
		OnlineLink.Kind.START:
			var said: Dictionary = value
			Global.follow(clampi(whole(said.get("stage")), 0, Stages.ORDER.size()), maxi(0, whole(said.get("deaths"))),
					seconds(said.get("time")), minf(seconds(said.get("after")), 5.0))
		OnlineLink.Kind.LOBBY:
			go_to_screen()


static func whole(value: Variant) -> int:
	return value if value is int else 0


static func seconds(value: Variant) -> float:
	return maxf(0.0, value) if value is float and is_finite(value as float) else 0.0


static func _other_seat(seat: Players.Seat) -> Players.Seat:
	return Players.Seat.GRID if seat == Players.Seat.SIDE else Players.Seat.SIDE
