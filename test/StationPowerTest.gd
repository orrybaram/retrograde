extends GdUnitTestSuite

## SRV-7 is dead until its core is cold-started: StationPower, the
## emergency alarms at the cuts, and the limp comm dish.


func _gs() -> GameState:
	return auto_free(GameState.new())


func test_unpowered_until_the_core_starts() -> void:
	var gs := _gs()
	assert_bool(StationPower.is_powered(gs)).is_false()
	for id in Sections.DATA.keys() + [Sections.SOLAR_ARRAY_2]:
		gs.progress.mark(Progress.SEATED_SECTIONS, id)
	assert_bool(StationPower.is_powered(gs)).override_failure_message("the wings are pieces, not a switch").is_false()
	gs.progress.flag(Progress.CORE_STARTED)
	assert_bool(StationPower.is_powered(gs)).is_true()


func test_no_game_state_is_no_power() -> void:
	assert_bool(StationPower.is_powered(null)).is_false()


func test_the_emergency_lamp_pulses_slowly_and_never_goes_out() -> void:
	assert_float(CutAlarm.lamp_level(0.0)).is_equal_approx(CutAlarm.LAMP_MIN, 0.001)
	assert_float(CutAlarm.lamp_level(CutAlarm.PERIOD * 0.5)).is_equal_approx(1.0, 0.001)
	assert_float(CutAlarm.lamp_level(CutAlarm.PERIOD)).is_equal_approx(CutAlarm.LAMP_MIN, 0.001)
	for i in 20:
		assert_float(CutAlarm.lamp_level(i * 0.37)).is_between(CutAlarm.LAMP_MIN, 1.0)


func test_a_stopped_alarm_throws_no_sparks() -> void:
	var alarm: CutAlarm = auto_free(CutAlarm.new())
	alarm.segments = [[Vector2(0, -10), Vector2(0, 10), Vector2.RIGHT]]
	alarm._burst()
	assert_int(alarm._sparks.size()).is_greater(0)
	alarm.active = false
	assert_int(alarm._sparks.size()).is_equal(0)
	assert_bool(alarm.is_processing()).is_false()


func test_a_limp_dish_hangs_bowl_down() -> void:
	# +x is the bowl: hanging, it points down (+y) and a little out, swaying round that
	for t: float in [0.0, 1.0, 2.5, 4.0]:
		var bowl := Vector2.RIGHT.rotated(CommDish.limp_rotation(t))
		assert_float(bowl.y).is_greater(0.8)
		assert_float(absf(CommDish.limp_rotation(t) - CommDish.LIMP_ANGLE)).is_less_equal(CommDish.SWAY + 0.0001)


func test_lights_come_on_dark_and_wake_one_by_one() -> void:
	var lights: StationLights = auto_free(StationLights.new())
	lights.windows = StationLights.default_windows()
	lights.beacons = StationLights.default_beacons()
	lights.set_lit(true, false)
	assert_bool(lights.is_waking()).is_true()
	# Part way in, some are lit and some are still dark
	lights._process(lights.wake_time() * 0.5)
	var showing := range(lights.windows.size()).filter(func(i: int) -> bool: return lights._showing(i))
	assert_int(showing.size()).is_greater(0)
	assert_int(showing.size()).is_less(lights.windows.size())
	lights._process(lights.wake_time())
	assert_bool(lights.is_waking()).is_false()
	for i in lights.windows.size():
		assert_bool(lights._showing(i)).is_true()
	lights.set_lit(false)
	assert_bool(lights._showing(0)).is_false()


func test_the_lights_wake_section_by_section_outward_from_the_core() -> void:
	var w := StationLights.default_windows()
	var b := StationLights.default_beacons()
	var delays := StationLights.wake_order_delays(w, b)
	var all := w + b
	# Each section starts only after the one before it has finished, with a gap between
	var first: Array[float] = []
	var last: Array[float] = []
	for s in StationLights.WAKE_REACH.size() + 1:
		var mine: Array = []
		for i in all.size():
			if StationLights.wake_section(all[i], i >= w.size()) == s:
				mine.append(delays[i])
		mine.sort()
		assert_int(mine.size()).override_failure_message("section %d has lights" % s).is_greater(0)
		for k in range(1, mine.size()):
			assert_float(mine[k] - mine[k - 1]).is_equal_approx(StationLights.WAKE_STEP, 0.0001)
		first.append(mine.front())
		last.append(mine.back())
	assert_float(first[0]).is_equal_approx(StationLights.WAKE_DELAY, 0.0001)
	for s in range(1, first.size()):
		assert_float(first[s] - last[s - 1]).is_equal_approx(StationLights.WAKE_SECTION_GAP, 0.0001)
	# The hub (next to the core) catches before the ring pods up top, the beacons last
	var hub := _nearest(w, Vector2(0, -134))
	var pod := _nearest(w, Vector2(-368, -380))
	assert_float(delays[hub]).is_less(delays[pod])
	assert_float(delays[w.size()]).is_greater(delays[pod])


func test_the_wake_is_over_in_a_few_seconds() -> void:
	var lights: StationLights = auto_free(StationLights.new())
	lights.windows = StationLights.default_windows()
	lights.beacons = StationLights.default_beacons()
	assert_float(lights.wake_time()).is_between(2.0, 5.0)


func test_a_window_wakes_by_how_far_along_the_ship_it_is_both_ways() -> void:
	for side: float in [-1.0, 1.0]:
		assert_int(StationLights.wake_section(Vector2(side * 100, -18))).is_equal(0)
		assert_int(StationLights.wake_section(Vector2(side * 400, 60))).is_equal(1)
		assert_int(StationLights.wake_section(Vector2(side * 700, -239))).is_equal(3)
	assert_int(StationLights.wake_section(Vector2(0, 55), true)).is_equal(StationLights.WAKE_REACH.size())


func test_the_dish_pings_once_it_finds_the_sun_under_power() -> void:
	var holder: Node2D = auto_free(Node2D.new())
	add_child(holder)
	var dish := CommDish.new()
	holder.add_child(dish)
	dish.limp = true
	dish._process(0.016)
	dish.limp = false
	assert_bool(dish.is_waking()).is_true()
	for i in 600:
		dish._process(0.05)
		if not dish.is_waking():
			break
	assert_bool(dish.is_waking()).is_false()
	assert_object(dish.get_node_or_null("Ping")).is_not_null()


func test_the_dish_swings_up_within_its_budget_wherever_the_sun_is() -> void:
	# Turning the post round moves the Sun round the dish: every way it can lie
	for k in 12:
		var holder: Node2D = auto_free(Node2D.new())
		holder.rotation = k * TAU / 12.0
		add_child(holder)
		var dish := CommDish.new()
		holder.add_child(dish)
		dish.set_process(false)
		dish.limp = true
		dish._process(0.016)
		dish.limp = false
		var t := 0.0
		while dish.is_waking() and t < 10.0:
			dish._process(0.05)
			t += 0.05
		assert_bool(dish.is_waking()).is_false()
		assert_float(t).is_less_equal(CommDish.WAKE_SWING_MAX_TIME + 0.1)


func test_a_live_wake_goes_on_the_air_then_wakes_with_a_glow_pulse() -> void:
	var station: Node2D = auto_free(Node2D.new())
	add_child(station)
	var lights := StationLights.new()
	lights.name = "Lights"
	station.add_child(lights)
	var dish := CommDish.new()
	dish.name = "Dish"
	station.add_child(dish)
	var power := StationPower.new()
	power.name = "StationPower"
	power.lights = NodePath("../Lights")
	power.dish = NodePath("../Dish")
	station.add_child(power)
	await await_idle_frame()
	lights.set_process(false)
	dish.set_process(false)
	power._apply(false, true)
	dish._process(0.016)
	var order: Array[String] = []
	power.on_air.connect(func() -> void: order.append("on_air"))
	power.woken.connect(func() -> void: order.append("woken"))
	power._apply(true, false)
	assert_bool(dish.limp).override_failure_message("the dish waits for the lights").is_true()
	lights._process(lights.wake_time() + 0.1)
	assert_bool(dish.limp).is_false()
	# The station swells warm as the last light catches...
	await await_millis(int(StationPower.PULSE_RISE * 1000.0) + 50)
	assert_float(station.modulate.r).is_greater(1.0)
	for i in 200:
		dish._process(0.05)
		if not order.is_empty():
			break
	assert_array(order).is_equal(["on_air"])
	# ...and settles back to its own colours
	await await_millis(int(StationPower.PULSE_FALL * 1000.0) + 100)
	assert_that(station.modulate).is_equal(Color.WHITE)
	await await_millis(int(StationPower.PING_WATCH * 1000.0) - 700)
	assert_array(order).is_equal(["on_air", "woken"])


func test_a_load_brings_the_dish_up_without_a_ping() -> void:
	var holder: Node2D = auto_free(Node2D.new())
	add_child(holder)
	var dish := CommDish.new()
	holder.add_child(dish)
	dish.limp = true
	dish._process(0.016)
	dish.limp = false
	dish.cancel_wake()
	dish._process(0.016)
	assert_bool(dish.is_waking()).is_false()
	assert_object(dish.get_node_or_null("Ping")).is_null()


func _buried(threshold: float) -> Freight:
	var f: Freight = auto_free(Freight.new())
	f.buried = true
	f.pull_threshold = threshold
	return f


func test_a_pull_past_the_threshold_held_long_enough_tears_it_free() -> void:
	var f := _buried(0.6)
	var steps := ceili(Freight.PULL_TIME / 0.1)
	for i in steps - 1:
		assert_bool(f.pull(1.0, 0.1)).is_false()
	f.pull(1.0, 0.1)
	assert_bool(f.pull(1.0, 0.1)).is_true()
	f.break_free(null)
	assert_bool(f.is_buried()).is_false()


func test_a_pull_short_of_the_threshold_only_strains() -> void:
	var f := _buried(0.6)
	for i in 100:
		assert_bool(f.pull(0.5, 0.1)).is_false()
	assert_float(f.pull_progress).is_equal(0.0)
	assert_float(f.strain_of(0.5)).is_between(0.8, 0.9)
	assert_float(f.strain_of(2.0)).is_equal(1.0)


func test_easing_off_loses_the_pull_slowly() -> void:
	var f := _buried(0.6)
	f.pull(1.0, 0.5)
	var built := f.pull_progress
	f.pull(0.0, 0.1)
	assert_float(f.pull_progress).is_between(0.0, built - 0.001)


func test_the_pull_is_thrust_pointed_out_of_the_ground() -> void:
	# Nose on the Lug, facing down into the ground: reverse thrust pulls straight out
	assert_float(FlyingState.pull_force(Vector2.DOWN, -1.0, Vector2.UP)).is_equal_approx(1.0, 0.0001)
	# Thrusting into the ground, or across it, pulls nothing
	assert_float(FlyingState.pull_force(Vector2.DOWN, 1.0, Vector2.UP)).is_equal(0.0)
	assert_float(FlyingState.pull_force(Vector2.RIGHT, -1.0, Vector2.UP)).is_equal_approx(0.0, 0.0001)
	# The Burn pulls harder than the Aux
	assert_float(FlyingState.pull_force(Vector2.DOWN, -1.0, Vector2.UP, 2.0)).is_equal_approx(2.0, 0.0001)


func test_a_heavy_piece_demands_the_burn() -> void:
	var ship_boost := 2.667  # Ship.boost_power_multiplier
	var aux := FlyingState.pull_force(Vector2.DOWN, -1.0, Vector2.UP)
	var burn := FlyingState.pull_force(Vector2.DOWN, -1.0, Vector2.UP, ship_boost)
	var heavy := _buried(1.5)
	for i in 40:
		heavy.pull(aux, 0.1)
	assert_float(heavy.pull_progress).is_equal(0.0)
	var freed := false
	for i in 40:
		freed = heavy.pull(burn, 0.1) or freed
	assert_bool(freed).is_true()


func test_a_buried_piece_saves_that_it_is_buried() -> void:
	var world: Node2D = auto_free(Node2D.new())
	add_child(world)
	var f := Freight.new()
	Sections.apply(f, Sections.SOLAR_ARRAY)
	world.add_child(f)
	f.buried = true
	var back := Freight.from_row(world, f.to_row())
	assert_bool(back.is_buried()).is_true()
	# A save from before the pull kept a count of tugs left
	var old := f.to_row()
	old["buried"] = 2
	assert_bool(Freight.from_row(world, old).is_buried()).is_true()
	old["buried"] = 0
	assert_bool(Freight.from_row(world, old).is_buried()).is_false()


func test_the_hanging_wing_sways_but_only_a_little() -> void:
	for t: float in [0.0, 1.0, 2.0, 3.3]:
		assert_float(absf(ArrayNudge.sway_at(t))).is_less_equal(ArrayNudge.SWAY + 0.0001)
	assert_float(ArrayNudge.HANG_ANGLE).is_greater(deg_to_rad(40.0))



func _powered_dish() -> CommDish:
	var holder: Node2D = auto_free(Node2D.new())
	add_child(holder)
	var dish := CommDish.new()
	holder.add_child(dish)
	dish.limp = true
	dish._process(0.016)
	dish.limp = false
	for i in 600:
		dish._process(0.05)
		if not dish.is_waking():
			break
	return dish


func test_the_power_on_ping_is_mustard() -> void:
	var dish := _powered_dish()
	var ring: SonarRing = dish.get_node("Ping")._rings[0]
	assert_that(ring["color"]).is_equal(Colors.PRIMARY)


func test_a_powered_dish_answers_a_sweep_with_the_same_ping() -> void:
	var dish := _powered_dish()
	dish._process(CommDish.PING_COOLDOWN + 0.1)
	var before: int = dish.get_node("Ping").ring_count()
	dish.on_sonar_touched()
	assert_int(dish.get_node("Ping").ring_count()).is_equal(before + 1)
	assert_that(dish.get_node("Ping")._rings.back()["color"]).is_equal(Colors.PRIMARY)
	# Its own ring reaching it straight away is not another ping
	dish.on_sonar_touched()
	assert_int(dish.get_node("Ping").ring_count()).is_equal(before + 1)


func test_the_dish_keeps_quiet_in_the_prologue() -> void:
	# Its great ring reaches the prologue's fields and would light the scrap the pilot is
	# being taught to ping for (day 2)
	var gs := auto_free(GameState.new()) as GameState
	gs.add_to_group("game_state")
	add_child(gs)
	gs.progress.set_stage(Progress.Stage.ORDINARY)
	var dish := _powered_dish()
	dish._process(CommDish.PING_COOLDOWN + 0.1)
	var before: int = dish.get_node("Ping").ring_count()
	dish.on_sonar_touched()
	assert_int(dish.get_node("Ping").ring_count()).is_equal(before)
	gs.progress.set_stage(Progress.Stage.POST_STORM)
	dish.on_sonar_touched()
	assert_int(dish.get_node("Ping").ring_count()).is_equal(before + 1)


func test_a_dead_dish_answers_nothing() -> void:
	var holder: Node2D = auto_free(Node2D.new())
	add_child(holder)
	var dish := CommDish.new()
	holder.add_child(dish)
	dish.limp = true
	dish._process(0.016)
	dish.on_sonar_touched()
	assert_object(dish.get_node_or_null("Ping")).is_null()


func test_the_windows_are_not_a_mirror_image() -> void:
	var w := StationLights.default_windows()
	var left := 0
	var right := 0
	for p in w:
		if p.x < 0.0:
			left += 1
		elif p.x > 0.0:
			right += 1
	assert_int(left).override_failure_message("more missing on the left than the right").is_less(right)
	# and none sits exactly on the old grid lines
	var off_line := 0
	for p in w:
		if not is_equal_approx(p.y, -380.0) and not is_equal_approx(p.y, -228.0) and not is_equal_approx(p.y, -134.0):
			off_line += 1
	assert_int(off_line).is_greater(w.size() / 2)


func test_some_windows_stay_dark_and_the_rest_vary() -> void:
	var q := StationLights.window_quirks(60)
	var dead := q.filter(func(d: Dictionary) -> bool: return d["glow"] == 0.0).size()
	var faulty := q.filter(func(d: Dictionary) -> bool: return d["faulty"]).size()
	assert_int(dead).is_greater(0)
	assert_int(dead).is_less(15)
	assert_int(faulty).is_greater(0)


func test_the_same_station_every_run() -> void:
	assert_array(StationLights.default_windows()).is_equal(StationLights.default_windows())


## The window nearest `spot` (they sit a little off their lines).
func _nearest(w: PackedVector2Array, spot: Vector2) -> int:
	var best := 0
	for i in w.size():
		if w[i].distance_to(spot) < w[best].distance_to(spot):
			best = i
	return best


## #227: SRV-7's dish is big enough to read at flying range, and its boom is long enough that
## the bowl swings round on it, whichever way the Sun is, without its back cutting into the nose.
func test_the_dish_is_big_and_swings_clear_of_the_nose() -> void:
	var station := auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	var nose := station.get_node("Visuals/Bridge/Hull") as Polygon2D
	var dish := station.get_node("Visuals/Bridge/CommDish") as CommDish
	var bowl := dish.get_node("D1") as Polygon2D
	var span := 0.0
	for p in bowl.polygon:
		span = maxf(span, absf(p.y) * 2.0 * dish.scale.y)
	# Every part swings round the hinge: the feed arm and horn reach furthest
	var reach := 0.0
	for part in dish.get_children():
		var pts := PackedVector2Array()
		if part is Polygon2D:
			pts = (part as Polygon2D).polygon
		elif part is Line2D:
			pts = (part as Line2D).points
		for p in pts:
			reach = maxf(reach, (p * dish.scale).length())
	assert_float(reach).is_greater(40.0)
	assert_float(span).override_failure_message("bowl only %.0f px across" % span).is_greater_equal(64.0)
	var nose_end := -INF
	for p in nose.polygon:
		nose_end = maxf(nose_end, p.x)
	assert_float(dish.position.x - nose_end).is_greater(reach)
	# The boom runs from the nose to the dish's hinge
	var boom := Freight.bounds((station.get_node("Visuals/Bridge/DishBoom") as Polygon2D).polygon)
	assert_float(boom.position.x).is_less_equal(nose_end)
	assert_float(boom.end.x).is_equal_approx(dish.position.x, 3.0)
