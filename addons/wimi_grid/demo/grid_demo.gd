extends Node2D
## Arrow keys move the green square one tile at a time; grey walls block,
## and the orange crate slides when pushed (its interact()).

const TILE := Vector2(48, 48)
const WALLS := [Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3), Vector2i(9, 6), Vector2i(9, 7)]

var _mover: WimiGridMover


class Crate:
	extends StaticBody2D
	var mover: WimiGridMover

	func interact(direction: Vector2i, _who: Node) -> void:
		mover.try_move(direction)


func _ready() -> void:
	for cell: Vector2i in WALLS:
		add_child(_block(cell, Color(0.45, 0.45, 0.5), StaticBody2D.new()))
	var crate := Crate.new()
	var crate_mover := WimiGridMover.new()
	crate_mover.tile_size = TILE
	crate_mover.collision_mask = 1
	crate.mover = crate_mover
	_block(Vector2i(8, 5), Color(0.9, 0.55, 0.2), crate)
	crate.add_child(crate_mover)
	add_child(crate)
	var player := Node2D.new()
	player.position = Vector2(4, 5) * TILE
	var body := Polygon2D.new()
	body.polygon = _square(18)
	body.color = Color(0.3, 0.85, 0.4)
	player.add_child(body)
	_mover = WimiGridMover.new()
	_mover.tile_size = TILE
	_mover.step_time = 0.15
	player.add_child(_mover)
	add_child(player)
	var help := Label.new()
	help.text = "Arrow keys: move. Walls block; the crate gets pushed."
	help.position = Vector2(16, 680)
	add_child(help)


func _physics_process(_delta: float) -> void:
	var dir := Vector2i(Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").round())
	if dir != Vector2i.ZERO:
		_mover.try_move(dir)


func _block(cell: Vector2i, color: Color, block: CollisionObject2D) -> CollisionObject2D:
	block.position = Vector2(cell) * TILE + TILE * 0.5
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = TILE * 0.9
	shape.shape = rect
	block.add_child(shape)
	var look := Polygon2D.new()
	look.polygon = _square(22)
	look.color = color
	block.add_child(look)
	return block


func _square(half: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])
