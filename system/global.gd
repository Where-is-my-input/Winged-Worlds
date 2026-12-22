extends Node

enum WORLD { PLATFORMER, TOPDOWN, NONE }
enum WORLD_COLOR {WHITE, BLACK}

var color0 = Color.WHITE
var color1 = Color.BLACK

var currentStage:int = 0
var deaths = 0

var gameCleared = false

#var currentColor = color0

signal platformTrigger
signal topDownTrigger

signal restart
signal colorSwap
signal platformColorSwap
signal topdownColorSwap

signal platformFinished
signal topdownFinished

const AUDIO_MAIN_MENU = preload("res://system/audio/audioMainMenu.tscn")
const AUDIO_IN_GAME = preload("res://system/audio/audio_in_game.tscn")

const STAGE_COUNT := 19

## The run's clock. It stops while the tree is paused.
var timer := WimiGameTimer.new()
var _music: AudioStreamPlayer = null


func _ready():
	RenderingServer.set_default_clear_color(Color.BLACK)
	process_mode = ProcessMode.PROCESS_MODE_ALWAYS
	add_child(timer)
	setBGM(true)

func _input(event):
	if event.is_action_pressed("windowMode"):
		if DisplayServer.window_get_mode() == 0:
			DisplayServer.window_set_mode(3)
		else:
			DisplayServer.window_set_mode(0)

func colorSwapped():
	colorSwap.emit()

func setBGM(menu := false):
	if _music:
		_music.queue_free()
	_music = (AUDIO_MAIN_MENU if menu else AUDIO_IN_GAME).instantiate()
	add_child(_music)


func newGame():
	deaths = 0
	currentStage = 0
	timer.reset()
	timer.start()


## A run from the stage at `index` (0 is the first), with its own clock and deaths.
func playStage(index: int) -> void:
	newGame()
	currentStage = index
	setBGM()
	get_tree().change_scene_to_file("res://system/load_screen.tscn")
