extends RefCounted
class_name Regulator

signal knocked
signal sheared

const TAPS := 3
const TAP_TIME := 0.3
const GAP_TIME := 0.5
const HOLD_TIME := 3.0
const KICK_PX := 1.6
const KICK_TIME := 0.12
const SHAKE_PX := Vector2(0.6, 3.4)

var _taps := 0
var _down := false
var _held := 0.0
var _up := 0.0
var _kick := 0.0
var _clock := 0.0


func tick(dt: float, held: bool) -> void:
	_clock += dt
	_kick = maxf(_kick - dt / KICK_TIME, 0.0)
	if held and not _down:
		if _up > GAP_TIME:
			_taps = 0
		_down = true
		_held = 0.0
		if _taps < TAPS:
			_kick = 1.0
			knocked.emit()
	elif held:
		_held += dt
		if is_straining() and _held >= HOLD_TIME:
			reset()
			sheared.emit()
	elif _down:
		_down = false
		_up = 0.0
		_taps = _taps + 1 if _held <= TAP_TIME and _taps < TAPS else 0
	else:
		_up += dt


func reset() -> void:
	_taps = 0
	_down = false
	_held = 0.0
	_up = 0.0
	_kick = 0.0


func is_straining() -> bool:
	return _down and _taps == TAPS


func progress() -> float:
	return clampf(_held / HOLD_TIME, 0.0, 1.0) if is_straining() else 0.0


func shake() -> Vector2:
	var px := _kick * KICK_PX
	if is_straining():
		px += lerpf(SHAKE_PX.x, SHAKE_PX.y, progress())
	return Vector2(sin(_clock * 71.0), cos(_clock * 83.0)) * px
