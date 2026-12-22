class_name CharacterLook
extends Node
## Plays a character's drawn frames for what it does: waiting (it breathes, blinks
## and now and then beats its wing), walking, rising, falling, landing, and
## bumping into a wall. Only the picture changes.

## The frames in a sheet, in the order tools/pixel_art.gd draws them (POSES).
enum {
	STAND, BREATHE, BLINK, FLUTTER, FLUTTER_DOWN,
	WALK, WALK_2, WALK_3, WALK_4, WALK_5, WALK_6,
	RISE, RISE_DOWN, TOP, FALL, FALL_DOWN,
	LAND, HURT, GLAD, FRAMES,
}
## The free space round the character in a frame, in the picture's pixels.
const ROOM := Vector2i(14, 3)
const WALK_FRAMES := 6
const WALK_TIME := 0.07
const BREATH_TIME := 0.55
## Waiting repeats after this long: a blink, a double beat of the wing, a blink.
const WAIT_TIME := 6.6
const BLINK_TIME := 0.12
const BEAT_TIME := 0.09
const LAND_TIME := 0.12
## Slower than this, up or down, is the top of a jump.
const TOP_SPEED := 90.0
const BUMP_TIME := 0.14
## Pushing on against a wall bumps again only after this.
const BUMP_REST := 0.6

const DUST_LIGHT: Array[Color] = [Color("ffffff"), Color("dfe9f8"), Color("b9cbe8")]
const DUST_DARK: Array[Color] = [Color("7d77a0"), Color("565170"), Color("b7b2cc")]

var _sprite: Sprite2D
var _body: CharacterBody2D
var _world: Node2D
var _time := 0.0
## How long it has been waiting, in the air, and since it landed.
var _waited := 0.0
var _aloft := 0.0
var _landed := INF
var _was_grounded := true
## Seconds left of the step being walked on the grid, and how many were taken.
var _step_left := 0.0
var _step_time := 0.16
var _steps := 0
var _bumped := INF


## `body` is the character, `sprite` its picture: its frames in a row.
static func dress(world: Node2D, body: CharacterBody2D, sprite: Sprite2D) -> void:
	var look := CharacterLook.new()
	look._sprite = sprite
	look._body = body
	look._world = world
	body.add_child(look)
	var mover := body.get_node_or_null("WimiGridMover") as WimiGridMover
	if mover:
		look._step_time = mover.step_time
		mover.moved.connect(look._stepped)
		mover.bumped.connect(look._bump)


## The frame of a character with nothing to do, `time` seconds into it.
static func waiting(time: float) -> int:
	var now := fmod(time, WAIT_TIME)
	if (now > 2.0 and now < 2.0 + BLINK_TIME) or (now > 5.3 and now < 5.3 + BLINK_TIME):
		return BLINK
	var beat := int((now - 3.85) / BEAT_TIME) if now > 3.85 else -1
	if beat >= 0 and beat < 4:
		return FLUTTER if beat % 2 == 0 else FLUTTER_DOWN
	return STAND if fmod(now, BREATH_TIME * 2.0) < BREATH_TIME else BREATHE


func _process(delta: float) -> void:
	_time += delta
	_step_left = maxf(0.0, _step_left - delta)
	_bumped += delta
	_landed += delta
	_watch_the_ground(delta)
	_waited = _waited + delta if _is_waiting() else 0.0
	_sprite.frame = frame_now()


## A step taken on the grid; one into a wall is none.
func _stepped(from: Vector2, _to: Vector2) -> void:
	_step_left = _step_time + 0.02
	_steps += 1
	var at: Vector2 = (_body.get_parent() as Node2D).to_global(from)
	PixelBurst.at(_world, _world.to_local(at) + Vector2(0, 26), DUST_DARK, 6, 70.0, 0.3)


## Into a wall: the picture leans against it and comes back.
func _bump(_wall: Object, step: Vector2i) -> void:
	if _bumped < BUMP_REST:
		return
	_bumped = 0.0
	var lean := _sprite.create_tween().set_trans(Tween.TRANS_QUAD)
	lean.tween_property(_sprite, "offset", Vector2(step) * 2.0, BUMP_TIME * 0.4)
	lean.tween_property(_sprite, "offset", Vector2.ZERO, BUMP_TIME * 0.6)


## Dust where the feet push off or land.
func _watch_the_ground(delta: float) -> void:
	if _on_grid():
		return
	var grounded := _grounded()
	_aloft = 0.0 if grounded else _aloft + delta
	if grounded != _was_grounded:
		if grounded:
			_landed = 0.0
		PixelBurst.at(_world, _world.to_local(_body.global_position) + Vector2(0, 40 * _pull()), DUST_LIGHT, 8, 90.0, 0.35, 60.0)
	_was_grounded = grounded


func _grounded() -> bool:
	return _body.get("on_ground")


## -1 while the light world is turned over.
func _pull() -> int:
	return _body.get("pull")


func _on_grid() -> bool:
	return _body.has_node("WimiGridMover")


func _is_walking() -> bool:
	return _step_left > 0.0 if _on_grid() else _grounded() and absf(_body.velocity.x) > 1.0


func _is_waiting() -> bool:
	return not _is_walking() and (_on_grid() or _grounded())


func frame_now() -> int:
	if not _on_grid() and not _grounded():
		if absf(_body.velocity.y) < TOP_SPEED:
			return TOP
		var down := int(_aloft / BEAT_TIME) % 2 == 1
		if _body.velocity.y * _pull() < 0.0:
			return RISE_DOWN if down else RISE
		return FALL_DOWN if down else FALL
	if _is_walking():
		if not _on_grid():
			return WALK + int(_time / WALK_TIME) % WALK_FRAMES
		# Each step on the grid is one foot's half of the walk.
		var part := clampi(int((1.0 - _step_left / (_step_time + 0.02)) * 3.0), 0, 2)
		return WALK + part + (3 if _steps % 2 == 0 else 0)
	if _landed < LAND_TIME:
		return LAND
	if _bumped < BUMP_TIME:
		return BLINK
	return waiting(_waited)
