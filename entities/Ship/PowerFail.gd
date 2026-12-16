extends RefCounted
class_name PowerFail

## The ship giving out over the last minute of the reserve, owned by the Ship as `ship.power`:
## the engine cuts out for a moment at a time, oftener as the end comes, and the hull goes dim.
## Once the reserve is gone the ship is adrift (AdriftState) and the hull all but dark.
##
## It only says how bad it is; the Ship takes the thrust away and tints the hull, the HUD
## fails the dashboard, LowFuelEffect draws the backfire. Names no class.

## The engine just cut out.
signal coughed

## Seconds of flight left when it starts to show.
const LAST_MINUTE := 60.0
## Seconds between two coughs, at the start of the last minute and at its end, and how long
## each one has the engine cut.
const GAP_FIRST := Vector2(6.0, 9.0)
const GAP_LAST := Vector2(1.0, 1.8)
const CUT := Vector2(0.18, 0.5)
## How bright the hull is drawn: at the end of the last minute, during a cough, and adrift.
const LIGHT_LAST := 0.65
const LIGHT_CUT := 0.5
const LIGHT_OUT := 0.38
## How fast the light changes (share per second).
const LIGHT_RATE := 0.6

## How far gone it is: 0 until the last minute, 1 as the reserve runs out.
var share := 0.0
## How bright the hull is drawn, 0..1.
var light := 1.0
## Its own dice, so a cough never shifts a gameplay roll. Seed it to test.
var rng := RandomNumberGenerator.new()

var _cut_left := 0.0
var _next := -1.0


func _init() -> void:
	rng.randomize()


## How far gone the ship is with `seconds` of reserve left (INF when it isn't running down).
static func share_for(seconds: float) -> float:
	if is_inf(seconds):
		return 0.0
	return clampf(1.0 - seconds / LAST_MINUTE, 0.0, 1.0)


## One physics step: `seconds` of flight left, whether the engine is being asked for anything,
## and whether the power has gone altogether.
func tick(dt: float, seconds: float, thrusting: bool, out := false) -> void:
	share = 1.0 if out else share_for(seconds)
	_cut_left = maxf(_cut_left - dt, 0.0)
	if share <= 0.0 or out:
		_cut_left = 0.0
		_next = -1.0
	elif thrusting and not is_cut():
		if _next < 0.0:
			_next = _gap() * 0.3  # the first comes soon after the last minute starts
		_next -= dt
		if _next <= 0.0:
			_cut_left = rng.randf_range(CUT.x, CUT.y)
			_next = _gap()
			coughed.emit()
	var target := LIGHT_OUT if out else lerpf(1.0, LIGHT_LAST, share)
	light = move_toward(light, target, LIGHT_RATE * dt)


## Whether a cough has the engine cut right now.
func is_cut() -> bool:
	return _cut_left > 0.0


## How bright the hull is drawn this step.
func hull_light() -> float:
	return minf(light, LIGHT_CUT) if is_cut() else light


## Power back, at once: a ship reset, or home.
func reset() -> void:
	share = 0.0
	light = 1.0
	_cut_left = 0.0
	_next = -1.0


func _gap() -> float:
	var g := GAP_FIRST.lerp(GAP_LAST, share)
	return rng.randf_range(g.x, g.y)
