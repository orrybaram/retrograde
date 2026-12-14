extends RefCounted
class_name Regulator

## What holds a stock ship's boost shut. Every hull has the Burn (Drive); the regulator's pin
## keeps it from lighting until the pilot shears it: boost tapped TAPS times, then held for
## HOLD_TIME. It works from the first flight, whether or not the pilot has read how (Manual).
##
## Nothing on screen says any of this. Each tap knocks (`knocked`), and the hold shakes the ship
## harder until the pin goes (`sheared`); let go early and it starts over. The other flight keys
## make no difference.
##
## The Ship ticks it in flight while the boost is shut, and grants the boost (Gear.BOOST) when it
## shears. Pure: no scene, no RNG.

## Boost went down on the way to the hold: the pin knocks.
signal knocked
signal sheared

const TAPS := 3
## The longest press that is still a tap, and the longest wait before the next press (s).
const TAP_TIME := 0.3
const GAP_TIME := 0.5
const HOLD_TIME := 3.0
## A knock's jolt, and the shake as the hold begins and ends (px of camera).
const KICK_PX := 1.6
const KICK_TIME := 0.12
const SHAKE_PX := Vector2(0.6, 3.4)

var _taps := 0
var _down := false
## How long boost has been down, or up.
var _held := 0.0
var _up := 0.0
var _kick := 0.0
var _clock := 0.0


## One flight step; `held` is whether boost is down.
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


## Back to nothing tapped (docked, landed, the boost open).
func reset() -> void:
	_taps = 0
	_down = false
	_held = 0.0
	_up = 0.0
	_kick = 0.0


## Tapped, and now held: the pin is under load.
func is_straining() -> bool:
	return _down and _taps == TAPS


## How far through the hold the pin is, 0..1.
func progress() -> float:
	return clampf(_held / HOLD_TIME, 0.0, 1.0) if is_straining() else 0.0


## The camera's offset from it this step.
func shake() -> Vector2:
	var px := _kick * KICK_PX
	if is_straining():
		px += lerpf(SHAKE_PX.x, SHAKE_PX.y, progress())
	return Vector2(sin(_clock * 71.0), cos(_clock * 83.0)) * px
