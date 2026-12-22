extends Node
## Opens the stage whose turn it is, or game over after the last one.


func _ready() -> void:
	add_child(WorldsBackdrop.new(Stages.grid_left(Global.currentStage)))
	await get_tree().create_timer(0.2).timeout
	var stage := Stages.path(Global.currentStage)
	get_tree().change_scene_to_file(stage if stage else "res://UI/game_over.tscn")
