extends Node

func kill(body):
	if !body.is_in_group("player") or !body.is_mine(): return
	Global.died.emit(body)
	Global.restart.emit()
