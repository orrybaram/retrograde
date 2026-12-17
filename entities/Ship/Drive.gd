extends RefCounted
class_name Drive

signal changed
signal coughed

enum Level { OK, LOW, CRITICAL }

const LOW_RATIO := 0.25
const CRITICAL_RATIO := 0.10
const CAPACITY := 150.0
const RECHARGE_TIME := 30.0
const COUGH_GAP := {Level.LOW: Vector2(1.2, 2.8), Level.CRITICAL: Vector2(0.25, 0.8)}
const COUGH_LENGTH := Vector2(0.2, 0.4)

var max_fuel := CAPACITY:
	set(value):
		max_fuel = maxf(value, 0.0)
		fuel = fuel
var fuel: float:
	get:
		return _fuel
	set(value):
		_fuel = clampf(value, 0.0, max_fuel)
		changed.emit()
var burn_rate := 15.0
var infinite := false
var fitted := true
var rng := RandomNumberGenerator.new()

var _fuel := 0.0
var _flying := false
var _attempting := false
var _cough_left := 0.0
var _next_cough := 0.0

func _init() -> void:
	rng.randomize()

static func level_for(amount: float, capacity: float) -> Level:
	if capacity <= 0.0 or amount <= 0.0:
		return Level.CRITICAL
	var ratio := amount / capacity
	if ratio <= CRITICAL_RATIO:
		return Level.CRITICAL
	if ratio <= LOW_RATIO:
		return Level.LOW
	return Level.OK

func level() -> Level:
	return level_for(fuel, max_fuel)

func warning() -> Level:
	return level() if _flying else Level.OK

func is_lit() -> bool:
	return fitted and _attempting and fuel > 0.0 and not is_coughing()

func is_coughing() -> bool:
	return _cough_left > 0.0

func tick(dt: float, attempting: bool) -> void:
	_flying = true
	_attempting = attempting and fitted
	attempting = _attempting
	if level() == Level.OK:
		_cough_left = 0.0
		_next_cough = 0.0
		return
	if _cough_left > 0.0:
		_cough_left = maxf(_cough_left - dt, 0.0)
		return
	if not attempting:
		return
	var gap: Vector2 = COUGH_GAP[level()]
	if _next_cough <= 0.0:
		_next_cough = rng.randf_range(gap.x, gap.y) * 0.5
	_next_cough -= dt
	if _next_cough <= 0.0:
		_cough_left = rng.randf_range(COUGH_LENGTH.x, COUGH_LENGTH.y)
		_next_cough = rng.randf_range(gap.x, gap.y)
		coughed.emit()

func rest() -> void:
	_flying = false
	_attempting = false
	_cough_left = 0.0
	_next_cough = 0.0

func try_burn(dt: float) -> bool:
	if not is_lit():
		return false
	if infinite:
		return true
	fuel -= burn_rate * dt
	return true

# Emits nothing: a load must not trigger the low-fuel radio call.
func restore(amount: float) -> void:
	_fuel = clampf(amount, 0.0, max_fuel)

func recharge(dt: float) -> void:
	if not _attempting and fuel < max_fuel:
		fuel += max_fuel / RECHARGE_TIME * dt

func fill() -> void:
	fuel = max_fuel
