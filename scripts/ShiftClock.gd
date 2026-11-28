extends RefCounted
class_name ShiftClock

## The pilot's shift: about twenty minutes of flying before they need to sleep. It is the
## pressure to end the day (Rest). Owned by GameState, which refills it when a day starts
## (a rest, or a lost clone's relaunch) and saves it.
##
## The ship drains it, and only in free flight (Ship._drains_shift): docked, landed on a
## planet, paused, in a menu or the dev panel, or riding a Gate transit (that happens in the
## berth) it holds. Below LOW_RATIO it warns; at empty the pilot is exhausted until they rest:
## thrust is sluggish (EXHAUSTED_THRUST), the sonar flickers and the dashboard nods off. It
## never hurts the ship or the pilot.
##
## Names no class.

## Emitted when the level steps (OK -> LOW -> EMPTY on the way down, back to OK on a refill).
## A load (restore) changes it quietly: a saved tired pilot is no fresh warning.
signal level_changed(level: Level)

enum Level { OK, LOW, EMPTY }

## A full shift, in seconds of flight.
const LENGTH := 1200.0
## Below this share of the shift it warns.
const LOW_RATIO := 0.3
## Thrust (main engine, boost and side jets) while exhausted, as a share of normal.
const EXHAUSTED_THRUST := 0.5

## Seconds of flight left.
var left := LENGTH
var _level := Level.OK


## The level for `seconds_left` of a full shift.
static func level_for(seconds_left: float) -> Level:
	if seconds_left <= 0.0:
		return Level.EMPTY
	if seconds_left / LENGTH < LOW_RATIO:
		return Level.LOW
	return Level.OK


## How much of the shift is left, 0..1.
func ratio() -> float:
	return clampf(left / LENGTH, 0.0, 1.0)


func level() -> Level:
	return _level


func is_exhausted() -> bool:
	return _level == Level.EMPTY


## `dt` seconds of flight.
func drain(dt: float) -> void:
	if dt <= 0.0 or left <= 0.0:
		return
	set_left(left - dt)


## A full shift: a new day, a new clone, a new game.
func refill() -> void:
	set_left(LENGTH)


## Straight to empty (the dev panel).
func empty() -> void:
	set_left(0.0)


## Back to a saved `seconds` left, without announcing the level.
func restore(seconds: float) -> void:
	left = clampf(seconds, 0.0, LENGTH)
	_level = level_for(left)


## Straight to `seconds` left, announcing the level if it steps (the dev panel).
func set_left(seconds: float) -> void:
	left = clampf(seconds, 0.0, LENGTH)
	var now := level_for(left)
	if now != _level:
		_level = now
		level_changed.emit(now)
