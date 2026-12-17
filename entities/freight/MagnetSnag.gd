extends RefCounted
class_name MagnetSnag

const TIME := 0.1
const HEADWAY := 1.0
const TURN_PX := 40.0

var _best := INF
var _stalled := 0.0

func reset() -> void:
	_best = INF
	_stalled = 0.0

func stuck(gap: float, turn: float, dt: float) -> bool:
	var left := gap + absf(turn) * TURN_PX
	if left < _best - HEADWAY:
		_best = left
		_stalled = 0.0
		return false
	_stalled += dt
	return _stalled >= TIME
