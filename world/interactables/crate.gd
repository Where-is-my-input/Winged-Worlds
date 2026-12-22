class_name PushedCrate
extends Node2D
## A crate on the grid, pushed by walking into it. Each push moves the twin
## platforms with the same `triggerValue` one tile the same way, in the light
## world. It stops at walls, at other crates and at anything it could shut in:
## blocks that flip, keys and the exit.

const TILE := 64.0
const SLIDE := 0.16
const STOPS: Array[String] = ["blocker.tscn", "goal.tscn", "button.tscn"]

@export var triggerValue := 1

@onready var _body: StaticBody2D = $Body
@onready var _picture: Node2D = $Picture


func _ready() -> void:
	# With no platform it has no gem. Both worlds are in by then.
	_show_gem.call_deferred()


func _show_gem() -> void:
	if is_inside_tree():
		($Picture/LinkMark as Node2D).visible = not TwinPlatform.of(triggerValue, get_tree()).is_empty()


## The crate on the tile at `place` in the same world as `beside`, or null. Areas do
## not notice one that is put on them, so plates and gates ask.
static func at(beside: Node2D, place: Vector2) -> PushedCrate:
	for body in beside.get_tree().get_nodes_in_group("crates"):
		var crate := body.get_parent() as PushedCrate
		if crate.get_viewport() == beside.get_viewport() and not crate.is_queued_for_deletion() \
				and crate.global_position.distance_to(place) < TILE / 4.0:
			return crate
	return null


func can_go(step: Vector2i) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2.ONE * (TILE - 8.0)
	query.shape = shape
	query.transform = Transform2D(0.0, global_position + Vector2(step) * TILE)
	query.collision_mask = 3
	query.collide_with_areas = true
	query.exclude = [_body.get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var area := hit["collider"] as Area2D
		if area == null or (area.owner and area.owner.scene_file_path.get_file() in STOPS):
			return false
	return TwinPlatform.of(triggerValue, get_tree()).all(func(twin: TwinPlatform) -> bool: return twin.can_go(step))


func go(step: Vector2i) -> void:
	position += Vector2(step) * TILE
	# Physics hears of it at once: the step that pushes it is checked in this tick.
	_body.force_update_transform()
	_picture.position -= Vector2(step) * TILE
	create_tween().tween_property(_picture, "position", Vector2.ZERO, SLIDE)
	Global.crate_moved.emit(triggerValue, step)
