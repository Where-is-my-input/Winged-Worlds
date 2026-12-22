class_name PixelBurst
extends Node2D
## A handful of square pixels thrown out from a point, gone in a moment: dust
## under a step, sparks from a key, a character's end.

var _bits: Array[Dictionary] = []
var _time := 0.0
var _life := 0.4
var _gravity := 0.0


## Throws `count` bits from `at` (in the space of `parent`), at up to `speed`
## units a second. `spread` limits them to an angle around `toward`.
static func at(parent: Node, place: Vector2, colors: Array[Color], count: int, speed: float, life := 0.4,
		gravity := 0.0, toward := Vector2.UP, spread := PI) -> PixelBurst:
	var burst := PixelBurst.new()
	burst.position = place
	burst.z_index = 20
	burst._life = life
	burst._gravity = gravity
	for i in count:
		var way := toward.rotated(randf_range(-spread, spread))
		burst._bits.append({
			"way": way * speed * randf_range(0.35, 1.0),
			"color": colors[i % colors.size()],
			"size": 2.0 * randi_range(1, 3),
			"life": randf_range(0.6, 1.0),
		})
	parent.add_child(burst)
	return burst


func _process(delta: float) -> void:
	_time += delta
	if _time >= _life:
		queue_free()
	queue_redraw()


func _draw() -> void:
	for bit in _bits:
		var left := 1.0 - _time / (_life * float(bit["life"]))
		if left <= 0.0:
			continue
		var way: Vector2 = bit["way"]
		# Quick at first, then slowing; kept on the art's pixels.
		var place := way * _time * (0.5 + left * 0.5) + Vector2(0, _gravity * _time * _time / 2.0)
		var size := maxf(2.0, snappedf(float(bit["size"]) * left, 2.0))
		draw_rect(Rect2(place.snapped(Vector2(2, 2)), Vector2(size, size)), bit["color"] as Color)
