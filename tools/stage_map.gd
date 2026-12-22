extends RefCounted
## A stage drawn as two text maps, in stages/maps/<stage>.txt: the side view and
## the grid, one letter per tile of 64. tools/build_stages.gd makes the scenes.
##
##   left: grid        (optional: the grid is on the left half)
##   side:
##   #@..=..O#
##   grid:
##   @.X.O
##   solution: jump 3, right, ...
##
## Both:  # wall   @ start   O exit   . nothing (floor on the grid)   space: outside
##        k K key 1, 2      D E its door     p q plate 1, 2     G H its gate
## Side:  = platform a step flips, there at first      - the same, away at first
##        2 z the same, flipping every second step     3 y every third
##        T U the twin platform of crate 1, 2          B a thin ledge: never flips
## Grid:  X block a jump flips, there at first         x the same, away at first
##        2 z, 3 y as above, by jumps                  S s spikes, out or in at first
##        C U crate 1, 2     F tile that turns gravity over
##
## Platforms lie along the top of their tile, level with the walls' tops.

const FLIPS := {
	"=": [true, 1], "-": [false, 1], "X": [true, 1], "x": [false, 1],
	"2": [true, 2], "z": [false, 2], "3": [true, 3], "y": [false, 3],
}
const STEPS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const VALUES := {"k": 1, "K": 2, "D": 1, "E": 2, "p": 1, "q": 2, "G": 1, "H": 2, "T": 1, "C": 1, "U": 2}

var name := ""
var side: Array[String] = []
var grid: Array[String] = []
var grid_left := false
var solution: PackedStringArray = []
## The lines before the maps, kept as they are.
var notes: Array[String] = []


static func read(path: String) -> RefCounted:
	var map: RefCounted = (load("res://tools/stage_map.gd") as GDScript).new()
	map.name = path.get_file().get_basename()
	map.parse(FileAccess.get_file_as_string(path))
	return map


func parse(text: String) -> void:
	var into: Array[String] = notes
	for raw in text.split("\n"):
		var line := raw.trim_suffix("\r")
		if line == "side:":
			into = side
		elif line == "grid:":
			into = grid
		elif line.begins_with("left:"):
			grid_left = line.contains("grid")
		elif line.begins_with("solution:"):
			solution = PackedStringArray()
			for part in line.trim_prefix("solution:").split(",", false):
				solution.append(part.strip_edges())
			into = notes
		elif not line.is_empty():
			into.append(line)


func to_text() -> String:
	var lines: Array[String] = notes.duplicate()
	if grid_left:
		lines.append("left: grid")
	lines.append("side:")
	lines.append_array(side)
	lines.append("grid:")
	lines.append_array(grid)
	lines.append("solution: " + ", ".join(solution))
	return "\n".join(lines) + "\n"


static func size_of(rows: Array[String]) -> Vector2i:
	var wide := 0
	for row in rows:
		wide = maxi(wide, row.length())
	return Vector2i(wide, rows.size())


static func letter(rows: Array[String], at: Vector2i) -> String:
	if at.y < 0 or at.y >= rows.size() or at.x < 0 or at.x >= rows[at.y].length():
		return " "
	return rows[at.y][at.x]


static func find(rows: Array[String], what: String) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y in rows.size():
		for x in rows[y].length():
			if what.contains(rows[y][x]):
				found.append(Vector2i(x, y))
	return found
