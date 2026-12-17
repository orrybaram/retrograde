extends Node2D
class_name StoneTrail

const SEED := 943
const TRIED := 520
const FROM := 270.0
const SPREAD := 62.0
const THINNING := 0.6
const GRAIN := Vector2(0.8, 1.9)
const PALE_SHARE := 0.3

var grains := PackedVector2Array()
var _sizes := PackedFloat32Array()
var _pale: Array[bool] = []


func _init() -> void:
	z_index = -1


func lay_toward(spot: Vector2, short: float) -> void:
	rotation = spot.angle()
	var distance := spot.length()
	var end := distance - short
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	grains.clear()
	_sizes.clear()
	_pale.clear()
	for i in TRIED:
		var out := rng.randf_range(FROM, end)
		if rng.randf() > 1.0 - THINNING * out / distance:
			continue
		var off := rng.randf() + rng.randf() + rng.randf() - 1.5
		grains.append(Vector2(out, off * SPREAD * (1.0 + out / distance)))
		_sizes.append(lerpf(GRAIN.x, GRAIN.y, rng.randf() * rng.randf()))
		_pale.append(rng.randf() < PALE_SHARE)
	queue_redraw()


func _draw() -> void:
	var dull := Colors.HULL_MID.lerp(Colors.HULL_LIGHT, 0.33)
	var pale := Colors.HULL_MID.lerp(Colors.HULL_LIGHT, 0.86)
	for i in grains.size():
		var half := Vector2.ONE * _sizes[i]
		draw_rect(Rect2(grains[i] - half, half * 2.0), pale if _pale[i] else dull)
