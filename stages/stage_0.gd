extends BoxContainer

@onready var platformer_subviewport: SubViewport = $platformerContainer/platformerSubviewport
@onready var topdown_subviewport: SubViewport = $topdownContainer/topdownSubviewport
@onready var label: Label = $Label
@onready var loading: CanvasLayer = $loading

@export var platformer: PackedScene
@export var topdown: PackedScene

## How long the last exit is watched.
const EXIT_TIME := 0.5
const LIGHT_BITS: Array[Color] = [Color("fdf1c7"), Color.WHITE, Color("2fb5a6")]
const DARK_BITS: Array[Color] = [Color("7d77a0"), Color("d62a44"), Color("f6f2fc"), Color("ffd257")]

var topdownFinished := false
var platformerFinished := false
## True while the stage loads, restarts or ends: no death, goal, restart or
## pause counts then.
var busy := true

## True while the stage is out or coming in.
var loading_now := true

var pause_menu := PauseMenu.new()
## Played with somebody over the network: null otherwise.
var _online: OnlineStage = null
## A character played here died: why the stage restarts.
var _fell := false
## Above the loading screen, so a death is still seen as the stage goes.
var _over := CanvasLayer.new()


func _ready() -> void:
	label.text = str(Global.currentStage)
	# First, so that an arrival is told before what follows from it.
	if Global.online.together():
		_online = OnlineStage.new(self)
		add_child(_online)
	Global.topdownFinished.connect(finished)
	Global.platformFinished.connect(finished)
	Global.restart.connect(restart)
	Global.died.connect(_show_death)
	_over.layer = 5
	add_child(_over)
	loading.add_child(WorldsBackdrop.new(platformer.resource_path.contains("/topdow/")))
	pause_menu.restart_chosen.connect(restart)
	Global.players.lost.connect(_pad_lost)
	add_child(pause_menu)
	if Global.currentStage == 0:
		add_child(ControlsHint.new(platformer.resource_path.contains("/topdow/")))
	loadStage()


func loadStage() -> void:
	busy = true
	loading_now = true
	Global.timer.stop()
	loading.visible = true
	get_tree().paused = true
	for half: Array in [[platformer_subviewport, platformer], [topdown_subviewport, topdown]]:
		var world: Node2D = (half[1] as PackedScene).instantiate()
		(half[0] as SubViewport).add_child(world)
		WorldLook.dress(world)
	await get_tree().create_timer(0.5).timeout
	if _online:
		await _online.both_loaded()
		if not is_inside_tree():
			return
	get_tree().paused = pause_menu.is_open or pause_menu.held
	loading.visible = false
	busy = false
	loading_now = false
	Global.timer.start()
	if not Global.players.missing().is_empty():
		pause_menu.open()
	if _online:
		_online.can_play()


## The side view and the grid, as long as they are in.
func worlds() -> Array[Node]:
	var found: Array[Node] = []
	for half in [platformer_subviewport, topdown_subviewport]:
		for world: Node in (half as Node).get_children():
			if not world.is_queued_for_deletion():
				found.append(world)
	return found


func finished(value: Global.WORLD) -> void:
	if busy:
		return
	match value:
		Global.WORLD.PLATFORMER:
			platformerFinished = true
		Global.WORLD.TOPDOWN:
			topdownFinished = true
		_:
			platformerFinished = true
			topdownFinished = true
	if platformerFinished and topdownFinished:
		finishStage()


func _show_death(body: Node2D) -> void:
	if busy:
		return
	if body.is_mine():
		_fell = true
	var half := body.get_viewport().get_parent() as Control
	var at := half.global_position + body.get_viewport().get_canvas_transform() * body.global_position
	at.y = minf(at.y, half.size.y - 48.0)
	var light := body.name == &"cb2Platformer"
	var tones := LIGHT_BITS if light else DARK_BITS
	PixelBurst.at(_over, at, tones, 40, 190.0, 0.8, 220.0).scale = Vector2(2, 2)
	_fall_away(body, at)
	body.visible = false


## The character is hurt, thrown up and falls out of the world, over the loading screen.
func _fall_away(body: Node2D, at: Vector2) -> void:
	var seen: Sprite2D = body.find_children("*", "Sprite2D", true, false)[0]
	var copy: Sprite2D = seen.duplicate(0)
	copy.frame = CharacterLook.HURT
	copy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_over.add_child(copy)
	copy.global_transform = body.get_viewport().get_canvas_transform() * seen.global_transform
	copy.position = at
	# The tree is paused while the stage loads again.
	var fall := copy.create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fall.tween_property(copy, "position:y", at.y - 70.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fall.tween_property(copy, "rotation", copy.rotation + 0.5, 0.55)
	fall.tween_property(copy, "position:y", at.y + 130.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.2)
	fall.tween_property(copy, "modulate:a", 0.0, 0.2).set_delay(0.35)
	fall.chain().tween_callback(copy.queue_free)


func restart() -> void:
	if busy:
		return
	if _online and not _online.may_restart(_fell):
		# The host says when. After a death nothing counts until then.
		busy = _fell
		return
	restart_now()


func restart_now() -> void:
	busy = true
	loading_now = true
	_fell = false
	pause_menu.close()
	if _online:
		_online.held.by = ""
	Global.deaths += 1
	platformerFinished = false
	topdownFinished = false
	await get_tree().create_timer(0.1).timeout
	loading.visible = true
	deloadStage()
	await get_tree().create_timer(0.1).timeout
	loadStage()


## The game waits for a player whose controller was unplugged.
func _pad_lost() -> void:
	if not busy:
		pause_menu.open()


func deloadStage() -> void:
	for world: Node in [platformer_subviewport, topdown_subviewport]:
		for child in world.get_children():
			child.queue_free()


## Esc always pauses, and Start when no button does: with those taken off in Settings there
## would be no way out of a stage.
static func asks_to_pause(event: InputEvent) -> bool:
	if Settings.goes_down(event, &"pause"):
		return true
	var pressed_key := event as InputEventKey
	if pressed_key:
		return pressed_key.pressed and not pressed_key.echo and pressed_key.physical_keycode == KEY_ESCAPE
	var button := event as InputEventJoypadButton
	return button != null and button.pressed and button.button_index == JOY_BUTTON_START \
			and Settings.get_binding("pause", WimiInputEvents.Slot.PAD) == null


func _input(event: InputEvent) -> void:
	if busy or pause_menu.is_open:
		return
	if Settings.goes_down(event, &"restart"):
		restart()
	elif asks_to_pause(event):
		get_viewport().set_input_as_handled()
		pause_menu.open()


func finishStage() -> void:
	busy = true
	if _online and not Global.online.is_host():
		# The host starts the next one for both.
		return
	Global.nextStage(EXIT_TIME)
