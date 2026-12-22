extends CharacterBody2D


const SPEED = 300.0
const JUMP_VELOCITY = -400.0
@onready var audio_jump: AudioStreamPlayer2D = $audioJump
@onready var audio_death: AudioStreamPlayer2D = $audioDeath

# Get the gravity from the project settings to be synced with RigidBody nodes.
var gravity = ProjectSettings.get_setting("physics/2d/default_gravity")
@onready var tmr_jump_buffer = $tmrJumpBuffer

var facing = 1
## Whether it stood on something after its last move.
var on_ground := false

func _ready():
	Global.connect("platformFinished", finished)

func finished(v):
	queue_free()

## Played on this machine, not over the network.
func is_mine() -> bool:
	return Global.players.is_mine(Players.Seat.SIDE)

func _physics_process(delta):
	if not is_mine():
		return
	# Add the gravity.
	if not is_on_floor():
		velocity.y += gravity * delta

	# Handle jump.
	
	if Input.is_action_just_pressed(Global.players.action(&"platformer_up")): tmr_jump_buffer.start(0.2)
	
	if !tmr_jump_buffer.is_stopped() and is_on_floor():
		velocity.y = JUMP_VELOCITY
		leap()
		tmr_jump_buffer.stop()

	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	# A stick half pushed walks at full speed, like the keys.
	var direction := signf(Input.get_axis(Global.players.action(&"platformer_left"), Global.players.action(&"platformer_right")))
	if direction:
		velocity.x = direction * SPEED
		turn(int(direction))
		#look_at(Vector2(global_position.x + direction, global_position.y))
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	move_and_slide()
	on_ground = is_on_floor()

func turn(direction: int) -> void:
	if facing != direction:
		scale.x *= -1
		facing = direction

## A jump, as the other world and whoever listens notice it.
func leap() -> void:
	audio_jump.play()
	Global.platformColorSwap.emit()

## Puts it where its player, on another machine, has it.
func show_at(at: Vector2, speed: Vector2, grounded: bool, direction: int) -> void:
	global_position = at
	velocity = speed
	on_ground = grounded
	turn(direction)

func die():
	if not is_mine(): return
	audio_death.play()
	Global.died.emit(self)
	Global.restart.emit()
