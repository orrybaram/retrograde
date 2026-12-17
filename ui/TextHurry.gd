class_name TextHurry
extends RefCounted

const TAP := 0.22
const TAP_FRAMES := 8
const TIMES := 8.0
const LEAST := 900.0

var _since := -1.0
var _frame := 0


static func is_press(event: InputEvent) -> bool:
	return event.is_action_pressed(&"menu_accept") or event.is_action_pressed(&"action")


static func hint() -> String:
	return Loc.t(&"MENU_HOLD_FASTER_TAP_FINISH") % Controls.label(&"menu_accept")


func press() -> void:
	_since = _now()
	_frame = Engine.get_process_frames()


func drop() -> void:
	_since = -1.0


func held() -> bool:
	return _since >= 0.0


func tapped() -> bool:
	if not held() or Input.is_action_pressed(&"menu_accept") or Input.is_action_pressed(&"action"):
		return false
	var tap := _now() - _since <= TAP or Engine.get_process_frames() - _frame <= TAP_FRAMES
	_since = -1.0
	return tap


func rate(chars_per_sec: float) -> float:
	return maxf(LEAST, chars_per_sec * TIMES) if held() else chars_per_sec


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
