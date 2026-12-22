extends CharacterBody2D
## The dark character on the grid: one tile per step. The body is on the next
## tile at once, so keys, spikes and blocks see whole tiles; its picture slides.

@onready var mover: WimiGridMover = $WimiGridMover
@onready var sprite: Sprite2D = $Picture/Sprite2D
@onready var audio_move: AudioStreamPlayer2D = $audioMove
@onready var audio_death: AudioStreamPlayer2D = $audioDeath


func _ready() -> void:
	Global.topdownFinished.connect(queue_free.unbind(1))
	mover.moved.connect(_moved)


## Played on this machine, not over the network.
func is_mine() -> bool:
	return Global.players.is_mine(Players.Seat.GRID)


func _physics_process(_delta: float) -> void:
	if not is_mine():
		return
	var pushed := Vector2(_axis(&"topdown_left", &"topdown_right"), _axis(&"topdown_up", &"topdown_down"))
	if pushed == Vector2.ZERO:
		return
	# On a stick the stronger axis wins; two keys together step sideways.
	var step := Vector2i(int(signf(pushed.x)), 0)
	if absf(pushed.y) > absf(pushed.x):
		step = Vector2i(0, int(signf(pushed.y)))
	mover.try_move(step)


func _axis(less: StringName, more: StringName) -> float:
	return Input.get_axis(Global.players.action(less), Global.players.action(more))


func _moved(from: Vector2, to: Vector2) -> void:
	if to.x != from.x:
		sprite.flip_h = to.x > from.x
	Global.topdownColorSwap.emit()
	audio_move.play()


func die() -> void:
	if not is_mine():
		return
	audio_death.play()
	Global.died.emit(self)
	Global.restart.emit()
