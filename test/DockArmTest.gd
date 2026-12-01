extends GdUnitTestSuite

## SR-7's dock arm: out from day 1, so a new game has a berth to rest in; its lamps dark
## until every piece of the station is home, then lit on the core's battery.

var _world: Node2D
var _gs: GameState
var _station: SpaceStation

func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = GameState.new()
	_world.add_child(_gs)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	await get_tree().process_frame

func after_test() -> void:
	Freight.clear_all(get_tree())
	NavSystem.track_home()

func _arm() -> DockArm:
	return _station.get_node("DockArm") as DockArm

func _whole() -> void:
	for id in GameState.station_pieces():
		_gs.progress.mark(Progress.SEATED_SECTIONS, id)


func test_lit_only_when_whole_or_running() -> void:
	assert_bool(DockArm.should_be_lit(null)).is_false()
	assert_bool(DockArm.should_be_lit(_gs)).is_false()
	for id in Sections.DATA.keys():
		_gs.progress.mark(Progress.SEATED_SECTIONS, id)
	assert_bool(DockArm.should_be_lit(_gs)).override_failure_message("the hanging wing counts too").is_false()
	_gs.progress.mark(Progress.SEATED_SECTIONS, Sections.SOLAR_ARRAY_2)
	assert_bool(DockArm.should_be_lit(_gs)).is_true()


func test_a_running_core_means_the_lamps_are_lit() -> void:
	_gs.progress.flag(Progress.CORE_STARTED)
	assert_bool(DockArm.should_be_lit(_gs)).is_true()


func test_a_new_station_has_a_dark_dock_that_takes_a_ship() -> void:
	await get_tree().physics_frame
	var arm := _arm()
	var port := arm.get_port()
	assert_bool(port.accepts_docking()).override_failure_message("a berth from day 1").is_true()
	assert_bool(port.is_open()).override_failure_message("but nobody runs it").is_false()
	assert_bool(arm.is_lit()).is_false()
	for shape in arm.get_node("Slide").find_children("*", "CollisionShape2D", true, false):
		assert_bool(shape.disabled).is_false()


func test_a_load_into_a_whole_station_snaps_the_lamps_on() -> void:
	_whole()
	var arm := _arm()
	arm.refresh()
	assert_bool(arm.is_lit()).is_true()


func test_the_last_piece_catches_the_lamps_rather_than_snapping_them() -> void:
	var arm := _arm()
	_whole()
	arm._on_section_seated(Sections.SOLAR_ARRAY_2)
	assert_bool(arm.is_catching()).is_true()
	assert_bool(arm.is_lit()).override_failure_message("they catch while the player watches").is_false()


func test_the_station_no_longer_carries_the_boom_in_its_own_collision() -> void:
	# The boom collides from the arm
	var hull := _station.get_node("CollisionShape2D") as CollisionPolygon2D
	assert_bool(Geometry2D.is_point_in_polygon(Vector2(300, 100), hull.polygon)).is_false()

func test_the_boom_head_is_solid_up_to_the_pad() -> void:
	# The housing at the boom's end (RefuelBoom D15/D16) stood clear of the boom's collision,
	# so a ship could fly into it and sit there
	var poly := (_arm().get_node("Slide/BoomBody/Collision") as CollisionPolygon2D).polygon
	for p: Vector2 in [Vector2(200, 100), Vector2(357, 72), Vector2(357, 100), Vector2(374, 128)]:
		assert_bool(Geometry2D.is_point_in_polygon(p, poly)).override_failure_message("open at %s" % p).is_true()


func test_the_port_moves_with_the_station_through_the_arm() -> void:
	# The port hangs off the arm's Slide, not the station body: a ship let go of it must
	# keep the station's motion, not be left standing as SR-7 drifts on
	_station.linear_velocity = Vector2(30, -40)
	assert_vector(_arm().get_port().get_dock_velocity()).is_equal(Vector2(30, -40))


func test_the_lamps_catching_point_the_tracker_at_the_dock() -> void:
	NavSystem.clear()
	var arm := _arm()
	_whole()
	await arm.catch_lamps()
	var target := NavSystem.get_target() as NodeTrackingTarget
	assert_object(target).override_failure_message("the dock is tracked").is_not_null()
	assert_object(target.node).is_same(arm.get_port())
	assert_str(target.get_label()).is_equal(DockArm.DOCK_LABEL)


func test_docking_there_clears_the_pointer() -> void:
	var arm := _arm()
	NavSystem.track(arm.dock_target())
	NavSystem.docked_at(arm.get_port())
	assert_object(NavSystem.get_target()).is_null()


func test_docking_elsewhere_keeps_the_pointer() -> void:
	var arm := _arm()
	NavSystem.track(arm.dock_target())
	NavSystem.docked_at(_station)
	assert_object(NavSystem.get_target()).is_not_null()
	NavSystem.clear()


func test_a_load_into_a_whole_cold_station_points_at_the_dock_once_the_ship_is_placed() -> void:
	NavSystem.clear()
	_whole()
	EventBus.planets_restored.emit()
	assert_object(NavSystem.get_target()).override_failure_message("not before the ship is placed").is_null()
	EventBus.ship_respawned.emit()
	var target := NavSystem.get_target() as NodeTrackingTarget
	assert_object(target).override_failure_message("the pointer comes back on a load").is_not_null()
	assert_object(target.node).is_same(_arm().get_port())


func test_a_load_into_a_running_station_does_not_point_at_the_dock() -> void:
	NavSystem.clear()
	_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	EventBus.planets_restored.emit()
	EventBus.ship_respawned.emit()
	assert_object(NavSystem.get_target()).is_null()


func test_a_respawn_without_a_load_does_not_point_at_the_dock() -> void:
	NavSystem.clear()
	_whole()
	EventBus.ship_respawned.emit()
	assert_object(NavSystem.get_target()).override_failure_message("a relaunch is not a load").is_null()
