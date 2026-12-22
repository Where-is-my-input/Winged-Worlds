class_name WimiHexBoard
extends RefCounted
## A board of hexes for a game of rules: axial cells (q, r) within a radius of the centre
## (radius 4: 61 cells), hex distance, the six neighbours always in one order, straight
## lines, and a breadth-first search that finds the same paths on every machine. Pure: it
## knows no units, callers pass the cells that are blocked. WimiHexLayout draws it.

## The six axial directions, going round. A direction is an index into this list (0 to 5).
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]

var radius: int = 0
## Every cell, in a fixed order: q ascending, then r ascending.
var _cells: Array[Vector2i] = []
## Vector2i -> its index in _cells.
var _index: Dictionary = {}


func _init(board_radius: int = 4) -> void:
	radius = maxi(0, board_radius)
	for q in range(-radius, radius + 1):
		for r in range(maxi(-radius, -q - radius), mini(radius, -q + radius) + 1):
			var cell := Vector2i(q, r)
			_index[cell] = _cells.size()
			_cells.append(cell)


## Every cell of the board, in the board's fixed order.
func cells() -> Array[Vector2i]:
	return _cells.duplicate()


func cell_count() -> int:
	return _cells.size()


func has_cell(cell: Vector2i) -> bool:
	return _index.has(cell)


## The cell's place in the board's fixed order (-1 off the board): sorts cells
## the same way on every machine.
func order_of(cell: Vector2i) -> int:
	return (_index.get(cell, -1) as int)


## How many steps apart two cells are.
static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	# (|dq| + |dr| + |dq + dr|) / 2, as the largest of the three: no division.
	return maxi(absi(d.x), maxi(absi(d.y), absi(d.x + d.y)))


## The cell `steps` hexes from `cell` in direction `direction` (0..5).
static func step(cell: Vector2i, direction: int, steps: int = 1) -> Vector2i:
	return cell + DIRECTIONS[direction] * steps


## The neighbours of `cell` that are on the board, in DIRECTIONS order.
func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir in DIRECTIONS:
		var next := cell + dir
		if has_cell(next):
			out.append(next)
	return out


## The next `length` cells from `from` (not included) in `direction`, cut at
## the board's edge.
func line(from: Vector2i, direction: int, length: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if direction < 0 or direction >= DIRECTIONS.size():
		return out
	for k in range(1, length + 1):
		var cell := step(from, direction, k)
		if not has_cell(cell):
			break
		out.append(cell)
	return out


## The board cells within `reach` of `center`, in board order. `include_center`
## false leaves the centre out.
func within(center: Vector2i, reach: int, include_center: bool = true) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell in _cells:
		var d := distance(center, cell)
		if d <= reach and (include_center or d > 0):
			out.append(cell)
	return out


## Every cell reachable from `from` in at most `budget` steps without entering
## a blocked cell (`blocked`: Vector2i -> anything), by a breadth-first search
## that tries neighbours in DIRECTIONS order: the same paths on every machine.
## Returns cell -> the path to it (the steps, `from` left out), in the order
## the search found them. `from` itself is not in the result.
func reachable(from: Vector2i, budget: int, blocked: Dictionary) -> Dictionary:
	var paths := {}
	if not has_cell(from) or budget <= 0:
		return paths
	var parent := {from: from}
	var depth := {from: 0}
	var frontier: Array[Vector2i] = [from]
	var head := 0
	while head < frontier.size():
		var cell := frontier[head]
		head += 1
		var d: int = depth[cell]
		if d >= budget:
			continue
		for next in neighbors(cell):
			if parent.has(next) or blocked.has(next):
				continue
			parent[next] = cell
			depth[next] = d + 1
			frontier.append(next)
			var path: Array[Vector2i] = []
			var at := next
			while at != from:
				path.push_front(at)
				at = parent[at]
			paths[next] = path
	return paths
