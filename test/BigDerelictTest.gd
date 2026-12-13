extends GdUnitTestSuite

## The big derelict short of Veld answers SRV-7's dish (CommDish.ping): heard, it pings on
## the minimap's rim until it has been boarded. Its hull shapes a Sweep ring (PLATE), and
## its breach waits, inert, for boarding.

var _gs: GameState

func before_test() -> void:
	_gs = auto_free(GameState.new())
	add_child(_gs)

func _derelict() -> BigDerelict:
	var veld := auto_free(load("res://entities/Planet/Planet.tscn").instantiate()) as Planet
	veld.name = "Veld"
	veld.radius = 2400.0
	veld.enable_orbiting = false
	add_child(veld)
	var d: BigDerelict = auto_free(load("res://entities/structures/BigDerelict.tscn").instantiate())
	veld.add_child(d)
	return d


func test_it_is_far_bigger_than_a_station_module() -> void:
	var d := _derelict()
	var box := Rect2(d.HULL[0], Vector2.ZERO)
	for p: Vector2 in d.HULL:
		box = box.expand(p)
	assert_float(box.size.x).is_greater(1200.0)
	assert_float(box.size.y).is_greater(400.0)


func test_its_hull_shapes_a_ring_as_plate() -> void:
	var d := _derelict()
	var surface := d.get_node("SonarSurface") as SonarSurface
	assert_object(surface).is_not_null()
	assert_object(surface.get_sonar_material()).is_same(SonarMaterial.PLATE)
	surface.refresh()
	assert_bool(surface.is_active()).is_true()
	assert_bool(surface.contains(d.global_position)).is_true()
	# The breach is a gap in the plate
	assert_bool(surface.contains(d.to_global(d.BREACH_RECT.get_center()))).is_false()


## The solid outline is one clean polygon, about 2,270 px of hull; the solar panels are only
## drawn, so the ship flies over them.
func test_its_outline_is_sound_and_the_panels_are_not_in_it() -> void:
	var d := _derelict()
	var hull := PackedVector2Array(BigDerelict.HULL)
	assert_int(Geometry2D.triangulate_polygon(hull).size()).is_greater(0)
	assert_int(Geometry2D.decompose_polygon_in_convex(hull).size()).is_greater(0)
	for a in hull.size():
		for b in range(a + 2, hull.size()):
			if a == 0 and b == hull.size() - 1:
				continue
			assert_object(Geometry2D.segment_intersects_segment(hull[a], hull[a + 1], hull[b], hull[(b + 1) % hull.size()])).is_null()
	var surface := d.get_node("SonarSurface") as SonarSurface
	surface.refresh()
	for p in TallowArt.PANELS:
		assert_bool(surface.contains(d.to_global((p[0] as Rect2).get_center()))).is_false()


## Containers drift by the hull, one of them empty: solid plates the Sweep shapes, clear of
## the hull and well clear of the breach's mouth.
func test_containers_drift_beside_it_clear_of_the_hull_and_breach() -> void:
	var d := _derelict()
	var hull := PackedVector2Array(BigDerelict.HULL)
	assert_int(TallowArt.FLOTSAM.size()).is_greater_equal(3)
	assert_int(TallowArt.FLOTSAM.filter(func(f: Array) -> bool: return f[3]).size()).is_equal(1)
	for i in TallowArt.FLOTSAM.size():
		var f: Array = TallowArt.FLOTSAM[i]
		var outline := TallowArt.flotsam_outline(f[0], f[1], f[2])
		assert_array(Geometry2D.intersect_polygons(outline, hull)).override_failure_message("container %d is off the hull" % i).is_empty()
		for p in outline:
			assert_float(p.distance_to(BigDerelict.BREACH_MOUTH)).is_greater(180.0)
		var can := d.get_node("Flotsam%d" % i) as CollisionPolygon2D
		assert_object(can).is_not_null()
		var surface := d.get_node("FlotsamSonar%d" % i) as SonarSurface
		surface.refresh()
		assert_bool(surface.contains(d.to_global(f[0]))).is_true()


func test_it_rides_out_from_its_planet() -> void:
	var d := _derelict()
	assert_float(d.position.length()).is_equal_approx(6500.0, 1.0)
	assert_bool(d.is_in_group("deep_space")).override_failure_message("out of the way of a ship in Veld's orbit").is_true()


func test_nothing_on_the_scope_before_the_dish_pings() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var t := BigDerelictMinimapTarget.new(_derelict())
	assert_bool(t.is_minimap_visible()).is_false()


func test_the_dish_ping_puts_it_on_the_scope() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var d := _derelict()
	var t := BigDerelictMinimapTarget.new(d)
	d.on_dish_ping()
	assert_bool(t.is_minimap_visible()).is_true()
	assert_bool(t.is_ping()).is_true()
	assert_float(t.search_radius()).override_failure_message("a search area from anywhere").is_greater(0.0)
	assert_str(t.search_key()).is_equal(d.key)
	assert_vector(t.get_minimap_position()).is_equal(d.global_position)


func test_it_hears_the_dish_from_across_the_system() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var d := _derelict()
	assert_bool(d.is_in_group("dish_listeners")).is_true()
	var dish: CommDish = auto_free(CommDish.new())
	dish.add_child(Polygon2D.new())  # a part to glow
	add_child(dish)
	dish.global_position = d.global_position + Vector2(-9000, 0)
	dish.ping()
	assert_bool(d.heard).override_failure_message("an answer, not instant").is_false()
	await await_millis(int(CommDish.DISH_ANSWER_DELAY * 1000.0) + 200)
	assert_bool(d.heard).is_true()


func test_it_goes_quiet_once_boarded() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var d := _derelict()
	var t := BigDerelictMinimapTarget.new(d)
	d.on_dish_ping()
	assert_bool(d.mark_boarded()).is_true()
	assert_bool(d.is_boarded()).is_true()
	assert_bool(_gs.progress.holds(Progress.BOARDED_DERELICTS, BigDerelict.FIRST)).is_true()
	assert_bool(t.is_minimap_visible()).is_false()


## Its hull is a solid echo at its own size whatever the dish has done, so the ship can
## see it coming rather than fly into it.
func test_its_hull_is_on_the_scope_before_the_dish_pings() -> void:
	var d := _derelict()
	var hull := BigDerelictHullMinimapTarget.new(d)
	assert_bool(hull.is_minimap_visible()).is_true()
	assert_bool(hull.is_ping()).is_false()
	assert_float(hull.echo_world_radius()).is_greater(400.0)
	assert_float(hull.search_radius()).override_failure_message("only the ping is heard from afar").is_equal(0.0)
	assert_object(hull.get_minimap_node()).is_same(d)


## On the scope it is the hull's own shape, where the derelict lies, not a round blob.
func test_its_hull_echo_is_the_hull_shape() -> void:
	var d := _derelict()
	var outline := BigDerelictHullMinimapTarget.new(d).echo_outline()
	assert_int(outline.size()).is_equal(BigDerelict.HULL.size())
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		box = box.expand(p)
	assert_float(maxf(box.size.x, box.size.y)).is_greater(1200.0)
	assert_bool(Geometry2D.is_point_in_polygon(d.global_position, outline)).is_true()


func test_its_hull_stays_on_the_scope_once_boarded() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var d := _derelict()
	d.on_dish_ping()
	d.mark_boarded()
	assert_bool(BigDerelictHullMinimapTarget.new(d).is_minimap_visible()).is_true()


func test_it_registers_its_hull_with_the_minimap() -> void:
	var minimap: Minimap = auto_free(Minimap.new())
	add_child(minimap)
	var d := _derelict()
	await await_idle_frame()
	var hulls := minimap.targets.filter(func(t: MinimapTarget) -> bool:
		return t is BigDerelictHullMinimapTarget and t.get_minimap_node() == d)
	assert_int(hulls.size()).is_equal(1)
	d.get_parent().remove_child(d)
	assert_bool(minimap.targets.any(func(t: MinimapTarget) -> bool:
		return t.get_minimap_node() == d)).is_false()


## An old save from before the derelict, the core running: it is heard on load.
func test_a_load_after_the_cold_start_has_it_pinging() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var d := _derelict()
	EventBus.planets_restored.emit()
	assert_bool(BigDerelictMinimapTarget.new(d).is_minimap_visible()).is_true()


func test_a_new_game_takes_it_off_the_scope() -> void:
	var d := _derelict()
	d.on_dish_ping()
	EventBus.planets_restored.emit()
	assert_bool(d.heard).is_false()


func test_its_computer_is_read_under_its_key() -> void:
	var d := _derelict()
	assert_str(d.computer_key()).is_equal(BigDerelict.FIRST)
	assert_bool(d.is_computer_read()).is_false()
	_gs.progress.mark(Progress.READ_COMPUTERS, d.computer_key())
	assert_bool(d.is_computer_read()).is_true()


## Open from the first day, with nothing heard, and still open through a load.
func test_the_breach_is_open_unheard() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	var d := _derelict()
	var breach := d.breach_area()
	assert_object(breach).is_not_null()
	EventBus.planets_restored.emit()
	await await_idle_frame()
	assert_bool(d.heard).is_false()
	assert_bool(breach.monitoring).is_true()
	# The mouth is outside the hull, off the breach's flank
	var surface := d.get_node("SonarSurface") as SonarSurface
	surface.refresh()
	assert_bool(surface.contains(d.breach_position())).is_false()


## Once it has been seen it is a landmark: on the chart for good, boarded and read or not.
func test_located_it_stays_on_the_chart_for_good() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	var d := _derelict()
	d.on_dish_ping()
	var t := BigDerelictMinimapTarget.new(d)
	_gs.progress.mark(Progress.PINPOINTED, t.search_key())
	_gs.progress.mark(Progress.BOARDED_DERELICTS, d.key)
	_gs.progress.mark(Progress.READ_COMPUTERS, d.computer_key())
	assert_bool(t.is_minimap_visible()).override_failure_message("no ping once boarded").is_false()
	var marks := Minimap.located_of([t] as Array[MinimapTarget], _gs.progress)
	assert_int(marks.size()).is_equal(1)
	assert_str(marks[0]["label"]).is_equal("DERELICT")


## A pilot who boards it with no signal up has it on the chart from then on. Sent to it later,
## there is still a signal on the chart to put a waypoint on, until they have.
func test_boarded_unheard_it_goes_on_the_chart() -> void:
	_gs.progress.set_stage(Progress.Stage.DAY_1)
	var d := _derelict()
	var t := BigDerelictMinimapTarget.new(d)
	var list := [t] as Array[MinimapTarget]
	assert_array(Minimap.located_of(list, _gs.progress)).is_empty()
	d.mark_boarded()
	assert_str(Minimap.located_of(list, _gs.progress)[0]["label"]).is_equal("DERELICT")
	_gs.progress.set_stage(Progress.Stage.HEADING)
	_gs.progress.flag(Progress.SIGNAL_FOUND)
	assert_str(Minimap.located_of(list, _gs.progress)[0]["label"]).is_equal("UNKNOWN SIGNAL")
	_gs.progress.flag(Progress.SIGNAL_PINNED)
	assert_str(Minimap.located_of(list, _gs.progress)[0]["label"]).is_equal("DERELICT")


## Three equal holds side by side, the breach under the middle one, the cabin pod under the
## bow one; the hull is solid over all of them.
func test_the_breach_is_under_the_middle_hold_and_the_pod_under_the_bow() -> void:
	var d := _derelict()
	var surface := d.get_node("SonarSurface") as SonarSurface
	surface.refresh()
	var holds: Array = TallowArt.HOLDS
	assert_int(holds.size()).is_equal(3)
	for i in holds.size():
		var x: float = holds[i]
		assert_bool(surface.contains(d.to_global(Vector2(x + TallowArt.HOLD_W / 2.0, -120.0)))).is_true()
		if i > 0:
			assert_float(x - float(holds[i - 1])).is_equal_approx(float(holds[1]) - float(holds[0]), 0.5)
	var middle := Vector2(float(holds[1]), float(holds[1]) + TallowArt.HOLD_W)
	assert_float(d.BREACH_RECT.get_center().x).is_equal_approx((middle.x + middle.y) / 2.0, 1.0)
	assert_float(d.BREACH_MOUTH.x).is_equal_approx(d.BREACH_RECT.get_center().x, 1.0)
	assert_bool(d.BREACH_RECT.position.x > middle.x and d.BREACH_RECT.end.x < middle.y).is_true()
	assert_float(d.BREACH_MOUTH.y).is_greater(TallowArt.HOLD_H)
	assert_vector(d.breach_area().position).is_equal(d.BREACH_RECT.get_center())
	# The pod: under the bow hold, below its floor, and solid
	var pod := Rect2(TallowArt.POD[0], Vector2.ZERO)
	for p: Vector2 in TallowArt.POD:
		pod = pod.expand(p)
	assert_bool(pod.position.x > float(holds[2]) and pod.end.x < float(holds[2]) + TallowArt.HOLD_W).is_true()
	assert_float(pod.end.y).is_greater(TallowArt.HOLD_H)
	assert_bool(surface.contains(d.to_global(Vector2(pod.get_center().x, (TallowArt.HOLD_H + pod.end.y) / 2.0)))).is_true()


## A ship flying into the breach, under the middle hold, emits breach_entered.
func test_a_ship_in_the_breach_boards() -> void:
	var d := _derelict()
	var entered: Array = []
	d.breach_entered.connect(func(s: Node2D) -> void: entered.append(s))
	var ship: CharacterBody2D = auto_free(CharacterBody2D.new())
	ship.add_to_group("ship")
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 12.0
	shape.shape = circle
	ship.add_child(shape)
	add_child(ship)
	ship.global_position = d.breach_position()
	await await_idle_frame()
	await get_tree().physics_frame
	assert_array(entered).is_empty()
	ship.global_position = d.to_global(d.BREACH_RECT.get_center())
	for i in 3:
		await get_tree().physics_frame
	assert_array(entered).contains([ship])
