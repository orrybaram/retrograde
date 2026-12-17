extends Node2D
class_name TankBreach

const HOLE_AT := Vector2(78.0, 117.0)
const HOLE_RADIUS := 11.0
const HOLE_JAG: Array[float] = [1.0, 0.7, 1.15, 0.8, 1.3, 0.65, 1.05, 0.9, 1.25, 0.75, 1.1, 0.85]
const PETALS: Array[Vector3] = [
	Vector3(2.4, 9.0, 5.0), Vector3(3.1, 12.0, 6.0), Vector3(3.8, 8.0, 4.5), Vector3(-2.2, 6.0, 4.0),
]
const OUT := -PI * 0.5
const SCORCH_RADIUS := 22.0

const RATE_MIN := 3.0
const RATE_MAX := 14.0
const SPUTTER_PERIOD := 2.3
const LIFE := Vector2(2.2, 4.0)
const SPEED := Vector2(10.0, 26.0)
const SPREAD := 0.5
const SIZE := Vector2(1.0, 5.5)
const ALPHA := 0.3
const GLINT_CHANCE := 0.12

var _rng := RandomNumberGenerator.new()
var _puffs: Array[Dictionary] = []
var _clock := 0.0
var _owed := 0.0
var _hole := PackedVector2Array()

func _ready() -> void:
	_rng.seed = 2231
	add_to_group(StormDamage.GROUP)
	EventBus.planets_restored.connect(refresh)
	refresh()
	for i in HOLE_JAG.size():
		var a := TAU * i / HOLE_JAG.size()
		_hole.append(HOLE_AT + Vector2.from_angle(a) * HOLE_RADIUS * HOLE_JAG[i])

func refresh() -> void:
	visible = StormDamage.shows(get_tree())
	set_process(visible)
	if not visible:
		_puffs.clear()

static func rate_at(t: float) -> float:
	var k := 0.5 + 0.5 * sin(t * TAU / SPUTTER_PERIOD) * sin(t * TAU / (SPUTTER_PERIOD * 2.7))
	return lerpf(RATE_MIN, RATE_MAX, clampf(k, 0.0, 1.0))

func _process(delta: float) -> void:
	_clock += delta
	_owed += rate_at(_clock) * delta
	while _owed >= 1.0:
		_owed -= 1.0
		_emit()
	for p in _puffs:
		p["age"] += delta
		p["at"] += p["v"] * delta
		p["v"] *= 1.0 - 0.25 * delta
	_puffs = _puffs.filter(func(p: Dictionary) -> bool: return p["age"] < p["life"])
	queue_redraw()

func _emit() -> void:
	var a := PI + OUT + _rng.randf_range(-SPREAD, SPREAD)
	_puffs.append({
		"at": HOLE_AT + Vector2(-HOLE_RADIUS * 0.5, _rng.randf_range(-4.0, 4.0)).rotated(OUT),
		"v": Vector2.from_angle(a) * _rng.randf_range(SPEED.x, SPEED.y),
		"age": 0.0,
		"life": _rng.randf_range(LIFE.x, LIFE.y),
		"glint": _rng.randf() < GLINT_CHANCE,
	})

func puff_count() -> int:
	return _puffs.size()

func _draw() -> void:
	for i in 3:
		draw_circle(HOLE_AT, SCORCH_RADIUS * (1.0 - i * 0.28), Color(Colors.SPACE_BG, 0.22))
	for p in PETALS:
		var dir := Vector2.from_angle(p.x + OUT)
		var root := HOLE_AT + dir * HOLE_RADIUS * 0.8
		var side := dir.orthogonal() * p.z * 0.5
		var tip := root + dir * p.y + side * 0.6
		draw_colored_polygon(PackedVector2Array([root - side, root + side, tip]), Colors.HULL_MID)
		draw_line(root + side, tip, Colors.HULL_LIGHT, 1.0)
	draw_colored_polygon(_hole, Colors.SPACE_BG)
	var rim := _hole.duplicate()
	rim.append(_hole[0])
	draw_polyline(rim, Colors.HULL_LIGHT, 1.0)
	for p in _puffs:
		var f: float = p["age"] / p["life"]
		var size := lerpf(SIZE.x, SIZE.y, f)
		if p["glint"]:
			var twinkle := 0.5 + 0.5 * sin(p["age"] * 11.0)
			draw_rect(Rect2(p["at"] - Vector2.ONE * 0.6, Vector2.ONE * 1.2), Color(Colors.CREAM, 0.8 * (1.0 - f) * twinkle))
			continue
		draw_circle(p["at"], size, Color(Colors.CREAM_SOFT, ALPHA * (1.0 - f) * (1.0 - f)))
