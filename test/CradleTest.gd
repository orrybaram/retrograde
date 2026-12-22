extends GdUnitTestSuite


const SAVE_FILE := "user://cradle_test_save.cfg"
const PART := "test_part"
const PART_OUTLINE := [
	Vector2(-58, -30), Vector2(50, -30), Vector2(58, -22), Vector2(58, 22),
	Vector2(50, 30), Vector2(-58, 30),
]

var _world: Node2D
var _gs: GameState
var _station: SpaceStation
var _claw: DorsalClaw

func before_test() -> void:
	_world = auto_free(Node2D.new()) as Node2D
	add_child(_world)
	_gs = auto_free(GameState.new()) as GameState
	_gs.mark_station_whole()
	_gs.progress.flag(Progress.CORE_STARTED)
	add_child(_gs)
	_station = load("res://entities/structures/SpaceStation.tscn").instantiate() as SpaceStation
	_world.add_child(_station)
	await get_tree().process_frame
	_claw = Cradle.find(get_tree()) as DorsalClaw
	for t in ["reach_time", "swing_time", "set_time", "open_time", "stow_time", "shut_time", "reset_time"]:
		_claw.set(t, 0.02)

func after_test() -> void:
	Freight.clear_all(get_tree())
	NavSystem.track_home()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))

func _bay(xf: Transform2D) -> Freight:
	var f := Freight.new()
	f.component = PART
	f.label = "TEST PART"
	f.mass = 4.0
	f.outline = PackedVector2Array(PART_OUTLINE)
	f.lug_position = Vector2(-58, 0)
	f.lug_facing = Vector2.LEFT
	_world.add_child(f)
	f.global_transform = xf
	return f

func _at_drop(offset := Vector2.ZERO, turn := 0.0) -> Transform2D:
	var drop := _claw.drop_pose()
	return Transform2D(drop.get_rotation() + turn, drop.origin + _station.global_transform.basis_xform(offset))

func _arm_home(on: bool) -> void:
	if on:
		_gs.progress.mark(Progress.SEATED_SECTIONS, Sections.DORSAL_ARM)
	else:
		_gs.progress = _gs.progress.fresh()
		for id in GameState.station_pieces():
			if id != Sections.DORSAL_ARM:
				_gs.progress.mark(Progress.SEATED_SECTIONS, id)
		_gs.progress.flag(Progress.CORE_STARTED)
	Mount.for_section(get_tree(), Sections.DORSAL_ARM).refresh()

func _state() -> String:
	return _claw.state_machine.get_current_state_name()


func test_sr7s_one_cradle_is_the_dorsal_claw() -> void:
	assert_object(_claw).is_not_null()
	assert_object(_claw.get_parent()).is_same(_station)
	assert_int(get_tree().get_nodes_in_group("cradles").size()).is_equal(1)
	assert_str(_state()).is_equal("ClawStowed")

func test_a_load_at_the_drop_point_is_clear_of_the_hull() -> void:
	var outline := PackedVector2Array(PART_OUTLINE)
	var hull := (_station.get_node("CollisionShape2D") as CollisionPolygon2D).polygon
	var at := Transform2D(PI, _claw.drop_point)
	for p in outline:
		assert_bool(Geometry2D.is_point_in_polygon(at * p, hull)).is_false()

func test_the_bay_is_in_the_front_wall_of_the_tower() -> void:
	var hull := _station.get_node("Visuals/Tower/Hull") as Polygon2D
	var box := Freight.bounds(_station.global_transform.affine_inverse() * hull.global_transform * hull.polygon)
	var strip := _station.get_node("Visuals/Strip/ContainerTop1") as Polygon2D
	var top := Freight.bounds(_station.global_transform.affine_inverse() * strip.global_transform * strip.polygon).position.y
	assert_float(_claw.bay.position.x).is_equal_approx(box.end.x, 4.0)
	assert_float(_claw.bay.position.y - TowerBay.HALF).is_greater_equal(box.position.y)
	assert_float(_claw.bay.position.y + TowerBay.HALF).override_failure_message("over the containers").is_less(top)

func test_the_drop_point_and_the_bay_are_in_the_arms_reach() -> void:
	var reach := _claw.upper_length + _claw.fore_length
	var grip := _claw.drop_point + Vector2.LEFT * (DorsalClaw.half_length(null) + _claw.palm)
	assert_float(grip.distance_to(_claw.shoulder)).is_less(reach)
	assert_float(_claw.slot_wrist().distance_to(_claw.shoulder)).is_less(reach)


func test_every_size_of_piece_goes_in_clear_of_the_station() -> void:
	var delta := 0.02
	_claw.set_process(false)
	for size: Vector2 in [Vector2(85, 41), Vector2(48, 96), Vector2(96, 90), Vector2(146, 46), Vector2(180, 100)]:
		for turn: float in [0.0, 0.7, -0.7, 2.5, PI]:
			_claw.refresh()
			for t: Array in [["reach_time", 0.02], ["swing_time", 6.0], ["set_time", 3.5]]:
				_claw.set(t[0], t[1])
			var f := _bay(_at_drop(Vector2.ZERO, turn))
			var h := size * 0.5
			f.outline = PackedVector2Array([-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)])
			_claw.wrist = _claw.grip_wrist(f, _claw.pose_of(f))
			_claw._grab(f)
			var what := "%s turned %s" % [size, turn]
			var last := _claw.pose_of(f).origin
			while _state() == "ClawDelivering":
				_claw.state_machine.current_state.process(delta)
				var box := Freight.bounds(_claw.pose_of(f) * f.outline)
				assert_float(box.end.y).override_failure_message("%s: over the containers" % what).is_less(-76.0)
				if _claw.is_lined_up():
					assert_float(box.position.y).override_failure_message("%s: under the lintel" % what).is_greater_equal(_claw.bay.position.y - TowerBay.HALF)
					assert_float(box.end.y).override_failure_message("%s: over the sill" % what).is_less_equal(_claw.bay.position.y + TowerBay.HALF)
				elif box.end.y > -290.0 and _state() == "ClawDelivering":
					assert_float(box.position.x).override_failure_message("%s: clear of the cab" % what).is_greater_equal(-543.0)
				assert_float(_claw.wrist.distance_to(_claw.reachable(_claw.wrist))).override_failure_message("%s: in reach" % what).is_less(0.5)
				assert_float(_claw.pose_of(f).origin.distance_to(last)).override_failure_message("%s: no jump" % what).is_less(12.0)
				last = _claw.pose_of(f).origin
			assert_float(Freight.bounds(_claw.pose_of(f) * f.outline).end.x).override_failure_message("%s: all the way in" % what).is_less_equal(_claw.bay.position.x + 0.5)
			f.free()
			_claw.piece = null

func test_the_doors_open_for_a_piece_and_shut_behind_it() -> void:
	assert_bool(_claw.bay_wanted()).is_false()
	_claw.seat(_bay(_at_drop()))
	assert_bool(_claw.bay_wanted()).is_true()
	await await_millis(600)
	assert_bool(_claw.bay_wanted()).is_false()

func test_it_takes_a_component_anywhere_in_the_catch_radius_at_any_angle() -> void:
	for pose: Array in [[Vector2.ZERO, 0.0], [Vector2(60, -50), 0.6], [Vector2(-40, 70), -1.1], [Vector2(20, 20), PI]]:
		var bay := _bay(_at_drop(pose[0], pose[1]))
		assert_object(Cradle.accepting(get_tree(), bay)).override_failure_message("taken at %s, turned %s" % pose).is_same(_claw)
		bay.free()

func test_out_of_the_catch_radius_it_does_not() -> void:
	assert_object(Cradle.accepting(get_tree(), _bay(_at_drop(Vector2(_claw.catch_radius + 10.0, 0))))).is_null()

func test_only_a_component_goes_in_the_cradle() -> void:
	var drop := _claw.drop_pose()
	assert_object(Cradle.accepting(get_tree(), Freight.spawn(_world, drop.origin, drop.get_rotation()))).is_null()
	assert_object(Cradle.accepting(get_tree(), Freight.spawn_section(_world, Sections.FUEL_TANK, drop.origin, drop.get_rotation()))).is_null()

func test_the_release_prompt_offers_the_cradle() -> void:
	assert_object(CarryingState.home_for(get_tree(), _bay(_at_drop()))).is_same(_claw)

func test_no_arm_and_nothing_is_taken() -> void:
	_arm_home(false)
	assert_bool(_claw.arm_home()).is_false()
	assert_object(Cradle.accepting(get_tree(), _bay(_at_drop()))).is_null()
	_arm_home(true)
	assert_object(Cradle.accepting(get_tree(), _bay(_at_drop()))).is_same(_claw)

func test_a_dead_core_takes_nothing() -> void:
	_gs.progress = _gs.progress.fresh()
	_gs.mark_station_whole()
	assert_object(Cradle.accepting(get_tree(), _bay(_at_drop()))).is_null()
	assert_array(_claw.slope_lamps()).contains_exactly([Colors.MUSTARD_DARK, Colors.MUSTARD_DARK])


func test_let_go_of_it_is_the_cradles_at_once_and_goes_below() -> void:
	var bay := _bay(_at_drop(Vector2(30, -20), 0.4))
	_claw.seat(bay)
	assert_array(_gs.cradled).contains_exactly([PART])
	assert_bool(bay.is_in_group("freight")).is_false()
	assert_bool(bay.is_in_group("sonar_listeners")).is_false()
	assert_object(NavSystem.get_target()).is_null()
	assert_str(_state()).is_equal("ClawDelivering")
	assert_bool(_claw.is_full()).is_true()
	await await_millis(600)
	assert_bool(is_instance_valid(bay)).override_failure_message("gone below").is_false()
	assert_str(_state()).is_equal("ClawStowed")
	assert_bool(_claw.is_full()).override_failure_message("the pad is back up").is_false()

func test_the_bay_is_always_open() -> void:
	_claw.seat(_bay(_at_drop()))
	assert_bool(_claw.fits(_bay(_at_drop()))).override_failure_message("busy mid-delivery").is_false()
	await await_millis(600)
	var second := _bay(_at_drop())
	assert_object(Cradle.accepting(get_tree(), second)).is_same(_claw)
	_claw.seat(second)
	assert_array(_gs.cradled).contains_exactly([PART, PART])

func test_a_load_leaves_the_bay_ready() -> void:
	_claw.seat(_bay(_at_drop()))
	_claw.refresh()
	assert_bool(_claw.is_full()).is_false()
	assert_str(_state()).is_equal("ClawStowed")
	assert_array(_gs.cradled).contains_exactly([PART])


func test_the_lamps_say_which_side_of_level_the_load_is() -> void:
	var ship := auto_free(load("res://entities/Ship/Ship.tscn").instantiate()) as Ship
	_world.add_child(ship)
	var bay := _bay(Transform2D.IDENTITY)
	ship.carry(bay, true)
	var red := Colors.RUST_RED
	var green := Colors.SAGE
	for case: Array in [[-80.0, [red, green]], [0.0, [green, green]], [80.0, [green, red]]]:
		ship.global_transform = _at_drop(Vector2(250, case[0])) * bay.transform.affine_inverse()
		assert_array(_claw.slope_lamps()).override_failure_message("%s px below level" % case[0]).contains_exactly(case[1])
	ship.global_transform = _at_drop(Vector2(_claw.warn_radius + 50.0, 0)) * bay.transform.affine_inverse()
	assert_array(_claw.slope_lamps()).override_failure_message("far off: dark").contains_exactly([Colors.MUSTARD_DARK, Colors.MUSTARD_DARK])
	assert_bool(_claw.beam_on()).override_failure_message("far off: the bay is dark").is_false()
	ship.global_transform = _at_drop(Vector2(250, 0)) * bay.transform.affine_inverse()
	assert_bool(_claw.beam_on()).override_failure_message("near: the bay lights").is_true()

func test_with_nothing_coming_the_bay_is_dark() -> void:
	assert_bool(_claw.is_open()).is_true()
	assert_bool(_claw.beam_on()).is_false()
	assert_array(_claw.slope_lamps()).contains_exactly([Colors.MUSTARD_DARK, Colors.MUSTARD_DARK])


func test_what_is_waiting_is_saved_and_leaves_no_loose_copy() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("wreck", "freight", [{"component": PART}, {"section": Sections.FUEL_TANK}])
	cfg.save(SAVE_FILE)
	Save.save_cradled(PackedStringArray([PART]), SAVE_FILE)
	cfg.load(SAVE_FILE)
	assert_array(cfg.get_value("sections", "cradled")).contains_exactly([PART])
	assert_array(cfg.get_value("wreck", "freight")).contains_exactly([{"section": Sections.FUEL_TANK}])

func test_a_save_from_before_the_cradle_has_it_empty() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "stores", 0)
	cfg.save(SAVE_FILE)
	assert_array(SaveSnapshot.read(SAVE_FILE).cradled()).is_empty()

func test_an_old_saves_cargo_bay_waiting_in_the_cradle_is_left_out() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sections", "cradled", PackedStringArray(["cargo_bay"]))
	cfg.save(SAVE_FILE)
	assert_array(SaveSnapshot.read(SAVE_FILE).cradled()).is_empty()
	cfg.set_value("sections", "cradled", "cargo_bay")
	cfg.save(SAVE_FILE)
	assert_array(SaveSnapshot.read(SAVE_FILE).cradled()).is_empty()
	cfg.set_value("sections", "cradled", "")
	cfg.save(SAVE_FILE)
	assert_array(SaveSnapshot.read(SAVE_FILE).cradled()).is_empty()

func test_an_old_saves_fitted_cargo_bay_is_not_on_the_ship() -> void:
	_gs.progress.mark(Progress.FITTED_COMPONENTS, "cargo_bay")
	assert_array(_gs.fitted()).is_empty()

func test_an_old_saves_loose_cargo_bay_is_not_put_back() -> void:
	Freight.restore_all(_world, [
		{"component": "cargo_bay", "x": 10.0, "y": 0.0, "buried": true, "lodged": true},
		{"section": Sections.FUEL_TANK, "x": 400.0, "y": 0.0},
	])
	var back := get_tree().get_nodes_in_group("freight")
	assert_int(back.size()).is_equal(1)
	assert_str((back[0] as Freight).section).is_equal(Sections.FUEL_TANK)


func test_a_clamped_component_tracks_the_drop_point() -> void:
	var bay := _bay(Transform2D(0.0, Vector2(3000, 0)))
	var target := bay.destination() as NodeTrackingTarget
	assert_vector(target.node.global_position).is_equal_approx(_claw.drop_pose().origin, Vector2(0.5, 0.5))
	assert_str(target.get_label()).is_equal("CRADLE")


func test_the_folded_arm_is_what_the_mount_takes() -> void:
	var m := Mount.for_section(get_tree(), Sections.DORSAL_ARM)
	var art := _station.get_node("Visuals/Tower/DorsalArm") as Polygon2D
	var part := _station.global_transform.affine_inverse() * art.global_transform * art.polygon
	var outline := PackedVector2Array(Sections.DATA[Sections.DORSAL_ARM]["outline"])
	var seated := m.transform * outline
	for i in outline.size():
		assert_float(seated[i].distance_to(part[i])).is_less(6.0)
	var w := _claw.stow_wrist
	for p in [_claw.shoulder + Vector2(0, -8), _claw.elbow_for(w), w, w + Vector2(40, 30), w + Vector2(40, -30)]:
		assert_bool(Geometry2D.is_point_in_polygon(p, part)).override_failure_message("%s is inside the folded arm" % p).is_true()

func test_the_folded_arm_is_the_hardest_carry() -> void:
	var arm := Freight.box_inertia(PackedVector2Array(Sections.DATA[Sections.DORSAL_ARM]["outline"]), 1.0)
	for id in [Sections.FUEL_TANK, Sections.SOLAR_ARRAY]:
		assert_float(arm).is_greater(Freight.box_inertia(PackedVector2Array(Sections.DATA[id]["outline"]), 1.0))
