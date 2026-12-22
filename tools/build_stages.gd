extends SceneTree
## Makes the scenes of the stages drawn in stages/maps/, and writes the shortest
## solution under each map. Change a map, then run it from Git Bash:
##
##   godot --headless --path . --log-file build/stages.log \
##       --script res://tools/build_stages.gd -- [stage_21 ...] [--solve] [--check]
##
## --solve solves again even where a solution is written. --check only solves, and names
## the keys, plates, crates and turning tiles a stage could do without.
## The map's letters are in tools/stage_map.gd.

const StageMap := preload("res://tools/stage_map.gd")
const StageSolver := preload("res://tools/stage_solver.gd")
const MAPS := "res://stages/maps/"
const TILE := 64
const WALL := Vector2i(2, 2)
const FLOOR := Vector2i(3, 3)

const SIDE_START := Vector2(0, -10)
const LEDGE := Vector2(0, -24)
const PIECES := {
	"platform": "res://world/collision/platform.tscn",
	"blocker": "res://world/collision/blocker.tscn",
	"door": "res://world/collision/door.tscn",
	"gate": "res://world/collision/gate.tscn",
	"twin_platform": "res://world/collision/twin_platform.tscn",
	"button": "res://world/interactables/button.tscn",
	"goal": "res://world/interactables/goal.tscn",
	"spikes": "res://world/interactables/spikes.tscn",
	"plate": "res://world/interactables/plate.tscn",
	"platformer_plate": "res://world/interactables/platformer_plate.tscn",
	"crate": "res://world/interactables/crate.tscn",
	"turn_tile": "res://world/interactables/turn_tile.tscn",
	"ledge": "res://world/collision/ledge.tscn",
	"kill_plane": "res://system/kill_plane.tscn",
}
const LETTERS := {
	"O": "goal", "k": "button", "K": "button", "D": "door", "E": "door", "G": "gate", "H": "gate",
	"T": "twin_platform", "B": "ledge", "=": "platform", "-": "platform",
	"X": "blocker", "x": "blocker", "S": "spikes", "s": "spikes", "F": "turn_tile", "C": "crate",
}

var _map: StageMap


func _initialize() -> void:
	var asked := OS.get_cmdline_user_args()
	var names := Array(asked).filter(func(one: String) -> bool: return not one.begins_with("--"))
	if names.is_empty():
		for file in DirAccess.get_files_at(MAPS):
			if file.ends_with(".txt"):
				names.append(file.get_basename())
	var failed := 0
	for one: String in names:
		if not _build(one, "--solve" in asked, "--check" in asked):
			failed += 1
	print("STAGES: %d done, %d with no solution" % [names.size() - failed, failed])
	quit(1 if failed else 0)


func _build(stage: String, again: bool, only_solve: bool) -> bool:
	_map = StageMap.read(MAPS + stage + ".txt")
	if _map.solution.is_empty() or again or only_solve:
		var solver := StageSolver.new()
		_map.solution = solver.solve(_map)
		if _map.solution.is_empty():
			solver.in_the_air = true
			_map.solution = solver.solve(_map)
		print("%s: %d moves, %d states%s: %s" % [stage, _map.solution.size(), solver.seen_count,
				", some in the air" if solver.in_the_air else "", ", ".join(_map.solution)])
	if _map.solution.is_empty():
		return false
	if only_solve:
		var spare := StageSolver.spare(_map)
		if not spare.is_empty():
			print("%s: can be finished without %s" % [stage, spare])
		return true
	_write(MAPS + stage + ".txt", _map.to_text())
	var number := stage.trim_prefix("stage_")
	var side := "res://stages/platformer/platformer_stage_%s.tscn" % number
	var grid := "res://stages/topdow/topdown_stage_%s.tscn" % number
	_write(side, _world(side.get_file().get_basename(), _map.side, true))
	_write(grid, _world(grid.get_file().get_basename(), _map.grid, false))
	_write("res://stages/%s.tscn" % stage, "\n".join([
		"[gd_scene format=3]", "",
		"[ext_resource type=\"PackedScene\" path=\"res://stages/stage_0.tscn\" id=\"stage\"]",
		"[ext_resource type=\"PackedScene\" path=\"%s\" id=\"side\"]" % side,
		"[ext_resource type=\"PackedScene\" path=\"%s\" id=\"grid\"]" % grid, "",
		"[node name=\"%s\" instance=ExtResource(\"stage\")]" % stage,
		"platformer = ExtResource(\"%s\")" % ("grid" if _map.grid_left else "side"),
		"topdown = ExtResource(\"%s\")" % ("side" if _map.grid_left else "grid"), ""]))
	return true


static func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## One world as a scene that inherits its default one.
func _world(scene: String, rows: Array[String], side: bool) -> String:
	var used := {}
	var nodes: Array[String] = []
	var counts := {}
	for y in rows.size():
		for x in rows[y].length():
			var letter := rows[y][x]
			var piece := _piece(letter, side)
			if piece.is_empty():
				continue
			used[piece] = true
			counts[piece] = int(counts.get(piece, 0)) + 1
			var at := Vector2(x, y) * TILE
			if piece in ["platform", "twin_platform", "ledge"]:
				at += LEDGE
			var lines: Array[String] = ["[node name=\"%s%s\" parent=\".\" instance=ExtResource(\"%s\")]" % [
				piece, str(counts[piece]) if counts[piece] > 1 else "", piece], "position = Vector2(%d, %d)" % [at.x, at.y]]
			lines.append_array(_settings(letter, piece, side))
			nodes.append("\n".join(lines))
	var extra := ""
	if side:
		used["kill_plane"] = true
		extra = _kill_planes(StageMap.size_of(rows))
	var text := "[gd_scene format=3]\n\n[ext_resource type=\"PackedScene\" path=\"res://stages/%s.tscn\" id=\"default\"]\n" % (
			"platformer/platformer_default" if side else "topdow/topdown_default")
	for piece: String in used:
		text += "[ext_resource type=\"PackedScene\" path=\"%s\" id=\"%s\"]\n" % [PIECES[piece], piece]
	if side:
		text += "\n[sub_resource type=\"RectangleShape2D\" id=\"below\"]\nsize = Vector2(4000, 64)\n"
	var start := Vector2(StageMap.find(rows, "@")[0]) * TILE + (SIDE_START if side else Vector2.ZERO)
	var size := Vector2(StageMap.size_of(rows)) * TILE
	text += "\n[node name=\"%s\" instance=ExtResource(\"default\")]\nframe = Rect2(-32, -32, %d, %d)\n" % [scene, size.x, size.y]
	text += "\n[node name=\"TileMap\" parent=\".\" index=\"0\"]\ntile_map_data = PackedByteArray(\"%s\")\n" % _tiles(rows, side)
	text += "\n[node name=\"%s\" parent=\".\" index=\"1\"]\nposition = Vector2(%d, %d)\n\n" % ["player_sidescroller" if side else "player", start.x, start.y]
	return text + "\n\n".join(nodes) + "\n" + extra


static func _piece(letter: String, side: bool) -> String:
	if letter in "23zy":
		return "platform" if side else "blocker"
	if letter in "pq":
		return "platformer_plate" if side else "plate"
	if letter == "U":
		return "twin_platform" if side else "crate"
	return LETTERS.get(letter, "")


## What differs from the piece as it comes.
func _settings(letter: String, piece: String, side: bool) -> Array[String]:
	var lines: Array[String] = []
	match piece:
		"platform", "blocker":
			var flip: Array = StageMap.FLIPS[letter]
			if not flip[0]:
				lines.append("disabled = true")
			# A platform is dark while it is there, a block light.
			lines.append("color = %d" % (int(not flip[0]) if side else int(flip[0])))
			if int(flip[1]) > 1:
				lines.append("every = %d" % int(flip[1]))
			if side:
				lines.append("world = 1")
		"spikes":
			if letter == "s":
				lines.append("disabled = true")
		"goal", "button":
			if not side:
				lines.append("world = 1")
		"door":
			# It listens to the world its key is in.
			if StageMap.find(_map.side, "k" if letter == "D" else "K").is_empty():
				lines.append("world = 1")
	if piece != "goal" and int(StageMap.VALUES.get(letter, 1)) > 1:
		lines.append("triggerValue = %d" % int(StageMap.VALUES[letter]))
	return lines


## Falling out of the world, down or up.
static func _kill_planes(size: Vector2i) -> String:
	return "\n[node name=\"kill_plane\" parent=\".\" instance=ExtResource(\"kill_plane\")]\n" + "".join([-1, 1].map(func(way: int) -> String:
		var y := (size.y * TILE + 160) if way > 0 else -288
		return "\n[node name=\"%s\" type=\"CollisionShape2D\" parent=\"kill_plane\"]\nposition = Vector2(%d, %d)\nshape = SubResource(\"below\")\n" % [
				"Below" if way > 0 else "Above", size.x * TILE / 2.0, y]))


## The tiles of 16: whole tiles of wall, plain ones between (the floor, or the back of
## a room), and a rim of wall round the grid.
static func _tiles(rows: Array[String], side: bool) -> String:
	var layer := TileMapLayer.new()
	var shown := (load("res://world/tile_sets/tile_map.tscn") as PackedScene).instantiate() as TileMapLayer
	layer.tile_set = shown.tile_set
	shown.free()
	var floor_cells := {}
	# Open to the sky, there is no back wall.
	var open := rows[0].strip_edges().replace("#", "") != ""
	for y in rows.size():
		for x in rows[y].length():
			var letter := rows[y][x]
			if letter == " " or (side and letter != "#" and open) or (not side and letter == "#" and not _inside(rows, Vector2i(x, y))):
				continue
			for i in 16:
				var cell := Vector2i(x, y) * 4 + Vector2i(i % 4, floori(i / 4.0)) - Vector2i(2, 2)
				layer.set_cell(cell, 1, WALL if letter == "#" else FLOOR)
				if letter != "#":
					floor_cells[cell] = true
	if not side:
		for cell: Vector2i in floor_cells:
			for y in range(-1, 3):
				for x in range(-1, 2):
					if layer.get_cell_source_id(cell + Vector2i(x, y)) == -1:
						layer.set_cell(cell + Vector2i(x, y), 1, WALL)
	var data := Marshalls.raw_to_base64(layer.tile_map_data)
	layer.free()
	return data


## Whether a wall of the grid stands in the middle of the floor. One at the edge is
## left out: the rim goes round it.
static func _inside(rows: Array[String], at: Vector2i) -> bool:
	return StageMap.STEPS.all(func(way: Vector2i) -> bool: return StageMap.letter(rows, at + way) != " ")
