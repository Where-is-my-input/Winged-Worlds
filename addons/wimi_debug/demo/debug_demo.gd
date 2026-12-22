extends Node2D
## A spinning square under the debug overlay, an in-game timer and the frame
## stepper: F3 overlay, F9 pause, F10 one frame.

var _square: Polygon2D
var _overlay: WimiDebugOverlay


func _ready() -> void:
	_square = Polygon2D.new()
	_square.polygon = PackedVector2Array([Vector2(-40, -40), Vector2(40, -40), Vector2(40, 40), Vector2(-40, 40)])
	_square.color = Color(0.9, 0.6, 0.2)
	_square.position = Vector2(640, 360)
	add_child(_square)
	_overlay = WimiDebugOverlay.new()
	_overlay.release_too = true
	add_child(_overlay)
	add_child(WimiFrameStepper.new())
	var timer := WimiGameTimer.new()
	timer.autostart = true
	add_child(timer)
	var layer := CanvasLayer.new()
	add_child(layer)
	var label := WimiTimerLabel.new()
	label.timer = timer
	label.position = Vector2(1100, 16)
	label.add_theme_font_size_override("font_size", 24)
	layer.add_child(label)
	var help := Label.new()
	help.text = "F3 overlay   F9 pause   F10 step one frame"
	help.position = Vector2(16, 680)
	layer.add_child(help)


func _process(delta: float) -> void:
	_square.rotation += delta * 2.0
	_overlay.watch("rotation", "%.2f" % _square.rotation)
