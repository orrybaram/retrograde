class_name TextHurry
extends RefCounted

## Hurrying text along as it types, the same wherever text does: hold ENTER (or the action
## key) and it runs, tap it and it is all there at once. Whoever types the text tells it of a
## fresh press (`press`), asks every frame whether that turned out to be a tap (`tapped`), and
## types at `rate`. A key already down when the text started does nothing until pressed again,
## so the press that picked a reply never runs off with the answer.

## A press let go within this is a tap, or within this many frames where they come slowly.
const TAP := 0.22
const TAP_FRAMES := 8
## How much faster held text runs, and the least it runs at.
const TIMES := 8.0
const LEAST := 900.0

var _since := -1.0
var _frame := 0


## Whether `event` is a fresh press of a key that hurries text.
static func is_press(event: InputEvent) -> bool:
	return event.is_action_pressed(&"menu_accept") or event.is_action_pressed(&"action")


## The keys, for the foot of the screen while text types.
static func hint() -> String:
	return "HOLD %s FASTER   TAP FINISH" % Controls.label(&"menu_accept")


func press() -> void:
	_since = _now()
	_frame = Engine.get_process_frames()


func drop() -> void:
	_since = -1.0


## Whether the key is held, hurrying the text.
func held() -> bool:
	return _since >= 0.0


## True once, on the frame a tap's key is let go: finish the text.
func tapped() -> bool:
	if not held() or Input.is_action_pressed(&"menu_accept") or Input.is_action_pressed(&"action"):
		return false
	var tap := _now() - _since <= TAP or Engine.get_process_frames() - _frame <= TAP_FRAMES
	_since = -1.0
	return tap


## How fast text typed at `chars_per_sec` goes now.
func rate(chars_per_sec: float) -> float:
	return maxf(LEAST, chars_per_sec * TIMES) if held() else chars_per_sec


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
