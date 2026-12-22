extends RefCounted
## Finds the shortest way through a stage's maps (tools/stage_map.gd), on a model
## of the rules: which tile each character is on, and what every jump and step
## flips. It is careful about jumps (tests/new_stages_test.gd plays what it finds
## in the real game). Distances up and down are in quarters of a tile.

const StageMap := preload("res://tools/stage_map.gd")
const Q := 4
const STEPS := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}

## Also steps taken while the other character is in the air.
var in_the_air := false
## Also the jumps that need a player's best: three columns across and one up, and a
## step at the last moment before landing.
var daring := false
var limit := 60000
## How many states were seen.
var seen_count := 0

var _map: StageMap
var _side: Vector2i
var _grid: Vector2i
var _every_jump := 1
var _every_step := 1
var _keys: Array[Vector2i] = []
var _side_keys := 0
var _crates: Array[Vector2i] = []
var _crate_values: Array[int] = []
var _twins: Array[Vector2i] = []
var _twin_values: Array[int] = []
var _rooms := {}
var _side_plates: Array[Array] = [[], []]
var _grid_plates: Array[Array] = [[], []]


## A state: side column, feet (quarters), pull (1 down, -1 up), side done; grid
## tile, done; jumps, steps (as far as they matter); keys taken; crates.
class State:
	var x := 0
	var f := 0
	var pull := 1
	var out := false
	var at := Vector2i.ZERO
	var grid_out := false
	var jumps := 0
	var steps := 0
	var keys := 0
	var crates: Array[Vector2i] = []
	var from: State = null
	var by := ""

	func copy() -> State:
		var other := State.new()
		other.x = x
		other.f = f
		other.pull = pull
		other.out = out
		other.at = at
		other.grid_out = grid_out
		other.jumps = jumps
		other.steps = steps
		other.keys = keys
		other.crates = crates.duplicate()
		return other

	## All of it in one number.
	func id() -> int:
		var all := 0 if out else (x + 1) * 128 + (f + 8) * 2 + int(pull > 0)
		all = all * 256 + (0 if grid_out else at.x * 16 + at.y + 1)
		all = ((all * 16 + jumps) * 16 + steps) * 16 + keys
		for crate in crates:
			all = all * 256 + crate.x * 16 + crate.y
		return all


## The moves of the shortest way, or [] when there is none.
func solve(map: StageMap) -> PackedStringArray:
	_begin(map)
	var first := State.new()
	var start := StageMap.find(map.side, "@")[0]
	first.x = start.x
	first.f = (start.y + 1) * Q
	first.at = StageMap.find(map.grid, "@")[0]
	first.crates = _crates.duplicate()
	if not _settle(first):
		return []
	var seen := {first.id(): true}
	var queue: Array[State] = [first]
	var next := 0
	while next < queue.size() and queue.size() < limit:
		var now := queue[next]
		next += 1
		for after in _moves(now):
			if after.out and after.grid_out:
				seen_count = queue.size()
				after.from = now
				return _told(after)
			var id := after.id()
			if not seen.has(id):
				seen[id] = true
				after.from = now
				queue.append(after)
	seen_count = queue.size()
	return []


## The keys, plates, crates and turning tiles (by their letters) that the stage can
## be finished without: it should have none.
static func spare(map: StageMap) -> String:
	var found := ""
	for letter: String in ["k", "K", "p", "q", "C", "U", "F"]:
		if StageMap.find(map.side, letter).is_empty() and StageMap.find(map.grid, letter).is_empty():
			continue
		var without := StageMap.new()
		# A crate that can't be pushed is a wall, and its platform stays.
		without.side.assign(map.side.map(func(row: String) -> String: return row if letter in "CU" else row.replace(letter, ".")))
		without.grid.assign(map.grid.map(func(row: String) -> String: return row.replace(letter, "#" if letter in "CU" else ".")))
		var solver: RefCounted = (load("res://tools/stage_solver.gd") as GDScript).new()
		solver.in_the_air = true
		solver.daring = true
		if not (solver.solve(without) as PackedStringArray).is_empty():
			found += letter
	return found


func _begin(map: StageMap) -> void:
	_map = map
	_side = StageMap.size_of(map.side)
	_grid = StageMap.size_of(map.grid)
	_rooms = {}
	for i in 2:
		_side_plates[i] = StageMap.find(map.side, "pq"[i])
		_grid_plates[i] = StageMap.find(map.grid, "pq"[i])
	_every_jump = _cycle(map.grid)
	_every_step = _cycle(map.side)
	_keys = StageMap.find(map.side, "kK")
	_side_keys = _keys.size()
	_keys.append_array(StageMap.find(map.grid, "kK"))
	_crates = StageMap.find(map.grid, "CU")
	_crate_values.assign(_crates.map(func(at: Vector2i) -> int: return _value(map.grid, at)))
	_twins = StageMap.find(map.side, "TU")
	_twin_values.assign(_twins.map(func(at: Vector2i) -> int: return _value(map.side, at)))


## After how many flips everything is as it was.
static func _cycle(rows: Array[String]) -> int:
	var cycle := 1
	for at in StageMap.find(rows, "=-Xx2z3ySs"):
		var every: int = StageMap.FLIPS.get(StageMap.letter(rows, at), [true, 1])[1]
		while cycle % (every * 2) != 0:
			cycle += 1
			if cycle % (every * 2) == 0 and cycle % 2 == 0 and cycle % maxi(1, every) == 0 and (cycle % 4 == 0 or every != 2):
				break
	return cycle if cycle < 5 else 12


static func _value(rows: Array[String], at: Vector2i) -> int:
	return int(StageMap.VALUES[StageMap.letter(rows, at)])


static func _told(last: State) -> PackedStringArray:
	var said := PackedStringArray()
	var now := last
	while now.from:
		said.append(now.by)
		now = now.from
	said.reverse()
	return said


func _flipped(letter: String, count: int) -> bool:
	var flip: Array = StageMap.FLIPS[letter]
	return bool(flip[0]) != (int(float(count) / int(flip[1])) % 2 == 1)


func _key_taken(state: State, value: int) -> bool:
	for i in _keys.size():
		if state.keys & (1 << i) and _value(_map.side if i < _side_keys else _map.grid, _keys[i]) == value:
			return true
	return false


func _pressed(state: State, value: int) -> bool:
	if not state.out and state.pull > 0 and state.f % Q == 0 and Vector2i(state.x, int(state.f / float(Q)) - 1) in _side_plates[value - 1]:
		return true
	for at: Vector2i in _grid_plates[value - 1]:
		if (at == state.at and not state.grid_out) or at in state.crates:
			return true
	return false


## The side view as it stands now.
class Room:
	var wide := 0
	var high := 0
	## A byte for each quarter, column by column: 1 solid, 2 a twin platform.
	var solid := PackedByteArray()
	## Whether the body fits with its feet there, falling down and falling up.
	var fit: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]

	func at(x: int, q: int) -> int:
		return solid[x * high + q] if x >= 0 and x < wide and q >= 0 and q < high else 0

	func fits(x: int, f: int, pull: int) -> bool:
		if x < 0 or x >= wide or f < -8 or f > high + 7:
			return true
		return fit[int(pull > 0)][x * (high + 16) + f + 8] == 0

	func stands(x: int, f: int, pull: int) -> bool:
		return at(x, f if pull > 0 else f - 1) > 0

	func measure() -> void:
		for down in 2:
			fit[down].resize(wide * (high + 16))
		for x in wide:
			for q in high:
				if solid[x * high + q] == 0:
					continue
				for i in range(1, Q + 1):
					fit[1][x * (high + 16) + q + i + 8] = 1
					fit[0][x * (high + 16) + q - i + 1 + 8] = 1


func _room(state: State) -> Room:
	var id := state.steps * 2 + int(_key_taken(state, 1))
	id = ((id * 2 + int(_key_taken(state, 2))) * 2 + int(_pressed(state, 1))) * 2 + int(_pressed(state, 2))
	for crate in state.crates:
		id = id * 256 + crate.x * 16 + crate.y
	if _rooms.has(id):
		return _rooms[id]
	var room := Room.new()
	room.wide = _side.x
	room.high = _side.y * Q
	room.solid.resize(room.wide * room.high)
	for y in _side.y:
		for x in _side.x:
			var letter := StageMap.letter(_map.side, Vector2i(x, y))
			var deep := 0
			match letter:
				"#": deep = Q
				"B": deep = 1
				"=", "-", "2", "z", "3", "y": deep = 1 if _flipped(letter, state.steps) else 0
				"D": deep = 0 if _key_taken(state, 1) else Q
				"E": deep = 0 if _key_taken(state, 2) else Q
				"G": deep = 0 if _pressed(state, 1) else Q
				"H": deep = 0 if _pressed(state, 2) else Q
			for q in deep:
				room.solid[x * room.high + y * Q + q] = 1
	for i in _twins.size():
		var at := _twin_at(state, i)
		if at.x >= 0 and at.x < _side.x and at.y >= 0 and at.y < _side.y:
			room.solid[at.x * room.high + at.y * Q] = 2
	room.measure()
	_rooms[id] = room
	return room


func _twin_at(state: State, twin: int) -> Vector2i:
	var at := _twins[twin]
	for i in _crates.size():
		if _crate_values[i] == _twin_values[twin]:
			at += state.crates[i] - _crates[i]
	return at


## Takes what the side character touches where it is. True once it is out.
func _touch(state: State) -> bool:
	var top := state.f - Q if state.pull > 0 else state.f
	for y in [floori(top / float(Q)), floori((top + Q - 1) / float(Q))]:
		var middle: int = y * Q + 1
		if middle + 1 < top or middle > top + Q - 1:
			continue
		match StageMap.letter(_map.side, Vector2i(state.x, y)):
			"O":
				state.out = true
				return true
			"k", "K":
				state.keys |= 1 << _keys.find(Vector2i(state.x, y))
	return false


## The side character falls until it stands. False when it falls out of the world,
## or something would shut on it.
func _settle(state: State) -> bool:
	while not state.out:
		var room := _room(state)
		if not room.fits(state.x, state.f, state.pull):
			return false
		if _touch(state):
			return true
		room = _room(state)
		if room.stands(state.x, state.f, state.pull):
			return true
		state.f += state.pull
		if state.f > _side.y * Q + Q or state.f < -Q:
			return false
	return true


func _moves(now: State) -> Array[State]:
	var found: Array[State] = []
	if not now.grid_out:
		for step: String in STEPS:
			var after := now.copy()
			if _step(after, STEPS[step] as Vector2i) and _settle(after):
				after.by = step
				found.append(after)
	if not now.out:
		for way: int in [-1, 1]:
			var after := now.copy()
			after.x += way
			if _room(now).fits(after.x, after.f, after.pull) and _settle(after):
				after.by = "walk %d" % after.x
				found.append(after)
		for way: int in [0, -1, 1, -2, 2, -3, 3]:
			_jumps(now, way, found)
	return found


func _jumps(now: State, way: int, found: Array[State]) -> void:
	var name := "hop" if way == 0 else "jump %d" % (now.x + way)
	var after := now.copy()
	after.jumps = (after.jumps + 1) % _every_jump
	if _grid_lives(after):
		var landed := after.copy()
		if _fly(now, landed, way) and _settle(landed):
			landed.by = name
			found.append(landed)
	else:
		return
	if in_the_air and not now.grid_out:
		for step: String in STEPS:
			var both := after.copy()
			if _step(both, STEPS[step] as Vector2i) and both.pull == now.pull and _fly(now, both, way) and _settle(both):
				both.by = "%s + %s" % [name, step]
				found.append(both)
	if daring and not now.grid_out:
		_late_steps(now, after, way, name, found)


## A step at the end of the arc: what it flips is there, or gone, just for the landing.
func _late_steps(now: State, jumped: State, way: int, name: String, found: Array[State]) -> void:
	for step: String in STEPS:
		var late := jumped.copy()
		if _fly(now, late, way, true) and not late.out and _step(late, STEPS[step] as Vector2i) and late.pull == now.pull and _settle(late):
			late.by = "%s + late %s" % [name, step]
			found.append(late)


## The arc of a jump `way` columns on, as far as the highest place over the last one.
func _fly(from: State, state: State, way: int, to_the_top := false) -> bool:
	var up := -state.pull
	var before := _room(from)
	var room := _room(state)
	var rise := 0
	while rise < 5 and before.fits(state.x, state.f + up * (rise + 1), state.pull) and room.fits(state.x, state.f + up * (rise + 1), state.pull):
		rise += 1
	if rise < 2:
		return way == 0
	if way == 0:
		# What it touches on the way up; then down again to where it stood.
		for i in rise:
			state.f += up
			if _touch(state):
				return true
		return true
	var far := absi(way)
	if far > 1 and rise < 5:
		return false
	var side := signi(way)
	# Over the columns between, the body may be anywhere from here to the top.
	var lowest := 1
	var land := _landing(room, state.x + way, state.f + up * rise, state.pull)
	var climb := (state.f - land) * state.pull
	if to_the_top:
		# Nothing to land on yet: it is still up there.
		climb = clampi(climb, 0, rise - 1)
	if climb > rise - 1 or (far == 3 and climb > 0 and not daring):
		return false
	lowest = maxi(climb, 0)
	for i in range(1, far + 1):
		for high in range(lowest, rise + 1):
			var f := state.f + up * high
			if not room.fits(state.x + side * i, f, state.pull):
				return false
			if i < far and _exit_near(state.x + side * i, f, state.pull):
				return false
	state.x += way
	state.f += up * (rise if to_the_top else maxi(climb, 0))
	return true


func _exit_near(x: int, f: int, pull: int) -> bool:
	var top := f - Q if pull > 0 else f
	for y in [floori(top / float(Q)), floori((top + Q - 1) / float(Q))]:
		if StageMap.letter(_map.side, Vector2i(x, y)) == "O":
			return true
	return false


## Where feet dropped at `f` come to rest, or far below.
func _landing(room: Room, x: int, f: int, pull: int) -> int:
	while f >= -Q and f <= _side.y * Q + Q:
		if room.stands(x, f, pull):
			return f
		f += pull
	return f


func _wall(state: State, at: Vector2i) -> bool:
	var letter := StageMap.letter(_map.grid, at)
	match letter:
		"#", " ": return true
		"X", "x", "2", "z", "3", "y": return _flipped(letter, state.jumps)
		"D": return not _key_taken(state, 1)
		"E": return not _key_taken(state, 2)
		"G": return not _pressed(state, 1)
		"H": return not _pressed(state, 2)
	return false


func _grid_lives(state: State) -> bool:
	if state.grid_out:
		return true
	var letter := StageMap.letter(_map.grid, state.at)
	return not ((letter == "S" and state.jumps % 2 == 0) or (letter == "s" and state.jumps % 2 == 1))


func _step(state: State, step: Vector2i) -> bool:
	var to := state.at + step
	if _wall(state, to):
		return false
	var crate := state.crates.find(to)
	if crate >= 0:
		var beyond := to + step
		if _wall(state, beyond) or beyond in state.crates or "OkKXx2z3y".contains(StageMap.letter(_map.grid, beyond)):
			return false
		if not _push(state, crate, step):
			return false
	state.at = to
	state.steps = (state.steps + 1) % _every_step
	match StageMap.letter(_map.grid, to):
		"F":
			if not state.out:
				state.f += Q * -state.pull
				state.pull = -state.pull
		"O":
			state.grid_out = true
		"k", "K":
			state.keys |= 1 << (_side_keys + _keys.slice(_side_keys).find(to))
	return _grid_lives(state)


## Pushes a crate, and its twin with whoever stands on it.
func _push(state: State, crate: int, step: Vector2i) -> bool:
	var room := _room(state)
	var rides := false
	if not state.out:
		var under := state.f if state.pull > 0 else state.f - 1
		rides = under >= 0 and under < _side.y * Q and room.at(state.x, under) == 2
	var ridden := false
	for i in _twins.size():
		if _twin_values[i] != _crate_values[crate]:
			continue
		var at := _twin_at(state, i)
		if rides and at.x == state.x and at.y * Q == (state.f if state.pull > 0 else state.f - 1):
			ridden = true
		var to := at + step
		# It never goes through a wall, nor off the map.
		if to.x < 0 or to.x >= _side.x or to.y < 0 or to.y >= _side.y or "#DEGHB".contains(StageMap.letter(_map.side, to)) or room.at(to.x, to.y * Q) == 1:
			return false
	state.crates[crate] += step
	if ridden:
		state.x += step.x
		state.f += step.y * Q
	return true
