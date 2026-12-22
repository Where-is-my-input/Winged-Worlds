extends Node2D
## A tile on the grid that turns the light world's gravity over each time the
## dark character steps on it.

@onready var _sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	Global.grid_stepped.connect(_stepped)


func _stepped(to: Vector2) -> void:
	if global_position.distance_to(to) < 16.0:
		Global.gravity_turned.emit()
		_sprite.frame = 1 - _sprite.frame
