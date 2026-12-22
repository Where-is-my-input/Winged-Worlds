extends "res://tests/game_case.gd"
## The pieces that came with the stages made from maps: plates and gates, crates
## and their twin platforms, blocks that flip on every second or third move, and
## the tile that turns gravity over. Each on the stage that shows it first.

const PLATES := 25
const SLOW := 31
const CRATES := 37
const GRAVITY := 43


func _side_world(stage: Node) -> Node2D:
	return stage.get_node(PLATFORMER).get_child(0)


func _grid_world(stage: Node) -> Node2D:
	return stage.get_node(TOPDOWN).get_child(0)


func _step(code: Key) -> void:
	await key(code)
	await physics_frames(14)


func _stand_at(world: Node2D, column: int, row: int) -> void:
	platformer().global_position = world.to_global(Vector2(column * 64, row * 64 - 10))
	platformer().velocity = Vector2.ZERO
	await physics_frames(6)


func test_a_plate_holds_its_gate_only_while_stood_on() -> void:
	var stage := await open_stage(PLATES)
	var gate := _grid_world(stage).get_node("gate")
	var side := _side_world(stage)
	await _step(KEY_RIGHT)
	await _step(KEY_RIGHT)
	check_near(grid().position.x, 64.0, 0.5, "the gate is shut")
	await _stand_at(side, 4, 2)
	check(gate.is_open(), "standing on the plate in the other world opens it")
	await _stand_at(side, 2, 2)
	check(not gate.is_open(), "stepping off shuts it")


func test_a_gate_never_shuts_on_somebody() -> void:
	var stage := await open_stage(PLATES)
	var gate := _grid_world(stage).get_node("gate")
	var side := _side_world(stage)
	await _stand_at(side, 4, 2)
	await _step(KEY_RIGHT)
	await _step(KEY_RIGHT)
	check_near(grid().position.x, 128.0, 0.5, "in the gate")
	await _stand_at(side, 2, 2)
	check(gate.is_open(), "it waits for whoever is in it")
	await _step(KEY_RIGHT)
	check(not gate.is_open(), "and shuts behind them")
	await _step(KEY_LEFT)
	check_near(grid().position.x, 192.0, 0.5, "for real")


func test_a_slow_block_counts_the_jumps() -> void:
	var stage := await open_stage(SLOW)
	var slow: Node = null
	for block in _grid_world(stage).find_children("blocker*", "Node2D", false, false):
		if block.every == 2:
			slow = block
	var was: bool = slow.disabled
	Global.platformColorSwap.emit()
	check_eq(slow.disabled, was, "one jump does nothing")
	check_eq(slow.left, 1, "but it counts")
	Global.platformColorSwap.emit()
	check_eq(slow.disabled, not was, "the second flips it")
	check_eq(slow.left, 2, "and it counts again")


func test_a_crate_takes_its_platform_and_who_rides_it() -> void:
	var stage := await open_stage(CRATES)
	var crate: Node2D = _grid_world(stage).get_node("crate")
	var platform: Node2D = _side_world(stage).get_node("twin_platform/AnimatableBody2D")
	platformer().global_position = platform.global_position - Vector2(0, 50)
	await physics_frames(8)
	check(platformer().is_on_floor(), "standing on the platform")
	var from := [platform.global_position.x, platformer().global_position.x, crate.position.x]
	await _step(KEY_RIGHT)
	check_near(crate.position.x, from[2], 0.1, "not pushed yet")
	await _step(KEY_RIGHT)
	await physics_frames(20)
	check_near(crate.position.x - from[2], 64.0, 0.5, "the crate goes one tile")
	check_near(platform.global_position.x - from[0], 64.0, 0.5, "so does the platform")
	check_near(platformer().global_position.x - from[1], 64.0, 3.0, "with its rider")


func test_a_crate_stops_at_a_wall() -> void:
	var stage := await open_stage(CRATES)
	var crate: Node2D = _grid_world(stage).get_node("crate")
	for i in 6:
		await _step(KEY_RIGHT)
	check_near(crate.position.x, 256.0, 0.5, "against the wall")
	check_near(grid().position.x, 192.0, 0.5, "and nobody walks through it")


func test_the_tile_turns_gravity_over_and_back() -> void:
	var stage := await open_stage(GRAVITY)
	var side := platformer()
	var floor_at := side.global_position.y
	await _step(KEY_RIGHT)
	check_eq(side.pull, 1, "a plain tile does nothing")
	await _step(KEY_RIGHT)
	check_eq(side.pull, -1, "the light world is turned over")
	check(await wait_until(func() -> bool: return side.is_on_floor()), "it lands on the ceiling")
	check(side.global_position.y < floor_at - 64.0, "above where it was")
	var ceiling := side.global_position.y
	await key(KEY_SPACE)
	await physics_frames(10)
	check(side.global_position.y > ceiling + 20.0, "a jump goes down from there")
	await wait_until(func() -> bool: return side.is_on_floor())
	await _step(KEY_LEFT)
	await _step(KEY_RIGHT)
	check_eq(side.pull, 1, "the second time turns it back")
	await physics_frames(60)
	check_near(side.global_position.y, floor_at, 1.0, "on the floor again")
	check(not (stage as Node).busy, "and nobody died")


func test_the_gems_say_what_belongs_together() -> void:
	var stage := await open_stage(CRATES)
	var crate: Node = _grid_world(stage).get_node("crate/Picture/LinkMark")
	var platform: Node = _side_world(stage).get_node("twin_platform/AnimatableBody2D/LinkMark")
	check(crate.visible and crate.pair == platform.pair, "a crate and its platform share one")
	stage = await open_stage(PLATES)
	check_ne(_grid_world(stage).get_node("gate/LinkMark").pair, platform.pair if is_instance_valid(platform) else 2, "plates have others")
	stage = await open_stage(49)
	check(not _grid_world(stage).get_node("crate/Picture/LinkMark").visible, "a crate with no platform has none")


func _put_at(place: Vector2) -> void:
	platformer().global_position = place
	platformer().velocity = Vector2.ZERO
	await physics_frames(10)


func test_a_platform_never_crushes_its_rider() -> void:
	var stage := await open_stage(39)
	var crate: Node2D = _grid_world(stage).get_node("crate")
	var platform: Node2D = _side_world(stage).get_node("twin_platform/AnimatableBody2D")
	await _put_at(platform.global_position - Vector2(0, 50))
	for code: Key in [KEY_RIGHT, KEY_RIGHT, KEY_DOWN, KEY_RIGHT]:
		await _step(code)
	# From below the crate, up as often as it goes.
	for i in 4:
		await _step(KEY_UP)
		await physics_frames(20)
		check(not stage.busy, "nobody died")
		check(not platformer().test_move(platformer().global_transform, Vector2.ZERO), "nor is stuck in anything")
	check_near(crate.position.y, 64.0, 0.5, "the crate stops where the platform has no more room")
	check(platformer().is_on_floor(), "still riding")


func test_a_platform_never_lands_on_a_head() -> void:
	var stage := await open_stage(39)
	var platform: Node2D = _side_world(stage).get_node("twin_platform/AnimatableBody2D")
	var from := platform.position
	for code: Key in [KEY_UP, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_LEFT, KEY_LEFT]:
		await _step(code)
	await physics_frames(20)
	check(platform.position.x < from.x, "the crate was pushed")
	check(not platformer().test_move(platformer().global_transform, Vector2.ZERO), "but not over the character")


func test_a_moving_platform_lends_a_jump_nothing() -> void:
	var stage := await open_stage(39)
	var platform: Node2D = _side_world(stage).get_node("twin_platform/AnimatableBody2D")
	await _put_at(platform.global_position - Vector2(0, 50))
	platform.get_parent()._crate_moved(1, Vector2i.UP)
	await physics_frames(8)
	var from := platformer().global_position.y
	await key(KEY_SPACE, 1)
	var top := [from]
	for i in 40:
		await physics_frames(1)
		top[0] = minf(top[0], platformer().global_position.y)
	check(from - top[0] < 100.0, "as high as any other jump (%d)" % int(from - top[0]))
