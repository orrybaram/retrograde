extends Node

## The day count (autoload). Nothing in the system moves while the player flies: every orbit
## is a pure function of the day (OrbitalMotion.angle_on), and the world is re-placed only
## when a day ends. `end_day()` is the one way a day ends in play; a load or a new game puts
## the count back with `restore()`, which places the bodies without starting a new day.
##
## The query helpers read any day's layout, past or future, so content can be designed
## around it ("Veld and Sonder align on day 14").
##
## Names no class: OrbitalMotion names this autoload, and the UI reads it the same way.

## Every OrbitalMotion joins this group; `place_bodies` places them all for the day.
const ORBIT_GROUP := &"day_orbits"
## Whatever is held to a body and has to go where it goes when the day turns: the ship,
## docked or landed. Each one answers `hold_for_day()` before the bodies move and
## `ride_day()` after, so it is in its new place before anything hears the day start.
const RIDER_GROUP := &"day_riders"
const FIRST_DAY := 1
## The furthest ahead `days_until_all_aligned` looks.
const MAX_LOOKAHEAD := 10000

var day: int = FIRST_DAY


## The day is over: count the next one, put every body where it sits on it, and announce it.
func end_day() -> void:
	set_day(day + 1)


## Jump to `new_day` as if it had just begun (the dev panel's day controls).
func set_day(new_day: int) -> void:
	day = maxi(FIRST_DAY, new_day)
	place_bodies()
	EventBus.day_started.emit(day)


## Put the count back to a saved `saved_day` (a load) and place the bodies there. No new day
## starts, so nothing that ticks per day (regrowth, refills) runs.
func restore(saved_day: int) -> void:
	day = maxi(FIRST_DAY, saved_day)
	place_bodies()


## A new game: day one.
func reset() -> void:
	restore(FIRST_DAY)


## Every orbit placed for today. Each one works out its own body's position for the day
## (OrbitalMotion.position_on), so the order they run in makes no difference. Riders
## (RIDER_GROUP) go with what they are held to, before `day_started` is emitted: the
## encounter field rebuilds its window around the ship's position when it hears it.
func place_bodies() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	tree.call_group(RIDER_GROUP, "hold_for_day")
	tree.call_group(ORBIT_GROUP, "place_for_day", day)
	tree.call_group(RIDER_GROUP, "ride_day")


# --- Queries -----------------------------------------------------------------

## The orbit behind `body`: an OrbitalMotion, or a node carrying one in `_orbital_motion`
## (Planet, SpaceStation, Gate). Null when it has none.
func orbit_of(body: Object) -> Object:
	if body == null:
		return null
	if body.has_method("angle_on"):
		return body
	var motion: Variant = body.get("_orbital_motion")
	return motion if motion is Object and motion.has_method("angle_on") else null


## The orbit angle of `body` on `on_day`, in radians (0 for something that doesn't orbit).
func angle_of(body: Object, on_day: int) -> float:
	var motion := orbit_of(body)
	return motion.angle_on(on_day) if motion else 0.0


## The first day, `from_day` or later, on which `a` and `b` sit at the same orbit angle
## within `tolerance` radians. -1 if they never do: the pair's layout repeats every
## lcm(period_a, period_b) days, so nothing past that is looked at.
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


## The narrowest arc, in radians, that holds the orbit angle of every one of `bodies` on
## `on_day`: 0 when they all sit on one line out from what they orbit, on the same side.
## `through_centre` counts either side of what they orbit as the same line (a body exactly
## opposite the rest adds nothing), so it reads 0 for a line drawn right through it.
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


## True when every one of `bodies` is within `tolerance` radians of one line on `on_day`
## (on one side, or either with `through_centre`: spread_on).
func all_aligned_on(bodies: Array, tolerance: float, on_day: int, through_centre := false) -> bool:
	return spread_on(bodies, on_day, through_centre) <= tolerance


## The first day, `from_day` or later, on which all of `bodies` line up within `tolerance`
## (all_aligned_on). -1 if they never do in one `cycle_of` them.
func days_until_all_aligned(bodies: Array, tolerance: float, from_day: int = -1) -> int:
	var start := day if from_day < 0 else from_day
	for d in range(start, start + cycle_of(bodies)):
		if all_aligned_on(bodies, tolerance, d):
			return d
	return -1


## Days until the layout of `bodies` repeats exactly: the lcm of their periods, and no more
## than MAX_LOOKAHEAD for periods that share nothing (8/13/21/34/55 only repeat after two
## million days). Anything that happens to them happens again this many days later.
func cycle_of(bodies: Array) -> int:
	var cycle := 1
	for body in bodies:
		var motion := orbit_of(body)
		cycle = _lcm(cycle, maxi(1, motion.effective_period() if motion else 1))
		if cycle > MAX_LOOKAHEAD:
			return MAX_LOOKAHEAD
	return cycle


## Where `body` sits on `on_day`: off its own orbit when it has one, else where it is now.
func position_of(body: Node2D, on_day: int) -> Vector2:
	var motion := orbit_of(body)
	if motion and motion.has_method("position_on"):
		return motion.position_on(on_day)
	return body.global_position


## The direction, in radians, that `target` is seen in from `observer` on `on_day`.
func apparent_angle(observer: Node2D, target: Node2D, on_day: int) -> float:
	return (position_of(target, on_day) - position_of(observer, on_day)).angle()


## True when `target`, seen from `observer`, is in retrograde on `on_day`: it slid backward
## against the stars since the day before. Planets go round the way angles grow
## (OrbitalMotion), so backward is a falling angle. Either end of a pair sees the same days.
func is_retrograde(observer: Node2D, target: Node2D, on_day: int) -> bool:
	return angle_difference(apparent_angle(observer, target, on_day - 1),
			apparent_angle(observer, target, on_day)) < 0.0


## The first and last day of the retrograde that `on_day` falls in, `target` seen from
## `observer` (is_retrograde). (-1, -1) when it isn't in retrograde that day.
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
