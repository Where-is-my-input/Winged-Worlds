extends Node2D
## The gem that says which plate opens which gate, and which crate moves which
## platform: the same shape and colour on both, by their `triggerValue`.

const TONES: Array[Color] = [Color("46e0c8"), Color("ff7ab8"), Color("ffc23c"), Color("b58cff")]
const SHAPES: Array[Array] = [
	["..#..", ".###.", "#####", ".###.", "..#.."],
	[".###.", "#####", "#####", "#####", ".###."],
	["#####", "#####", "#####", "#####", "#####"],
	["#...#", ".###.", ".###.", ".###.", "#...#"],
]
const LINE := Color("0c0a14")

## Half the size, for a thin platform.
@export var small := false
## Crates and their platforms start at this one, so they never look like a plate's.
@export var pair := 0


func _draw() -> void:
	var piece: Node = self
	while piece and not "triggerValue" in piece:
		piece = piece.get_parent()
	if piece == null:
		return
	var kind := posmod(int(piece.get("triggerValue")) - 1 + pair, TONES.size())
	var pixel := 2.0 if small else 4.0
	for grown: bool in [true, false]:
		for y in 5:
			for x in 5:
				if str(SHAPES[kind][y])[x] == "#":
					var dot := Rect2((Vector2(x, y) - Vector2.ONE * 2.5) * pixel, Vector2.ONE * pixel)
					if grown:
						draw_rect(dot.grow(2.0), LINE)
					else:
						draw_rect(dot, TONES[kind].lightened(0.45) if x + y < 4 else TONES[kind])
