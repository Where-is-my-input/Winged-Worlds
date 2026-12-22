extends Node2D
## One world of a stage. Frames it in its half of the screen: as large as fits,
## centred, and following the character only where it is bigger than the view.

## Whole steps of a half, so a pixel of the art stays a whole number of pixels.
const ZOOMS: Array[float] = [2.0, 1.5, 1.0]
const MARGIN := 16.0

@export var player: Node2D

## The room of a stage made from a map; else what its tiles take.
@export var frame := Rect2()

@onready var camera_2d: Camera2D = $Camera2D
@onready var tile_map: TileMapLayer = $TileMap

## What the camera keeps in view: the tiles and everything standing on them.
var bounds := Rect2()


func _ready() -> void:
	# After the characters move, so the camera is never a tick behind.
	process_physics_priority = 100
	bounds = _bounds()
	camera_2d.zoom = Vector2.ONE * zoom_for(bounds.size, get_viewport_rect().size)
	_frame()


func _physics_process(_delta: float) -> void:
	_frame()


static func zoom_for(size: Vector2, view: Vector2) -> float:
	for zoom in ZOOMS:
		if (size.x + MARGIN * 2.0) * zoom <= view.x and (size.y + MARGIN * 2.0) * zoom <= view.y:
			return zoom
	return ZOOMS[-1]


## The middle of the view on one axis: centred when it all fits, else as close
## to the character as the edges let it.
static func centre(from: float, to: float, view: float, character: float) -> float:
	if to - from <= view:
		return (from + to) / 2.0
	return clampf(character, from + view / 2.0, to - view / 2.0)


func _frame() -> void:
	var at := camera_2d.global_position
	if is_instance_valid(player) and is_instance_valid(player.camera):
		at = (player.camera as Node2D).global_position
	var view := get_viewport_rect().size / camera_2d.zoom
	camera_2d.global_position = Vector2(
		centre(bounds.position.x, bounds.end.x, view.x, at.x),
		centre(bounds.position.y, bounds.end.y, view.y, at.y))


func _bounds() -> Rect2:
	var rect := WimiCameraLimits.layer_rect(tile_map)
	if frame.has_area():
		rect = Rect2(to_global(frame.position), frame.size).merge(rect)
	for node in find_children("*", "Node2D", false, false):
		var file := node.scene_file_path.get_file()
		if file in ["turret.tscn", "goal.tscn", "button.tscn"]:
			rect = rect.merge(Rect2((node as Node2D).global_position - Vector2(24, 24), Vector2(48, 48)))
	return rect
