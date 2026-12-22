extends Node2D
## Bars that are down only while somebody, or a crate, stands on a plate with
## the same `triggerValue`, in either world. With somebody between them they
## wait until they leave.

@export var triggerValue := 1

@onready var _shape: CollisionShape2D = $StaticBody2D/CollisionShape2D
@onready var _sprite: Sprite2D = $Sprite2D
@onready var _audio: AudioStreamPlayer2D = $audioGate

## How many of its plates are held now.
var _held := 0
var _inside := 0


func _ready() -> void:
	Global.plate_pressed.connect(_plate)
	Global.crate_moved.connect(_set_open.unbind(2))


func is_open() -> bool:
	return _sprite.frame == 1


func _plate(value: int, down: bool) -> void:
	if value != triggerValue:
		return
	_held += 1 if down else -1
	_set_open()


func _set_open() -> void:
	if not is_inside_tree():
		return
	var open := _held > 0 or (is_open() and (_inside > 0 or PushedCrate.at(self, global_position) != null))
	if open == is_open():
		return
	_sprite.frame = 1 if open else 0
	_shape.set_deferred("disabled", open)
	if _audio.is_inside_tree():
		_audio.play()


func _on_area_2d_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_inside += 1


func _on_area_2d_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_inside -= 1
		_set_open()
