extends Node2D
@onready var sprite_2d = $Sprite2D

@export var world:Global.WORLD = Global.WORLD.PLATFORMER

func _ready() -> void:
	var turn := create_tween().set_loops()
	turn.tween_property(sprite_2d, "frame", 3, 0.36).from(0)
	turn.tween_interval(0.12)

func _on_area_2d_body_entered(body):
	if !body.is_in_group("player") or !body.is_mine(): return
	match world:
		Global.WORLD.PLATFORMER:
			Global.platformFinished.emit(Global.WORLD.PLATFORMER)
		Global.WORLD.TOPDOWN:
			Global.topdownFinished.emit(Global.WORLD.TOPDOWN)
		_:
			Global.platformFinished.emit(Global.WORLD.PLATFORMER)
			Global.topdownFinished.emit(Global.WORLD.TOPDOWN)
