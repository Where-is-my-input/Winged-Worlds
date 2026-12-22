extends SceneTree
## One of two games that play a stage together, each in its own process
## (tests/two_games.sh). `-- host|join <port> <report file>`: plays, then writes
## what it saw as lines the two reports must agree on.

## A stage whose floors stay, so moving blindly leaves both standing.
const FIRST := 2

var G: Node
var report: Array[String] = []
var hosting := false


func _initialize() -> void:
	go()


func hold(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func tap(code: Key, ticks := 4) -> void:
	hold(code, true)
	for i in ticks:
		await physics_frame
	hold(code, false)


func wait_for(what: String, test: Callable, seconds := 12.0) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call():
		if Time.get_ticks_msec() > until:
			print("FAILED: waited for ", what)
			quit(1)
			await create_timer(100.0).timeout
		await process_frame


func character(name_: String) -> CharacterBody2D:
	for body in get_nodes_in_group("player"):
		if body.name == name_ and not body.is_queued_for_deletion():
			return body as CharacterBody2D
	return null


func playing() -> bool:
	return current_scene != null and current_scene.has_method("worlds") and not current_scene.busy \
			and character("cb2Platformer") != null and character("CharacterBody2D") != null


## Every block, spike and door of both worlds, and where both characters are.
func state() -> String:
	var found := PackedStringArray()
	for world: Node in current_scene.worlds():
		for node in world.find_children("*", "CollisionShape2D", true, false):
			var body := node.get_parent()
			if not body.is_in_group("player") and not str(body.name).contains("ullet"):
				found.append("1" if (node as CollisionShape2D).disabled else "0")
	var side := character("cb2Platformer")
	var grid := character("CharacterBody2D")
	return "%s side %s grid %s" % ["".join(found), side.global_position.round() if side else "gone", grid.global_position.round() if grid else "gone"]


## Until nothing has moved or flipped for a second.
func still() -> void:
	var last := ["", Time.get_ticks_msec()]
	await wait_for("stillness", func() -> bool:
		var now := state() if playing() else str(last[1])
		if now != last[0]:
			last[0] = now
			last[1] = Time.get_ticks_msec()
		return Time.get_ticks_msec() - int(last[1]) > 1000)


## Both scripts are here before either goes on (a file each: outside the game itself).
func meet(part: String) -> void:
	var folder := OS.get_cmdline_user_args()[2].get_base_dir()
	FileAccess.open("%s/%s_%s.txt" % [folder, part, "host" if hosting else "join"], FileAccess.WRITE).close()
	await wait_for("the other at " + part, func() -> bool:
		return FileAccess.file_exists("%s/%s_%s.txt" % [folder, part, "join" if hosting else "host"]), 25.0)


func go() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	hosting = args[0] == "host"
	var port := args[1].to_int()
	G = root.get_node("Global")
	var net := root.get_node("Net") as NetSession
	net.config.enet_connect_timeout = 20.0
	if hosting:
		net.host_lan(port, "127.0.0.1")
	else:
		net.join_lan("127.0.0.1", args[3].to_int() if args.size() > 3 else port)
	await wait_for("the other player", func() -> bool: return G.online.together() and G.players.is_online(), 25.0)
	if hosting:
		await create_timer(0.3).timeout
		G.playStage(FIRST)
	await wait_for("the stage", playing)
	await meet("moves")
	# Each moves its own character at the same time, whatever the other does.
	for round_ in 5:
		if hosting:
			await tap(KEY_W)
			await create_timer(0.75).timeout
		else:
			await tap(KEY_RIGHT if round_ % 2 == 0 else KEY_LEFT)
			await create_timer(0.52).timeout
	await create_timer(1.5).timeout
	await still()
	report.append("moved %s deaths %d" % [state(), G.deaths])
	await meet("restart")
	# Both press restart at once, still moving: what they do as the old try ends is not
	# done in the new one.
	hold(KEY_W if hosting else KEY_RIGHT, true)
	await create_timer(0.4).timeout
	await tap(KEY_R)
	await create_timer(0.5).timeout
	hold(KEY_W if hosting else KEY_RIGHT, false)
	await create_timer(2.0).timeout
	await wait_for("the restart", playing)
	await still()
	report.append("restarted %s" % state())
	# The guest dies.
	var before: int = G.deaths
	await meet("death")
	if not hosting:
		character("CharacterBody2D").die()
	await wait_for("the death", func() -> bool: return G.deaths == before + 1)
	await create_timer(1.5).timeout
	await wait_for("the next try", playing)
	report.append("after a death %s deaths %d" % [state(), G.deaths - before])
	await meet("exits")
	# Both walk into their exits, put beside them.
	for body in [character("cb2Platformer"), character("CharacterBody2D")]:
		if body.is_mine():
			for goal in current_scene.find_children("goal*", "Node2D", true, false):
				if goal.get_viewport() == body.get_viewport():
					body.global_position = goal.global_position
	await wait_for("the next stage", func() -> bool: return G.currentStage == FIRST + 1 and playing())
	report.append("stage %d" % G.currentStage)
	await meet("pause")
	# The host pauses: both stop.
	await create_timer(0.5).timeout
	if hosting:
		await tap(KEY_P)
	await wait_for("the pause", func() -> bool: return paused)
	await create_timer(0.8).timeout
	if hosting:
		current_scene.pause_menu.resume()
	await wait_for("going on", func() -> bool: return not paused)
	await create_timer(0.8).timeout
	report.append("paused and on %s" % state())
	var file := FileAccess.open(args[2], FileAccess.WRITE)
	file.store_string("\n".join(report) + "\n")
	file.close()
	# The guest closes its game; the host is told.
	if hosting:
		await wait_for("the guest leaving", func() -> bool:
			return current_scene != null and current_scene.scene_file_path == "res://UI/online.tscn", 20.0)
		print("DONE host")
	else:
		await create_timer(0.5).timeout
		G.online.leave()
		await create_timer(0.3).timeout
		print("DONE guest")
	quit()
