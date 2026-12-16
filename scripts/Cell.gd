extends RefCounted
class_name Cell

## The ship's Aux cell: about twenty minutes of free flight on the Aux thrust, and the day's
## length - the pressure to end the day (Rest). Owned by GameState, which refills it when a
## day starts (a rest, or a lost clone's relaunch) and saves it.
##
## A full cell is `capacity` seconds: LENGTH, or BIG_CELL times it with the big cell fitted
## (Gear.CELL; GameState keeps it in step, set_capacity). Every share (ratio, the LOW level,
## a refill) is of the capacity; the reserve is the same either way.
##
## The ship drains it, and only in free flight (Ship._drains_cell): docked, landed on a
## planet, paused, in a menu or the dev panel, or riding a Gate transit (that happens in the
## berth) it holds. Each sonar ping spends PING_COST of it (spend). Below LOW_RATIO the Aux
## derates: the thrust ceiling (aux_ceiling) falls linearly to FLOOR at empty. Past empty the
## ship flies on RESERVE seconds more (the same drain), exhausted: FLOOR thrust, the sonar
## flickers and the dashboard nods off. When the reserve runs out too the cell is `depleted`
## and stays clamped there until a refill.
##
## Names no class.

## Emitted when the level steps (OK -> LOW -> RESERVE on the way down, back on a refill).
## A load (restore) changes it quietly: a saved tired pilot is no fresh warning.
signal level_changed(level: Level)
## The reserve ran out (once, until a refill). Nothing below it: the cell stays at the end.
signal depleted

enum Level { OK, LOW, RESERVE }

## A full stock cell, in seconds of free flight.
const LENGTH := 1200.0
## The big cell (Gear.CELL) holds this many stock cells.
const BIG_CELL := 1.5
## Below this share of the cell the Aux derates and it warns.
const LOW_RATIO := 0.3
## Seconds of flight past empty before the cell is depleted.
const RESERVE := 300.0
## The Aux ceiling (thrust share) at empty, and all through the reserve.
const FLOOR := 0.5
## The share a rest gives back if the cell was run onto its reserve.
const BAD_SLEEP := 0.75
## The share a ship brought home on UNIT-7's own charge comes up with (Session.tow): there was
## nobody at SRV-7 to top it up.
const LIMP_SLEEP := 0.5
## Seconds of cell one sonar ping costs.
const PING_COST := 2.0

## Seconds of flight left in the cell, before the reserve.
## Counts the times the cell was set straight to a value (a load, the dev panel), not spent:
## the gauge reads a change here as a jump, never as a spend to flash.
var jumps := 0
## Seconds of flight in a full cell (LENGTH unless the big cell is fitted, set_capacity).
var capacity := LENGTH
var left := LENGTH
## Seconds of reserve left (all of it until the cell is empty).
var reserve := RESERVE
var _level := Level.OK
## The level before the last step (level_changed): a higher one was a refill.
var was := Level.OK
var _depleted := false


## The level for `seconds_left` of a full cell of `full` seconds (0 or less: on reserve).
static func level_for(seconds_left: float, full := LENGTH) -> Level:
	if seconds_left <= 0.0:
		return Level.RESERVE
	if seconds_left / full < LOW_RATIO:
		return Level.LOW
	return Level.OK


## The Aux thrust ceiling at `r` of a full cell: 1.0 at or above LOW_RATIO, falling linearly
## to FLOOR at empty (and on reserve).
static func ceiling_for(r: float) -> float:
	if r >= LOW_RATIO:
		return 1.0
	return FLOOR + (1.0 - FLOOR) * maxf(r, 0.0) / LOW_RATIO


## How much of the cell is left, 0..1 (0 on reserve).
func ratio() -> float:
	return clampf(left / capacity, 0.0, 1.0)


## How much of the reserve is left, 0..1.
func reserve_ratio() -> float:
	return clampf(reserve / RESERVE, 0.0, 1.0)


func level() -> Level:
	return _level


## Past empty, flying on the reserve (or out of it).
func on_reserve() -> bool:
	return _level == Level.RESERVE


## On reserve the pilot is exhausted: the sonar flickers and the dashboard nods.
func is_exhausted() -> bool:
	return on_reserve()


## The reserve ran out too: the end of the cell.
func is_depleted() -> bool:
	return _depleted


## The share of thrust the Aux allows now (ceiling_for the cell's ratio).
func aux_ceiling() -> float:
	return FLOOR if on_reserve() else ceiling_for(ratio())


## `dt` seconds of free flight: off the cell, then the reserve.
func drain(dt: float) -> void:
	spend(dt)


## `seconds` of cell for something it pays for (a ping, a repair): off the cell, then the
## reserve. Announces a level step, and `depleted` when the reserve runs out.
func spend(seconds: float) -> void:
	if seconds <= 0.0 or _depleted:
		return
	var from_cell := minf(seconds, left)
	left -= from_cell
	reserve = maxf(reserve - (seconds - from_cell), 0.0)
	_announce()
	if left <= 0.0 and reserve <= 0.0:
		_depleted = true
		depleted.emit()


## A new day: `share` of a full cell and a full reserve (a rest, a new clone, a new game).
func refill(share := 1.0) -> void:
	reserve = RESERVE
	_depleted = false
	set_left(capacity * share)


## The ratio a rest gives back now: BAD_SLEEP if the cell was run onto its reserve, else full.
func rest_ratio() -> float:
	return BAD_SLEEP if on_reserve() else 1.0


## Straight to empty, the reserve still full (the dev panel).
func empty() -> void:
	set_left(0.0)


## Back to a saved `seconds` left and `reserve_left`, without announcing the level.
func restore(seconds: float, reserve_left := RESERVE) -> void:
	jumps += 1
	left = clampf(seconds, 0.0, capacity)
	reserve = RESERVE if left > 0.0 else clampf(reserve_left, 0.0, RESERVE)
	_level = level_for(left, capacity)
	_depleted = left <= 0.0 and reserve <= 0.0


## A cell of `seconds` (the big cell fitted, or a load that says it is not). A bigger one
## comes charged with what it adds: the seconds left grow by the difference, so a full cell
## stays full and a bought one mid-day lengthens the day by the same 20%. A smaller one keeps
## what fits. Quiet, like a load: a level it steps to is not announced, and the gauge reads
## it as a jump.
func set_capacity(seconds: float) -> void:
	seconds = maxf(seconds, 1.0)
	if is_equal_approx(seconds, capacity):
		return
	jumps += 1
	# A cell already run onto its reserve stays there: a bigger cell waits for the next refill
	var grown := maxf(seconds - capacity, 0.0) if left > 0.0 else 0.0
	capacity = seconds
	left = clampf(left + grown, 0.0, capacity)
	_level = level_for(left, capacity)
	_depleted = left <= 0.0 and reserve <= 0.0


## Straight to `seconds` left, announcing the level if it steps (the dev panel). The reserve
## is full again whenever there is cell left.
func set_left(seconds: float) -> void:
	jumps += 1
	left = clampf(seconds, 0.0, capacity)
	if left > 0.0:
		reserve = RESERVE
		_depleted = false
	_announce()


func _announce() -> void:
	var now := level_for(left, capacity)
	if now != _level:
		was = _level
		_level = now
		level_changed.emit(now)
