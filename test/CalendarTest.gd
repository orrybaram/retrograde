extends GdUnitTestSuite

## The day model (scripts/Calendar.gd, scripts/OrbitalMotion.gd): every orbit is a pure
## function of the day, nothing moves in flight, the day turns only when it is ended, and
## the save carries the day instead of where each planet had got to.

const PLANET_SCENE := preload("res://entities/Planet/Planet.tscn")
const HOME_SYSTEM := "res://scenes/HomeSystem.tscn"
const SAVE_FILE := "user://calendar_test_save.cfg"

## Where every body of HomeSystem stands (global px) on each of LAYOUT_DAYS. A change to how
## orbits are set up must leave these alone; one that means to move a body updates them.
const LAYOUT_DAYS: Array[int] = [1, 7, 40]
const LAYOUT := {
	"Sun/TERRA-0/Gate": [Vector2(38111.67, 58135.76), Vector2(13833.603, 68267.5), Vector2(-65926.125, -22007.068)],
	"Sun/TERRA-0": [Vector2(26754.857, 41916.55), Vector2(8708.985, 49142.17), Vector2(-46201.47, -20281.385)],
	"Sun/Roke/Cairn": [Vector2(64027.367, -44034.723), Vector2(63790.77, -25958.5), Vector2(64670.81, 52412.164)],
	"Sun/Roke/Gate": [Vector2(66789.97, -53436.195), Vector2(76260.72, -36455.344), Vector2(55026.883, 55271.53)],
	"Sun/Roke": [Vector2(54949.844, -49126.742), Vector2(63660.72, -36455.344), Vector2(59336.336, 43431.402)],
	"Sun/Sonder/Char": [Vector2(-23607.908, 107551.09), Vector2(-29271.844, 95168.84), Vector2(-71273.234, 101845.26)],
	"Sun/Sonder/Gate": [Vector2(-6273.1787, 84067.26), Vector2(-9364.75, 83548.98), Vector2(-54771.867, 96998.734)],
	"Sun/Sonder": [Vector2(-1272.1111, 112429.72), Vector2(-14365.817, 111911.44), Vector2(-79713.4, 82598.734)],
	"Sun/Crom/Dross": [Vector2(-180752.77, 36478.707), Vector2(-171544.81, 22415.045), Vector2(-172827.72, -23542.533)],
	"Sun/Crom/Barrow": [Vector2(-165212.88, 30300.625), Vector2(-162677.45, 28037.076), Vector2(-181789.11, -43095.605)],
	"Sun/Crom/Gate": [Vector2(-187588.56, 40611.05), Vector2(-189042.89, 24750.586), Vector2(-165914.6, -42559.09)],
	"Sun/Crom": [Vector2(-173188.56, 40611.05), Vector2(-175511.31, 29675.676), Vector2(-175170.73, -31528.049)],
	"Sun/Veld/Rook/SpaceStation": [Vector2(-224617.34, -132768.28), Vector2(-216545.13, -126412.11), Vector2(-210588.77, -189108.92)],
	"Sun/Veld/Rook": [Vector2(-221517.34, -132768.28), Vector2(-213445.13, -126412.11), Vector2(-207488.77, -189108.92)],
	"Sun/Veld/BigDerelict": [Vector2(-231980.3, -124952.47), Vector2(-226276.42, -128270.34), Vector2(-204135.77, -175915.81)],
	"Sun/Veld/Gate": [Vector2(-228365.56, -127652.664), Vector2(-221765.95, -127617.13), Vector2(-205181.58, -180030.83)],
	"Sun/Veld/CallowPod": [Vector2(-238139.63, -120351.45), Vector2(-233840, -129365.7), Vector2(-202176.52, -168206.72)],
	"Sun/Veld": [Vector2(-237018.02, -121189.3), Vector2(-232454.45, -129165.05), Vector2(-202521.36, -169563.58)],
	"Sun/SunStation": [Vector2(16180.34, 11755.705), Vector2(11755.705, 16180.34), Vector2(-17820.13, 9079.81)],
	"Sun/Gate": [Vector2(14386.796, 13893.168), Vector2(9389.432, 17658.951), Vector2(-18910.371, 6511.3633)],
}

var _days: Array[int] = []


func before_test() -> void:
	_days.clear()
	Calendar.restore(Calendar.FIRST_DAY)


func after_test() -> void:
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)
	Calendar.restore(Calendar.FIRST_DAY)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func _on_day_started(day: int) -> void:
	_days.append(day)


func _body(parent: Node, body_name: String, distance: float, period: int,
		angle := 0.0, ecc := 0.0) -> Planet:
	var body := auto_free(PLANET_SCENE.instantiate()) as Planet
	body.name = body_name
	body.radius = 200.0
	body.orbital_distance = distance
	body.period_days = period
	body.initial_angle = angle
	body.eccentricity = ecc
	parent.add_child(body)
	for grown in body.get_ore_deposits():
		grown.free()
	return body


func _sun() -> Planet:
	var sun := auto_free(PLANET_SCENE.instantiate()) as Planet
	sun.name = "Sun"
	sun.planet_type = Planet.PlanetType.SUN
	sun.radius = 400.0
	sun.enable_orbiting = false
	add_child(sun)
	sun.global_position = Vector2.ZERO
	return sun


## An orbit that is not in any tree, for the pure queries.
func _orbit(period: int, angle := 0.0, retro := false) -> OrbitalMotion:
	var orbit := auto_free(OrbitalMotion.new()) as OrbitalMotion
	orbit.period_days = period
	orbit.initial_angle = angle
	orbit.retrograde = retro
	return orbit


# --- Angles ------------------------------------------------------------------

func test_a_body_is_back_at_its_day_zero_angle_after_one_period() -> void:
	for period in [1, 4, 7, 55]:
		var orbit := _orbit(period, 1.3)
		var lap := orbit.effective_period()
		assert_int(lap).is_equal(period * OrbitalMotion.DAY_SLOWDOWN)
		var start := orbit.angle_on(0)
		assert_float(orbit.angle_on(lap)).is_equal(start)
		assert_float(orbit.angle_on(lap * 9)).is_equal(start)
		if period > 1:
			assert_float(orbit.angle_on(1)).is_not_equal(start)


func test_the_angle_steps_a_lap_over_the_period_and_backwards_when_retrograde() -> void:
	var prograde := _orbit(4)
	var retro := _orbit(4, 0.0, true)
	assert_float(prograde.angle_on(1)).is_equal_approx(PI / 2.0, 1e-6)
	assert_float(retro.angle_on(1)).is_equal_approx(3.0 * PI / 2.0, 1e-6)


func test_a_zero_period_holds_its_angle_every_day() -> void:
	var still := _orbit(0, 2.0)
	for day in [0, 1, 2, 300]:
		assert_float(still.angle_on(day)).is_equal_approx(2.0, 1e-6)


func test_angle_of_reads_a_body_through_its_orbit() -> void:
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 8, 0.5)
	assert_float(Calendar.angle_of(planet, 3)).is_equal(planet._orbital_motion.angle_on(3))
	assert_float(Calendar.angle_of(sun, 3)).is_equal(0.0)


# --- Alignment ---------------------------------------------------------------

## Run DAY_SLOWDOWN (k) times slower, 4- and 6-day orbits meet every 12 * k days, the first
## time k - 1 days short of that (day 1 already sits one period-step on).
func test_two_orbits_of_four_and_six_days_next_align_every_twelve_slowed_days() -> void:
	var k := OrbitalMotion.DAY_SLOWDOWN
	var first := 12 * k - k + 1
	var a := _orbit(4)
	var b := _orbit(6)
	assert_int(Calendar.days_until_aligned(a, b, 0.01, 1)).is_equal(first)
	assert_int(Calendar.days_until_aligned(a, b, 0.01, first + 1)).is_equal(first + 12 * k)
	# Already lined up on the day asked from
	assert_int(Calendar.days_until_aligned(a, b, 0.01, first)).is_equal(first)


func test_orbits_that_never_line_up_say_so() -> void:
	# Same period, half a lap apart: they never meet
	assert_int(Calendar.days_until_aligned(_orbit(5), _orbit(5, PI), 0.1, 1)).is_equal(-1)


func test_alignment_defaults_to_counting_from_today() -> void:
	var k := OrbitalMotion.DAY_SLOWDOWN
	var first := 12 * k - k + 1
	Calendar.restore(first + 1)
	assert_int(Calendar.days_until_aligned(_orbit(4), _orbit(6), 0.01)).is_equal(first + 12 * k)


# --- Placement ---------------------------------------------------------------

func test_position_on_is_a_query_and_moves_nothing() -> void:
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 8, 0.5, 0.04)
	var here := planet.global_position
	var ahead: Vector2 = planet._orbital_motion.position_on(Calendar.day + 3)
	assert_vector(planet.global_position).is_equal(here)
	assert_vector(ahead).is_not_equal(here)
	# And the same day always gives the same answer
	assert_vector(planet._orbital_motion.position_on(Calendar.day + 3)).is_equal(ahead)


func test_nothing_moves_in_flight() -> void:
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 3, 0.5, 0.04)
	var moon := _body(planet, "Rook", 2000.0, 2, 1.0)
	var at := [planet.global_position, moon.global_position]
	for i in 30:
		await get_tree().physics_frame
	assert_vector(planet.global_position).is_equal(at[0])
	assert_vector(moon.global_position).is_equal(at[1])


## SRV-7's hanging wing (ArrayNudge) has a collision of its own against the hull. A station the physics could move was pushed off by it all day once the orbit
## stopped putting it back every frame: an orbiting body is frozen, so nothing shoves it.
func test_a_station_with_its_dock_arm_out_holds_still_in_flight() -> void:
	var sun := _sun()
	var moon := _body(sun, "Rook", 10000.0, 4, 0.5)
	var station := (load("res://entities/structures/SpaceStation.tscn") as PackedScene).instantiate() as SpaceStation
	station.orbital_distance = 3000.0
	station.period_days = 3
	moon.add_child(station)
	await get_tree().process_frame
	assert_bool(station.freeze).is_true()
	var at := station.global_position
	for i in 30:
		await get_tree().physics_frame
	assert_vector(station.global_position).is_equal(at)
	assert_vector(moon.global_position).is_equal(moon._orbital_motion.position_on(Calendar.day))
	station.free()


## The Sun orbits nothing, but every planet hangs off it: it is held still like the rest,
## so a body shoved into it can't carry the system off.
func test_the_sun_is_held_still_against_a_shove() -> void:
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 8, 0.5)
	await get_tree().process_frame
	assert_bool(sun.freeze).is_true()
	sun.apply_central_impulse(Vector2(1.0e9, 0.0))
	for i in 10:
		await get_tree().physics_frame
	assert_vector(sun.global_position).is_equal(Vector2.ZERO)
	assert_vector(planet.global_position).is_equal(planet._orbital_motion.position_on(Calendar.day))


func test_ending_the_day_counts_on_places_every_body_and_announces_it() -> void:
	EventBus.day_started.connect(_on_day_started)
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 8, 0.5, 0.04)
	var moon := _body(planet, "Rook", 2000.0, 3, 1.0)
	var start := Calendar.day

	Calendar.end_day()

	assert_int(Calendar.day).is_equal(start + 1)
	assert_array(_days).is_equal([start + 1])
	assert_vector(planet.global_position) \
		.is_equal_approx(planet._orbital_motion.position_on(start + 1), Vector2(0.01, 0.01))
	assert_vector(moon.global_position) \
		.is_equal_approx(moon._orbital_motion.position_on(start + 1), Vector2(0.01, 0.01))


## Gems, Freight and derelicts float free: they are nobody's orbit, so turning the day leaves
## them exactly where they were while the planets move on. (A Section: plain cargo left loose
## is cleared away when the day turns, LostCargoTest.)
func test_free_floating_things_do_not_move_when_the_day_ends() -> void:
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 8, 0.5)
	var world := auto_free(Node2D.new()) as Node2D
	add_child(world)
	var freight := Freight.spawn_section(world, Sections.FUEL_TANK, Vector2(-30000, 2000), 0.4)
	var derelict := DerelictShip.spawn(world, null, ["shard"], Vector2(5000, -30000), Vector2.ZERO, 0.0, 0.0, 5)
	await get_tree().process_frame
	var at := [freight.global_position, derelict.global_position]
	var planet_at := planet.global_position

	Calendar.end_day()
	await get_tree().process_frame

	assert_vector(planet.global_position).is_not_equal(planet_at)
	assert_vector(freight.global_position).is_equal_approx(at[0], Vector2(0.5, 0.5))
	assert_vector(derelict.global_position).is_equal_approx(at[1], Vector2(0.5, 0.5))
	Freight.clear_all(get_tree())
	derelict.queue_free()


func test_restoring_a_day_places_the_bodies_without_starting_a_day() -> void:
	EventBus.day_started.connect(_on_day_started)
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 8, 0.5)
	Calendar.restore(6)
	assert_int(Calendar.day).is_equal(6)
	assert_array(_days).is_empty()
	assert_float(planet.orbital_angle).is_equal(planet._orbital_motion.angle_on(6))


func test_the_day_never_goes_below_one() -> void:
	Calendar.set_day(-4)
	assert_int(Calendar.day).is_equal(Calendar.FIRST_DAY)


## A node riding a moon (GLOBAL, like a scrap ring's) lands in the right place whichever of
## the two is placed first.
func test_a_body_lands_in_the_same_place_whatever_order_orbits_are_placed_in() -> void:
	var sun := _sun()
	var planet := _body(sun, "Veld", 10000.0, 8, 0.5)
	var holder := auto_free(Node2D.new()) as Node2D
	add_child(holder)
	var rider := OrbitalMotion.new()
	rider.auto_initialize = false
	rider.position_mode = OrbitalMotion.PositionMode.GLOBAL
	rider.orbital_distance = 700.0
	rider.initial_angle = 2.0
	holder.add_child(rider)
	rider.initialize(planet)

	Calendar.day = 5  # bypass place_bodies to place by hand in each order
	rider.place_for_day(5)  # the rider first, while its planet is still on day 1
	planet._orbital_motion.place_for_day(5)
	var rider_first := holder.global_position
	planet._orbital_motion.place_for_day(5)
	rider.place_for_day(5)
	assert_vector(rider_first).is_equal_approx(holder.global_position, Vector2(0.01, 0.01))
	assert_float(holder.global_position.distance_to(planet.global_position)) \
		.is_equal_approx(700.0, 0.01)


func test_the_home_system_lays_out_the_same_on_the_same_day_across_fresh_loads() -> void:
	var first := await _layout_on(9)
	var again := await _layout_on(9)
	var other := await _layout_on(10)
	assert_int(first.size()).is_greater(10)
	for key in first:
		assert_vector(again[key]).is_equal(first[key])
	var moved := 0
	for key in first:
		if other[key] != first[key]:
			moved += 1
	assert_int(moved).is_greater(0)


func test_every_body_of_the_home_system_stands_where_it_always_has() -> void:
	for i in LAYOUT_DAYS.size():
		var layout := await _layout_on(LAYOUT_DAYS[i])
		assert_array(layout.keys()).contains_exactly_in_any_order(LAYOUT.keys())
		for key: String in LAYOUT:
			assert_vector(layout[key]).override_failure_message("%s on day %d: %s, not %s" \
					% [key, LAYOUT_DAYS[i], layout[key], LAYOUT[key][i]]) \
				.is_equal_approx(LAYOUT[key][i], Vector2(0.1, 0.1))


## A new game opens on day 1 with SRV-7 off Rook's left side (west of the moon, level with it).
func test_sr7_starts_day_one_to_the_left_of_rook() -> void:
	var layout := await _layout_on(1)
	var rook: Vector2 = layout["Sun/Veld/Rook"]
	var station: Vector2 = layout["Sun/Veld/Rook/SpaceStation"]
	var off := station - rook
	assert_float(off.x).is_less(-3000.0)
	assert_float(absf(off.y)).is_less(1.0)


## SRV-7 keeps its place by Rook whatever the day.
func test_sr7_stays_by_rook_every_day() -> void:
	var first := await _layout_on(1)
	var off: Vector2 = first["Sun/Veld/Rook/SpaceStation"] - first["Sun/Veld/Rook"]
	for day in [2, 3, 7, 40]:
		var layout := await _layout_on(day)
		var now: Vector2 = layout["Sun/Veld/Rook/SpaceStation"] - layout["Sun/Veld/Rook"]
		assert_vector(now).is_equal_approx(off, Vector2.ONE)


## Every orbiting body in a freshly loaded HomeSystem, by path, on `day`.
func _layout_on(day: int) -> Dictionary:
	Calendar.restore(day)
	var system := (load(HOME_SYSTEM) as PackedScene).instantiate() as Node2D
	add_child(system)
	await get_tree().process_frame  # the geosync Gate locks a frame late
	var out := {}
	for orbit in get_tree().get_nodes_in_group(Calendar.ORBIT_GROUP):
		var body := (orbit as Node).get_parent() as Node2D
		if body and system.is_ancestor_of(body) and not (body is OrbitalNode):
			out[str(system.get_path_to(body))] = body.global_position
	system.free()
	return out


# --- Save --------------------------------------------------------------------

func test_the_save_holds_the_day_and_not_the_planets_angles() -> void:
	var gs := auto_free(GameState.new()) as GameState
	Calendar.restore(17)
	Save.save(gs, null, SAVE_FILE)
	var cfg := ConfigFile.new()
	assert_int(cfg.load(SAVE_FILE)).is_equal(OK)
	assert_bool(cfg.has_section("planets")).is_false()
	assert_int(SaveSnapshot.read(SAVE_FILE).day()).is_equal(17)


func test_a_save_from_before_days_loads_on_day_one() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 40)
	cfg.set_value("planets", "Veld", 2.4)
	cfg.set_value("planets", "Veld/Rook", 0.7)
	cfg.set_value("encounters", "elapsed", 900.0)
	cfg.save(SAVE_FILE)
	assert_int(SaveSnapshot.read(SAVE_FILE).day()).is_equal(Calendar.FIRST_DAY)
	# And with no save at all
	assert_int(SaveSnapshot.read("user://no_such_save.cfg").day()).is_equal(Calendar.FIRST_DAY)
