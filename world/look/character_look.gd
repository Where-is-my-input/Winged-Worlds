class_name CharacterLook
extends Node
## Plays a character's drawn frames: standing, breathing, walking, in the air.

enum { STAND, BREATHE, STRIDE, PASS, AIR }
const STRIDE_TIME := 0.09
const BREATH_TIME := 0.55

var _sprite: Sprite2D
var _body: CharacterBody2D
var _time := 0.0


## `body` is the character, `sprite` its picture, `texture` its frames in a row.
static func dress(body: CharacterBody2D, sprite: Sprite2D, texture: Texture2D, at: Vector2, size: Vector2) -> void:
	var look := CharacterLook.new()
	look._sprite = sprite
	look._body = body
	sprite.texture = texture
	sprite.hframes = 5
	sprite.position = at
	sprite.scale = size
	body.add_child(look)


func _process(delta: float) -> void:
	_time += delta
	_sprite.frame = frame_now()


func frame_now() -> int:
	var mover := _body.get_node_or_null("WimiGridMover") as WimiGridMover
	var walking := false
	if mover:
		walking = mover.is_moving()
	else:
		if not _body.is_on_floor():
			return AIR
		walking = absf(_body.velocity.x) > 1.0
	if walking:
		return STRIDE if fmod(_time, STRIDE_TIME * 2.0) < STRIDE_TIME else PASS
	return STAND if fmod(_time, BREATH_TIME * 2.0) < BREATH_TIME else BREATHE
