extends GdUnitTestSuite

## The ship camera's dev zoom (1 out, 2 in): it scales the zoom now and the zoom the states
## return to.


func test_dev_zoom_scales_the_zoom_and_where_it_returns_to() -> void:
	var cam := auto_free(ShipCamera.new()) as ShipCamera
	add_child(cam)
	cam.zoom = Vector2(1.2, 1.2)
	cam.original_zoom = Vector2(1.2, 1.2)
	cam.dev_zoom(ShipCamera.DEV_ZOOM_STEP)
	assert_vector(cam.zoom).is_equal_approx(Vector2(1.5, 1.5), Vector2(0.0001, 0.0001))
	assert_vector(cam.original_zoom).is_equal_approx(Vector2(1.5, 1.5), Vector2(0.0001, 0.0001))
	cam.dev_zoom(1.0 / ShipCamera.DEV_ZOOM_STEP)
	assert_vector(cam.zoom).is_equal_approx(Vector2(1.2, 1.2), Vector2(0.0001, 0.0001))


func test_keys_one_and_two_zoom_out_and_in() -> void:
	var cam := auto_free(ShipCamera.new()) as ShipCamera
	add_child(cam)
	cam.zoom = Vector2.ONE
	var key := InputEventKey.new()
	key.keycode = KEY_1
	key.pressed = true
	cam._unhandled_key_input(key)
	assert_float(cam.zoom.x).is_less(1.0)
	key.keycode = KEY_2
	cam._unhandled_key_input(key)
	cam._unhandled_key_input(key)
	assert_float(cam.zoom.x).is_greater(1.0)


func _resting() -> ShipCamera:
	var cam := auto_free(ShipCamera.new()) as ShipCamera
	add_child(cam)
	cam.set_process(false)
	cam.zoom = Vector2(1.2, 1.2)
	return cam


func test_holding_the_look_zooms_out_and_letting_go_comes_back() -> void:
	var cam := _resting()
	cam.looking = true
	cam._process(ShipCamera.LOOK_TIME * 0.5)
	assert_float(cam.zoom.x).is_between(1.2 * ShipCamera.LOOK_OUT + 0.01, 1.19)
	cam._process(ShipCamera.LOOK_TIME)
	assert_float(cam.zoom.x).is_equal_approx(1.2 * ShipCamera.LOOK_OUT, 0.001)
	cam.looking = false
	cam._process(ShipCamera.LOOK_TIME)
	assert_float(cam.zoom.x).is_equal_approx(1.2, 0.001)


func test_a_state_zooming_from_a_look_still_returns_to_the_resting_zoom() -> void:
	var cam := _resting()
	cam.looking = true
	cam._process(ShipCamera.LOOK_TIME)
	cam.zoom_camera_in(Vector2(1.5, 1.5))
	assert_vector(cam.original_zoom).is_equal_approx(Vector2(1.2, 1.2), Vector2(0.001, 0.001))
	var at := cam.zoom
	cam._process(0.1)
	assert_vector(cam.zoom).override_failure_message("the look fought the tween").is_equal(at)


func test_a_held_look_leaves_the_zoom_to_the_cinematic() -> void:
	var cam := _resting()
	cam.looking = true
	cam._process(ShipCamera.LOOK_TIME)
	cam.look_held = true
	cam.looking = false
	cam._process(ShipCamera.LOOK_TIME)
	assert_float(cam.zoom.x).is_equal_approx(1.2 * ShipCamera.LOOK_OUT, 0.001)
	cam.look_held = false
	cam._process(ShipCamera.LOOK_TIME)
	assert_float(cam.zoom.x).is_equal_approx(1.2, 0.001)
