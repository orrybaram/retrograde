extends GdUnitTestSuite

## SRV-7 coming alive, watched (WakeCinematic): the camera frames the station, holds on the
## ping, comes home and hands the controls back - or comes straight home on a skip.


func _rig() -> Array:
	var world: Node2D = auto_free(Node2D.new())
	add_child(world)
	var station := Node2D.new()
	station.position = Vector2(2000, 0)
	world.add_child(station)
	var lights := StationLights.new()
	lights.name = "Lights"
	station.add_child(lights)
	var power := StationPower.new()
	power.name = "StationPower"
	power.lights = NodePath("../Lights")
	station.add_child(power)
	var holder := Node2D.new()
	holder.position = Vector2(2200, 0)
	world.add_child(holder)
	var camera := ShipCamera.new()
	camera.zoom = Vector2(2.5, 2.5)
	camera.original_zoom = Vector2(1.2, 1.2)
	holder.add_child(camera)
	var cine := WakeCinematic.new()
	world.add_child(cine)
	cine.set_process(false)
	cine.set_process_input(false)
	cine.start(camera, power)
	return [cine, camera, power, station]


func test_the_whole_station_fits_on_screen() -> void:
	var r := WakeCinematic.frame_rect(StationLights.default_windows() + StationLights.default_beacons())
	var z := WakeCinematic.frame_zoom(r, Vector2(1280, 720))
	assert_float(r.size.x * WakeCinematic.FRAME_MARGIN * z.x).is_less_equal(1280.0 + 0.01)
	assert_float(r.size.y * WakeCinematic.FRAME_MARGIN * z.y).is_less_equal(720.0 + 0.01)
	# and it is not shrunk to a speck: one side fills the screen
	assert_bool(is_equal_approx(r.size.x * WakeCinematic.FRAME_MARGIN * z.x, 1280.0) or is_equal_approx(r.size.y * WakeCinematic.FRAME_MARGIN * z.y, 720.0)).is_true()


func test_frame_zoom_is_clamped() -> void:
	assert_float(WakeCinematic.frame_zoom(Rect2(0, 0, 10, 10), Vector2(1280, 720)).x).is_equal_approx(WakeCinematic.FRAME_ZOOM_MAX, 0.0001)
	assert_float(WakeCinematic.frame_zoom(Rect2(0, 0, 100000, 100000), Vector2(1280, 720)).x).is_equal_approx(WakeCinematic.FRAME_ZOOM_MIN, 0.0001)


func test_it_frames_the_station_then_hands_back_after_the_ping() -> void:
	var rig := _rig()
	var cine: WakeCinematic = rig[0]
	var camera: ShipCamera = rig[1]
	var power: StationPower = rig[2]
	assert_bool(cine.is_playing()).is_true()
	cine._process(WakeCinematic.FRAME_TIME + 0.1)
	assert_float(cine.weight).is_equal(1.0)
	# Centred on the lights, not the ship
	var centre := WakeCinematic.frame_rect(StationLights.default_windows() + StationLights.default_beacons()).get_center() + Vector2(2000, 0)
	assert_vector(camera.global_position + camera.offset).is_equal_approx(centre, Vector2(0.01, 0.01))
	# Pulled back off the dock to fit the station on this screen
	var fit := WakeCinematic.frame_zoom(WakeCinematic.frame_rect(cine._frame_points()), camera.get_viewport_rect().size)
	assert_vector(camera.zoom).is_equal_approx(fit, Vector2(0.001, 0.001))
	assert_float(camera.zoom.x).is_less(2.5)
	# It holds on the station however long the wake takes, until the dish is on the air
	for i in 10:
		cine._process(1.0)
	assert_int(cine.phase).is_equal(WakeCinematic.Phase.FRAMING)
	power.on_air.emit()
	cine._process(WakeCinematic.PING_HOLD * 0.5)
	assert_int(cine.phase).is_equal(WakeCinematic.Phase.HOLDING)
	cine._process(WakeCinematic.PING_HOLD)
	assert_int(cine.phase).is_equal(WakeCinematic.Phase.RETURNING)
	cine._process(WakeCinematic.RETURN_TIME + 0.1)
	assert_bool(cine.is_playing()).is_false()
	assert_vector(camera.offset).is_equal(Vector2.ZERO)
	assert_vector(camera.zoom).is_equal_approx(Vector2(1.2, 1.2), Vector2(0.001, 0.001))


func test_a_skip_comes_straight_home() -> void:
	var rig := _rig()
	var cine: WakeCinematic = rig[0]
	var camera: ShipCamera = rig[1]
	cine._process(0.5)
	cine.skip()
	assert_bool(cine.skipped).is_true()
	cine._process(WakeCinematic.SKIP_RETURN_TIME + 0.01)
	assert_bool(cine.is_playing()).is_false()
	assert_vector(camera.offset).is_equal(Vector2.ZERO)


func test_the_controls_come_back_even_if_the_dish_never_pings() -> void:
	var cine: WakeCinematic = _rig()[0]
	var t := 0.0
	while cine.is_playing() and t < WakeCinematic.MAX_TIME + WakeCinematic.RETURN_TIME + 1.0:
		cine._process(0.25)
		t += 0.25
	assert_bool(cine.is_playing()).is_false()


func test_stop_puts_the_camera_home_at_once() -> void:
	var rig := _rig()
	var cine: WakeCinematic = rig[0]
	var camera: ShipCamera = rig[1]
	cine._process(1.0)
	cine.stop()
	assert_bool(cine.is_playing()).is_false()
	assert_vector(camera.offset).is_equal(Vector2.ZERO)


func _press(action: StringName) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return e


func test_the_action_key_skips() -> void:
	var cine: WakeCinematic = _rig()[0]
	cine._process(WakeCinematic.SKIP_GRACE + 0.1)
	cine._input(_press(&"action"))
	assert_bool(cine.skipped).is_true()
	assert_int(cine.phase).is_equal(WakeCinematic.Phase.RETURNING)


func test_enter_and_esc_skip_too() -> void:
	for a: StringName in [&"ui_accept", &"ui_cancel"]:
		var cine: WakeCinematic = _rig()[0]
		cine._process(WakeCinematic.SKIP_GRACE + 0.1)
		cine._input(_press(a))
		assert_bool(cine.skipped).override_failure_message("%s skips" % a).is_true()


func test_a_press_straight_after_the_console_log_is_not_a_skip() -> void:
	# The same keys skip the reboot log: mashing through it must not skip this unseen
	var cine: WakeCinematic = _rig()[0]
	cine._process(WakeCinematic.SKIP_GRACE * 0.5)
	cine._input(_press(&"action"))
	assert_bool(cine.skipped).is_false()
	assert_int(cine.phase).is_equal(WakeCinematic.Phase.FRAMING)


func test_a_watched_wake_is_over_in_a_few_seconds() -> void:
	# From REBOOT CORE to the dish's ping: the core's cold start, the lights, the dish's
	# swing up - however far round the Sun is
	var lights: StationLights = auto_free(StationLights.new())
	lights.windows = StationLights.default_windows()
	lights.beacons = StationLights.default_beacons()
	var cold_start := CoreHousing.SEAT_TIME + CoreHousing.CYCLE_DELAY + CoreHousing.CATCH_TIME
	var to_ping := cold_start + lights.wake_time() + CommDish.WAKE_SWING_MAX_TIME
	assert_float(to_ping).is_less_equal(8.0)
	# and the controls back soon after
	assert_float(to_ping + WakeCinematic.PING_HOLD + WakeCinematic.RETURN_TIME).is_less_equal(10.5)
