extends WimiTestCase
## The board's 61 cells, hex distance, the neighbours in one order, straight lines and the
## search that finds the same paths everywhere; and where the hexes sit in the world.


func test_board_has_61_cells() -> void:
	var board := WimiHexBoard.new(4)
	check_eq(board.cell_count(), 61, "radius 4: 61 hexes")
	var seen := {}
	for cell in board.cells():
		check(WimiHexBoard.distance(Vector2i.ZERO, cell) <= 4, "%s within 4 of the centre" % cell)
		check(not seen.has(cell), "%s listed once" % cell)
		seen[cell] = true
	for cell: Vector2i in [Vector2i(-4, 0), Vector2i(4, 0), Vector2i(0, -4), Vector2i(4, -4), Vector2i(-4, 4), Vector2i(0, 0)]:
		check(board.has_cell(cell), "%s is on the board" % cell)
	for cell: Vector2i in [Vector2i(5, 0), Vector2i(3, 2), Vector2i(-4, -1), Vector2i(2, 3)]:
		check(not board.has_cell(cell), "%s is off the board" % cell)
	check_eq(WimiHexBoard.new(1).cell_count(), 7, "radius 1: 7 hexes")


func test_distance() -> void:
	var board := WimiHexBoard.new(4)
	var cells := board.cells()
	var mismatches := 0
	for a in cells:
		for b in cells:
			var dq := a.x - b.x
			var dr := a.y - b.y
			# (|dq| + |dr| + |dq + dr|) / 2, compared without dividing.
			if 2 * WimiHexBoard.distance(a, b) != absi(dq) + absi(dr) + absi(dq + dr):
				mismatches += 1
			if WimiHexBoard.distance(a, b) != WimiHexBoard.distance(b, a):
				mismatches += 1
	check_eq(mismatches, 0, "every pair of the 61 cells is right, both ways")
	check_eq(WimiHexBoard.distance(Vector2i(-4, 0), Vector2i(4, 0)), 8, "from one end to the other")
	check_eq(WimiHexBoard.distance(Vector2i(0, -2), Vector2i(0, 2)), 4, "across the axes")
	check_eq(WimiHexBoard.distance(Vector2i(0, 0), Vector2i(2, -1)), 2)
	check_eq(WimiHexBoard.distance(Vector2i(1, 1), Vector2i(1, 1)), 0)


func test_neighbours_in_one_order() -> void:
	var board := WimiHexBoard.new(4)
	var expected: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0),
		Vector2i(-1, 1), Vector2i(0, 1)]
	check_eq(WimiHexBoard.DIRECTIONS, expected, "the six directions")
	check_eq(board.neighbors(Vector2i.ZERO), expected, "the centre has all six, in that order")
	var edge: Array[Vector2i] = [Vector2i(4, -1), Vector2i(3, 0), Vector2i(3, 1)]
	check_eq(board.neighbors(Vector2i(4, 0)), edge, "a corner has three, still in order")
	for cell in board.cells():
		for n in board.neighbors(cell):
			check_eq(WimiHexBoard.distance(cell, n), 1, "neighbours are 1 apart")


func test_lines_stop_at_the_edge() -> void:
	var board := WimiHexBoard.new(4)
	var three: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	check_eq(board.line(Vector2i.ZERO, 0, 3), three, "three hexes east of the centre")
	var cut: Array[Vector2i] = [Vector2i(4, 0)]
	check_eq(board.line(Vector2i(3, 0), 0, 3), cut, "cut at the board's edge")
	var north_west: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, -2), Vector2i(0, -3), Vector2i(0, -4)]
	check_eq(board.line(Vector2i.ZERO, 2, 4), north_west, "direction 2 is (0, -1)")
	check(board.line(Vector2i.ZERO, 6, 3).is_empty(), "no seventh direction")
	check_eq(board.within(Vector2i.ZERO, 1).size(), 7, "radius 1 with its centre")
	check_eq(board.within(Vector2i.ZERO, 2, false).size(), 18, "radius 2 without its centre")


func test_bfs_is_deterministic_within_its_budget() -> void:
	var board := WimiHexBoard.new(4)
	var open := board.reachable(Vector2i.ZERO, 2, {})
	check_eq(open.size(), 18, "two steps from the centre on an empty board: 18 hexes")
	var to_corner: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0)]
	check_eq(open[Vector2i(2, 0)], to_corner, "straight east")
	var via_first: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1)]
	check_eq(open[Vector2i(1, 1)], via_first, "two equal paths: the one through the first direction")
	check(not open.has(Vector2i(3, 0)), "three steps away: out of a 2-step budget")
	check(not open.has(Vector2i.ZERO), "not the start")
	var again := board.reachable(Vector2i.ZERO, 2, {})
	check_eq(again.keys(), open.keys(), "the same cells in the same order")
	check_eq(again.values(), open.values(), "and the same paths")
	check(board.reachable(Vector2i.ZERO, 0, {}).is_empty(), "no budget, nowhere to go")


func test_bfs_goes_around_blocked_cells() -> void:
	var board := WimiHexBoard.new(4)
	# The corner (-4, 0) has three neighbours: (-3, 0), (-3, -1), (-4, 1).
	var walled := board.reachable(Vector2i(-4, 0), 2, {Vector2i(-3, 0): 1, Vector2i(-3, -1): 1, Vector2i(-4, 1): 1})
	check(walled.is_empty(), "walled in: nowhere")
	var gap := board.reachable(Vector2i(-4, 0), 2, {Vector2i(-3, 0): 1, Vector2i(-3, -1): 1})
	check(not gap.has(Vector2i(-3, 0)) and not gap.has(Vector2i(-2, 0)), "not onto or through a blocked hex")
	var around: Array[Vector2i] = [Vector2i(-4, 1), Vector2i(-3, 1)]
	check_eq(gap[Vector2i(-3, 1)], around, "the way round through the open neighbour")
	for cell: Vector2i in gap:
		var path: Array[Vector2i] = []
		path.assign(gap[cell] as Array)
		check_eq(path[0], Vector2i(-4, 1), "every path leaves by the open side")


func test_a_point_finds_its_hex() -> void:
	for size: float in [1.0, 2.5]:
		for cell in WimiHexBoard.new(4).cells():
			var centre := WimiHexLayout.to_world(cell, 0.0, size)
			var points: Array[Vector3] = [centre]
			for corner in WimiHexLayout.corners(cell, 0.0, size):
				check_near(centre.distance_to(corner), size, 0.0001, "a corner is its size away")
				points.append(centre.lerp(corner, 0.95))
			for point in points:
				check_eq(WimiHexLayout.to_cell(point.x, point.z, size), cell, "%s is in %s" % [point, cell])
				check(WimiHexLayout.board_rect(4, size).has_point(Vector2(point.x, point.z)), "%s is on the board" % point)


func test_neighbours_touch() -> void:
	var here := Vector2i(1, -2)
	for dir in 6:
		var next := WimiHexBoard.step(here, dir)
		check_near(WimiHexLayout.to_world(here, 0.0, 2.0).distance_to(WimiHexLayout.to_world(next, 0.0, 2.0)), 2.0 * WimiHexLayout.SQRT3, 0.0001, "two halves apart")
		check_eq(WimiHexLayout.direction_toward(here, WimiHexBoard.step(here, dir, 3)), dir, "the way there is direction %d" % dir)
		check_near(WimiHexLayout.direction_vector(dir).length(), 1.0, 0.0001, "a unit long")
	check_eq(WimiHexLayout.direction_toward(here, here), -1, "nowhere to go")
	check_near(WimiHexLayout.to_world(here, 3.0).y, 3.0, 0.0001, "at the height asked for")
