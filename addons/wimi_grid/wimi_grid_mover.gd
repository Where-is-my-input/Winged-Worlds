class_name WimiGridMover
extends Node
## Tile-by-tile movement for its parent Node2D (puzzle and Sokoban-style
## games): one tile per step, tweened, blocked by physics bodies/areas on
## `collision_mask`. Bumping into something calls its `interact(direction,
## mover)` method when it has one (push a box, open a door).
##
##   mover.try_move(Vector2i.RIGHT)        # from input, a buffer, a replay…
##   mover.moved.connect(_on_moved)
##
## `can_move` (optional `func(direction: Vector2i) -> bool`) can veto a step,
## e.g. a move budget. Diagonal input moves along x only.

signal moved(from: Vector2, to: Vector2)
signal bumped(collider: Object, direction: Vector2i)
signal step_finished

@export var tile_size := Vector2(64, 64)
## Seconds per step.
@export var step_time := 1.0 / 3.0
@export var transition := Tween.TRANS_SINE
@export_flags_2d_physics var collision_mask := 1
## Whether areas on `collision_mask` block a step, or only bodies. Off for a game
## whose spikes, keys and goals are areas the player steps onto.
@export var collide_with_areas := true
## Look for blockers with the parent's own collision shapes, placed on the tile
## ahead, instead of a ray from centre to centre. A ray can slip along the seam
## between two tiles smaller than a step. Needs a CollisionObject2D parent, with
## shapes a little smaller than the tile so its neighbours do not count.
@export var check_with_shapes := false
## A child of the parent (its sprite). When set, the parent itself is on the next
## tile at once, so physics and rules see whole tiles, and only this is tweened
## there from the tile before.
@export var visual: Node2D
## Snap the parent to the centre of its tile on _ready.
@export var snap_on_ready := true
## Mirror horizontal input (for mirrored twin characters).
@export var mirror_x := false

var can_move: Callable
## Last direction tried, for facing and animation.
var facing := Vector2i.DOWN

var _busy := false
## Where `visual` rests, relative to the parent.
var _visual_rest := Vector2.ZERO
var _followed: Tween = null


func _ready() -> void:
	if visual:
		_visual_rest = visual.position
	if snap_on_ready:
		snap_to_grid()


## The Node2D this moves.
func body() -> Node2D:
	return get_parent() as Node2D


## Whether a step is still being animated.
func is_moving() -> bool:
	return _busy


## Puts the parent on the centre of the tile it is over.
func snap_to_grid() -> void:
	var target := body()
	if target == null:
		return
	var cell := (target.position / tile_size).floor()
	target.position = cell * tile_size + tile_size * 0.5


## Tries one step in `direction`. Returns true when the step started. A
## blocked step emits `bumped` (and calls the collider's interact()) and
## waits out `step_time` before the next one can start.
func try_move(direction: Vector2i) -> bool:
	var target := body()
	if _busy or target == null or direction == Vector2i.ZERO:
		return false
	if mirror_x:
		direction.x = -direction.x
	var step := Vector2i(signi(direction.x), 0) if direction.x != 0 else Vector2i(0, signi(direction.y))
	facing = step
	if can_move.is_valid() and not bool(can_move.call(step)):
		return false
	var offset := Vector2(step) * tile_size
	var collider := blocker(offset)
	_busy = true
	if collider != null:
		bumped.emit(collider, step)
		if collider.has_method("interact"):
			collider.call("interact", step, self)
		_cool_down()
		return false
	var from := target.position
	var tween := create_tween()
	if visual:
		target.position = from + offset
		visual.position = _visual_rest - target.transform.affine_inverse().basis_xform(offset)
		tween.tween_property(visual, "position", _visual_rest, step_time).set_trans(transition)
	else:
		tween.tween_property(target, "position", from + offset, step_time).set_trans(transition)
	moved.emit(from, from + offset)
	_run_step(tween)
	return true


## Shows a step taken elsewhere, such as another player's over a network: the body
## goes to `to` (a position in its parent) whatever is in the way, `visual` slides
## after it, and `moved` is emitted as for a step taken here. A step that comes
## while the last one still slides starts at once.
func follow_step(to: Vector2) -> void:
	var target := body()
	if target == null:
		return
	if _followed and _followed.is_valid():
		_followed.kill()
	var from := target.position
	_followed = create_tween()
	if visual:
		target.position = to
		visual.position = _visual_rest - target.transform.affine_inverse().basis_xform(to - from)
		_followed.tween_property(visual, "position", _visual_rest, step_time).set_trans(transition)
	else:
		_followed.tween_property(target, "position", to, step_time).set_trans(transition)
	moved.emit(from, to)


## The first collider between the parent and `offset` from it, or null.
func blocker(offset: Vector2) -> Object:
	var target := body()
	if target is PhysicsBody2D:
		# Shapes added since the last physics step (a level that just loaded) are
		# not there yet for a query; a body testing a move brings them in.
		(target as PhysicsBody2D).test_move(target.global_transform, Vector2.ZERO)
	if check_with_shapes and target is CollisionObject2D:
		return _shape_blocker(target as CollisionObject2D, offset)
	var space := target.get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(target.global_position, target.global_position + offset, collision_mask)
	query.collide_with_areas = collide_with_areas
	query.hit_from_inside = false
	var owner_rid := _own_rid(target)
	if owner_rid.is_valid():
		query.exclude = [owner_rid]
	var hit := space.intersect_ray(query)
	return hit.get("collider") if not hit.is_empty() else null


func _shape_blocker(target: CollisionObject2D, offset: Vector2) -> Object:
	var space := target.get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = collision_mask
	query.collide_with_areas = collide_with_areas
	query.exclude = [target.get_rid()]
	var there := target.global_transform.translated(offset)
	for shape_owner in target.get_shape_owners():
		if target.is_shape_owner_disabled(shape_owner):
			continue
		query.transform = there * target.shape_owner_get_transform(shape_owner)
		for index in target.shape_owner_get_shape_count(shape_owner):
			query.shape = target.shape_owner_get_shape(shape_owner, index)
			var hits := space.intersect_shape(query, 1)
			if not hits.is_empty():
				return hits[0].get("collider")
	return null


func _run_step(tween: Tween) -> void:
	await tween.finished
	_busy = false
	step_finished.emit()


## A bump takes as long as a step, so holding a direction into a wall does
## not spam interact().
func _cool_down() -> void:
	await get_tree().create_timer(step_time, false).timeout
	_busy = false
	step_finished.emit()


func _own_rid(target: Node2D) -> RID:
	if target is CollisionObject2D:
		return (target as CollisionObject2D).get_rid()
	return RID()
