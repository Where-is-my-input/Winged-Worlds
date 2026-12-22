class_name WimiSpatialGrid
extends RefCounted
## Who is near whom, without asking everybody: things by index in square cells, for the
## hundreds of units, citizens or bullets of a simulation. Filled again each tick, which
## allocates nothing:
##
##   var grid := WimiSpatialGrid.new(Rect2(-50, -50, 100, 100), 2.0)
##   grid.fill(positions)                                  # PackedVector2Array, each tick
##   for other in grid.within(positions, positions[i], 1.5, i): ...
##
## A cell about as wide as the usual reach is the quickest. Things outside the bounds are
## kept in the cells at its edge, so they are found all the same.
##
## The cells are linked lists in two packed arrays. A loop that runs thousands of times a
## tick walks them itself, since a call for each neighbour costs more than the check:
##
##   var i := heads[grid.cell_of(at)]
##   while i >= 0:
##       ...
##       i = nexts[i]
##
## The same positions always give the same order, whatever the machine: safe in a
## simulation that must replay or stay in step.

## The side of a cell.
var cell: float = 1.0
## Where the first cell's corner is.
var origin: Vector2 = Vector2.ZERO
var columns: int = 1
var rows: int = 1
## Per cell, row by row, its first thing; per thing, the next one in its cell. -1 ends.
var heads: PackedInt32Array = PackedInt32Array()
var nexts: PackedInt32Array = PackedInt32Array()


func _init(bounds: Rect2, cell_size: float) -> void:
	cell = maxf(cell_size, 0.0001)
	origin = bounds.position
	# (Sixty cells of 0.1 are sixty, not sixty-one for the last bit of a float.)
	columns = maxi(ceili(bounds.size.x / cell - 0.001), 1)
	rows = maxi(ceili(bounds.size.y / cell - 0.001), 1)
	heads.resize(columns * rows)
	heads.fill(-1)


## Everything filed under the cell it is in. Each cell lists its own by index, lowest first.
func fill(positions: PackedVector2Array) -> void:
	clear(positions.size())
	var last_column := columns - 1
	var last_row := rows - 1
	var from := origin
	for i in range(positions.size() - 1, -1, -1):
		var at := positions[i]
		var here := clampi(int((at.y - from.y) / cell), 0, last_row) * columns + clampi(int((at.x - from.x) / cell), 0, last_column)
		nexts[i] = heads[here]
		heads[here] = i


## Emptied, with room for things numbered below `count`: for whoever has no array of positions
## and calls put() for each, from the last to the first to have the cells in order.
func clear(count: int) -> void:
	heads.fill(-1)
	if nexts.size() < count:
		nexts.resize(count)


func put(index: int, at: Vector2) -> void:
	var here := cell_of(at)
	nexts[index] = heads[here]
	heads[here] = index


func column_of(x: float) -> int:
	return clampi(int((x - origin.x) / cell), 0, columns - 1)


func row_of(y: float) -> int:
	return clampi(int((y - origin.y) / cell), 0, rows - 1)


func cell_of(at: Vector2) -> int:
	return row_of(at.y) * columns + column_of(at.x)


## The things in the cells that `reach` around a place touches: all of those within it, and
## some a little farther.
func around(at: Vector2, reach: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for row in range(row_of(at.y - reach), row_of(at.y + reach) + 1):
		for column in range(column_of(at.x - reach), column_of(at.x + reach) + 1):
			var i := heads[row * columns + column]
			while i >= 0:
				out.append(i)
				i = nexts[i]
	return out


## Those of `positions` (as filled) less than `radius` from a place, but for `besides`.
func within(positions: PackedVector2Array, at: Vector2, radius: float, besides: int = -1) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in around(at, radius):
		if i != besides and positions[i].distance_squared_to(at) < radius * radius:
			out.append(i)
	return out


## The closest of them, or -1 with none within `radius`. Of two as close, the lower index.
func nearest(positions: PackedVector2Array, at: Vector2, radius: float, besides: int = -1) -> int:
	var best := -1
	var best_off := radius * radius
	for i in around(at, radius):
		if i == besides:
			continue
		var off := positions[i].distance_squared_to(at)
		if off < best_off or (off == best_off and best >= 0 and i < best):
			best = i
			best_off = off
	return best
