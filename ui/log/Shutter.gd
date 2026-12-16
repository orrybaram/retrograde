class_name Shutter
extends Control

## One screen snapping to another: the one that is up shuts to a line across the middle, and the
## next opens out from it. `between` puts the next one up while nothing can be seen.

const SHUT_TIME := 0.17
const OPEN_TIME := 0.16
const EDGE := 3.0
const LIGHT := Color(1.0, 0.965, 0.87)

var _shut := 0.0
var _turn: Tween


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func run(between: Callable) -> void:
	drop()
	visible = true
	_turn = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_trans(Tween.TRANS_CUBIC)
	_turn.tween_method(_set_shut, 0.0, 1.0, SHUT_TIME).set_ease(Tween.EASE_OUT)
	_turn.tween_callback(between)
	_turn.tween_method(_set_shut, 1.0, 0.0, OPEN_TIME).set_ease(Tween.EASE_IN)
	_turn.tween_callback(drop)


func is_running() -> bool:
	return visible


func drop() -> void:
	if _turn and _turn.is_valid():
		_turn.kill()
	_shut = 0.0
	visible = false


func _set_shut(amount: float) -> void:
	_shut = amount
	queue_redraw()


func _draw() -> void:
	var lid := size.y / 2.0 * _shut
	draw_rect(Rect2(0, 0, size.x, lid), Colors.TERM_GLASS)
	draw_rect(Rect2(0, size.y - lid, size.x, lid), Colors.TERM_GLASS)
	draw_rect(Rect2(0, lid - EDGE, size.x, EDGE), LIGHT)
	draw_rect(Rect2(0, size.y - lid, size.x, EDGE), LIGHT)
