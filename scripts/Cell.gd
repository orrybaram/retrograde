extends RefCounted
class_name Cell

signal level_changed(level: Level)
signal depleted

enum Level { OK, LOW, RESERVE }

const LENGTH := 1200.0
const BIG_CELL := 1.5
const LOW_RATIO := 0.3
const RESERVE := 300.0
const FLOOR := 0.5
const BAD_SLEEP := 0.75
const LIMP_SLEEP := 0.5
const PING_COST := 2.0

var jumps := 0
var capacity := LENGTH
var left := LENGTH
var reserve := RESERVE
var _level := Level.OK
var was := Level.OK
var _depleted := false


static func level_for(seconds_left: float, full := LENGTH) -> Level:
	if seconds_left <= 0.0:
		return Level.RESERVE
	if seconds_left / full < LOW_RATIO:
		return Level.LOW
	return Level.OK


static func ceiling_for(r: float) -> float:
	if r >= LOW_RATIO:
		return 1.0
	return FLOOR + (1.0 - FLOOR) * maxf(r, 0.0) / LOW_RATIO


func ratio() -> float:
	return clampf(left / capacity, 0.0, 1.0)


func reserve_ratio() -> float:
	return clampf(reserve / RESERVE, 0.0, 1.0)


func level() -> Level:
	return _level


func on_reserve() -> bool:
	return _level == Level.RESERVE


func is_exhausted() -> bool:
	return on_reserve()


func is_depleted() -> bool:
	return _depleted


func aux_ceiling() -> float:
	return FLOOR if on_reserve() else ceiling_for(ratio())


func drain(dt: float) -> void:
	spend(dt)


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


func refill(share := 1.0) -> void:
	reserve = RESERVE
	_depleted = false
	set_left(capacity * share)


func rest_ratio() -> float:
	return BAD_SLEEP if on_reserve() else 1.0


func empty() -> void:
	set_left(0.0)


func restore(seconds: float, reserve_left := RESERVE) -> void:
	jumps += 1
	left = clampf(seconds, 0.0, capacity)
	reserve = RESERVE if left > 0.0 else clampf(reserve_left, 0.0, RESERVE)
	_level = level_for(left, capacity)
	_depleted = left <= 0.0 and reserve <= 0.0


func set_capacity(seconds: float) -> void:
	seconds = maxf(seconds, 1.0)
	if is_equal_approx(seconds, capacity):
		return
	jumps += 1
	var grown := maxf(seconds - capacity, 0.0) if left > 0.0 else 0.0
	capacity = seconds
	left = clampf(left + grown, 0.0, capacity)
	_level = level_for(left, capacity)
	_depleted = left <= 0.0 and reserve <= 0.0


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
