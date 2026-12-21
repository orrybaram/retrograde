extends Node2D
class_name StoneTrail

const SEED := 943
const TRIED := 150
const FROM := 270.0
const SPREAD := 62.0
const THINNING := 0.6
const GRAIN := Vector2(0.8, 1.9)
const PALE_SHARE := 0.3
const FAINT := 0.3
const RUN_SPEED := 800.0
const RISE := 0.15
const HOLD := 2.5
const FADE := 2.5
const LIT_GROW := 1.35
const HALO := 3.2
const HALO_ALPHA := 0.2

var grains := PackedVector2Array()
var _sizes := PackedFloat32Array()
var _pale: Array[bool] = []
var _length := 0.0
var _lit_from := 0.0
var _lit_age := INF


func _init() -> void:
	z_index = -1
	set_process(false)


func _ready() -> void:
	add_to_group("sonar_listeners")
	# Or a ping from outside Veld's orbit passes it by (SonarPulse.out_of_layer).
	add_to_group(&"deep_space")


func sonar_point() -> Vector2:
	var ship := get_tree().get_first_node_in_group("ship") as Node2D
	return to_global(grains[_nearest(to_local(ship.global_position) if ship else Vector2.ZERO)])


func on_sonar_touched(_strength := 1.0, _clarity := -1.0) -> void:
	_lit_from = to_local(sonar_point()).x
	_lit_age = 0.0
	set_process(true)
	queue_redraw()


func glow_at(i: int) -> float:
	var t := _lit_age - absf(grains[i].x - _lit_from) / RUN_SPEED
	if t <= 0.0 or t >= HOLD + FADE:
		return 0.0
	return minf(t / RISE, 1.0) * minf((HOLD + FADE - t) / FADE, 1.0)


func is_lit() -> bool:
	return is_processing()


func _process(delta: float) -> void:
	_lit_age += delta
	if _lit_age > HOLD + FADE + _length / RUN_SPEED:
		_lit_age = INF
		set_process(false)
	queue_redraw()


func _nearest(at: Vector2) -> int:
	var best := 0
	for i in grains.size():
		if grains[i].distance_squared_to(at) < grains[best].distance_squared_to(at):
			best = i
	return best


func lay_toward(spot: Vector2, short: float) -> void:
	rotation = spot.angle()
	var distance := spot.length()
	var end := distance - short
	_length = end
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
		var glow := glow_at(i)
		var half := Vector2.ONE * _sizes[i] * lerpf(1.0, LIT_GROW, glow)
		if glow > 0.0:
			var halo := half * HALO
			draw_rect(Rect2(grains[i] - halo, halo * 2.0), Color(Colors.PRIMARY, HALO_ALPHA * glow))
		var resting := Color(pale if _pale[i] else dull, FAINT)
		draw_rect(Rect2(grains[i] - half, half * 2.0), resting.lerp(Colors.PRIMARY, glow))
