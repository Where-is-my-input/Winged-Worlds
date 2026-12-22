class_name WimiHexLayout
extends RefCounted
## Where the hexes of a WimiHexBoard sit in 3D, and which one a point is in: pointy-top,
## on the ground plane, x to the right and z toward the camera. In 2D take x and z. For
## flat tops turn the node they are under by 30 degrees. All static; `size` is a hex's
## circumradius, its centre to a corner.

const SQRT3 := 1.7320508075688772
## "No cell": nothing under the pointer.
const NO_CELL := Vector2i(1 << 20, 1 << 20)


## The centre of `cell` at `height`.
static func to_world(cell: Vector2i, height: float = 0.0, size: float = 1.0) -> Vector3:
	return Vector3(size * SQRT3 * (float(cell.x) + float(cell.y) * 0.5), height, size * 1.5 * float(cell.y))


## The hex under the ground point (x, z), on the board or off it.
static func to_cell(x: float, z: float, size: float = 1.0) -> Vector2i:
	var q := (SQRT3 / 3.0 * x - z / 3.0) / size
	var r := (2.0 / 3.0 * z) / size
	var s := -q - r
	var rq := roundf(q)
	var rr := roundf(r)
	var rs := roundf(s)
	# The three add up to 0: the one rounded farthest is worked out from the others.
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(roundi(rq), roundi(rr))


## The way of direction `dir` (WimiHexBoard.DIRECTIONS) along the ground.
static func direction_vector(dir: int) -> Vector3:
	return to_world(WimiHexBoard.DIRECTIONS[dir]).normalized()


## The direction (0 to 5) whose line from `from` points closest to `to`; -1 when they
## are the same cell.
static func direction_toward(from: Vector2i, to: Vector2i) -> int:
	if from == to:
		return -1
	var aim := (to_world(to) - to_world(from)).normalized()
	var best := 0
	var best_dot := -2.0
	for dir in WimiHexBoard.DIRECTIONS.size():
		var along := aim.dot(direction_vector(dir))
		if along > best_dot + 0.0001:
			best = dir
			best_dot = along
	return best


## The six corners of `cell`, at `height`.
static func corners(cell: Vector2i, height: float = 0.0, size: float = 1.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	var centre := to_world(cell, height, size)
	for i in 6:
		var angle := deg_to_rad(60.0 * float(i) + 30.0)
		out.append(centre + Vector3(cos(angle), 0.0, sin(angle)) * size)
	return out


## The ground (x, z) a board of `radius` covers, corners included.
static func board_rect(radius: int, size: float = 1.0) -> Rect2:
	var half_x := size * SQRT3 * (float(radius) + 0.5)
	var half_z := size * (1.5 * float(radius) + 1.0)
	return Rect2(-half_x, -half_z, half_x * 2.0, half_z * 2.0)
