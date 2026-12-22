extends "res://tests/game_case.gd"
## The new pixel art, on the stages that have it.


func test_a_block_looks_solid_exactly_when_it_is() -> void:
	for number: int in [2, 11]:
		await open_stage(number)
		await physics_frames(40)
		var before := _drawn()
		check(before.size() >= 4, "stage %d: its blocks are dressed" % number)
		_check_drawn(number)
		await key(KEY_W, 4)
		await physics_frames(20)
		_check_drawn(number)
		check(_drawn() != before, "stage %d: a jump flips some" % number)
		get_tree().unload_current_scene()
		await settle()


## What each block shows now, by its place in the tree.
func _drawn() -> Dictionary:
	var found := {}
	for look: BlockLook in get_tree().root.find_children("*", "BlockLook", true, false):
		found[str(look.get_path())] = look._shown[0]
	return found


func _check_drawn(number: int) -> void:
	for look: BlockLook in get_tree().root.find_children("*", "BlockLook", true, false):
		var shape: CollisionShape2D = look.get_parent().get_node("CollisionShape2D")
		check_eq(look._shown[0], not shape.disabled, "stage %d: %s is drawn as it is" % [number, look._block.name])


func test_blocks_are_drawn_while_the_stage_still_loads() -> void:
	await open("res://stages/stage_2.tscn")
	check(get_tree().paused, "still loading")
	check_eq(_drawn().size(), 4, "every block has its look")


func test_a_block_stood_on_keeps_its_look_until_left() -> void:
	var stage := await open_stage(2)
	var world: Node2D = stage.get_node(TOPDOWN).get_child(0)
	var block: Node2D = world.get_node("blocker2")
	var look: BlockLook = block.find_children("*", "BlockLook", true, false)[0]
	check(not look._shown[0], "open at first")
	grid().global_position = block.global_position
	await physics_frames(4)
	Global.platformColorSwap.emit()
	await physics_frames(4)
	check(bool(block.get("waitingSwap")), "its flip waits")
	check(not look._shown[0], "still drawn open")
	grid().global_position = block.global_position - Vector2(128, 0)
	await physics_frames(6)
	check(look._shown[0], "solid once left")


func test_a_step_into_a_wall_raises_no_dust() -> void:
	var stage := await open_stage(2)
	var world: Node2D = stage.get_node(TOPDOWN).get_child(0)
	await physics_frames(40)
	await key(KEY_UP, 4)
	check_eq(_bursts(world), 0, "a wall above")
	check(_look(grid()).frame_now() < CharacterLook.WALK, "and no walking")


func test_the_last_exit_is_seen_before_the_next_stage() -> void:
	var stage := await open_stage(2)
	for half: String in [PLATFORMER, TOPDOWN]:
		var world: Node2D = stage.get_node(half).get_child(0)
		var who := platformer() if half == PLATFORMER else grid()
		who.global_position = (world.get_node("goal") as Node2D).global_position
		await physics_frames(4)
	check_eq(Global.currentStage, 1, "counted at once")
	check(await wait_until(func() -> bool: return _bursts(stage.get_node(TOPDOWN)) > 0), "its sparks are reached")
	check(await scene_is(Stages.path(1)), "then the next stage opens")


func test_the_light_character_has_a_picture_for_each_thing_it_does() -> void:
	await open_stage(2)
	var body := platformer()
	var look := _look(body)
	await wait_until(func() -> bool: return body.is_on_floor())
	await physics_frames(12)
	check(look.frame_now() < CharacterLook.WALK, "waiting")
	var seen := await _seen_during(look, 60, func() -> void: await key(KEY_W, 3))
	for frame: int in [CharacterLook.RISE, CharacterLook.RISE_DOWN, CharacterLook.TOP, CharacterLook.FALL, CharacterLook.LAND]:
		check(frame in seen, "a jump shows frame %d" % frame)
	check(seen.find(CharacterLook.RISE) < seen.find(CharacterLook.TOP) and seen.find(CharacterLook.TOP) < seen.find(CharacterLook.FALL), "up, the top, down")
	# To and fro: the shaft is narrow.
	seen = await _seen_during(look, 60, func() -> void:
		for turn in 3:
			await key(KEY_D, 9)
			await key(KEY_A, 9))
	for frame in range(CharacterLook.WALK, CharacterLook.WALK + CharacterLook.WALK_FRAMES):
		check(frame in seen, "a walk shows frame %d" % frame)


func test_the_dark_character_steps_with_one_foot_and_then_the_other() -> void:
	await open_stage(2)
	var look := _look(grid())
	var shown: Array[int] = []
	for step in 2:
		look._stepped(grid().position, grid().position)
		for i in 10:
			await get_tree().physics_frame
			if look.frame_now() >= CharacterLook.WALK and not look.frame_now() in shown:
				shown.append(look.frame_now())
	check_eq(shown.size(), 6, "the whole walk in two steps")
	await physics_frames(20)
	check(look.frame_now() < CharacterLook.WALK, "then it waits")


func test_waiting_breathes_blinks_and_beats_a_wing() -> void:
	var seen: Array[int] = []
	for i in int(CharacterLook.WAIT_TIME * 60.0):
		var frame := CharacterLook.waiting(i / 60.0)
		if not frame in seen:
			seen.append(frame)
	seen.sort()
	check_eq(seen, [CharacterLook.STAND, CharacterLook.BREATHE, CharacterLook.BLINK, CharacterLook.FLUTTER, CharacterLook.FLUTTER_DOWN] as Array[int])


func test_every_frame_is_drawn_and_the_feet_stay_on_the_ground() -> void:
	for who: String in ["alya", "yael"]:
		var sheet := (load(WorldLook.ART % who) as Texture2D).get_image()
		var wide := sheet.get_width() / CharacterLook.FRAMES
		check_eq(sheet.get_width() % CharacterLook.FRAMES, 0, who + ": as many frames as the list")
		var before: Array[PackedByteArray] = []
		var ground := 0
		for frame in CharacterLook.FRAMES:
			var picture := sheet.get_region(Rect2i(frame * wide, 0, wide, sheet.get_height()))
			check(not picture.get_data() in before, "%s: frame %d is its own" % [who, frame])
			before.append(picture.get_data())
			var used := picture.get_used_rect()
			check(used.position.x > 0 and used.end.x < wide and used.position.y > 0, "%s: frame %d is not cut off" % [who, frame])
			if frame == CharacterLook.STAND:
				ground = used.end.y
			if frame < CharacterLook.RISE or frame == CharacterLook.LAND:
				check_eq(used.end.y, ground, "%s: frame %d stands on the ground" % [who, frame])


func test_a_death_throws_the_character_out() -> void:
	var stage := await open_stage(2)
	grid().call("die")
	var thrown: Array[Node] = stage._over.find_children("*", "Sprite2D", false, false)
	check_eq(thrown.size(), 1, "it is seen")
	check_eq((thrown[0] as Sprite2D).frame, CharacterLook.HURT, "hurt")
	await wait_until(func() -> bool: return get_tree().paused)
	await wait_until(func() -> bool: return not get_tree().paused)
	check_eq(stage._over.find_children("*", "Sprite2D", false, false).size(), 0, "and gone when the stage is back")


func _look(body: Node) -> CharacterLook:
	return body.find_children("*", "CharacterLook", false, false)[0]


## Every frame `look` shows over `frames` physics frames, while `doing` runs.
func _seen_during(look: CharacterLook, frames: int, doing: Callable) -> Array[int]:
	var seen: Array[int] = []
	doing.call()
	for i in frames:
		await get_tree().physics_frame
		if not look.frame_now() in seen:
			seen.append(look.frame_now())
	return seen


func test_every_stage_can_take_the_look() -> void:
	# The others get it once the owner likes these two: no piece may trip it.
	for index in Stages.ORDER.size():
		var stage: Node = (load(Stages.path(index)) as PackedScene).instantiate()
		for half: String in ["platformer", "topdown"]:
			var world: Node2D = (stage.get(half) as PackedScene).instantiate()
			get_tree().root.add_child(world)
			WorldLook.dress(world)
			var scenery: Sprite2D = world.get_node("Scenery")
			check_eq(scenery.texture.get_size(), Vector2(world.get_node("TileMap").get_used_rect().size * WorldLook.CELL), "%s %s: painted" % [Stages.ORDER[index], half])
			world.free()
		stage.free()
	await settle()


func _bursts(under: Node) -> int:
	return under.find_children("*", "PixelBurst", true, false).size()


func test_a_death_bursts_over_the_loading_screen() -> void:
	var stage := await open_stage(2)
	await physics_frames(40)
	var before := _bursts(stage._over)
	grid().die()
	check_eq(_bursts(stage._over) - before, 1, "one burst")
	check(not grid().visible, "the character is gone from the world")
	await wait_until(func() -> bool: return stage.loading.visible)
	check_eq(_bursts(stage._over), 1, "still seen while the stage loads")
	check(stage._over.layer > stage.loading.layer, "above it")
	await wait_playable()
	check(grid().visible, "back after the restart")


func test_the_exit_draws_the_character_in() -> void:
	var stage := await open_stage(2)
	await physics_frames(40)
	var world: Node2D = stage.get_node(PLATFORMER).get_child(0)
	var goal: Node2D = world.get_node("goal")
	platformer().global_position = goal.global_position
	check(await wait_until(func() -> bool: return platformer() == null), "the rules free the character")
	var sprites := func() -> int: return world.find_children("*", "Sprite2D", false, false).size()
	check_eq(sprites.call(), 2, "its picture stays, by the scenery")
	check(await wait_until(func() -> bool: return _bursts(world) > 0), "sparks as it goes")
	check(await wait_until(func() -> bool: return sprites.call() == 1), "then it is gone")
	check(await wait_until(func() -> bool: return _bursts(world) == 0), "and so are the sparks")


func test_a_key_and_its_door_throw_sparks() -> void:
	var stage := await open_stage(4)
	await physics_frames(40)
	var side: Node2D = stage.get_node(PLATFORMER).get_child(0)
	var top: Node2D = stage.get_node(TOPDOWN).get_child(0)
	check_eq(_bursts(side) + _bursts(top), 0, "calm at first")
	grid().global_position = (top.get_node("button") as Node2D).global_position
	check(await wait_until(func() -> bool: return _bursts(top) > 0 and _bursts(side) > 0), "at the key, and at the door in the other world")


func test_the_menu_blocks_swap_colours_when_used() -> void:
	var menu := await open("res://UI/main_menu.tscn")
	menu.timer.stop()
	var was: bool = menu.characters.swapped
	await key(KEY_DOWN)
	check(menu.characters.swapped != was, "swapped once, on the press")


func test_every_picture_is_ours() -> void:
	# Drawn by tools/pixel_art.gd, bar the logo, the tile set and the jam's cards (not exported).
	var known := ["assets/img/pixel", "assets/img/logo", "assets/img/tile_sets", "assets/img/wild_jam"]
	for folder in DirAccess.get_directories_at("res://assets/img"):
		check(("assets/img/" + folder) in known, folder + " is accounted for")
	check_eq(DirAccess.get_files_at("res://assets/img").size(), 0, "none loose")
	var drawn := FileAccess.get_file_as_string("res://tools/pixel_art.gd")
	for file in DirAccess.get_files_at("res://assets/img/pixel"):
		if file.ends_with(".png"):
			check(drawn.contains("_save(\"%s\"" % file.get_basename()), file + " is drawn by the script")


func test_a_piece_has_its_picture_without_the_look() -> void:
	for file: String in ["world/collision/door", "world/collision/platformer_door", "world/interactables/button", "world/interactables/bullet",
			"world/interactables/goal", "world/interactables/spikes", "world/interactables/platformer_spikes", "world/objects/turret", "world/duck",
			"characters/player/player", "characters/player_sidescroller/player_sidescroller"]:
		for needed in ResourceLoader.get_dependencies("res://%s.tscn" % file):
			if needed.contains(".png"):
				check(needed.contains("assets/img/pixel/"), "%s: %s" % [file, needed])
