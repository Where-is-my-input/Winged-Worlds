extends RefCounted
## Plays a stage by the solution written under its map (stages/maps/), with the
## same inputs a player has. The moves:
##   up, down, left, right   a step on the grid
##   walk 4                  the side character walks to column 4
##   jump 4, hop             it jumps there, or on the spot
##   jump 4 + right          a step on the grid while it is in the air

const TILE := 64.0
## Ticks to wait for something to settle before the solution counts as wrong.
const PATIENCE := 240

var _test: Node


func _init(test: Node) -> void:
	_test = test


## Plays `moves`. Returns "" when all went as written, or what did not.
func play(moves: PackedStringArray) -> String:
	for i in moves.size():
		var stage := Global.currentStage
		var deaths := Global.deaths
		var said := moves[i]
		var wrong := await _play_one(said)
		if wrong.is_empty() and Global.deaths > deaths:
			wrong = "a character died"
		if not wrong.is_empty():
			return "move %d, %s: %s (side at %s, grid at %s)" % [i + 1, said, wrong, _place(_side()), _place(_grid())]
		if Global.currentStage != stage and i < moves.size() - 1:
			return "over already at move %d" % (i + 1)
	return ""


func _play_one(said: String) -> String:
	var parts := said.split(" + ")
	var first := parts[0].split(" ")
	if first[0] in ["walk", "jump", "hop"]:
		return await _move_side(first[0], int(first[1]) if first.size() > 1 else -1, parts[1] if parts.size() > 1 else "")
	return await _step(said)


func _step(way: String) -> String:
	var grid := _grid()
	if grid == null:
		return "nobody is on the grid"
	var from := grid.global_position
	await _tap("topdown_" + way)
	# The step, and a platform it may have moved.
	await _ticks(20)
	if _grid() and _grid().global_position.distance_to(from) < TILE / 2.0 and Global.deaths == 0:
		return "the step was blocked"
	return await _rest()


func _move_side(how: String, column: int, step: String) -> String:
	var side := _side()
	if side == null:
		return "nobody is in the side view"
	var world := side.get_parent().get_parent() as Node2D
	var to := world.to_global(Vector2(column * TILE, 0)).x if column >= 0 else side.global_position.x
	if how != "walk":
		await _tap("platformer_up", 1)
	for tick in PATIENCE:
		if not is_instance_valid(side) or side.is_queued_for_deletion() or Global.deaths > 0:
			break
		if tick == 5 and not step.is_empty():
			Input.action_press("topdown_" + step)
		elif tick == 8 and not step.is_empty():
			Input.action_release("topdown_" + step)
		var left := to - side.global_position.x
		_push("platformer_right", left > 4.0)
		_push("platformer_left", left < -4.0)
		if absf(left) <= 4.0 and side.is_on_floor() and tick > 8:
			break
		await _ticks(1)
	_push("platformer_right", false)
	_push("platformer_left", false)
	var wrong := await _rest()
	if wrong.is_empty() and _side() and absf(_side().global_position.x - to) > 8.0:
		return "it did not get there"
	return wrong


## Until the side character stands still.
func _rest() -> String:
	var still := 0
	for tick in PATIENCE:
		var side := _side()
		if side == null or Global.deaths > 0:
			return ""
		still = still + 1 if side.is_on_floor() and absf(side.velocity.x) < 1.0 else 0
		if still > 3:
			return ""
		await _ticks(1)
	return "it never came to rest"


func _push(action: String, down: bool) -> void:
	if down and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not down and Input.is_action_pressed(action):
		Input.action_release(action)


func _tap(action: String, ticks := 2) -> void:
	Input.action_press(action)
	await _ticks(ticks)
	Input.action_release(action)


func _ticks(count: int) -> void:
	for i in count:
		await _test.get_tree().physics_frame


func _side() -> CharacterBody2D:
	return _test.call("platformer")


func _grid() -> CharacterBody2D:
	return _test.call("grid")


static func _place(body: CharacterBody2D) -> String:
	return "%.1f, %.1f" % [body.global_position.x / TILE, body.global_position.y / TILE] if body else "its exit"
