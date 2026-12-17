extends Node

const ORBIT_GROUP := &"day_orbits"
const RIDER_GROUP := &"day_riders"
const FIRST_DAY := 1
const MAX_LOOKAHEAD := 10000

var day: int = FIRST_DAY


func end_day() -> void:
	set_day(day + 1)


func set_day(new_day: int) -> void:
	day = maxi(FIRST_DAY, new_day)
	place_bodies()
	EventBus.day_started.emit(day)


func restore(saved_day: int) -> void:
	day = maxi(FIRST_DAY, saved_day)
	place_bodies()


func reset() -> void:
	restore(FIRST_DAY)


func place_bodies() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	tree.call_group(RIDER_GROUP, "hold_for_day")
	tree.call_group(ORBIT_GROUP, "place_for_day", day)
	tree.call_group(RIDER_GROUP, "ride_day")


func orbit_of(body: Object) -> Object:
	if body == null:
		return null
	if body.has_method("angle_on"):
		return body
	var motion: Variant = body.get("_orbital_motion")
	return motion if motion is Object and motion.has_method("angle_on") else null


func angle_of(body: Object, on_day: int) -> float:
	var motion := orbit_of(body)
	return motion.angle_on(on_day) if motion else 0.0


func days_until_aligned(a: Object, b: Object, tolerance: float, from_day: int = -1) -> int:
	var start := day if from_day < 0 else from_day
	var orbit_a := orbit_of(a)
	var orbit_b := orbit_of(b)
	if orbit_a == null or orbit_b == null:
		return -1
	var horizon := _lcm(maxi(1, orbit_a.effective_period()), maxi(1, orbit_b.effective_period()))
	for d in range(start, start + horizon):
		var gap := absf(angle_difference(orbit_a.angle_on(d), orbit_b.angle_on(d)))
		if gap <= tolerance:
			return d
	return -1


func spread_on(bodies: Array, on_day: int, through_centre := false) -> float:
	if bodies.is_empty():
		return 0.0
	var turn := PI if through_centre else TAU
	var angles: Array[float] = []
	for body in bodies:
		angles.append(fposmod(angle_of(body, on_day), turn))
	angles.sort()
	var widest_gap := angles[0] + turn - angles[-1]
	for i in range(1, angles.size()):
		widest_gap = maxf(widest_gap, angles[i] - angles[i - 1])
	return turn - widest_gap


func all_aligned_on(bodies: Array, tolerance: float, on_day: int, through_centre := false) -> bool:
	return spread_on(bodies, on_day, through_centre) <= tolerance


func days_until_all_aligned(bodies: Array, tolerance: float, from_day: int = -1) -> int:
	var start := day if from_day < 0 else from_day
	for d in range(start, start + cycle_of(bodies)):
		if all_aligned_on(bodies, tolerance, d):
			return d
	return -1


func cycle_of(bodies: Array) -> int:
	var cycle := 1
	for body in bodies:
		var motion := orbit_of(body)
		cycle = _lcm(cycle, maxi(1, motion.effective_period() if motion else 1))
		if cycle > MAX_LOOKAHEAD:
			return MAX_LOOKAHEAD
	return cycle


func position_of(body: Node2D, on_day: int) -> Vector2:
	var motion := orbit_of(body)
	if motion and motion.has_method("position_on"):
		return motion.position_on(on_day)
	return body.global_position


func apparent_angle(observer: Node2D, target: Node2D, on_day: int) -> float:
	return (position_of(target, on_day) - position_of(observer, on_day)).angle()


func is_retrograde(observer: Node2D, target: Node2D, on_day: int) -> bool:
	return angle_difference(apparent_angle(observer, target, on_day - 1),
			apparent_angle(observer, target, on_day)) < 0.0


func retrograde_window(observer: Node2D, target: Node2D, on_day: int) -> Vector2i:
	if not is_retrograde(observer, target, on_day):
		return Vector2i(-1, -1)
	var first := on_day
	while first > FIRST_DAY + 1 and on_day - first < MAX_LOOKAHEAD \
			and is_retrograde(observer, target, first - 1):
		first -= 1
	var last := on_day
	while last - on_day < MAX_LOOKAHEAD and is_retrograde(observer, target, last + 1):
		last += 1
	return Vector2i(first, last)


static func _lcm(x: int, y: int) -> int:
	var a := x
	var b := y
	while b != 0:
		var t := b
		b = a % b
		a = t
	return x / a * y
