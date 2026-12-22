extends "res://tests/game_case.gd"
## Playing over the network. The game under test is one side; the other is a
## second connection in this process, whose player does what the test says.

const SCREEN := "res://UI/online.tscn"
const MENU := "res://UI/main_menu.tscn"
const K := OnlineLink.Kind

var net: NetSession
var friend: NetSession
var branch: Node
## What the friend was told, as [kind, value].
var told: Array = []
var places: Array[Vector2] = []


func before_each() -> void:
	super()
	net = get_node("/root/Net")
	branch = Node.new()
	branch.name = "Friend"
	get_tree().root.add_child(branch)
	get_tree().set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	friend = NetSession.new()
	friend.name = "Net"
	friend.fallback_name = "Ana"
	branch.add_child(friend)
	friend.link.heard.connect(func(kind: int, value: Variant) -> void: told.append([kind, value]))
	friend.link.seen.connect(func(_t: int, at: Vector2, _v: Vector2, _g: bool, _f: int) -> void: places.append(at))
	told.clear()
	places.clear()


func after_each() -> void:
	Global.online.leave()
	friend.leave_session()
	await settle()
	Global._in_run = false
	Global.online._host_seat = Players.Seat.SIDE
	Global.online.notice = ""
	var path := branch.get_path()
	branch.free()
	get_tree().set_multiplayer(null, path)
	await super()


func test_the_menu_leads_to_a_game_for_two() -> void:
	var menu := await open(MENU)
	menu.online.grab_focus()
	await pad(JOY_BUTTON_A)
	check(await scene_is(SCREEN), "the menu opens it")
	await settle()
	var screen := get_tree().current_scene
	check(screen._find.visible, "it asks how to play")
	check(screen._steam.disabled, "without Steam, no Steam game")
	check_eq(focused(), "OpenAGameOnThisNetwork", "the pad has somewhere to start")
	var port := _free_port()
	net.host_lan(port, "127.0.0.1")
	screen._show()
	check(screen._waiting.visible, "a game waits for somebody")
	friend.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return screen._lobby.visible), "both are in")
	await settle()
	check_eq(screen._halves.who[Players.Seat.GRID].text, "Ana", "the friend has the dark world")
	check_eq(told.back(), [K.SEATS, Players.Seat.GRID], "and was told")
	screen._lobby.get_node("SwapWorlds").pressed.emit()
	check(await wait_until(func() -> bool: return told.back() == [K.SEATS, Players.Seat.SIDE]), "they swap")
	check(Global.players.is_mine(Players.Seat.GRID) and not Global.players.is_mine(Players.Seat.SIDE), "the host has the dark one")
	screen._lobby.get_node("NewGame").pressed.emit()
	check(await scene_is("res://stages/stage_2.tscn"), "the host starts it")
	check(await wait_until(func() -> bool: return _heard(K.START).size() == 1), "for both")


func test_the_host_shows_what_the_guest_does() -> void:
	var stage := await _hosting(0)
	var hero := grid()
	check(not hero.is_mine(), "the grid is the friend's")
	await key(KEY_W)
	check(await wait_until(func() -> bool: return _heard(K.LEAP).size() == 1), "a jump here is told")
	check(await wait_until(func() -> bool: return places.size() > 5), "and where the character is")
	var at := hero.position
	await key(KEY_DOWN, 6)
	await key(KEY_RIGHT, 6)
	check_eq(hero.position, at, "no key here moves it")
	var flips := [0]
	Global.topdownColorSwap.connect(func() -> void: flips[0] += 1)
	friend.link.say(K.STEP, at + Vector2(0, 64))
	check(await wait_until(func() -> bool: return hero.position == at + Vector2(0, 64)), "its player's step is shown")
	check_eq(flips[0], 1, "and flips once")
	await settle()
	check(_heard(K.STEP).is_empty(), "nothing is told back")
	hero.die()
	check(not stage.busy, "only its own player's game says it died")


func test_a_guest_plays_its_own_character_and_sees_the_other() -> void:
	await _visiting(0)
	var hero := platformer()
	check(not hero.is_mine() and grid().is_mine(), "the guest has the grid")
	await key(KEY_D, 10)
	var from := hero.global_position
	for i in 30:
		friend.link.show_place(i * 2, from + Vector2(i * 4.0, 0), Vector2(120, 0), true, 1)
		await physics_frames(2)
	check(hero.global_position.x > from.x + 80.0, "the other character follows its player")
	check(hero.on_ground, "on its feet")
	friend.link.show_place(200, Vector2(NAN, 0), Vector2.ZERO, true, 1)
	friend.link.show_place(202, Vector2(1e9, 0), Vector2.ZERO, true, 1)
	await settle()
	check(hero.global_position.is_finite() and hero.global_position.x < 5000.0, "nonsense is not shown")


func test_the_guest_asks_and_the_host_restarts() -> void:
	var stage := await _visiting(0)
	await key(KEY_R)
	check(await wait_until(func() -> bool: return _heard(K.AGAIN) == [false]), "the host is asked")
	check(not stage.busy, "and the game goes on until it answers")
	grid().die()
	check(stage.busy, "after a death nothing counts")
	check(await wait_until(func() -> bool: return _heard(K.AGAIN) == [false, true]), "the host hears of it")
	friend.link.say(K.RESTART, false)
	check(await wait_until(func() -> bool: return friend.link.loaded == friend.link.attempt), "the guest loads it again")
	check(get_tree().paused, "and waits")
	friend.link.say(K.GO, {"deaths": 7, "time": 90.0})
	check(await wait_playable(), "until the host lets both start")
	check_eq(Global.deaths, 7, "the host counts the deaths")
	check(Global.timer.time >= 90.0, "and the time")


func test_a_restart_that_comes_too_soon_is_kept() -> void:
	var stage := await _visiting(0)
	friend.link.say(K.RESTART, true)
	await wait_until(func() -> bool: return friend.link.loaded == friend.link.attempt)
	friend.link.say(K.GO, {"deaths": 1, "time": 1.0})
	friend.link.say(K.RESTART, false)
	check(await wait_until(func() -> bool: return friend.link.loaded == friend.link.attempt), "it restarts once more")
	friend.link.say(K.GO, {"deaths": 2, "time": 2.0})
	check(await wait_playable(), "and is played")
	check(not stage.busy, "for real")
	check_eq(Global.deaths, 2, "with the last count")


func test_a_death_there_restarts_here() -> void:
	await _hosting(0)
	friend.link.say(K.AGAIN, true)
	check(await wait_until(func() -> bool: return _heard(K.RESTART) == [false]), "both restart")
	friend.link.say(K.LOADED)
	check(await wait_playable(), "and go on")
	check_eq(Global.deaths, 1, "one death")
	friend.link.attempt -= 1
	friend.link.say(K.AGAIN, true)
	await physics_frames(20)
	check_eq(Global.deaths, 1, "one told of the last try is no death in this one")


func test_a_key_taken_there_opens_the_door_here() -> void:
	var stage := await _hosting(Stages.ORDER.find("stage_10"))
	var keys := stage.find_children("*", "Node2D", true, false).filter(func(node: Node) -> bool: return node.has_method("take"))
	check(not keys.is_empty(), "the stage has a key")
	var opened := [0]
	Global.platformTrigger.connect(func(_v: int) -> void: opened[0] += 1)
	Global.topDownTrigger.connect(func(_v: int) -> void: opened[0] += 1)
	var world: Node = stage.worlds()[0] if stage.worlds()[0].is_ancestor_of(keys[0]) else stage.worlds()[1]
	var path := "%d/%s" % [stage.worlds().find(world), world.get_path_to(keys[0])]
	for wrong: String in ["", "9/x", "0/..", "0/TileMap", "-1/x", "0//root/Global"]:
		friend.link.say(K.KEY, wrong)
	friend.link.say(K.KEY, path)
	friend.link.say(K.KEY, path)
	check(await wait_until(func() -> bool: return not is_instance_valid(keys[0])), "the key goes")
	await settle()
	check_eq(opened[0], 1, "and opens once")


func test_both_arrive_and_go_on() -> void:
	await _hosting(0)
	Global.platformFinished.emit(Global.WORLD.PLATFORMER)
	check(await wait_until(func() -> bool: return _heard(K.ARRIVED) == [Global.WORLD.PLATFORMER]), "arriving is told")
	check_eq(Global.currentStage, 0, "one is not enough")
	friend.link.say(K.ARRIVED, Global.WORLD.TOPDOWN)
	check(await scene_is("res://stages/stage_3.tscn"), "both are")
	var start: Dictionary = _heard(K.START).back()
	check_eq(start["stage"], 1, "the guest goes too")
	check(float(start["after"]) > 0.0, "once the last one was seen going")


func test_a_guest_keeps_its_own_run() -> void:
	Global.progress.keep_run(5, 3, 40.0)
	await _visiting(3)
	Global.keepRun()
	check_eq(Global.progress.run()["stage"], 5, "its own run is as it was")
	friend.link.say(K.START, {"stage": 4, "deaths": 1, "time": 9.0, "after": 0.1})
	check(await scene_is(Stages.path(4)), "on to the next")
	check(Global.progress.is_open(4), "which it has now reached")
	friend.link.say(K.START, {"stage": Stages.ORDER.size(), "deaths": 1, "time": 9.0, "after": 0.1})
	check(await scene_is("res://UI/game_over.tscn"), "the end")
	check_eq(Global.progress.run()["stage"], 5, "still its own run")
	check(Global.progress.cleared, "and the game is finished")
	await key(KEY_ESCAPE)
	check(await scene_is(SCREEN), "together, back to the online screen")


func test_a_pause_stops_both() -> void:
	var stage := await _hosting(0)
	friend.link.say(K.PAUSE, true)
	check(await wait_until(func() -> bool: return get_tree().paused), "theirs stops this game")
	check(stage._online.held.visible, "and says who")
	await key(KEY_P)
	check(stage.pause_menu.is_open, "the menu opens over it")
	friend.link.say(K.PAUSE, false)
	await settle()
	check(get_tree().paused, "now this side holds it")
	stage.pause_menu.resume()
	check(await wait_until(func() -> bool: return not get_tree().paused), "until it goes on")
	check(await wait_until(func() -> bool: return _heard(K.PAUSE) == [true, false]), "both told")


func test_a_restart_from_the_menu_ends_the_pause() -> void:
	var stage := await _hosting(0)
	friend.link.say(K.PAUSE, true)
	await wait_until(func() -> bool: return get_tree().paused)
	stage.pause_menu.open()
	stage.pause_menu._on_restart()
	await wait_until(func() -> bool: return not _heard(K.RESTART).is_empty())
	friend.link.say(K.LOADED)
	check(await wait_playable(), "it is played again")
	check(not stage._online.held.visible, "with nobody holding it")


func test_an_invite_taken_on_the_online_screen_shows_it_joining() -> void:
	var screen := await open(SCREEN)
	var fakes := [WimiFakeSteam.new(7001, "Bea"), WimiFakeSteam.new(7002, "Ana")]
	(fakes[1] as WimiFakeSteam).peer_port = _free_port()
	net.use_steam_service(fakes[0])
	friend.use_steam_service(fakes[1])
	friend.host(WimiNetSession.HostMode.STEAM_FRIENDS)
	await wait_until(func() -> bool: return friend.steam_lobby > 0)
	Global.online._invited(friend.steam_lobby)
	check(screen._waiting.visible and not screen._find.visible, "it shows that it is joining")
	screen._back()
	await settle()
	check(not net.is_connecting() and not net.in_session(), "and can be called off")
	check_eq(get_tree().current_scene, screen, "without leaving the screen")
	net.use_steam_service(WimiSteamService.new())
	WimiFakeSteam.reset_world()


func test_the_other_one_leaves() -> void:
	await _hosting(2)
	Global._worth_keeping = true
	stage_pause()
	friend.leave_session()
	check(await scene_is(SCREEN), "back to the online screen")
	await settle()
	check(not get_tree().paused, "not paused")
	check(get_tree().current_scene._status.text.contains("Ana"), "which says who left")
	check(net.is_host() and not Global.players.is_online(), "still open for them to come back")
	check_eq(Global.progress.run()["stage"], 2, "the run is kept")


func test_the_host_leaves() -> void:
	await _visiting(0)
	friend.leave_session()
	check(await scene_is(SCREEN), "back to the online screen")
	await settle()
	check(get_tree().current_scene._status.visible, "with a word on why")
	check(get_tree().current_scene._find.visible, "and another game can be found")
	check(platformer() == null, "out of the stage")


func test_leaving_by_choice() -> void:
	var stage := await _hosting(0)
	stage.pause_menu.open()
	stage.pause_menu._leave_to(PauseMenu.MAIN_MENU)
	check(await scene_is(MENU), "to the main menu")
	check(not net.in_session() and not Global.players.is_online(), "alone again")
	check(await wait_until(func() -> bool: return not friend.in_session()), "the friend notices")


func test_the_host_picks_another_stage() -> void:
	Global.progress.reach(3)
	var stage := await _hosting(0)
	stage.pause_menu.open()
	stage.pause_menu._leave_to(PauseMenu.STAGE_SELECT)
	check(await scene_is(PauseMenu.STAGE_SELECT), "the stages")
	check(await wait_until(func() -> bool: return _heard(K.LOBBY).size() == 1), "the guest waits on the online screen")
	Global.playStage(3)
	check(await wait_until(func() -> bool: return _heard(K.START).size() == 2), "and starts the one picked")


func test_a_guest_can_not_command() -> void:
	await _hosting(0)
	for said: Array in [[K.START, {"stage": 9}], [K.LOBBY, null], [K.SEATS, 0], [K.GO, {}], [K.STEP, "x"], [99, null]]:
		friend.link._hear.rpc_id(1, said[0], net.link.attempt + (1 if said[0] in [K.START, K.LOBBY] else 0), said[1])
	await physics_frames(20)
	check_eq(Global.currentStage, 0, "the stage is the host's to choose")
	check(Global.players.is_mine(Players.Seat.SIDE), "and the worlds")


func test_a_third_and_another_version_are_turned_away() -> void:
	friend.config.protocol_version += 1
	var port := _free_port()
	net.host_lan(port, "127.0.0.1")
	var why := [""]
	friend.connection_failed.connect(func(reason: String) -> void: why[0] = reason)
	friend.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return not why[0].is_empty()), "another version is turned away")
	check(why[0].contains("version"), "and told why")


func test_an_open_game_is_found_on_the_network() -> void:
	var screen := await open(SCREEN)
	if not screen.finder.is_looking():
		return # Another copy of the game on this PC looks already.
	var caller := WimiLanFinder.new()
	caller.session = friend
	add_node(caller)
	var port := _free_port()
	friend.host_lan(port, "127.0.0.1")
	check(await wait_until(func() -> bool: return screen._games.get_child_count() == 1), "the friend's game is on the list")
	check(not screen._nothing.visible, "which says so")
	screen._games.get_child(0).pressed.emit()
	check(await wait_until(func() -> bool: return Global.online.together() and friend.other() != 0), "one press and both are in, whatever the port")
	check(not screen.finder.is_looking(), "and nobody looks any more")


# --- Helpers

func stage_pause() -> void:
	get_tree().current_scene.pause_menu.open()


func _heard(kind: K) -> Array:
	return told.filter(func(said: Array) -> bool: return said[0] == kind).map(func(said: Array) -> Variant: return said[1])


func _free_port() -> int:
	return 20000 + (OS.get_process_id() * 131 + Time.get_ticks_usec() / 8) % 30000


## This game hosts, the friend has the grid; the stage at `index` is being played.
func _hosting(index: int) -> Node:
	var port := _free_port()
	net.host_lan(port, "127.0.0.1")
	friend.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return Global.online.together() and friend.other() != 0), "both are in")
	Global.playStage(index)
	check(await scene_is(Stages.path(index)), "the stage opens")
	check(await wait_until(func() -> bool: return friend.link.attempt == net.link.attempt), "the friend hears")
	friend.link.say(K.LOADED)
	check(await wait_playable(), "and it starts")
	return get_tree().current_scene


## The friend hosts and has the side view; this game is the guest.
func _visiting(index: int) -> Node:
	var port := _free_port()
	friend.host_lan(port, "127.0.0.1")
	net.join_lan("127.0.0.1", port)
	check(await wait_until(func() -> bool: return Global.online.together() and friend.other() != 0), "both are in")
	friend.link.say(K.SEATS, Players.Seat.GRID)
	friend.link.say(K.START, {"stage": index, "deaths": 0, "time": 0.0, "after": 0.0})
	check(await scene_is(Stages.path(index)), "the stage opens")
	check(await wait_until(func() -> bool: return friend.link.loaded == friend.link.attempt), "it says so once loaded")
	friend.link.say(K.GO, {"deaths": 0, "time": 0.0})
	check(await wait_playable(), "and it starts")
	return get_tree().current_scene


func test_a_game_over_steam() -> void:
	var kept: Array[WimiFakeSteam] = []
	for side: NetSession in [net, friend]:
		var fake := WimiFakeSteam.new(7001 + kept.size(), "Bea" if kept.is_empty() else "Ana")
		fake.peer_port = _free_port() if kept.is_empty() else kept[0].peer_port
		kept.append(fake)
		side.use_steam_service(fake)
	var screen := await open(SCREEN)
	check(not screen._steam.disabled, "with Steam, a Steam game can be opened")
	screen._steam.pressed.emit()
	check(await wait_until(func() -> bool: return net.is_steam_session()), "a lobby opens")
	await settle()
	check(screen._invite.visible, "friends can be invited")
	check_eq(net.steam_lobby > 0, true, "it has a lobby")
	friend.join_steam(net.steam_lobby)
	check(await wait_until(func() -> bool: return screen._lobby.visible), "a friend comes in")
	check_eq(Global.online.other_name(), "Ana", "by their Steam name")
	Global.online.leave()
	friend.leave_session()
	await settle()
	# An invite taken in the middle of a game alone.
	friend.host(WimiNetSession.HostMode.STEAM_FRIENDS)
	await wait_until(func() -> bool: return friend.steam_lobby > 0)
	Global.playStage(0)
	await scene_is(Stages.path(0))
	await wait_playable()
	check(Global.online._invited(friend.steam_lobby), "the game takes it")
	check(await scene_is(SCREEN), "the online screen opens")
	check(await wait_until(func() -> bool: return net.is_guest() and Global.online.together()), "in the friend's game")
	Global.online.leave()
	friend.leave_session()
	await settle()
	net.use_steam_service(WimiSteamService.new())
	WimiFakeSteam.reset_world()


func test_the_last_moments_of_a_try_do_not_count_in_the_next() -> void:
	var stage := await _hosting(0)
	stage.restart()
	await wait_until(func() -> bool: return friend.link.attempt == net.link.attempt)
	await wait_until(func() -> bool: return platformer() != null and stage.worlds().size() == 2 and get_tree().paused)
	var hero := grid()
	var at := hero.position
	var flips := [0]
	Global.topdownColorSwap.connect(func() -> void: flips[0] += 1)
	# The friend was still stepping, with the new number already heard.
	friend.link.say(K.STEP, at + Vector2(64, 0))
	friend.link.say(K.ARRIVED, Global.WORLD.TOPDOWN)
	friend.link.say(K.AGAIN, true)
	friend.link.say(K.LOADED)
	check(await wait_playable(), "it starts")
	check_eq(grid(), hero, "the character is there")
	check_eq(hero.position, at, "where it starts")
	check_eq(flips[0], 0, "and nothing flipped")
	check_eq(Global.deaths, 1, "one restart")


func test_a_guest_quicker_than_the_host_is_not_forgotten() -> void:
	var stage := await _hosting(0)
	stage.restart()
	await wait_until(func() -> bool: return friend.link.attempt == net.link.attempt)
	# The friend plays, and dies, before this side has started.
	(net.players[net.other()] as Dictionary)["ping"] = 900
	friend.link.say(K.LOADED)
	friend.link.say(K.AGAIN, true)
	check(await wait_until(func() -> bool: return _heard(K.RESTART).size() == 2), "its death restarts both")
	friend.link.say(K.LOADED)
	friend.link.say(K.ARRIVED, Global.WORLD.TOPDOWN)
	check(await wait_until(func() -> bool: return not stage.busy), "it goes on")
	await settle()
	check(stage.topdownFinished, "and an arrival as early counts")


func test_a_jump_told_after_the_exit_still_flips() -> void:
	await _visiting(0)
	var flips := [0]
	Global.platformColorSwap.connect(func() -> void: flips[0] += 1)
	friend.link.say(K.ARRIVED, Global.WORLD.PLATFORMER)
	friend.link.say(K.LEAP)
	check(await wait_until(func() -> bool: return flips[0] == 1), "it flips here too")


func test_the_screen_says_who_left_the_lobby() -> void:
	var screen := await open(SCREEN)
	var port := _free_port()
	net.host_lan(port, "127.0.0.1")
	friend.join_lan("127.0.0.1", port)
	await wait_until(func() -> bool: return screen._lobby.visible)
	friend.leave_session()
	check(await wait_until(func() -> bool: return screen._waiting.visible), "waiting again")
	check(screen._status.text.contains("Ana"), "and it says who left")


func test_the_guest_leaving_while_a_stage_loads() -> void:
	var stage := await _hosting(0)
	stage.restart()
	await wait_until(func() -> bool: return friend.link.attempt == net.link.attempt)
	await wait_until(func() -> bool: return get_tree().paused)
	friend.leave_session()
	check(await scene_is(SCREEN), "back to the online screen, without an error")
	await physics_frames(60)
	check(not get_tree().paused, "not paused")


func test_a_step_told_pushes_the_crate_here() -> void:
	var stage := await _hosting(Stages.ORDER.find("stage_37"))
	var hero := grid()
	var crate: Node2D = stage.find_child("crate", true, false)
	var platform: Node2D = stage.find_child("twin_platform", true, false).get_node("AnimatableBody2D")
	var from := [crate.position.x, platform.position.x]
	for i in 2:
		friend.link.say(K.STEP, hero.position + Vector2(64, 0))
		var to := hero.position.x + 64.0
		check(await wait_until(func() -> bool: return is_equal_approx(hero.position.x, to)), "the step is shown")
	await physics_frames(25)
	check_near(crate.position.x - from[0], 64.0, 0.5, "the crate it pushed goes here too")
	check_near(platform.position.x - from[1], 64.0, 0.5, "and its platform")


func test_a_step_told_turns_gravity_over_here() -> void:
	await _hosting(Stages.ORDER.find("stage_43"))
	for i in 2:
		var to := grid().position + Vector2(64, 0)
		friend.link.say(K.STEP, to)
		check(await wait_until(func() -> bool: return grid().position == to), "a step on")
	check_eq(platformer().pull, -1, "the light world turns over here")


func test_a_guest_does_not_speak_for_the_host() -> void:
	await _hosting(0)
	friend.link.say(K.ARRIVED, Global.WORLD.PLATFORMER)
	friend.link.say(K.ARRIVED, Global.WORLD.TOPDOWN)
	await physics_frames(30)
	check_eq(Global.currentStage, 0, "the host's own character has not arrived")


func test_the_ending_counts_even_if_the_other_drops() -> void:
	await _visiting(3)
	friend.link.say(K.START, {"stage": Stages.ORDER.size(), "deaths": 1, "time": 9.0, "after": 5.0})
	check(await wait_until(func() -> bool: return Global.progress.cleared), "before the results are on screen")


func test_an_address_with_menu_letters_can_be_typed() -> void:
	var screen := await open(SCREEN)
	var field: LineEdit = screen._address
	field.grab_focus()
	field.edit()
	for letter: String in ["s", "x", "w", ""]:
		var event := InputEventKey.new()
		event.keycode = OS.find_keycode_from_string(letter.to_upper()) if letter else KEY_BACKSPACE
		event.physical_keycode = event.keycode
		event.unicode = letter.unicode_at(0) if letter else 0
		event.pressed = true
		await _send(event, 1)
		event = event.duplicate()
		event.pressed = false
		await _send(event, 1)
	check_eq(field.text, "sx", "typed, and the last one deleted")
	check(field.is_editing(), "still writing")
	check_eq(get_tree().current_scene, screen, "still on the screen")
