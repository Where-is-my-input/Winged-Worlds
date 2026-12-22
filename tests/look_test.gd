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
	check((grid().find_children("*", "CharacterLook", false, false)[0] as CharacterLook).frame_now() in [CharacterLook.STAND, CharacterLook.BREATHE], "and no walking")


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


func test_the_characters_move_their_legs() -> void:
	await open_stage(2)
	var body := platformer()
	var look: CharacterLook = body.find_children("*", "CharacterLook", false, false)[0]
	await wait_until(func() -> bool: return body.is_on_floor())
	check(look.frame_now() in [CharacterLook.STAND, CharacterLook.BREATHE], "standing")
	await key(KEY_W, 3)
	check_eq(look.frame_now(), CharacterLook.AIR, "in the air")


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
