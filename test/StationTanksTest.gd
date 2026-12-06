extends GdUnitTestSuite

## SRV-7's two fuel tanks: the lower one blown out and leaking, the upper one (the FUEL TANK
## Section) carrying a level meter that comes home empty.

var _station: SpaceStation

func before_test() -> void:
	_station = auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate()) as SpaceStation
	add_child(_station)
	await get_tree().process_frame

func after_test() -> void:
	Freight.clear_all(get_tree())
	NavSystem.track_home()

func _gauge() -> FuelGauge:
	return _station.get_node("Visuals/Drive/FuelTank/Gauge") as FuelGauge

func _breach() -> TankBreach:
	return _station.get_node("Visuals/Drive/FuelTankLower/Breach") as TankBreach


func test_the_lower_tank_leaks() -> void:
	var breach := _breach()
	for i in 60:
		breach._process(1.0 / 30.0)
	assert_int(breach.puff_count()).is_greater(0)


func test_the_leak_sputters_but_never_stops() -> void:
	var lo := INF
	var hi := 0.0
	for i in 400:
		var r := TankBreach.rate_at(i * 0.05)
		lo = minf(lo, r)
		hi = maxf(hi, r)
	assert_float(lo).is_greater_equal(TankBreach.RATE_MIN)
	assert_float(hi - lo).override_failure_message("it comes in gasps").is_greater(3.0)


func test_the_hole_is_on_the_lower_tank() -> void:
	var tank := (_station.get_node("Visuals/Drive/FuelTankLower") as Polygon2D).polygon
	assert_bool(Geometry2D.is_point_in_polygon(TankBreach.HOLE_AT, tank)).is_true()


func test_the_upper_tank_comes_home_empty() -> void:
	var gauge := _gauge()
	assert_float(gauge.level).is_equal(0.0)
	assert_float(gauge.fill_rect().size.x).is_equal(0.0)


func test_the_meter_sits_on_the_upper_tank() -> void:
	var tank := (_station.get_node("Visuals/Drive/FuelTank") as Polygon2D).polygon
	var slot := FuelGauge.SLOT
	for corner in [slot.position, slot.end, Vector2(slot.position.x, slot.end.y), Vector2(slot.end.x, slot.position.y)]:
		assert_bool(Geometry2D.is_point_in_polygon(corner, tank)).is_true()


func test_the_meter_fills_from_the_aft_end() -> void:
	var gauge := _gauge()
	gauge.snap(0.5)
	var fill := gauge.fill_rect()
	assert_float(fill.position.x).is_equal_approx(FuelGauge.SLOT.grow(-1.5).position.x, 0.01)
	assert_float(fill.size.x).is_equal_approx(FuelGauge.SLOT.grow(-1.5).size.x * 0.5, 0.01)
	gauge.level = 2.0
	assert_float(gauge.level).is_equal(1.0)


# --- wear across the hull ---

func _damage() -> HullDamage:
	return _station.get_node("HullDamage") as HullDamage


func test_the_hull_is_marked_all_over() -> void:
	assert_int(_damage().mark_list().size()).is_greater((auto_free(HullDamage.new()) as HullDamage).marks / 2)
	assert_int(_damage().flap_list().size()).is_greater(0)


func test_the_sections_stay_clean() -> void:
	for part in ["Visuals/Drive/FuelTank", "Visuals/Power/SolarArray", "Visuals/Tower/DorsalArm"]:
		var art := _station.get_node(part) as Polygon2D
		var poly := _station.global_transform.affine_inverse() * art.global_transform * art.polygon
		for m in _damage().mark_list():
			assert_bool(Geometry2D.is_point_in_polygon(m["at"], poly)).override_failure_message(
				"%s is clean: a mark landed on it" % part).is_false()


func test_the_damage_is_the_same_every_run() -> void:
	var other: SpaceStation = auto_free(load("res://entities/structures/SpaceStation.tscn").instantiate())
	add_child(other)
	await get_tree().process_frame
	var a := _damage().mark_list()
	var b := (other.get_node("HullDamage") as HullDamage).mark_list()
	assert_int(b.size()).is_equal(a.size())
	assert_vector(b[0]["at"]).is_equal(a[0]["at"])


func test_the_prologue_station_is_clean() -> void:
	var gs: GameState = auto_free(GameState.new())
	add_child(gs)
	gs.progress.set_stage(Progress.Stage.DAY_1)
	_station.refresh_all(get_tree())
	assert_bool(_damage().visible).is_false()
	assert_bool(_breach().visible).is_false()
	gs.progress.flag(Progress.STORM_HIT)
	_station.refresh_all(get_tree())
	assert_bool(_damage().visible).is_true()
	assert_bool(_breach().visible).is_true()


# --- the containers' lamps ---

func test_the_containers_fill_in_order() -> void:
	assert_int(ContainerLamps.fill(0, 0)).is_equal(ContainerLamps.Fill.FILLING)
	assert_int(ContainerLamps.fill(1, 0)).is_equal(ContainerLamps.Fill.EMPTY)
	assert_int(ContainerLamps.fill(0, 3)).is_equal(ContainerLamps.Fill.FULL)
	assert_int(ContainerLamps.fill(1, 3)).is_equal(ContainerLamps.Fill.FILLING)
	assert_int(ContainerLamps.fill(7, 99)).is_equal(ContainerLamps.Fill.FULL)


func _locker() -> ContainerLamps:
	return _station.find_child("Lamps", true, false) as ContainerLamps


func test_the_artifact_locker_is_dark_until_pinged() -> void:
	var gs: GameState = auto_free(GameState.new())
	add_child(gs)
	var lamps := _locker()
	lamps.on_sonar_touched()
	assert_bool(lamps.is_tearing()).override_failure_message("empty, it has nothing to answer with").is_false()
	gs.progress.flag(Progress.ARTIFACT_DELIVERED)
	lamps._process(0.0)
	assert_bool(lamps.is_tearing()).override_failure_message("stored, it stays dark").is_false()
	assert_bool(lamps.is_in_group("sonar_listeners")).is_true()
	lamps.on_sonar_touched()
	assert_bool(lamps.is_tearing()).override_failure_message("a ping makes it tear").is_true()
	var tear := lamps.get_node("Tear") as ArtifactTear
	tear._process(ArtifactTear.TEAR + 0.1)
	assert_bool(lamps.is_tearing()).override_failure_message("and it goes dark again").is_false()

func test_the_blocks_banked_survive_a_load_and_count_after_the_storm() -> void:
	var store := Progress.MemoryStore.new()
	var ledger := Progress.new(store)
	ledger.set_stage(Progress.Stage.POST_STORM)
	ledger.record_delivery(5)
	ledger.record_delivery(5)
	assert_int(ledger.resumed().blocks_banked()).is_equal(2)
	assert_int(ledger.fresh().blocks_banked()).is_equal(0)
