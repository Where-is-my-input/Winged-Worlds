class_name Progress
extends RefCounted
## What is kept between sessions: the run to continue, the stages reached, whether
## the game was finished, and the two colours. Stages are kept by name, so a change of
## order or a new stage does not move the player.

const FILE := "user://progress.json"
const VERSION := 1

var _store: WimiJsonStore


## An empty `path` keeps everything in memory.
func _init(path: String = FILE) -> void:
	_store = WimiJsonStore.new(path, VERSION)
	_store.read()


var cleared: bool:
	get: return _store.data.get("cleared", false) == true
	set(value): _keep("cleared", value)


## Whether the stage at `index` can be picked: the first always, the others once they
## or a later one was reached (stages may come in between in an update), and all of
## them after the game was finished.
func is_open(index: int) -> bool:
	return index == 0 or cleared or Stages.ORDER.slice(index).any(func(stage: String) -> bool: return stage in _reached())


func reach(index: int) -> void:
	if not is_open(index):
		_keep("reached", _reached() + [Stages.ORDER[index]])


## Whether there is more than the first stage to pick from.
func has_choice() -> bool:
	return range(1, Stages.ORDER.size()).any(is_open)


## The run to continue: {} when there is none.
func run() -> Dictionary:
	var kept: Variant = _store.data.get("run")
	if not kept is Dictionary:
		return {}
	var found: Dictionary = kept
	var stage := Stages.ORDER.find(str(found.get("stage", "")))
	if stage < 0:
		return {}
	return {"stage": stage, "deaths": maxi(0, _number(found, "deaths") as int), "time": maxf(0.0, _number(found, "time"))}


func keep_run(stage: int, deaths: int, time: float) -> void:
	_keep("run", {"stage": Stages.ORDER[stage], "deaths": deaths, "time": time})


func forget_run() -> void:
	_keep("run", null)


func color(key: String, fallback: Color) -> Color:
	return Color.from_string(str(_store.data.get(key, "")), fallback)


func keep_color(key: String, value: Color) -> void:
	_keep(key, value.to_html(false))


func _reached() -> Array:
	var kept: Variant = _store.data.get("reached")
	return kept if kept is Array else []


func _number(from: Dictionary, key: String) -> float:
	var value: Variant = from.get(key, 0.0)
	return value if value is float or value is int else 0.0


func _keep(key: String, value: Variant) -> void:
	if _store.data.get(key) == value:
		return
	_store.set_value(key, value)
	_store.write()
