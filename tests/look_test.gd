extends "res://tests/game_case.gd"
## The new pixel art, on the stages that have it.


func test_a_block_looks_solid_exactly_when_it_is() -> void:
	for number: int in [2, 11]:
		await open_stage(number)
		for turn in 4:
			if turn > 0:
				await key(KEY_W if turn % 2 else KEY_RIGHT, 4)
				await physics_frames(20)
				await wait_playable()
			var looks := get_tree().root.find_children("*", "BlockLook", true, false)
			check(looks.size() >= 4, "stage %d: its blocks are dressed" % number)
			for look: BlockLook in looks:
				var shape: CollisionShape2D = look.get_parent().get_node("CollisionShape2D")
				if look.is_solid() == shape.disabled:
					check(false, "stage %d, turn %d: %s looks solid %s, is %s" % [number, turn, look._block.name, look.is_solid(), not shape.disabled])
		get_tree().unload_current_scene()
		await settle()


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
