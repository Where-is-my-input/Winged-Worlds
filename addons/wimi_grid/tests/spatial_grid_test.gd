extends WimiTestCase
## WimiSpatialGrid finds whom asking everybody finds, in the same order each time.


func _crowd(count: int, bounds: Rect2, salt: int) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var out := PackedVector2Array()
	for i in count:
		out.append(bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size)
	return out


func _asked(positions: PackedVector2Array, at: Vector2, radius: float, besides: int) -> Array[int]:
	var out: Array[int] = []
	for i in positions.size():
		if i != besides and positions[i].distance_to(at) < radius:
			out.append(i)
	return out


func test_it_finds_whom_asking_everybody_finds() -> void:
	var bounds := Rect2(-30, 10, 60, 25)
	var grid := WimiSpatialGrid.new(bounds, 2.0)
	check_eq([grid.columns, grid.rows], [30, 13], "cells enough for the whole of it")
	# Some of them outside.
	var positions := _crowd(400, bounds.grow(6.0), 5)
	grid.fill(positions)
	var wrong := 0
	var found_some := 0
	for i in positions.size():
		for radius: float in [0.5, 2.0, 7.3]:
			var asked := _asked(positions, positions[i], radius, i)
			var found: Array[int] = []
			found.assign(Array(grid.within(positions, positions[i], radius, i)))
			found.sort()
			wrong += int(found != asked)
			found_some += asked.size()
			var near := grid.nearest(positions, positions[i], radius, i)
			var closest := -1
			for other in asked:
				if closest < 0 or positions[other].distance_squared_to(positions[i]) < positions[closest].distance_squared_to(positions[i]):
					closest = other
			wrong += int(near != closest)
	check_eq(wrong, 0, "the same ones, and the same nearest, inside the bounds and out")
	check(found_some > 1000, "among %d" % found_some)


func test_a_cell_lists_its_own_in_order() -> void:
	var grid := WimiSpatialGrid.new(Rect2(0, 0, 4, 4), 2.0)
	var positions := PackedVector2Array([Vector2(1, 1), Vector2(3, 3), Vector2(0.5, 1.5), Vector2(1.9, 0)])
	grid.fill(positions)
	check_eq(Array(grid.around(Vector2(1, 1), 0.1)), [0, 2, 3], "by index")
	check_eq(grid.heads[grid.cell_of(Vector2(3, 3))], 1, "walked by hand too")
	check_eq(grid.nexts[1], -1, "to its end")
	check_eq(grid.nearest(PackedVector2Array([Vector2(1, 0), Vector2(9, 9), Vector2(1, 2), Vector2(9, 9)]), Vector2(1, 1), 1.5, 1), 0, "of two as close, the first")
	grid.fill(PackedVector2Array([Vector2(3, 3)]))
	check_eq(Array(grid.around(Vector2(2, 2), 9.0)), [0], "filled again, nobody of before is left")


func test_put_one_by_one_is_the_same() -> void:
	var positions := _crowd(60, Rect2(0, 0, 10, 10), 9)
	var filled := WimiSpatialGrid.new(Rect2(0, 0, 10, 10), 1.5)
	var put := WimiSpatialGrid.new(Rect2(0, 0, 10, 10), 1.5)
	filled.fill(positions)
	put.clear(positions.size())
	for i in range(positions.size() - 1, -1, -1):
		put.put(i, positions[i])
	check_eq(put.heads, filled.heads, "the same cells")
	check_eq(put.nexts, filled.nexts, "in the same order")


func test_odd_sizes() -> void:
	check_eq(WimiSpatialGrid.new(Rect2(0, 0, 6, 6), 0.1).columns, 60, "no cell more for the last bit of a float")
	var tiny := WimiSpatialGrid.new(Rect2(), 5.0)
	tiny.fill(PackedVector2Array([Vector2(100, 100)]))
	check_eq(Array(tiny.around(Vector2.ZERO, 1.0)), [0], "with no size at all, one cell for everybody")
	check_eq(tiny.nearest(PackedVector2Array([Vector2(100, 100)]), Vector2.ZERO, 1.0), -1, "though nobody is near")
