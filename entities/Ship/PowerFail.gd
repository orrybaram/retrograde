extends RefCounted
class_name PowerFail

signal coughed

const LAST_MINUTE := 60.0
const GAP_FIRST := Vector2(6.0, 9.0)
const GAP_LAST := Vector2(1.0, 1.8)
const CUT := Vector2(0.18, 0.5)
const LIGHT_LAST := 0.65
const LIGHT_CUT := 0.5
const LIGHT_OUT := 0.38
const LIGHT_RATE := 0.6

var share := 0.0
var light := 1.0
var rng := RandomNumberGenerator.new()

var _cut_left := 0.0
var _next := -1.0


func _init() -> void:
	rng.randomize()


static func share_for(seconds: float) -> float:
	if is_inf(seconds):
		return 0.0
	return clampf(1.0 - seconds / LAST_MINUTE, 0.0, 1.0)


func tick(dt: float, seconds: float, thrusting: bool, out := false) -> void:
	share = 1.0 if out else share_for(seconds)
	_cut_left = maxf(_cut_left - dt, 0.0)
	if share <= 0.0 or out:
		_cut_left = 0.0
		_next = -1.0
	elif thrusting and not is_cut():
		if _next < 0.0:
			_next = _gap() * 0.3
		_next -= dt
		if _next <= 0.0:
			_cut_left = rng.randf_range(CUT.x, CUT.y)
			_next = _gap()
			coughed.emit()
	var target := LIGHT_OUT if out else lerpf(1.0, LIGHT_LAST, share)
	light = move_toward(light, target, LIGHT_RATE * dt)


func is_cut() -> bool:
	return _cut_left > 0.0


func hull_light() -> float:
	return minf(light, LIGHT_CUT) if is_cut() else light


func reset() -> void:
	share = 0.0
	light = 1.0
	_cut_left = 0.0
	_next = -1.0


func _gap() -> float:
	var g := GAP_FIRST.lerp(GAP_LAST, share)
	return rng.randf_range(g.x, g.y)
