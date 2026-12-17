extends StationGoodLook
class_name StringLights

const HOOKS: Array[Vector2] = [
	Vector2(93, -72), Vector2(125, -72), Vector2(155, -72), Vector2(265, -72),
	Vector2(295, -72), Vector2(405, -72), Vector2(435, -72), Vector2(467, -72)]
const RUNS: Array[int] = [0, 2, 4, 6]
const SAG := 0.1
const BULB_EVERY := 7.0
const WIRE := Colors.MUSTARD_DARK
const BULBS: Array[Color] = [Colors.YELLOW, Colors.ORANGE, Colors.SAGE, Colors.RUST_RED, Colors.BLUE]
const GLOW := 0.18
const DIM := 0.35
const TWINKLE_EVERY := 0.6
const TWINKLE_SEED := 3540

var bulbs: Array[Vector2] = []
var dimmed := -1
var _wire: Array[PackedVector2Array] = []
var _rng := RandomNumberGenerator.new()
var _since := 0.0


func _init() -> void:
	good = StationGoods.LIGHTS
	_rng.seed = TWINKLE_SEED
	for i in RUNS:
		var a := HOOKS[i]
		var b := HOOKS[i + 1]
		var sag := a.distance_to(b) * SAG
		var line := PackedVector2Array()
		var steps := int(a.distance_to(b))
		for s in steps + 1:
			var t := float(s) / steps
			line.append((a.lerp(b, t) + Vector2(0, sin(PI * t) * sag)).round())
		_wire.append(line)
		var n := int(a.distance_to(b) / BULB_EVERY)
		for k in range(1, n):
			bulbs.append(line[roundi(float(k) / n * steps)])


func _process(delta: float) -> void:
	if not visible:
		return
	_since += delta
	if _since < TWINKLE_EVERY:
		return
	_since = 0.0
	dimmed = _rng.randi_range(-1, bulbs.size() - 1)
	queue_redraw()


func _draw() -> void:
	for line in _wire:
		for p in line:
			draw_rect(Rect2(p, Vector2.ONE), WIRE)
	for i in bulbs.size():
		var color := BULBS[i % BULBS.size()]
		var at := bulbs[i] + Vector2(0, 1)
		var a := DIM if i == dimmed else 1.0
		draw_rect(Rect2(at - Vector2(1, 0), Vector2(4, 4)), Color(color, GLOW * a))
		draw_rect(Rect2(at, Vector2(2, 2)), Color(color, a))
