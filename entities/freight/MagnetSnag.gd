extends RefCounted
class_name MagnetSnag

## Watches the magnet pulling a piece in (Freight.magnet_step) for a snag: the piece stops
## closing on its pose, wedged on something fixed between it and the nose (a loose body it
## passes through: Freight._slip_past_loose). Snagged, the magnet lets go rather than hold
## the piece pressed there.

## This long with no headway and the pull is snagged. The slowest the magnet ever closes
## (20 px/s, or turning the last few hundredths of a radian) makes headway well inside it.
const TIME := 0.1
## Closing this many px (or turning a radian's TURN_PX worth) counts as headway.
const HEADWAY := 1.0
## A radian of turn left to make, counted as px of gap.
const TURN_PX := 40.0

var _best := INF
var _stalled := 0.0

## A fresh pull: nothing made, nothing stalled.
func reset() -> void:
	_best = INF
	_stalled = 0.0

## One step of the pull, `gap` px and `turn` radians short of the pose. True once it has
## gone TIME without headway.
func stuck(gap: float, turn: float, dt: float) -> bool:
	var left := gap + absf(turn) * TURN_PX
	if left < _best - HEADWAY:
		_best = left
		_stalled = 0.0
		return false
	_stalled += dt
	return _stalled >= TIME
