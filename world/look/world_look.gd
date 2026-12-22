class_name WorldLook
## Dresses one world of a stage in the pixel art of assets/img/pixel/ (drawn by
## tools/pixel_art.gd): the light world of the sky, or the dark one of stone.
## Only pictures change; the tiles and shapes that characters touch stay.

const ART := "res://assets/img/pixel/%s.png"
## A tile of the map, in the art's pixels.
const CELL := 8
const SCALE := Vector2(2, 2)
const GOLD: Array[Color] = [Color("ffd75e"), Color("fff6c2"), Color("e08a3c")]
const WOOD: Array[Color] = [Color("8a4a30"), Color("4d2418")]


static func dress(world: Node2D) -> void:
	var side_view := world.get_node_or_null("player_sidescroller") != null
	world.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_backdrop(world, _art("sky" if side_view else "night"))
	var map: TileMapLayer = world.get_node("TileMap")
	_scenery(map, side_view)
	for node: Node in world.find_children("*", "Node2D", true, false):
		_piece(world, node as Node2D)


static func _art(name: String) -> Texture2D:
	return load(ART % name)


static func _backdrop(world: Node2D, texture: Texture2D) -> void:
	var layer := CanvasLayer.new()
	layer.name = "Backdrop"
	layer.layer = -10
	var picture := TextureRect.new()
	picture.texture = texture
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(picture)
	world.add_child(layer)


static func _piece(world: Node2D, node: Node2D) -> void:
	if node.scene_file_path.get_file() == "duck.tscn":
		_picture(node as Sprite2D, "duck")
	if node.get_script() == null:
		return
	match node.scene_file_path.get_file():
		"blocker.tscn", "platform.tscn", "moving_platform.tscn", "moving_platform_slide.tscn":
			BlockLook.dress(node)
		"player_sidescroller.tscn":
			var body: CharacterBody2D = node.get_node("cb2Platformer")
			CharacterLook.dress(world, body, body.get_node("Sprite2D"), _art("alya"), Vector2(0, -2), Vector2(-2, 2))
		"player.tscn":
			var body: CharacterBody2D = node.get_node("CharacterBody2D")
			CharacterLook.dress(world, body, body.get_node("Picture/Sprite2D"), _art("yael"), Vector2(0, -20), SCALE)
		"spikes.tscn", "platformer_spikes.tscn":
			_spikes(node.get_node("AnimatedSprite2D"))
		"door.tscn":
			_picture(node.get_node("CharacterBody2D/Sprite2D"), "door")
			_splinters(world, node)
		"platformer_door.tscn":
			_picture(node.get_node("CharacterBody2D/Sprite2D"), "door_tall")
			_splinters(world, node)
		"button.tscn":
			_picture(node.get_node("Area2D/Sprite2D"), "key")
			(node.get_node("Area2D") as Area2D).body_entered.connect(func(body: Node2D) -> void:
				if body.is_in_group("player"):
					PixelBurst.at(world, world.to_local(node.global_position), GOLD, 16, 160.0, 0.5, 120.0))
		"goal.tscn":
			_goal(world, node)
		"turret.tscn":
			_picture(node.get_node("Sprite2D"), "turret")
			(node.get_node("colorCell") as CanvasItem).visible = false
			var charge: TextureProgressBar = node.get_node("charge")
			charge.texture_progress = _art("charge")
			charge.modulate = Color.WHITE
			charge.position = Vector2(-24, -24)
			node.child_entered_tree.connect(func(child: Node) -> void:
				if child.has_node("Sprite2D"):
					_picture(child.get_node("Sprite2D"), "bullet"))


static func _picture(sprite: Sprite2D, art: String) -> void:
	sprite.texture = _art(art)
	sprite.scale = SCALE
	sprite.modulate = Color.WHITE


static func _spikes(sprite: AnimatedSprite2D) -> void:
	var frames := SpriteFrames.new()
	for i in 2:
		var cut := AtlasTexture.new()
		cut.atlas = _art("spikes")
		cut.region = Rect2(i * 32, 0, 32, 32)
		frames.add_animation(str(i))
		frames.add_frame(str(i), cut)
	var now := sprite.animation
	sprite.sprite_frames = frames
	sprite.animation = now
	sprite.scale = SCALE


## Sparks as a door opens.
static func _splinters(world: Node2D, door: Node2D) -> void:
	var sprite: Sprite2D = door.get_node("CharacterBody2D/Sprite2D")
	sprite.visibility_changed.connect(func() -> void:
		if not sprite.visible and sprite.is_inside_tree():
			PixelBurst.at(world, world.to_local(door.global_position), GOLD + WOOD, 26, 190.0, 0.55, 260.0))


static func _goal(world: Node2D, goal: Node2D) -> void:
	var sprite: Sprite2D = goal.get_node("Sprite2D")
	_picture(sprite, "goal")
	sprite.hframes = 4
	sprite.rotation = 0.0
	# Its script spins the old picture; this one has the turn drawn in.
	goal.set_process(false)
	var turn := sprite.create_tween().set_loops()
	turn.tween_property(sprite, "frame", 3, 0.36).from(0)
	turn.tween_interval(0.12)
	(goal.get_node("Area2D") as Area2D).body_entered.connect(func(body: Node2D) -> void:
		if body.is_in_group("player"):
			_drawn_in(world, goal, body))


## The character, freed at once by the rules, is seen spinning into the exit.
static func _drawn_in(world: Node2D, goal: Node2D, body: Node2D) -> void:
	var sprites := body.find_children("*", "Sprite2D", true, false)
	var seen: Sprite2D = sprites[0]
	var copy: Sprite2D = seen.duplicate(0)
	world.add_child(copy)
	copy.global_transform = seen.global_transform
	copy.z_index = 6
	var pull := goal.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	pull.tween_property(copy, "global_position", goal.global_position, 0.4)
	pull.tween_property(copy, "scale", Vector2.ZERO, 0.4)
	pull.tween_property(copy, "rotation", TAU, 0.4)
	pull.chain().tween_callback(copy.queue_free)
	pull.tween_callback(func() -> void: PixelBurst.at(world, world.to_local(goal.global_position), GOLD, 18, 150.0, 0.5))


## The walls and floor, painted into one picture from the map's tiles.
static func _scenery(map: TileMapLayer, side_view: bool) -> void:
	var picture := Sprite2D.new()
	picture.name = "Scenery"
	picture.centered = false
	picture.scale = SCALE
	var used := map.get_used_rect()
	picture.position = map.position + Vector2(used.position * CELL) * SCALE
	picture.texture = ImageTexture.create_from_image(paint(map, side_view))
	picture.z_index = -4
	map.add_sibling(picture)
	map.visible = false


static func paint(map: TileMapLayer, side_view: bool) -> Image:
	var corner := Vector2i.ZERO
	if not side_view:
		# The slabs line up with the tiles the character steps on.
		var character: Node2D = map.get_parent().get_node("player")
		corner = Vector2i((character.position - map.position - Vector2(32, 32)) / 16.0)
	var used := map.get_used_rect()
	var walls := {}
	for cell in map.get_used_cells():
		if map.get_cell_tile_data(cell).get_collision_polygons_count(0) > 0:
			walls[cell] = true
	var rooms := _rooms(used, walls)
	var image := Image.create_empty(used.size.x * CELL, used.size.y * CELL, false, Image.FORMAT_RGBA8)
	var wall := _pixels("light_wall" if side_view else "dark_wall")
	var floor_art := _pixels("dark_floor")
	for cell in map.get_used_cells():
		var at := (cell - used.position) * CELL
		var tile := Vector2i(posmod(cell.x, 4), posmod(cell.y, 4)) * CELL
		if walls.has(cell):
			# In the dark world a wall shows its front above the floor, and so do
			# the two rows of tiles that close a room below.
			var front := not side_view and (not walls.has(cell + Vector2i.DOWN) or _closes_below(map, walls, cell))
			image.blit_rect(wall, Rect2i(tile + (Vector2i(32, 0) if front else Vector2i.ZERO), Vector2i(CELL, CELL)), at)
			_edges(image, walls, cell, at, side_view)
		elif not side_view:
			var on := cell - corner
			var big := Vector2i(floori(on.x / 4.0), floori(on.y / 4.0))
			var slab := Vector2i(posmod(on.x, 4), posmod(on.y, 4)) * CELL
			image.blit_rect(floor_art, Rect2i(slab + Vector2i(32 * posmod(big.x + big.y, 2), 0), Vector2i(CELL, CELL)), at)
			if walls.has(cell + Vector2i.UP):
				_shade(image, Rect2i(at, Vector2i(CELL, 3)), Color(0.05, 0.03, 0.1, 0.45))
			if walls.has(cell + Vector2i.LEFT):
				_shade(image, Rect2i(at, Vector2i(2, CELL)), Color(0.05, 0.03, 0.1, 0.3))
		elif rooms.has(cell):
			# Inside the walls of the light world: the back of the room.
			image.blit_rect(wall, Rect2i(tile, Vector2i(CELL, CELL)), at)
			_shade(image, Rect2i(at, Vector2i(CELL, CELL)), Color("7f9cc9", 0.72))
			if walls.has(cell + Vector2i.UP):
				_shade(image, Rect2i(at, Vector2i(CELL, 3)), Color("3f5686", 0.4))
	return image


static func _closes_below(map: TileMapLayer, walls: Dictionary, cell: Vector2i) -> bool:
	for side: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if not walls.has(cell + side):
			return false
	return map.get_cell_source_id(cell + Vector2i.DOWN * 2) == -1


static func _pixels(name: String) -> Image:
	var image := _art(name).get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


static func _shade(image: Image, area: Rect2i, tone: Color) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			image.set_pixel(x, y, image.get_pixel(x, y).blend(tone))


## Where a wall ends: a dark line, with a lit rim inside it.
static func _edges(image: Image, walls: Dictionary, cell: Vector2i, at: Vector2i, side_view: bool) -> void:
	var line := Color("4a3b52") if side_view else Color("0c0a14")
	var rim := Color("fff8ea") if side_view else Color("7a6aa8")
	var whole := Rect2i(at, Vector2i(CELL, CELL))
	if not walls.has(cell + Vector2i.UP):
		image.fill_rect(Rect2i(whole.position, Vector2i(CELL, 1)), line)
		image.fill_rect(Rect2i(whole.position + Vector2i(0, 1), Vector2i(CELL, 2 if side_view else 1)), Color("e8b64c") if side_view else rim)
	if not walls.has(cell + Vector2i.DOWN):
		image.fill_rect(Rect2i(at + Vector2i(0, CELL - 1), Vector2i(CELL, 1)), line)
	if not walls.has(cell + Vector2i.LEFT):
		image.fill_rect(Rect2i(at + Vector2i(1, 1), Vector2i(1, CELL - 1)), rim)
		image.fill_rect(Rect2i(at, Vector2i(1, CELL)), line)
	if not walls.has(cell + Vector2i.RIGHT):
		image.fill_rect(Rect2i(at + Vector2i(CELL - 1, 0), Vector2i(1, CELL)), line)


## The empty tiles with a wall somewhere above, to the left and to the right:
## a room, even one open below. The others are open air.
static func _rooms(used: Rect2i, walls: Dictionary) -> Dictionary:
	var counts := {}
	var right := used.end.x - 1
	for y in range(used.position.y, used.end.y):
		for row: Array in [range(used.position.x, right + 1), range(right, used.position.x - 1, -1)]:
			var behind := false
			for x: int in row:
				behind = behind or walls.has(Vector2i(x, y))
				if behind:
					counts[Vector2i(x, y)] = int(counts.get(Vector2i(x, y), 0)) + 1
	var found := {}
	for x in range(used.position.x, right + 1):
		var under := false
		for y in range(used.position.y, used.end.y):
			var cell := Vector2i(x, y)
			under = under or walls.has(cell)
			if under and int(counts.get(cell, 0)) == 2 and not walls.has(cell):
				found[cell] = true
	return found
