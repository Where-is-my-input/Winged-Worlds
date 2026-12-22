extends Node
## The signals between the two worlds, the run being played, the two colours
## and the music.

enum WORLD { PLATFORMER, TOPDOWN, NONE }
enum WORLD_COLOR {WHITE, BLACK}

signal platformTrigger
signal topDownTrigger

## A character died (before the restart it causes).
signal died(body: Node2D)
signal restart
signal colorSwap
signal platformColorSwap
signal topdownColorSwap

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

var _music: AudioStreamPlayer = null
## True from a run's start until it is left or ends.
var _in_run := false
## Whether leaving now keeps the run: only once a stage is behind it, so
## opening a new game does not lose the run that could be continued.
var _worth_keeping := false


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color.BLACK)
	process_mode = Node.PROCESS_MODE_ALWAYS
	timer.count_while_paused = true
	add_child(timer)
	add_child(players)
	useColors()
	setBGM(true)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("windowMode"):
		(get_node("/root/Settings") as GameSettings).toggle_full_screen()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		keepRun()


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
	_worth_keeping = true
	keepRun()
	if after > 0.0:
		var scene := get_tree().current_scene.get_instance_id()
		await get_tree().create_timer(after).timeout
		var now := get_tree().current_scene
		if now == null or now.get_instance_id() != scene:
			return
	get_tree().change_scene_to_file("res://system/load_screen.tscn")


func keepRun() -> void:
	if _in_run and _worth_keeping and currentStage < Stages.ORDER.size():
		progress.keep_run(currentStage, deaths, timer.time)


## The run is left for a menu; it can be continued from there.
func leaveRun() -> void:
	keepRun()
	timer.stop()
	_in_run = false
	setBGM(true)


## The last stage is behind: nothing is left to continue.
func finishGame() -> void:
	timer.stop()
	_in_run = false
	gameCleared = true
	progress.forget_run()
	setBGM(true)


func _start_run(index: int, worth_keeping: bool) -> void:
	_in_run = true
	_worth_keeping = worth_keeping
	currentStage = index
	setBGM()
	get_tree().change_scene_to_file("res://system/load_screen.tscn")
