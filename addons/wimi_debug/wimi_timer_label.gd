class_name WimiTimerLabel
extends Label
## Shows a WimiGameTimer's time, updated every frame.

@export var timer_path: NodePath
@export var always_hours := false

var timer: WimiGameTimer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if timer == null and not timer_path.is_empty():
		timer = get_node_or_null(timer_path) as WimiGameTimer


func _process(_delta: float) -> void:
	if timer != null:
		text = WimiGameTimer.format_time(timer.time, always_hours)
