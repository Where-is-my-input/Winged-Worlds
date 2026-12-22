class_name WimiGameTimer
extends Node
## In-game timer (IGT) for speedruns, time trials and play-time stats, with
## splits. Counts scaled game time while running; set `count_while_paused`
## to keep counting when the tree is paused (real-time-style IGT).
##
##   timer.start()
##   timer.split("Level 1")
##   label.text = WimiGameTimer.format_time(timer.time)

signal split_recorded(name: String, time: float)

## Seconds counted so far.
var time := 0.0
## Splits recorded: [{"name", "time", "segment"}].
var splits: Array[Dictionary] = []
## Counting or not.
var running := false

@export var autostart := false
@export var count_while_paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS if count_while_paused else Node.PROCESS_MODE_PAUSABLE
	if autostart:
		start()


func _process(delta: float) -> void:
	if running:
		time += delta


## Starts (or resumes) counting.
func start() -> void:
	running = true


## Stops counting; time is kept.
func stop() -> void:
	running = false


## Back to zero, splits cleared, stopped.
func reset() -> void:
	time = 0.0
	splits.clear()
	running = false


## Records a split at the current time. Returns the segment length.
func split(split_name: String = "") -> float:
	var previous: float = splits[-1]["time"] if not splits.is_empty() else 0.0
	var segment := time - previous
	splits.append({"name": split_name if split_name != "" else "Split %d" % (splits.size() + 1), "time": time, "segment": segment})
	split_recorded.emit(splits[-1]["name"], time)
	return segment


## "HH:MM:SS.mmm" (hours shown only when non-zero unless `always_hours`).
static func format_time(seconds: float, always_hours: bool = false) -> String:
	var total_ms := int(round(maxf(seconds, 0.0) * 1000.0))
	var ms := total_ms % 1000
	var total_s := total_ms / 1000
	var s := total_s % 60
	var m := (total_s / 60) % 60
	var h := total_s / 3600
	if h > 0 or always_hours:
		return "%02d:%02d:%02d.%03d" % [h, m, s, ms]
	return "%02d:%02d.%03d" % [m, s, ms]
