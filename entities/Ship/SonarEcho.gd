extends Node2D
class_name SonarEcho

const RINGS := 2
const STAGGER := 0.12
const LIFETIME := 0.5
const START_RADIUS := 2.0
const END_RADIUS := 26.0
const MAX_ALPHA := 0.7
const WIDTH := 1.0
const ANSWER_ALPHA := 0.35
const ANSWER_REACH := 0.5
const BROKEN_ARCS := 36
const FAR_ANSWER_LIFETIME := 3.0
const CARRY_PAST := 1.5
const CARRY_ALPHA := 0.6
const CARRY_WIDTH := 2.0
const CARRY_DASH := 60.0
const CARRY_CLARITY := 0.6

var color := Colors.TITAN
var rings := RINGS
var lifetime := LIFETIME
var end_radius := END_RADIUS
var max_alpha := MAX_ALPHA
var width := WIDTH
var arcs: Array[bool] = []
var steady := false
var _age := 0.0

static func travel(parent: Node2D, at: Vector2, tint: Color, reach: float, speed: float,
		ring_width: float, alpha: float) -> SonarEcho:
	var echo := answer(parent, at, tint, 1)
	echo.steady = true
	echo.end_radius = reach
	echo.lifetime = reach / maxf(speed, 1.0)
	echo.width = ring_width
	echo.max_alpha = alpha
	return echo

static func answer_ping(parent: Node2D, at: Vector2, strength: float, tint := Colors.TITAN, clarity := 1.0) -> SonarEcho:
	var echo := answer(parent, at, tint, 1)
	strength = maxf(strength, 1.0)
	echo.end_radius = SonarPulse.END_RADIUS * strength * ANSWER_REACH
	echo.lifetime = SonarPulse.LIFETIME * strength
	echo.max_alpha = ANSWER_ALPHA
	if clarity < 1.0:
		echo.lifetime = SonarPulse.LIFETIME * minf(strength, FAR_ANSWER_LIFETIME)
		echo.max_alpha = ANSWER_ALPHA * clampf(clarity, 0.0, 1.0)
		echo.arcs = broken_arcs(clarity, echo.get_instance_id())
	return echo

static func carry(parent: Node2D, at: Vector2, distance: float, tint: Color, clarity: float) -> SonarEcho:
	var reach := distance * CARRY_PAST
	var clear := maxf(clarity, CARRY_CLARITY)
	var echo := travel(parent, at, tint, reach, reach / FAR_ANSWER_LIFETIME, CARRY_WIDTH, CARRY_ALPHA * clear)
	echo.arcs = broken_arcs(clear, echo.get_instance_id(), maxi(int(TAU * distance / CARRY_DASH), BROKEN_ARCS))
	return echo

static func broken_arcs(clarity: float, seed_value: int, count := BROKEN_ARCS) -> Array[bool]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array[bool] = []
	var kept := false
	for i in count:
		var on := rng.randf() < clarity
		out.append(on)
		kept = kept or on
	if not kept:
		out[0] = true
	return out

static func answer(parent: Node2D, at: Vector2, tint := Colors.TITAN, count := RINGS) -> SonarEcho:
	var echo := SonarEcho.new()
	echo.color = tint
	echo.rings = count
	echo.position = at
	echo.z_index = 1
	parent.add_child(echo)
	return echo

func _process(delta: float) -> void:
	_age += delta
	if _age > lifetime + STAGGER * (rings - 1):
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	for i in rings:
		var t := (_age - STAGGER * i) / lifetime
		if t <= 0.0 or t >= 1.0:
			continue
		var c := color
		c.a = max_alpha * ((1.0 - t * t) if steady else (1.0 - t))
		var r := lerpf(START_RADIUS, end_radius, t if steady else 1.0 - pow(1.0 - t, 2.0))
		if arcs.is_empty():
			draw_arc(Vector2.ZERO, r, 0.0, TAU, clampi(int(r / 4.0), 48, 512), c, width, true)
			continue
		var step := TAU / arcs.size()
		var points := clampi(int(r * step / 4.0), 4, 64)
		for k in arcs.size():
			if arcs[k]:
				draw_arc(Vector2.ZERO, r, k * step, (k + 0.7) * step, points, c, width, true)
