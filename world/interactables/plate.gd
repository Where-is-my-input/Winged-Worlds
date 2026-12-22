extends Node2D
## A plate: while a character or a crate stands on it, the gates with the same
## `triggerValue` are open, in both worlds.

@export var triggerValue := 1

@onready var _sprite: Sprite2D = $Sprite2D

var _feet := 0


func _ready() -> void:
	Global.crate_moved.connect(_weigh.unbind(2))
	# The gates and crates of both worlds are in by then.
	_weigh.call_deferred()


func is_down() -> bool:
	return _sprite.frame == 1


func _on_area_2d_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_feet += 1
		_weigh()


func _on_area_2d_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_feet -= 1
		_weigh()


func _weigh() -> void:
	if not is_inside_tree():
		return
	var down := _feet > 0 or PushedCrate.at(self, global_position) != null
	if down != is_down():
		_sprite.frame = 1 if down else 0
		Global.plate_pressed.emit(triggerValue, down)
