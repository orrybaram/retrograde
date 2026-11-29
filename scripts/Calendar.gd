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


static func _lcm(x: int, y: int) -> int:
	var a := x
	var b := y
	while b != 0:
		var t := b
		b = a % b
		a = t
	return x / a * y
