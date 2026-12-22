extends "res://tests/game_case.gd"
## Every stage made from a map can be finished: the solution written under it is
## played in the real game, with a player's inputs.

const StageMap := preload("res://tools/stage_map.gd")
const StagePlayer := preload("res://tests/stage_player.gd")
const MAPS := "res://stages/maps/"


func test_every_stage_made_from_a_map_can_be_finished() -> void:
	var names := Array(DirAccess.get_files_at(MAPS)).filter(func(file: String) -> bool: return file.ends_with(".txt"))
	names.sort()
	check(not names.is_empty(), "there are maps")
	for file: String in names:
		var map: StageMap = StageMap.read(MAPS + file)
		await open("res://stages/%s.tscn" % map.name)
		await wait_playable()
		Global.newGame()
		var wrong := await StagePlayer.new(self).play(map.solution)
		check_eq(wrong, "", map.name)
		if wrong.is_empty():
			check(await wait_until(func() -> bool: return Global.currentStage == 1), map.name + ": both reach their exit")
		get_tree().unload_current_scene()
		await settle()
