class_name OnlineStage
extends Node
## A stage played with somebody over the network. The character played here is
## as in a game alone, and what it does is told; the other one is shown doing
## what its player tells. Only its own player's game says that a character died,
## took a key or arrived, so nobody loses to a delay. The host answers for the
## stage: it lets both start at once, and restarts it.

## Ticks between two places told.
const EVERY := 2
## These wait until the stage can be played here too.
const WAITS: Array[OnlineLink.Kind] = [OnlineLink.Kind.AGAIN, OnlineLink.Kind.RESTART, OnlineLink.Kind.ARRIVED]

var stage: Node
var held := Held.new()

var _link: OnlineLink = Global.online.link
## True while something the other player did is played here: it is not told back.
var _hearing := false
var _tick := 0
var _clock: WimiSnapshotClock
var _places := {}
## What came while the stage was still loading here, as [kind, value].
var _early: Array[Array] = []


func _init(of: Node) -> void:
	stage = of


func _ready() -> void:
	add_child(held)
	held.pause_menu = stage.pause_menu
	_new_try()
	_link.heard.connect(_heard)
	_link.seen.connect(_seen)
	Global.platformColorSwap.connect(_tell_leap)
	Global.topdownColorSwap.connect(_tell_step)
	Global.key_taken.connect(_tell_key)
	Global.platformFinished.connect(_tell_arrival)
	Global.topdownFinished.connect(_tell_arrival)
	(stage.pause_menu as PauseMenu).opened.connect(_tell_pause.bind(true))
	(stage.pause_menu as PauseMenu).closed.connect(_tell_pause.bind(false))


## Waits until both games have the stage loaded, and gives them the same clock.
func both_loaded() -> void:
	_new_try()
	# A restart may already be on its way behind the start: this try is still loaded first.
	var this_try := _link.attempt
	if Global.online.is_host():
		while _link.loaded < this_try:
			await get_tree().process_frame
			if not is_inside_tree():
				return
		_link.say(OnlineLink.Kind.GO, {"deaths": Global.deaths, "time": Global.timer.time})
		# The guest hears it half a round trip later.
		var trip := clampi(Global.online.session.ping_ms(Global.online.session.other()), 0, 1000)
		await get_tree().create_timer(trip / 2000.0).timeout
		return
	_link.say(OnlineLink.Kind.LOADED)
	while _link.started < this_try:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	Global.deaths = maxi(0, Online.whole(_link.start_values.get("deaths")))
	Global.timer.time = Online.seconds(_link.start_values.get("time"))


## The stage can be played: what came meanwhile happens now.
func can_play() -> void:
	var early := _early
	_early = []
	for said in early:
		# Nothing of this try counts after a restart.
		if stage.loading_now:
			return
		_heard(said[0] as OnlineLink.Kind, said[1])


## Whether to restart now. The guest asks the host, who tells both.
func may_restart(by_death: bool) -> bool:
	if Global.online.is_host():
		_link.say(OnlineLink.Kind.RESTART, by_death)
		return true
	_link.say(OnlineLink.Kind.AGAIN, by_death)
	return false


func _new_try() -> void:
	_clock = WimiSnapshotClock.new()
	_clock.snapshot_ticks = EVERY
	_clock.delay_min = EVERY + 1.0
	_places = {}
	_tick = 0


func _physics_process(_delta: float) -> void:
	var side := _character("cb2Platformer")
	if side == null or stage.busy:
		return
	_tick += 1
	if side.is_mine():
		if _tick % EVERY == 0:
			_link.show_place(_tick, side.global_position, side.velocity, side.on_ground, side.facing)
		return
	_clock.advance()
	var drawn := _clock.sample(_places)
	if drawn.is_empty():
		return
	var at := (drawn[0] as Transform3D).origin
	var speed: Vector3 = drawn[1]
	var more: Array = drawn[2]
	side.show_at(Vector2(at.x, at.y), Vector2(speed.x, speed.y), float(more[0]) > 0.5, -1 if float(more[1]) < 0.0 else 1)


func _seen(tick: int, at: Vector2, velocity: Vector2, grounded: bool, facing: int) -> void:
	_clock.heard(tick)
	WimiSnapshotClock.add_sample(_places, tick, Transform3D(Basis.IDENTITY, Vector3(at.x, at.y, 0.0)),
			Vector3(velocity.x, velocity.y, 0.0), [float(grounded), float(facing)])


func _heard(kind: OnlineLink.Kind, value: Variant) -> void:
	if stage.loading_now and kind in WAITS:
		_early.append([kind, value])
		return
	_hearing = true
	match kind:
		OnlineLink.Kind.LEAP:
			var side := _character("cb2Platformer")
			if side and not side.is_mine():
				side.leap()
			elif side == null and not Global.players.is_mine(Players.Seat.SIDE):
				# It has already gone into its exit; the jump still flips.
				Global.platformColorSwap.emit()
		OnlineLink.Kind.STEP:
			var grid := _character("CharacterBody2D")
			if grid and not grid.is_mine() and OnlineLink.is_near(value as Vector2):
				(grid.mover as WimiGridMover).follow_step(value as Vector2)
			elif grid == null and not Global.players.is_mine(Players.Seat.GRID):
				Global.topdownColorSwap.emit()
		OnlineLink.Kind.KEY:
			var key := _key_at(value as String)
			if key and not _is_mine_there(key):
				key.take()
		OnlineLink.Kind.ARRIVED:
			if Global.players.is_mine(Players.Seat.SIDE if value == Global.WORLD.PLATFORMER else Players.Seat.GRID):
				pass # Only this game knows when its own character arrives.
			elif value == Global.WORLD.PLATFORMER:
				Global.platformFinished.emit(value)
			elif value == Global.WORLD.TOPDOWN:
				Global.topdownFinished.emit(value)
		OnlineLink.Kind.PAUSE:
			held.by = Global.online.other_name() if value else ""
			if not stage.loading_now:
				get_tree().paused = stage.pause_menu.is_open or held.is_on()
		OnlineLink.Kind.AGAIN:
			if not stage.busy:
				if value:
					_show_their_death()
				stage.restart()
		OnlineLink.Kind.RESTART:
			_restart(value as bool)
	_hearing = false


## Guest: the host restarts the stage, `by_death` when it died there.
func _restart(by_death: bool) -> void:
	stage.busy = false
	if by_death:
		_show_their_death()
	stage.restart_now()


func _show_their_death() -> void:
	for body in [_character("cb2Platformer"), _character("CharacterBody2D")]:
		if body and not body.is_mine():
			Global.died.emit(body)


func _tell_leap() -> void:
	if not _hearing and not stage.loading_now:
		_link.say(OnlineLink.Kind.LEAP)


func _tell_step() -> void:
	if not _hearing and not stage.loading_now:
		_link.say(OnlineLink.Kind.STEP, _character("CharacterBody2D").position)


func _tell_key(key: Node) -> void:
	if not _hearing and not stage.loading_now:
		var world := _world_of(key)
		_link.say(OnlineLink.Kind.KEY, "%d/%s" % [stage.worlds().find(world), world.get_path_to(key)])


func _tell_arrival(world: Global.WORLD) -> void:
	if not _hearing and not stage.loading_now:
		_link.say(OnlineLink.Kind.ARRIVED, world)


func _tell_pause(on: bool) -> void:
	_link.say(OnlineLink.Kind.PAUSE, on)


func _world_of(node: Node) -> Node:
	for world: Node in stage.worlds():
		if world.is_ancestor_of(node):
			return world
	return null


## Whether `key` is in the half this player walks: nobody else can take it there.
func _is_mine_there(key: Node) -> bool:
	for body in [_character("cb2Platformer"), _character("CharacterBody2D")]:
		if body and body.is_mine() and body.get_viewport() == key.get_viewport():
			return true
	return false


## The key said as "<half>/<its path there>", null for anything else.
func _key_at(path: String) -> Node:
	var half := path.get_slice("/", 0)
	var worlds: Array[Node] = stage.worlds()
	if not half.is_valid_int() or half.to_int() < 0 or half.to_int() >= worlds.size():
		return null
	var world := worlds[half.to_int()]
	var found := world.get_node_or_null(path.trim_prefix(half + "/"))
	return found if found and world.is_ancestor_of(found) and found.has_method("take") and not found.is_queued_for_deletion() else null


func _character(node_name: String) -> CharacterBody2D:
	for body in get_tree().get_nodes_in_group("player"):
		if body.name == node_name and not body.is_queued_for_deletion() and _world_of(body):
			return body as CharacterBody2D
	return null


## Says that the other player paused the game. Pause opens the menu from here too.
class Held:
	extends CanvasLayer

	var pause_menu: PauseMenu
	var by := "":
		set(value):
			by = value
			visible = is_on()
			if pause_menu:
				pause_menu.held = is_on()
			_write()

	var _words := WimiUiFactory.label("", &"TitleLabel", false, HORIZONTAL_ALIGNMENT_CENTER)

	func is_on() -> bool:
		return not by.is_empty()

	func _ready() -> void:
		layer = 90
		visible = false
		process_mode = Node.PROCESS_MODE_ALWAYS
		var center := CenterContainer.new()
		center.theme = GameTheme.build()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(center)
		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		center.add_child(card)
		_words.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		card.add_child(_words)

	func _input(event: InputEvent) -> void:
		if visible and not pause_menu.is_open and event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			pause_menu.open()

	func _write() -> void:
		_words.text = tr("%s paused the game") % by

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			_write()
