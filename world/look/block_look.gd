class_name BlockLook
extends Node2D
## How a block or platform that flips looks: a full block while it is solid, a
## dashed outline while characters pass through it. The mark in its middle says
## what flips it: an arrow for a jump, a cross for a step on the grid. It takes
## the player's two colours, and draws at any size.

## World units to a pixel of the art.
const PIXEL := 2.0
const FLASH_TIME := 0.18
const JUMP: Array[String] = ["..#..", ".###.", "##.##", "#...#"]
const STEP: Array[String] = [".##.", "####", "####", ".##."]

var _block: Node2D
var _cell: ColorRect
var _size := Vector2.ZERO
var _shown := []
## 1 when it has just flipped, down to 0: a flash in its place.
var _flash := 0.0


## Stands in for the flat square of `block` (platform.tscn or blocker.tscn).
static func dress(block: Node2D) -> BlockLook:
	var look := BlockLook.new()
	look._block = block
	look._cell = block.get_node("cb2Platform/colorCell")
	look._cell.visible = false
	look._size = look._cell.size
	look._cell.get_parent().add_child(look)
	# The stage is still paused when it is first seen.
	look._process(0.0)
	return look


## Whether characters collide with it now. One with a character on it flips
## only once they leave.
func is_solid() -> bool:
	return bool(_block.get("disabled")) == bool(_block.get("waitingSwap"))


func _process(delta: float) -> void:
	# A stretched platform is drawn longer, not with stretched pixels.
	var stretch := _block.global_scale.abs()
	scale = Vector2.ONE / stretch
	var now := [is_solid(), _cell.color, stretch, int(_block.get("left"))]
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta / FLASH_TIME)
		queue_redraw()
	if now != _shown:
		if not _shown.is_empty() and now[0] != _shown[0]:
			_flash = 1.0
		_shown = now
		queue_redraw()


func _draw() -> void:
	if _shown.is_empty():
		return
	var color: Color = _shown[1]
	var area := Rect2(-_size * (_shown[2] as Vector2) / 2.0, _size * (_shown[2] as Vector2))
	if _shown[0]:
		paint_solid(self, area, color, _mark())
	else:
		_draw_ghost(area, color)
	_draw_pips(area)
	if _flash > 0.0:
		draw_rect(area.grow(snappedf(_flash * 6.0, PIXEL)), Color(Color.WHITE, _flash * _flash * 0.55))


## A solid block on any canvas; the menu draws with it too.
static func paint_solid(on: CanvasItem, area: Rect2, color: Color, mark: Array[String] = []) -> void:
	# Pure black and white have no room for light and shade.
	var base := color.lerp(Color("5a4f86"), 0.42 if color.get_luminance() < 0.5 else 0.08)
	var light := base.lerp(Color.WHITE, 0.3 if color.get_luminance() < 0.5 else 0.85)
	var shade := base.lerp(Color("0c0a14") if color.get_luminance() < 0.5 else Color("5a4f86"), 0.55 if color.get_luminance() < 0.5 else 0.4)
	var tall := area.size.y > 32.0
	on.draw_rect(area, Color("0c0a14"))
	var inside := area.grow(-PIXEL)
	on.draw_rect(inside, shade)
	on.draw_rect(Rect2(inside.position, inside.size - Vector2(PIXEL, PIXEL * (3.0 if tall else 1.0))), light)
	on.draw_rect(Rect2(inside.position + Vector2.ONE * PIXEL, inside.size - Vector2(PIXEL * 2.0, PIXEL * (4.0 if tall else 2.0))), base)
	if tall:
		var panel := inside.grow(-PIXEL * 4.0)
		on.draw_rect(panel, shade)
		on.draw_rect(Rect2(panel.position + Vector2.ONE * PIXEL, panel.size - Vector2.ONE * PIXEL), base.lerp(light, 0.25))
	_paint_mark(on, mark, light.lightened(0.45) if color.get_luminance() < 0.5 else shade.darkened(0.35), PIXEL * (2.0 if tall else 1.0))


func _draw_ghost(area: Rect2, color: Color) -> void:
	var dark := color.get_luminance() < 0.5
	var under := Color("f6f2fc") if dark else Color("2a3358")
	var thin := area.size.y <= 32.0
	# A backing of the other tone, so the outline shows over anything.
	draw_rect(area, Color(under, 0.2 if dark else 0.42))
	draw_rect(area.grow(-PIXEL), Color(color, 0.1))
	# The gaps take the other tone: a colour close to the floor still shows.
	_dashes(area, Color(under, 0.6), thin, 1)
	_dashes(area, Color(color, 0.95), thin)
	var pixel := PIXEL * (1.0 if thin else 2.0)
	if not thin:
		draw_set_transform(Vector2(0, pixel))
		_paint_mark(self, _mark(), Color(under, 0.55), pixel)
		draw_set_transform(Vector2.ZERO)
	_paint_mark(self, _mark(), Color(color, 0.85), pixel)


## One that flips on every second or third move has a light for each: those still
## lit are the moves left.
func _draw_pips(area: Rect2) -> void:
	var every := int(_block.get("every"))
	if every < 2:
		return
	var thin := area.size.y <= 32.0
	for i in every:
		var at := Vector2(-14.0 - i * 8.0, 0.0) if thin else Vector2((i - (every - 1) / 2.0) * 16.0, 18.0)
		var half := Vector2.ONE * (2.0 if thin else 5.0)
		var pip := Rect2(at - half, half * 2.0)
		draw_rect(pip.grow(PIXEL), Color("0c0a14"))
		draw_rect(pip, Color("ffd75e") if i < int(_shown[3]) else Color("4a4268"))


func _dashes(line: Rect2, tone: Color, thin: bool, first := 0) -> void:
	const DASH := 8.0
	var across := int(line.size.x / DASH)
	for i in range(first, across + 1, 2):
		var x := line.position.x + i * DASH
		var long := minf(DASH, line.end.x - x)
		if long > 0.0:
			draw_rect(Rect2(x, line.position.y, long, PIXEL), tone)
			draw_rect(Rect2(x, line.end.y - PIXEL, long, PIXEL), tone)
	if thin and first > 0:
		return
	if thin:
		for x: float in [line.position.x, line.end.x - PIXEL]:
			draw_rect(Rect2(x, line.position.y, PIXEL, line.size.y), tone)
		return
	for i in range(first, int(line.size.y / DASH) + 1, 2):
		var y := line.position.y + i * DASH
		var long := minf(DASH, line.end.y - y)
		if long > 0.0:
			draw_rect(Rect2(line.position.x, y, PIXEL, long), tone)
			draw_rect(Rect2(line.end.x - PIXEL, y, PIXEL, long), tone)


func _mark() -> Array[String]:
	return JUMP if _block.get("world") == Global.WORLD.PLATFORMER else STEP


static func _paint_mark(on: CanvasItem, rows: Array[String], tone: Color, pixel: float) -> void:
	if rows.is_empty():
		return
	var from := -Vector2(rows[0].length(), rows.size()) * pixel / 2.0
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				on.draw_rect(Rect2(from + Vector2(x, y) * pixel, Vector2.ONE * pixel), tone)
