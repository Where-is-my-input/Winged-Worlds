class_name TwinPlatform
extends Node2D
## A platform that goes where its twin crate is pushed on the grid, and carries
## whoever stands on it. The crate stays put when there is no room here for the
## platform or its rider.

const TILE := 64.0
## Slow enough to stay under the feet of a character it takes down.
const SLIDE := 0.3
const SIZE := Vector2(64, 16)

@export var triggerValue := 1

@onready var _body: AnimatableBody2D = $AnimatableBody2D

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _time := SLIDE


func _ready() -> void:
	Global.crate_moved.connect(_crate_moved)


## The platforms a crate with this value moves.
static func of(value: int, tree: SceneTree) -> Array[TwinPlatform]:
	var found: Array[TwinPlatform] = []
	for node in tree.get_nodes_in_group("twins"):
		var twin := node as TwinPlatform
		if twin.triggerValue == value and not twin.is_queued_for_deletion():
			found.append(twin)
	return found


func can_go(step: Vector2i) -> bool:
	var there := to_global(_to + Vector2(step) * TILE)
	var apart: Array[RID] = [_body.get_rid()]
	var rider := _rider()
	if rider:
		apart.append(rider.get_rid())
		var shape: CollisionShape2D = rider.get_node("CollisionShape2D")
		var size := (shape.shape as RectangleShape2D).size - Vector2(4, 4)
		if not _hits(shape.global_position + there - _body.global_position, size, apart).is_empty():
			return false
	return _hits(there, SIZE - Vector2(4, 4), apart).is_empty()


## The character standing on it, or null.
func _rider() -> CharacterBody2D:
	for sign_: float in [-1.0, 1.0]:
		for hit in _hits(_body.global_position + Vector2(0, sign_ * SIZE.y / 2.0), Vector2(SIZE.x, 8), [_body.get_rid()]):
			var body := hit["collider"] as CharacterBody2D
			if body and body.is_in_group("player") and int(body.get("pull")) == -int(sign_) and body.get("on_ground"):
				return body
	return null


func _hits(at: Vector2, size: Vector2, apart: Array[RID]) -> Array[Dictionary]:
	var query := PhysicsShapeQueryParameters2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	query.shape = shape
	query.transform = Transform2D(0.0, at)
	query.collision_mask = 3
	query.exclude = apart
	return get_world_2d().direct_space_state.intersect_shape(query, 8)


func _crate_moved(value: int, step: Vector2i) -> void:
	if value != triggerValue:
		return
	_from = _body.position
	_to += Vector2(step) * TILE
	_time = 0.0


func _physics_process(delta: float) -> void:
	if _time >= SLIDE:
		return
	_time = minf(SLIDE, _time + delta)
	_body.position = _from.lerp(_to, _time / SLIDE)
