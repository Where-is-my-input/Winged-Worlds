extends Node2D
## A key: whoever takes it opens the doors with the same `triggerValue`.

@export var world:Global.WORLD
@export var triggerValue = 1

@export var type = 1

func _on_area_2d_body_entered(body):
	# Over the network, its own player's game says when a character takes one.
	if !body.is_in_group("player") or !body.is_mine() or is_queued_for_deletion():
		return
	take()
	Global.key_taken.emit(self)

func take() -> void:
	match world:
		Global.WORLD.PLATFORMER:
			Global.platformTrigger.emit(triggerValue)
		Global.WORLD.TOPDOWN:
			Global.topDownTrigger.emit(triggerValue)
	queue_free()
