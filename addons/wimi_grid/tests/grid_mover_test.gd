extends WimiTestCase


class Door:
	extends StaticBody2D
	var knocks: Array[Vector2i] = []

	func interact(direction: Vector2i, _mover: Node) -> void:
		knocks.append(direction)


func _player(at: Vector2) -> WimiGridMover:
	var player := Node2D.new()
	player.position = at
	var mover := WimiGridMover.new()
	mover.tile_size = Vector2(32, 32)
	mover.step_time = 0.05
	player.add_child(mover)
	add_node(player)
	return mover


func test_snaps_and_moves_one_tile() -> void:
	var mover := _player(Vector2(40, 40))
	check_eq(mover.body().position, Vector2(48, 48), "snaps to the tile centre")
	await physics_frames(2)
	check(mover.try_move(Vector2i.RIGHT), "an open step starts")
	check(not mover.try_move(Vector2i.RIGHT), "no new step while moving")
	await wait_signal(mover.step_finished, 1.0)
	check_eq(mover.body().position, Vector2(80, 48), "moved one tile right")
	check(mover.try_move(Vector2i(1, 1)), "diagonal input moves")
	await wait_signal(mover.step_finished, 1.0)
	check_eq(mover.body().position, Vector2(112, 48), "along x only")


func test_blocked_by_a_body_and_interacts() -> void:
	var mover := _player(Vector2(48, 48))
	var door := Door.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(30, 30)
	shape.shape = rect
	door.add_child(shape)
	door.position = Vector2(48, 80)
	add_node(door)
	await physics_frames(3)
	var bumps := {"n": 0}
	mover.bumped.connect(func(_c: Object, _d: Vector2i) -> void: bumps["n"] += 1)
	check(not mover.try_move(Vector2i.DOWN), "a blocked step does not start")
	check_eq(bumps["n"], 1, "bumped is emitted")
	check_eq(door.knocks, [Vector2i.DOWN] as Array[Vector2i], "the collider's interact() is called with the direction")
	await wait_signal(mover.step_finished, 1.0)
	check_eq(mover.body().position, Vector2(48, 48), "it stays put")


func test_can_move_veto_and_mirror() -> void:
	var mover := _player(Vector2(48, 48))
	var budget := {"left": 1}
	mover.can_move = func(_d: Vector2i) -> bool:
		if budget["left"] <= 0:
			return false
		budget["left"] -= 1
		return true
	mover.mirror_x = true
	await physics_frames(2)
	check(mover.try_move(Vector2i.RIGHT), "the first step is allowed")
	check_eq(mover.facing, Vector2i.LEFT, "mirror_x flips horizontal input")
	await wait_signal(mover.step_finished, 1.0)
	check_eq(mover.body().position, Vector2(16, 48), "moved left")
	check(not mover.try_move(Vector2i.RIGHT), "can_move vetoes once the budget is spent")


func test_areas_need_not_block() -> void:
	var mover := _player(Vector2(48, 48))
	var spikes := Area2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(30, 30)
	shape.shape = rect
	spikes.add_child(shape)
	spikes.position = Vector2(80, 48)
	add_node(spikes)
	await physics_frames(3)
	check_eq(mover.blocker(Vector2(32, 0)), spikes, "an area blocks by default")
	mover.collide_with_areas = false
	check(mover.try_move(Vector2i.RIGHT), "and lets the step through when told to")


func test_a_visual_slides_while_the_body_is_already_there() -> void:
	var player := Node2D.new()
	player.position = Vector2(48, 48)
	player.scale.x = -1.0
	var sprite := Node2D.new()
	sprite.position = Vector2(0, -8)
	player.add_child(sprite)
	var mover := WimiGridMover.new()
	mover.tile_size = Vector2(32, 32)
	mover.step_time = 0.2
	mover.visual = sprite
	player.add_child(mover)
	add_node(player)
	await physics_frames(2)
	check(mover.try_move(Vector2i.RIGHT))
	check_eq(player.position, Vector2(80, 48), "the body is on the next tile at once")
	check_near(sprite.global_position, Vector2(48, 40), 0.01, "the picture starts from the old one")
	await wait_signal(mover.step_finished, 1.0)
	check_near(sprite.position, Vector2(0, -8), 0.01, "and ends where it rests")


func test_the_whole_body_is_checked_where_a_ray_would_slip_through() -> void:
	var body := CharacterBody2D.new()
	body.position = Vector2(32, 32)
	body.add_child(_box(Vector2(60, 60)))
	var mover := WimiGridMover.new()
	mover.step_time = 0.05
	mover.collide_with_areas = false
	mover.snap_on_ready = false
	body.add_child(mover)
	add_node(body)
	# Two walls with a hairline gap where the ray runs.
	for y: float in [15.0, 49.0]:
		var wall := StaticBody2D.new()
		wall.position = Vector2(96, y)
		wall.add_child(_box(Vector2(60, 32)))
		add_node(wall)
	await physics_frames(3)
	check(mover.blocker(Vector2(64, 0)) == null, "the ray goes through the gap")
	mover.check_with_shapes = true
	check(mover.blocker(Vector2(64, 0)) is StaticBody2D, "the body does not fit")
	check(not mover.try_move(Vector2i.RIGHT))
	await wait_signal(mover.step_finished, 1.0)
	check(mover.try_move(Vector2i.LEFT), "an open tile is still open, the walls behind it do not count")


func _box(size: Vector2) -> CollisionShape2D:
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	return shape


func test_a_wall_blocks_before_its_first_physics_step() -> void:
	var body := CharacterBody2D.new()
	body.position = Vector2(32, 32)
	body.add_child(_box(Vector2(60, 60)))
	var mover := WimiGridMover.new()
	mover.snap_on_ready = false
	body.add_child(mover)
	add_node(body)
	await physics_frames(3)
	var wall := StaticBody2D.new()
	wall.position = Vector2(96, 32)
	wall.add_child(_box(Vector2(64, 64)))
	add_node(wall)
	check_eq(mover.blocker(Vector2(64, 0)), wall, "with a ray")
	var other := StaticBody2D.new()
	other.position = Vector2(-32, 32)
	other.add_child(_box(Vector2(64, 64)))
	add_node(other)
	mover.check_with_shapes = true
	check_eq(mover.blocker(Vector2(-64, 0)), other, "with the body's shapes")


func test_a_step_taken_elsewhere_is_shown_whatever_is_in_the_way() -> void:
	var mover := _player(Vector2(48, 48))
	var picture := Node2D.new()
	mover.body().add_child(picture)
	mover.visual = picture
	mover.can_move = func(_step: Vector2i) -> bool: return false
	var seen: Array = []
	mover.moved.connect(func(from: Vector2, to: Vector2) -> void: seen.append([from, to]))
	mover.follow_step(Vector2(80, 48))
	check_eq(mover.body().position, Vector2(80, 48), "the body is there at once")
	check_eq(picture.position, Vector2(-32, 0), "its picture slides after it")
	mover.follow_step(Vector2(80, 80))
	check_eq(seen, [[Vector2(48, 48), Vector2(80, 48)], [Vector2(80, 48), Vector2(80, 80)]], "each step is told")
	check(await wait_until(func() -> bool: return picture.position == Vector2.ZERO), "and arrives")
