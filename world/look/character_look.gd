class_name CharacterLook
extends Node
## Plays a character's drawn frames: standing, breathing, walking, in the air.

enum { STAND, BREATHE, STRIDE, PASS, AIR }
const STRIDE_TIME := 0.09
const BREATH_TIME := 0.55

var _sprite: Sprite2D
var _body: CharacterBody2D
var _time := 0.0
var _world: Node2D
var _was_grounded := true
var _was_moving := false
var _from := Vector2.ZERO

const DUST_LIGHT: Array[Color] = [Color("ffffff"), Color("dfe9f8"), Color("b9cbe8")]
const DUST_DARK: Array[Color] = [Color("7d77a0"), Color("565170"), Color("b7b2cc")]


## `body` is the character, `sprite` its picture, `texture` its frames in a row.
static func dress(world: Node2D, body: CharacterBody2D, sprite: Sprite2D, texture: Texture2D, at: Vector2, size: Vector2) -> void:
	var look := CharacterLook.new()
	look._sprite = sprite
	look._body = body
	look._world = world
	sprite.texture = texture
	sprite.hframes = 5
	sprite.position = at
	sprite.scale = size
	body.add_child(look)


func _process(delta: float) -> void:
	_time += delta
	_sprite.frame = frame_now()
	_dust()


## Dust where the feet push off or land.
func _dust() -> void:
	var mover := _body.get_node_or_null("WimiGridMover") as WimiGridMover
	if mover:
		if mover.is_moving() and not _was_moving:
			PixelBurst.at(_world, _world.to_local(_from) + Vector2(0, 26), DUST_DARK, 6, 70.0, 0.3)
		_was_moving = mover.is_moving()
		_from = _body.global_position
		return
	var grounded := _body.is_on_floor()
	if grounded != _was_grounded:
		PixelBurst.at(_world, _world.to_local(_body.global_position) + Vector2(0, 40), DUST_LIGHT, 8, 90.0, 0.35, 60.0)
	_was_grounded = grounded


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
