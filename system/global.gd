extends Node
## The signals between the two worlds, the run being played, the two colours
## and the music.

enum WORLD { PLATFORMER, TOPDOWN, NONE }
enum WORLD_COLOR {WHITE, BLACK}

## A key was taken on this machine.
signal key_taken(key: Node2D)
signal platformTrigger
signal topDownTrigger

## A character died (before the restart it causes).
signal died(body: Node2D)
signal restart
signal colorSwap
signal platformColorSwap
signal topdownColorSwap
## The dark character stepped onto the tile at `to` (global, on the grid).
signal grid_stepped(to: Vector2)
## Something stands on a plate, or nothing does any more.
signal plate_pressed(value: int, down: bool)
## A crate was pushed one tile.
signal crate_moved(value: int, step: Vector2i)
## The light world's down is up now, or down again.
signal gravity_turned

signal platformFinished
signal topdownFinished

const AUDIO_MAIN_MENU = preload("res://system/audio/audioMainMenu.tscn")
const AUDIO_IN_GAME = preload("res://system/audio/audio_in_game.tscn")

var color0 := Color.WHITE
var color1 := Color.BLACK

var currentStage: int = 0
var deaths: int = 0

## Finishing the game unlocks the colours, and every stage.
var gameCleared: bool:
	get: return progress.cleared
	set(value): progress.cleared = value

## What is kept between sessions. Tests and tools keep it in memory only.
var progress := Progress.new("" if WimiSettings.is_script_run() else Progress.FILE)
## The run's clock. It runs on in the pause menu and stops while a stage loads.
var timer := WimiGameTimer.new()

## One player or two, and on what. Kept until the game closes.
var players := Players.new()
## Playing with somebody over the network.
var online := Online.new()

var _music: AudioStreamPlayer = null
## True from a run's start until it is left or ends.
var _in_run := false
## Whether leaving now keeps the run: only once a stage is behind it, so
## opening a new game does not lose the run that could be continued.
var _worth_keeping := false
## A guest in the run of whoever hosts: nothing of it is kept as the player's own run.
var _visiting := false


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color.BLACK)
	process_mode = Node.PROCESS_MODE_ALWAYS
	timer.count_while_paused = true
	add_child(timer)
	add_child(players)
	add_child(online)
	useColors()
	setBGM(true)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("windowMode"):
		(get_node("/root/Settings") as GameSettings).toggle_full_screen()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		keepRun()
		online.leave()


## The colours kept in `progress`, or white and black.
func useColors() -> void:
	color0 = progress.color("color0", Color.WHITE)
	color1 = progress.color("color1", Color.BLACK)


func setBGM(menu := false) -> void:
	if _music:
		_music.queue_free()
	_music = (AUDIO_MAIN_MENU if menu else AUDIO_IN_GAME).instantiate()
	add_child(_music)


func newGame() -> void:
	deaths = 0
	currentStage = 0
	timer.reset()


## A run from the stage at `index` (0 is the first), with its own clock and deaths.
func playStage(index: int) -> void:
	newGame()
	_start_run(index, false)


## Goes on with the run kept from before.
func continueRun() -> void:
	var run := progress.run()
	if run.is_empty():
		return
	newGame()
	deaths = run["deaths"]
	timer.time = run["time"]
	_start_run(run["stage"], true)


## Both characters reached their goal: on to the next stage.
## The run is kept at once; the screen changes `after` seconds later, so the
## last character is seen going.
func nextStage(after := 0.0) -> void:
	currentStage += 1
	timer.stop()
	if currentStage < Stages.ORDER.size():
		progress.reach(currentStage)
	else:
		gameCleared = true
	_worth_keeping = true
	keepRun()
	online.start(after)
	_to_the_stage(after)


## A guest goes where the host's run is: the stage at `index`, `after` seconds from now.
func follow(index: int, deaths_so_far: int, time: float, after: float) -> void:
	if not _in_run:
		setBGM()
	_in_run = true
	_visiting = true
	get_tree().paused = false
	currentStage = index
	deaths = deaths_so_far
	timer.stop()
	timer.time = time
	# Finished together: the next stage is open in the guest's own game too.
	if index >= Stages.ORDER.size():
		gameCleared = true
	elif after > 0.0:
		progress.reach(index)
	_to_the_stage(after)


func _to_the_stage(after: float) -> void:
	if after > 0.0:
		var scene := get_tree().current_scene.get_instance_id()
		await get_tree().create_timer(after).timeout
		var now := get_tree().current_scene
		if now == null or now.get_instance_id() != scene:
			return
	get_tree().change_scene_to_file("res://system/load_screen.tscn")


func keepRun() -> void:
	if _in_run and not _visiting and _worth_keeping and currentStage < Stages.ORDER.size():
		progress.keep_run(currentStage, deaths, timer.time)


## The run is left for a menu; it can be continued from there.
func leaveRun() -> void:
	timer.stop()
	if not _in_run:
		return
	keepRun()
	_in_run = false
	setBGM(true)


## The last stage is behind: nothing is left to continue.
func finishGame() -> void:
	timer.stop()
	_in_run = false
	gameCleared = true
	if not _visiting:
		progress.forget_run()
	setBGM(true)


## Where a finished or cancelled choice leads: the main menu, or together the online screen.
func goHome() -> void:
	get_tree().change_scene_to_file(Online.SCREEN if online.is_open() else "res://UI/main_menu.tscn")


func _start_run(index: int, worth_keeping: bool) -> void:
	_visiting = false
	_in_run = true
	_worth_keeping = worth_keeping
	currentStage = index
	setBGM()
	online.start(0.0)
	get_tree().change_scene_to_file("res://system/load_screen.tscn")
