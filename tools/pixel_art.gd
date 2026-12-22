extends SceneTree
## Draws the game's pixel art into assets/img/pixel/. Run it after a change:
##   godot --headless --path . --log-file build/art.log --script res://tools/pixel_art.gd
## One pixel here is two units in the world (a tile of the grid is 32 x 32).
## The two characters are redrawn from Makaai's, kept in tools/reference/.

const OUT := "res://assets/img/pixel/"

const ALYA_COLORS := {
	"o": "4a3524", "h": "fdf1c7", "H": "ecd795", "k": "c4a25a", "w": "fffdf0", "x": "2b2036",
	"s": "ffe9df", "S": "efc3b2", "n": "8a4a34", "e": "3a1626", "b": "6d3219", "r": "ee8f8a",
	"W": "ffffff", "v": "ccd6ea", "V": "8792b4", "d": "f6f3fb", "D": "cfc7dc", "c": "c8b394",
	"g": "9d9ab4", "t": "2fb5a6", "T": "8df2df",
}
const ALYA: Array[String] = [
	".........kkkkk...........",
	".......kHhhhhhHHk........",
	"...k.kkhhwwwwhhhHHk......",
	"...kkhhhwwwwwhhhhhHHk....",
	"....khhhhwwhhhhhhhhHHk...",
	"...khhhhhhHhhhhhhhhhHk...",
	"..khhhhkhhhhhhhhhhhhHHk..",
	".khhhhHkhhhHhhhhhhkhhHk..",
	".khhhhHkhhhHhhhhHhkhhHHk.",
	".hhhhHkhhhhHhhhhHhhkhHHk.",
	".hhhhHkhhhhHHhhhHHhkkhHk.",
	"khhhhkHhhhhHHhhhkHHhkhHk.",
	"khhhHkHhhhhhHxxhkkHHkhHk.",
	"khhhHkHHhhhxxhhhkHHkkhHk.",
	".hhHkSkHhhhhHxxhkhhhhhHk.",
	".kHHSSSkHhhxxhhhkhhhhhHk.",
	".kHssssSkhhhkhhHHhhhhhHk.",
	".knsbbbbsSHHkhhHHhhhhhHk.",
	"..nseWWssSSkkhhHHhhhhhHk.",
	"..nsenWsssSSkhhHHhhhhhHk.",
	"..nssessssSSkhkHkhhhhhHk.",
	"..nssrrsssSSkhHkHhhHhhHk.",
	".VWnnssssSSSkhk.HhhHhhHk.",
	".VWWnnnsSSSkhHk.HhhHhhHk.",
	"VWWWvVnnnnnnkHk.HhhHHhHk.",
	"VWWWWvvvdddDkSn.HhhHHhHk.",
	"VWWVWWvVdtdDsSn.HhhHhhHk.",
	"VWWvWWVVddddDsn.khhkkhk..",
	"VWWvWWV.gggggDg.khhkkhk..",
	".VWvWv..DddddDc.khhk.kk..",
	".VWvWv..tdnssSn.kHHk.....",
	".VWvWv..ddnssSn.kHk......",
	"..VVvV.cdtnsSSn..kk......",
	"..VvVv.cdddnnnt..........",
	"...vV..cTtTtTtc..........",
	"...Vv.....nsSn...........",
	"....V.....nsSn...........",
	"..........nsSn...........",
	"..........tTTt...........",
	".........nssSn...........",
	".........nnnnn...........",
]
## The leg, cut out and set down again for each step.
const ALYA_LEG := Rect2i(9, 35, 5, 6)

const YAEL_COLORS := {
	"o": "0c0a14", "q": "20243a", "p": "3c4670", "Q": "565170", "P": "7d77a0", "w": "f6f2fc",
	"v": "b7b2cc", "s": "ffdccb", "S": "de9f8c", "n": "8a4438", "b": "5a2316", "e": "1d5f70",
	"E": "4fd6d0", "W": "ffffff", "R": "8a0f26", "r": "d62a44", "y": "ffd257",
}
const YAEL: Array[String] = [
	"...........o..................",
	"...........o........o.........",
	"..........oQo......oQo........",
	"..........oQo......oQo........",
	"..........oQPoo...oQPo........",
	"........oooQPqqooooQPo........",
	"......ooqqqqqqqqqoQQPo........",
	".....owwqqppppqqqoQPPoo.......",
	"...owwwwoqqqppppqQQPoqqo......",
	"..owwwwwvoqqqqqpqQPPoqqqo.....",
	"..owwvovwoqqqqqqoQPoqqqqqo....",
	".owwwoqovoqqqqqqqoooqqpqqo....",
	".owwvqqqvqqqppqqqqqqqqqpqqo...",
	".owwvqqqoqqqqppqqqqqqqqpqqo...",
	"owwvoqqqoqqqqqppqqqoqqqqpqo...",
	"owwvoqqoqooqqqqpqqqqoqqqpqo...",
	"owwvoqqooqqoqqqqqqqqoqqqqqo...",
	"owwvoSoqoooqooqqqqqqqoqqqqo...",
	".owvoSsooSoooqoqqqqqqqqqqqo...",
	".owvnsssossssoqqqnnnqqqqqqoo..",
	".oowvnsssssssonnnssSnqqqqqoQo.",
	"..oovnsbbbssSSoSsssnqqqqqoQQo.",
	"....nssWeEssSSoSSnnqqpqqqoQPQo",
	"...nsssWeEssSSonoqqoqpqqoQoPQo",
	"...nsssWeEssSSooqqqoqpqqoQoPQo",
	"....nssssssssSooqqqooqqQqoQPQo",
	"....nnnsssssSSooqqpooqoQqoQPQo",
	".....nssssssSSooqqpooqoQqqQPQo",
	"......nnnnnSnoooqqpqooQQqoQPQo",
	".........nSooqooqqqpoooQqoQPPo",
	".......oRRrooyoqqqqooQQqoQPQPo",
	".......orrrroqooqooQQqoQqQPQo.",
	".......oRrRooyoQQPPQqqooQqQPo.",
	".......oRoqqooooqqqqo..oqQqPQo",
	".......ooqqnnSnoqooo..oqoqQPQo",
	"........oqqnsSnoqooo....oqoqQo",
	".......oqqqnsSnoooo.....oqoqQo",
	"......oyqqqnnnnoo.......oqoqPo",
	"......oyyyqyyyyqo.......oqoqPo",
	".......oooooooooo........o.oqo",
	"..........nsSno............oqo",
	"..........nsSno.............o.",
	".........oqpqqo...............",
	"........oqpqqqo...............",
	"........ooooooo...............",
]
const YAEL_LEG := Rect2i(8, 40, 7, 5)

## Her wing open and raised, from the shoulder at the bottom left. Folded, it is
## part of the drawing above.
const YAEL_WING: Array[String] = [
	".........P......",
	"........PP......",
	".......PvQ......",
	"......PvQQP.....",
	".....PvQQQPP....",
	"....PvQQqPQQP...",
	"...PvQQqQPQQQP..",
	"..PvQQQqQPQqQPP.",
	"..PvQQqQPQQqQQPP",
	".PvQQQqQPQqQQP.P",
	".PvQQqQPQQqQP...",
	".PvQQqQPQqQQP...",
	"PvQQqQPQQ.QP....",
	"PvQqQPQQ..P.....",
	"PvQqPQ..........",
	"PvQPQ...........",
	"PPQP............",
	".PP.............",
]
## How far it is raised as drawn, and where the shoulder is in it.
const YAEL_WING_RAISED := 85.0
const YAEL_WING_SHOULDER := Vector2i(1, 16)
## Raised this much or more, a wing with an open picture shows it.
const OPEN_FROM := 40.0

## Free space on each side of a frame, for the wings when they are up.
const ROOM := Vector2i(14, 3)
## Every frame, in the order of CharacterLook's list. `rise`: pixels up (below 0 the
## body sinks on its feet); `legs`: where each goes, the far one first; `wing`: how
## many degrees it is raised; `sway` and `lift`: how the hair blows; `shut`: the eyes.
const POSES: Array[Dictionary] = [
	{},
	{"rise": -1, "wing": 5.0},
	{"shut": true},
	{"wing": 45.0},
	{"wing": 12.0, "rise": -1},
	# The walk: contact, down, passing, and the same on the other foot.
	{"legs": [Vector2i(-3, 0), Vector2i(3, 0)], "sway": 1, "wing": 8.0},
	{"legs": [Vector2i(-3, -1), Vector2i(1, 0)], "rise": -1, "sway": 1, "wing": 4.0},
	{"legs": [Vector2i(0, -2), Vector2i(-1, 0)], "rise": 1, "sway": 2, "wing": 14.0},
	{"legs": [Vector2i(3, 0), Vector2i(-3, 0)], "sway": 1, "wing": 8.0},
	{"legs": [Vector2i(1, 0), Vector2i(-3, -1)], "rise": -1, "sway": 1, "wing": 4.0},
	{"legs": [Vector2i(-1, 0), Vector2i(0, -2)], "rise": 1, "sway": 2, "wing": 14.0},
	# In the air: two beats up, the top, two beats down.
	{"legs": [Vector2i(-2, -1), Vector2i(2, -2)], "rise": 1, "wing": 60.0, "sway": 1},
	{"legs": [Vector2i(-2, -1), Vector2i(2, -2)], "rise": 2, "wing": 15.0, "sway": 0},
	{"legs": [Vector2i(-2, -2), Vector2i(3, -1)], "rise": 1, "wing": 75.0, "sway": 2, "lift": 1},
	{"legs": [Vector2i(-2, 0), Vector2i(3, -1)], "rise": 1, "wing": 90.0, "sway": 3, "lift": 3},
	{"legs": [Vector2i(-2, 0), Vector2i(3, -1)], "rise": 1, "wing": 68.0, "sway": 3, "lift": 2},
	# Landing, hurt, and glad to go.
	{"legs": [Vector2i(-3, 0), Vector2i(3, 0)], "rise": -2, "wing": 45.0, "sway": 2, "lift": 1},
	{"legs": [Vector2i(-4, -1), Vector2i(4, -2)], "rise": 1, "wing": 80.0, "sway": 3, "lift": 4, "shut": true},
	{"legs": [Vector2i(-2, -2), Vector2i(2, -1)], "rise": 2, "wing": 90.0, "sway": 2, "lift": 1, "shut": true},
]


## What the script knows of each: the leg, the row of the hip, the wing (its
## pixels, where it turns and which way), the hair that hangs free, and the
## dots that close the eyes.
static func _alya() -> Dictionary:
	return {
		"rows": ALYA, "colors": ALYA_COLORS, "leg": ALYA_LEG, "hip": 33, "hinge": Vector2i(6, 25), "wing_way": 1.0,
		"wing": func(x: int, y: int) -> bool: return y >= 22 and x <= 7 and ALYA[y][x] in "WvV",
		"hair": Rect2i(16, 18, 9, 15),
		"shut": [[Rect2i(4, 17, 4, 4), "s"], [Rect2i(4, 19, 4, 1), "b"]],
	}


static func _yael() -> Dictionary:
	return {
		"rows": YAEL, "colors": YAEL_COLORS, "leg": YAEL_LEG, "hip": 38, "hinge": Vector2i(21, 32), "wing_way": -1.0, "open": YAEL_WING,
		"wing": func(x: int, y: int) -> bool: return (y >= 19 and x >= 25) or (y >= 28 and x >= 21) or (y >= 33 and x >= 22),
		"shut": [[Rect2i(7, 21, 3, 4), "s"], [Rect2i(7, 23, 3, 1), "b"]],
	}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_save("alya", _frames(_alya()))
	_save("yael", _frames(_yael()))
	_save("light_wall", _light_wall())
	_save("dark_wall", _dark_wall())
	_save("dark_floor", _dark_floor())
	_save("sky", _sky())
	_save("night", _night())
	_save("spikes", _spikes())
	_save("door", _door(32))
	_save("door_tall", _door(64))
	_save("key", _key())
	_save("goal", _goal())
	_save("turret", _turret())
	_save("charge", _charge())
	_save("bullet", _bullet())
	_save("moon", _moon())
	_save("duck", _duck())
	_save("gate", _gate())
	_save("plate", _plate())
	_save("plate_side", _plate_side())
	_save("crate", _crate())
	_save("twin", _slab(Color("a8683c"), Color("5a3018"), Color("dba066")))
	_save("ledge", _slab(Color("cfc6b8"), Color("8d8296"), Color("fff8ea")))
	_save("turn_tile", _turn_tile())
	_save("map_tiles", _map_tiles())
	quit()


func _save(name: String, image: Image) -> void:
	var error := image.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("%s %s %s" % [name, image.get_size(), error_string(error)])


static func _new(w: int, h: int) -> Image:
	return Image.create_empty(w, h, false, Image.FORMAT_RGBA8)


static func _dot(image: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
		image.set_pixel(x, y, color)


static func _map(rows: Array[String], colors: Dictionary) -> Image:
	var image := _new(rows[0].length(), rows.size())
	for y in rows.size():
		for x in rows[y].length():
			var letter := rows[y][x]
			if letter != ".":
				image.set_pixel(x, y, Color(str(colors[letter])))
	return image


## An image one pixel larger all round, with a dark line around its shape.
static func _outlined(image: Image, color: Color) -> Image:
	var out := _new(image.get_width() + 2, image.get_height() + 2)
	for y in out.get_height():
		for x in out.get_width():
			var here := Vector2i(x - 1, y - 1)
			if _solid(image, here):
				out.set_pixel(x, y, image.get_pixelv(here))
				continue
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if _solid(image, here + side) and image.get_pixelv(here + side) != color:
					out.set_pixel(x, y, color)
					break
	return out


static func _solid(image: Image, at: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, image.get_size()).has_point(at) and image.get_pixelv(at).a > 0.5


## A character's frames side by side, in the order of CharacterLook's list. All
## the same size, the standing one in the middle with its feet where they were
## before there was room around it (ROOM) for the wings.
static func _frames(who: Dictionary) -> Image:
	var size: Vector2i = _map(who["rows"] as Array[String], who["colors"] as Dictionary).get_size() + Vector2i(6, 4) + ROOM * 2
	var sheet := _new(size.x * POSES.size(), size.y)
	for i in POSES.size():
		var frame := _posed(who, POSES[i], size)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, size), Vector2i(size.x * i, 0))
	return sheet


## One frame. The character is taken apart into legs, wing, hair and the rest;
## each is moved, given its dark outline and put back.
static func _posed(who: Dictionary, pose: Dictionary, size: Vector2i) -> Image:
	var colors: Dictionary = who["colors"]
	var line := Color(str(colors["o"]))
	var body := _map(who["rows"] as Array[String], colors)
	var origin := ROOM + Vector2i(2, 2)
	var out := _new(size.x, size.y)
	if pose.get("shut", false):
		for dot: Array in who["shut"]:
			body.fill_rect(dot[0] as Rect2i, Color(str(colors[dot[1]])))
	var leg: Rect2i = who["leg"]
	var foot := body.get_region(leg)
	body.fill_rect(leg, Color.TRANSPARENT)
	var steps: Array = pose.get("legs", [Vector2i.ZERO])
	for i in steps.size():
		var layer := _new(size.x - 2, size.y - 2)
		var drawn := foot.duplicate() as Image
		if i < steps.size() - 1:
			_darken(drawn, line)
		layer.blit_rect(drawn, Rect2i(Vector2i.ZERO, drawn.get_size()), origin + leg.position + (steps[i] as Vector2i))
		_over(out, _outlined(layer, line))
	var rise: int = pose.get("rise", 0)
	var turn: float = pose.get("wing", 0.0)
	if turn != 0.0:
		var folded := _cut(body, who["wing"] as Callable)
		var layer := _new(size.x - 2, size.y - 2)
		var shoulder := origin + (who["hinge"] as Vector2i) - Vector2i(0, rise)
		var way: float = who["wing_way"]
		if who.has("open") and turn >= OPEN_FROM:
			_turned(_map(who["open"] as Array[String], colors), layer, YAEL_WING_SHOULDER, shoulder, deg_to_rad(turn - YAEL_WING_RAISED) * way)
		else:
			_turned(folded, layer, who["hinge"] as Vector2i, shoulder, deg_to_rad(turn) * way)
		_over(out, _outlined(layer, line))
	if who.has("hair") and (pose.has("sway") or pose.has("lift")):
		_blow(body, who["hair"] as Rect2i, int(pose.get("sway", 0)), int(pose.get("lift", 0)))
	var rest := _new(size.x - 2, size.y - 2)
	var whole := Rect2i(Vector2i.ZERO, body.get_size())
	var hip: int = who["hip"]
	if rise < 0:
		# Sinking: what is above the hip comes down, the skirt and the feet stay.
		rest.blend_rect(body, Rect2i(0, hip, whole.size.x, whole.size.y - hip), origin + Vector2i(0, hip))
		rest.blend_rect(body, Rect2i(0, 0, whole.size.x, hip), origin + Vector2i(0, -rise))
	else:
		rest.blend_rect(body, whole, origin - Vector2i(0, rise))
	_over(out, _outlined(rest, line))
	return out


static func _over(out: Image, layer: Image) -> void:
	out.blend_rect(layer, Rect2i(Vector2i.ZERO, layer.get_size()), Vector2i.ZERO)


## The leg further away.
static func _darken(image: Image, line: Color) -> void:
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			if color.a > 0.5:
				image.set_pixel(x, y, color.lerp(line, 0.35))


## Takes the pixels `which` says (x, y) out of `body`.
static func _cut(body: Image, which: Callable) -> Image:
	var part := _new(body.get_width(), body.get_height())
	for y in body.get_height():
		for x in body.get_width():
			if which.call(x, y):
				part.set_pixel(x, y, body.get_pixel(x, y))
				body.set_pixel(x, y, Color.TRANSPARENT)
	return part


## `part` turned round its `hinge`, put at `at` on `out`. Each pixel takes the colour most of it
## falls on, so lines stay whole.
static func _turned(part: Image, out: Image, hinge: Vector2i, at: Vector2i, angle: float) -> void:
	for y in out.get_height():
		for x in out.get_width():
			var votes := {}
			for sub in 9:
				var from := (Vector2(x - at.x, y - at.y) + Vector2(sub % 3 - 1, sub / 3 - 1) / 3.0).rotated(-angle)
				var here := Vector2i(from.round()) + hinge
				var color := part.get_pixelv(here) if _solid(part, here) else Color.TRANSPARENT
				votes[color] = int(votes.get(color, 0)) + 1
			var most := Color.TRANSPARENT
			for color: Color in votes:
				if color.a > 0.5 and int(votes[color]) > int(votes.get(most, 0)) * (0 if most.a < 0.5 else 1):
					most = color
			if 9 - int(votes.get(Color.TRANSPARENT, 0)) >= 5:
				out.set_pixel(x, y, most)


## Hair hanging in `area`, its ends blown `sway` pixels away from the face and
## `lift` pixels up.
static func _blow(body: Image, area: Rect2i, sway: int, lift: int) -> void:
	var hair := body.get_region(area)
	body.fill_rect(area, Color.TRANSPARENT)
	var tall := area.size.y
	for y in tall - lift:
		var from := roundi(y * (tall - 1.0) / (tall - 1.0 - lift))
		var shift := roundi(sway * y / float(tall))
		for x in area.size.x:
			var color := hair.get_pixel(x, from)
			if color.a > 0.5:
				_dot(body, area.position.x + x + shift, area.position.y + y, color)


## Pale marble bricks, one repeat of the pattern.
static func _light_wall() -> Image:
	var image := _new(32, 32)
	var tones: Array[Color] = [Color("d9cfc4"), Color("cfc3ba"), Color("e2d9cd"), Color("d3c8c0")]
	for y in 32:
		for x in 32:
			var row := y / 8
			var shifted := posmod(x + (8 if row % 2 else 0), 32)
			var tone := tones[(row * 3 + shifted / 16) % 4]
			if y % 8 == 7 or shifted % 16 == 15:
				tone = Color("a5968f")
			elif y % 8 == 0 or shifted % 16 == 0:
				tone = tone.lightened(0.35)
			image.set_pixel(x, y, tone)
	for crack: Vector2i in [Vector2i(5, 11), Vector2i(6, 12), Vector2i(6, 13), Vector2i(20, 18), Vector2i(21, 19), Vector2i(27, 3), Vector2i(26, 4)]:
		image.set_pixelv(crack, Color("b3a49c"))
	return image


## Left half: the top of a wall. Right half: its front, seen where it faces us.
static func _dark_wall() -> Image:
	var image := _new(64, 32)
	for y in 32:
		for x in 32:
			var speck := posmod(x * 7 + y * 13 + x * y, 23) == 0
			image.set_pixel(x, y, Color("241c3a") if speck else Color("1d1730"))
			var row := y / 8
			var shifted := posmod(x + (4 if row % 2 else 0), 32)
			var tone: Color = [Color("4a3d6e"), Color("443766"), Color("504377")][(row + shifted / 8 * 2) % 3]
			if y % 8 == 7 or shifted % 8 == 7:
				tone = Color("241b3d")
			elif y % 8 == 0:
				tone = tone.lightened(0.18)
			image.set_pixel(x + 32, y, tone)
	return image


## Two flagstones, each a tile of the grid, so the steps can be counted.
static func _dark_floor() -> Image:
	var image := _new(64, 32)
	for tile in 2:
		var base := Color("5b4f84") if tile == 0 else Color("52477a")
		for y in 32:
			for x in 32:
				var tone := base
				var edge := mini(mini(x, y), mini(31 - x, 31 - y))
				if edge == 0:
					tone = Color("3a305a")
				elif edge == 1:
					tone = base.lightened(0.14) if x == 1 or y == 1 else base.darkened(0.16)
				elif posmod(x * 11 + y * 17 + x * y * 3 + tile * 5, 41) == 0:
					tone = base.darkened(0.12)
				elif posmod(x * 5 + y * 23 + x * y + tile * 9, 67) == 0:
					tone = base.lightened(0.1)
				image.set_pixel(tile * 32 + x, y, tone)
		var crack: Array[Vector2i] = [Vector2i(22, 5), Vector2i(21, 6), Vector2i(21, 7), Vector2i(20, 8), Vector2i(21, 9)]
		if tile == 1:
			crack = [Vector2i(7, 23), Vector2i(8, 24), Vector2i(9, 24), Vector2i(10, 25), Vector2i(10, 26), Vector2i(11, 27)]
		for spot in crack:
			image.set_pixel(tile * 32 + spot.x, spot.y, base.darkened(0.35))
	return image


## Ordered dither: which of two tones a pixel takes at `amount` between them.
static func _dither(x: int, y: int, amount: float) -> bool:
	const BAYER: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
	return amount > (BAYER[(y % 4) * 4 + x % 4] + 0.5) / 16.0


static func _bands(image: Image, tones: Array[Color]) -> void:
	for y in image.get_height():
		var at := float(y) / image.get_height() * (tones.size() - 1)
		var band := mini(int(at), tones.size() - 2)
		for x in image.get_width():
			# Only the middle of each step is dithered, so the bands stay calm.
			var next := _dither(x, y, clampf((at - band - 0.5) * 2.5 + 0.5, 0.0, 1.0))
			image.set_pixel(x, y, tones[band + 1] if next else tones[band])


static func _sky() -> Image:
	var image := _new(288, 324)
	_bands(image, [Color("6fa5dc"), Color("82b5e6"), Color("9ac6ee"), Color("b4d6f2"), Color("cfe4f3"), Color("f0e6dc")])
	var random := RandomNumberGenerator.new()
	random.seed = 72
	for layer in 3:
		for i in 5:
			var width := random.randi_range(34, 62) + layer * 14
			var at := Vector2i(random.randi_range(-20, 270), random.randi_range(14, 90) + layer * 95)
			_cloud(image, at, width, [0.25, 0.38, 0.6][layer], random)
	return image


static func _cloud(image: Image, at: Vector2i, width: int, strength: float, random: RandomNumberGenerator) -> void:
	var puffs: Array[Vector3] = []
	for i in 6:
		var along := (i + 0.5) / 6.0
		puffs.append(Vector3(at.x + along * width, at.y - random.randf() * 3.0, width * (0.09 + 0.14 * sin(along * PI))))
	for y in range(at.y - width, at.y + 3):
		for x in range(at.x - 10, at.x + width + 10):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			for puff in puffs:
				if Vector2(x - puff.x, y - puff.y).length() < puff.z:
					var low := y > at.y - width * 0.07
					image.set_pixel(x, y, image.get_pixel(x, y).lerp(Color("dfe9f8") if low else Color.WHITE, strength))
					break


static func _night() -> Image:
	var image := _new(288, 324)
	_bands(image, [Color("0d0a1a"), Color("120e24"), Color("18122e"), Color("120e24"), Color("0d0a1a")])
	var random := RandomNumberGenerator.new()
	random.seed = 31
	for i in 90:
		var at := Vector2i(random.randi_range(1, 286), random.randi_range(1, 322))
		var tone: Color = [Color("3a2f5e"), Color("54457f"), Color("7a4a86")][random.randi_range(0, 2)]
		image.set_pixelv(at, tone)
		if i % 9 == 0:
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				image.set_pixelv(at + side, tone.darkened(0.35))
			image.set_pixelv(at, Color("c7a6e6"))
	return image


## Two tiles: spikes out, then only their holes.
static func _spikes() -> Image:
	var image := _new(64, 32)
	for frame in 2:
		for y in 32:
			for x in 32:
				var edge := mini(mini(x, y), mini(31 - x, 31 - y))
				if edge >= 2:
					image.set_pixel(frame * 32 + x, y, Color("2c2445") if edge > 2 else Color("191329"))
		for row in 2:
			for column in 3:
				var foot := Vector2i(frame * 32 + 8 + column * 8, 14 + row * 12)
				for x in range(-2, 3):
					_dot(image, foot.x + x, foot.y, Color("0c0a14"))
					if absi(x) < 2:
						_dot(image, foot.x + x, foot.y + 1, Color("0c0a14"))
				if frame == 1:
					_dot(image, foot.x, foot.y, Color("6d6488"))
					continue
				for up in 10:
					var half := 2 - up / 4
					for x in range(-half, half + 1):
						var tone := Color("f0edf8") if x < 0 else (Color("b9b3d0") if x == 0 else Color("736b94"))
						if up >= 8:
							tone = Color("ff5468")
						_dot(image, foot.x + x, foot.y - up, tone)
	return image


static func _door(height: int) -> Image:
	var image := _new(32, height)
	for y in height:
		for x in 32:
			var arch := y < 10 and Vector2(x - 15.5, (y - 12) * 1.25).length() > 15.5
			if arch:
				continue
			var inner := x > 3 and x < 28 and y > 3 and (y >= 10 or Vector2(x - 15.5, (y - 12) * 1.25).length() < 11.5)
			var tone: Color = Color("e0a53a") if not inner else [Color("7a3f2a"), Color("8a4a30")][x / 4 % 2]
			if not inner and (x == 0 or x == 31 or y == height - 1):
				tone = Color("5e3a1c")
			elif not inner and x % 31 < 2:
				tone = Color("f6cf6b")
			elif inner and x % 4 == 0:
				tone = Color("4d2418")
			image.set_pixel(x, y, tone)
	for y: int in [12, height - 7]:
		for x in range(4, 28):
			image.set_pixel(x, y, Color("3a3350"))
			image.set_pixel(x, y + 1, Color("6b6190"))
		for x: int in [6, 15, 25]:
			image.set_pixel(x, y, Color("b9b3d0"))
	# The keyhole, on a gold plate: this door wants a key.
	var middle := height / 2 + 2
	for y in range(-5, 6):
		for x in range(-4, 5):
			if absi(x) + absi(y) < 8:
				image.set_pixel(16 + x, middle + y, Color("f6cf6b") if absi(x) + absi(y) < 6 else Color("9a6420"))
	for y in range(-2, 4):
		for x in range(-1, 2):
			if y < 1 or x == 0:
				image.set_pixel(16 + x, middle + y, Color("1c0f14"))
	return image


static func _key() -> Image:
	var rows: Array[String] = [
		"..ggg.........",
		".gwyyg........",
		"gwg.gyg.......",
		"gy...ygggggggg",
		"gy...yywyyyyyg",
		"gyg.gydgdgdydg",
		".gyydg...gyyg.",
		"..ggg....ggg..",
	]
	return _outlined(_map(rows, {"g": "c98a22", "w": "fff6c2", "y": "ffd75e", "d": "a86d18"}), Color("2a1a10"))


## The way out: a spiral turning, four frames of 24.
static func _goal() -> Image:
	var image := _new(96, 24)
	for frame in 4:
		for y in 24:
			for x in 24:
				var from := Vector2(x - 11.5, y - 11.5)
				var far := from.length()
				if far > 11.5:
					continue
				var arm := fposmod(from.angle() / TAU * 2.0 + far / 9.0 - frame / 4.0, 1.0)
				var tone := Color("120a24")
				if far > 10.3:
					tone = Color("0c0a14")
				elif far > 3.0:
					tone = Color("ffe07a") if arm < 0.2 else (Color("e08a3c") if arm < 0.38 else (Color("6b2f6e") if arm < 0.6 else Color("2c1648")))
				image.set_pixel(frame * 24 + x, y, tone)
	return image


## A horned stone head, looking down (the game turns it to where it shoots).
static func _turret() -> Image:
	var rows: Array[String] = [
		".l................l.",
		".lb..............bl.",
		".lbb............bbl.",
		"..lbb..........bbl..",
		"..lbbbllllllllbbbl..",
		"...lbllaaaaaallbl...",
		"....llaaaaaaaall....",
		"...llaaaaaaaaaall...",
		"...laaaaaaaaaaaal...",
		"...larrraaaarrral...",
		"...larRrraarrRral...",
		"...laarrraarrraal...",
		"...lbaaaabbaaaabl...",
		"....baaabddbaaab....",
		"....bbaaaaaaaabb....",
		".....baddddddab.....",
		".....badkkkkdab.....",
		".....bbdkkkkdbb.....",
		"......bddddddb......",
		".......bbbbbb.......",
	]
	return _outlined(_map(rows, {"l": "a9a0cc", "a": "8279a8", "b": "5a5080", "d": "2e2548", "k": "0c0a14", "r": "ff5468", "R": "ffd9a0"}), Color("0c0a14"))


static func _charge() -> Image:
	var image := _new(48, 48)
	for y in 24:
		for x in 24:
			var far := Vector2(x - 11.5, y - 11.5).length()
			if far < 12.0 and far > 9.4:
				image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), Color("ff7a5c") if far > 10.6 else Color("ffd257"))
	return image


static func _bullet() -> Image:
	var image := _new(8, 8)
	for y in 8:
		for x in 8:
			var far := Vector2(x - 3.5, y - 3.5).length()
			if far < 4.0:
				image.set_pixel(x, y, Color("0c0a14") if far > 3.3 else (Color("ff5468") if far > 2.2 else Color("ffe9c9")))
	return image


## Behind the logo's dark wing on the main menu.
static func _moon() -> Image:
	var image := _new(52, 52)
	for y in 52:
		for x in 52:
			var from := Vector2(x - 25.5, y - 25.5)
			var far := from.length()
			if far < 22.0:
				var lit := (from.x + from.y) / 44.0 + 0.5
				image.set_pixel(x, y, Color("d9cdea") if _dither(x, y, clampf(lit * 1.6 - 0.5, 0.0, 1.0)) else Color("f6eedd"))
			elif far < 25.5 and _dither(x, y, 0.3):
				image.set_pixel(x, y, Color("54457f"))
	for crater: Vector3i in [Vector3i(16, 18, 4), Vector3i(33, 13, 3), Vector3i(36, 33, 5), Vector3i(20, 37, 3)]:
		for y in range(-crater.z, crater.z + 1):
			for x in range(-crater.z, crater.z + 1):
				if Vector2(x, y).length() < crater.z:
					image.set_pixel(crater.x + x, crater.y + y, Color("c4b5dc"))
	return image


## Stage 17's duck, still cross.
static func _duck() -> Image:
	var rows: Array[String] = [
		"....yyyyy...........",
		"...ywwyyyy..........",
		"..yywyyyyyy......y..",
		"..yykkyyyyy.....yy.y",
		"..yyykkyyyy.....yyyy",
		".ooyykkyyyy....yyyyY",
		"ooooyyyyyyYyyyyyyyyY",
		"OOOoyyyyyyYyyyyyyyyY",
		".OOyyyyyyyyyyyyYyyyY",
		"...yyyyyyYyyyyyYyyY.",
		"..yyyyyyyyYYyyYyyyY.",
		"..yyyyyyyyyYYYyyyY..",
		"..Yyyyyyyyyyyyyyy...",
		"...YYyyyyyyyyyYY....",
		".....YYYYYYYYY......",
	]
	return _outlined(_map(rows, {"y": "ffe04a", "w": "fff8c0", "Y": "d9a321", "o": "ff9a3c", "O": "c9641e", "k": "1c0f14"}), Color("2a1a10"))


## Iron bars in a stone frame: down, and drawn up into the frame.
static func _gate() -> Image:
	var image := _new(64, 32)
	for frame in 2:
		var from := frame * 32
		for y in 32:
			for x in 32:
				var edge := mini(mini(x, 31 - x), mini(y, 31 - y))
				if edge < 4 and (frame == 0 or x < 4 or x > 27 or y < 4):
					image.set_pixel(from + x, y, Color("0c0a14") if edge == 0 else (Color("8f86b4") if edge == 1 else Color("5a5080")))
				elif frame == 0:
					image.set_pixel(from + x, y, Color("191329"))
		for bar in 4:
			var x := from + 6 + bar * 6
			for y in range(4, 28 if frame == 0 else 7):
				for i in 3:
					image.set_pixel(x + i, y, [Color("e4e0f0"), Color("a9a0cc"), Color("4a4268")][i])
			if frame == 1:
				image.set_pixel(x + 1, 7, Color("e4e0f0"))
		if frame == 0:
			for y: int in [9, 22]:
				for x in range(4, 28):
					image.set_pixel(from + x, y, Color("a9a0cc"))
					image.set_pixel(from + x, y + 1, Color("4a4268"))
	return image


## A plate seen from above: standing out of the floor, and pressed.
static func _plate() -> Image:
	var image := _new(64, 32)
	for frame in 2:
		for y in range(3, 29):
			for x in range(3, 29):
				var edge := mini(mini(x, y), mini(31 - x, 31 - y)) - 3
				var tone := Color("9d93bd") if frame == 0 else Color("6d6488")
				if edge == 0:
					tone = Color("0c0a14")
				elif edge < 3:
					var lit := x + y < 31
					tone = Color("d8d2ea") if lit == (frame == 0) else Color("4a4268")
				image.set_pixel(frame * 32 + x, y, tone)
	return image


## The same from the side.
static func _plate_side() -> Image:
	var image := _new(64, 8)
	for frame in 2:
		var top := 2 if frame == 0 else 5
		for y in range(top, 8):
			var from := 4 if y < 6 else 2
			for x in range(from, 32 - from):
				var tone := Color("d8d2ea") if y == top + 1 else (Color("9d93bd") if y < 6 else Color("6d6488"))
				if y == top or x == from or x == 31 - from:
					tone = Color("0c0a14")
				image.set_pixel(frame * 32 + x, y, tone)
	return image


static func _crate() -> Image:
	var image := _new(32, 32)
	for y in range(1, 31):
		for x in range(1, 31):
			var edge := mini(mini(x, y), mini(31 - x, 31 - y)) - 1
			var tone := Color("a8683c") if (y - 1) % 6 > 0 else Color("6e3d20")
			if edge == 0:
				tone = Color("1c0f14")
			elif edge < 5:
				tone = Color("dba066") if edge == 1 and x + y < 31 else (Color("5a3018") if edge == 4 else Color("c07f49"))
			elif absi(x - y) < 3 or absi(x + y - 31) < 3:
				tone = Color("c07f49") if absi(x - y) < 2 or absi(x + y - 31) < 2 else Color("5a3018")
			image.set_pixel(x, y, tone)
	for corner: Vector2i in [Vector2i(3, 3), Vector2i(28, 3), Vector2i(3, 28), Vector2i(28, 28)]:
		image.set_pixelv(corner, Color("fff0c8"))
	return image


## A thin platform in one material, with a nail at each end.
static func _slab(base: Color, shade: Color, light: Color) -> Image:
	var image := _new(32, 8)
	for y in 8:
		for x in 32:
			var tone := base
			if x == 0 or x == 31 or y == 0 or y == 7:
				tone = Color("1c0f14")
			elif y == 1:
				tone = light
			elif y == 6 or x == 30:
				tone = shade
			image.set_pixel(x, y, tone)
	for x: int in [4, 27]:
		image.set_pixel(x, 3, light)
		image.set_pixel(x, 4, shade)
	return image


## A slab with the way down on it: an arrow down, or up when it is turned over.
static func _turn_tile() -> Image:
	var image := _new(64, 32)
	for frame in 2:
		for y in range(1, 31):
			for x in range(1, 31):
				var edge := mini(mini(x, y), mini(31 - x, 31 - y))
				var tone := Color("23345e") if (x + y) % 8 < 6 else Color("2c4275")
				if edge < 3:
					tone = Color("0c0a14") if edge == 1 else Color("5fa8e8")
				var up := y if frame == 1 else 31 - y
				var wide := up - 6
				if (up >= 7 and up < 16 and absi(x * 2 - 31) < wide * 2) or (up >= 16 and up < 25 and absi(x * 2 - 31) < 7):
					tone = Color("d9f2ff") if x < 16 else Color("8fcaf5")
				image.set_pixel(frame * 32 + x, y, tone)
	return image


## What a stage's TileMap is laid with in the editor: raised stone where a tile stops
## characters, flat floor where it doesn't. Never seen in play, where WorldLook paints the
## scenery over it, but the tile sets keep their tiles by their place in this picture.
static func _map_tiles() -> Image:
	var image := _new(368, 384)
	# Read as text: the scene can't be loaded before this picture is there.
	var rows := FileAccess.get_file_as_string("res://world/tile_sets/tile_map.tscn")
	for found in RegEx.create_from_string("(?m)^(\\d+):(\\d+)/0 = 0").search_all(rows):
		var tile := Vector2i(int(found.get_string(1)), int(found.get_string(2)))
		var wall := rows.contains("\n%d:%d/0/physics_layer_0/polygon_0/" % [tile.x, tile.y])
		var base := Color("8d82b5") if wall else Color("3d3560")
		for y in 16:
			for x in 16:
				var tone := base
				if x == 0 or y == 0:
					tone = base.lightened(0.25 if wall else 0.08)
				elif x == 15 or y == 15:
					tone = base.darkened(0.45 if wall else 0.15)
				elif posmod(x * 11 + y * 17 + x * y * 3, 41) == 0:
					tone = base.darkened(0.15)
				image.set_pixelv(tile * 16 + Vector2i(x, y), tone)
	return image
