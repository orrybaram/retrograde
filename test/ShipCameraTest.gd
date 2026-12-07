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
