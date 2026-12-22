extends "res://tests/game_case.gd"
## How each world sits in its half of the screen, on every stage.

const StageScript := preload("res://stages/stage.gd")


func _worlds(stage: Node) -> Array[Node2D]:
	var found: Array[Node2D] = []
	for half in [PLATFORMER, TOPDOWN]:
		for child in stage.get_node(half).get_children():
			if child is Node2D:
				found.append(child as Node2D)
	return found


func _seen(world: Node2D) -> Rect2:
	var camera: Camera2D = world.get_node("Camera2D")
	var size := world.get_viewport_rect().size / camera.zoom
	return Rect2(camera.global_position - size / 2.0, size)


func test_zoom_is_the_largest_that_fits() -> void:
	var view := Vector2(576, 648)
	check_eq(StageScript.zoom_for(Vector2(160, 120), view), 2.0, "a small room is doubled")
	check_eq(StageScript.zoom_for(Vector2(160, 368), view), 1.5, "a tall one takes what its height allows")
	check_eq(StageScript.zoom_for(Vector2(1300, 400), view), 1.0, "a wide one is never shrunk")
	check_eq(StageScript.centre(0, 100, 200, 900), 50.0, "what fits is centred")
	check_eq(StageScript.centre(0, 1000, 200, 20), 100.0, "the view stops at the near edge")
	check_eq(StageScript.centre(0, 1000, 200, 990), 900.0, "and at the far one")
	check_eq(StageScript.centre(0, 1000, 200, 400), 400.0, "and follows in between")


func test_every_stage_starts_with_its_characters_in_view() -> void:
	for index in Stages.ORDER.size():
		var stage := await open_stage(int(Stages.ORDER[index].trim_prefix("stage_")))
		var worlds := _worlds(stage)
		check_eq(worlds.size(), 2, "%s: two worlds" % Stages.ORDER[index])
		for world in worlds:
			var body := platformer() if world.has_node("player_sidescroller") else grid()
			check(_seen(world).has_point(body.global_position), "%s: %s sees its character" % [Stages.ORDER[index], world.name])
		get_tree().unload_current_scene()
		await settle()


